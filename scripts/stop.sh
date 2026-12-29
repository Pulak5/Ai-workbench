#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

stop_pid_file() {
  local name="$1"
  local pid_file="$PROJECT_ROOT/logs/${name}.pid"
  if [[ ! -f "$pid_file" ]]; then
    echo "$name: no pid file"
    return 0
  fi
  local pid
  pid="$(cat "$pid_file")"
  if kill -0 "$pid" 2>/dev/null; then
    echo "Stopping $name (pid $pid)..."
    kill "$pid" 2>/dev/null || true
    for _ in $(seq 1 15); do
      if ! kill -0 "$pid" 2>/dev/null; then
        break
      fi
      sleep 1
    done
    if kill -0 "$pid" 2>/dev/null; then
      echo "$name did not exit cleanly; sending SIGKILL..."
      kill -9 "$pid" 2>/dev/null || true
    fi
  else
    echo "$name (pid $pid) is not running"
  fi
  rm -f "$pid_file"
}

stop_pid_file "open-webui"
stop_pid_file "litellm"
stop_pid_file "llama-server"

echo "Checking ports 8001, 4000, 3000..."
if command -v ss >/dev/null 2>&1; then
  listeners="$(ss -tlnp 2>/dev/null | grep -E ':(8001|4000|3000)\b' || true)"
  if [[ -n "$listeners" ]]; then
    echo "WARNING: ports still listening:"
    echo "$listeners"
    exit 1
  fi
fi
echo "All ports (8001, 4000, 3000) are free."
