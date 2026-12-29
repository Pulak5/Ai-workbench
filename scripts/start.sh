#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

if [[ ! -f .env ]]; then
  echo "ERROR: .env not found. Copy .env.example to .env and set LITELLM_MASTER_KEY." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

HOST="${HOST:-127.0.0.1}"
LLAMA_PORT="${LLAMA_PORT:-8001}"
GATEWAY_PORT="${GATEWAY_PORT:-4000}"
WEBUI_PORT="${WEBUI_PORT:-3000}"
LOCAL_MODEL_PATH="${LOCAL_MODEL_PATH:-./models/qwen2.5-1.5b-instruct-q4_k_m.gguf}"
LOCAL_MODEL_ALIAS="${LOCAL_MODEL_ALIAS:-qwen2.5-1.5b-instruct}"
LOCAL_CONTEXT_SIZE="${LOCAL_CONTEXT_SIZE:-4096}"
LOCAL_GPU_LAYERS="${LOCAL_GPU_LAYERS:-99}"
OPEN_WEBUI_DATA_DIR="${OPEN_WEBUI_DATA_DIR:-./data/open-webui}"

if [[ "$HOST" != "127.0.0.1" ]]; then
  echo "ERROR: HOST must be 127.0.0.1 in Phase 1 (got: $HOST)." >&2
  exit 1
fi

mkdir -p "$PROJECT_ROOT/logs" "$OPEN_WEBUI_DATA_DIR"

wait_for_http() {
  local name="$1"
  local url="$2"
  local timeout_s="$3"
  local elapsed=0
  while (( elapsed < timeout_s )); do
    if curl -fsS --max-time 2 "$url" >/dev/null 2>&1; then
      echo "$name is ready ($url)"
      return 0
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done
  echo "ERROR: Timed out waiting for $name at $url after ${timeout_s}s" >&2
  return 1
}

# 1. Start llama-server
echo "Starting llama-server on ${HOST}:${LLAMA_PORT}..."
LD_LIBRARY_PATH="$PROJECT_ROOT/backends/local/bin" \
  nohup "$PROJECT_ROOT/backends/local/bin/llama-server" \
    --host "$HOST" \
    --port "$LLAMA_PORT" \
    --model "$LOCAL_MODEL_PATH" \
    --alias "$LOCAL_MODEL_ALIAS" \
    --ctx-size "$LOCAL_CONTEXT_SIZE" \
    --n-gpu-layers "$LOCAL_GPU_LAYERS" \
    --flash-attn auto \
    > "$PROJECT_ROOT/logs/llama-server.log" 2>&1 &
echo $! > "$PROJECT_ROOT/logs/llama-server.pid"

wait_for_http "llama-server" "http://${HOST}:${LLAMA_PORT}/health" 60

# 2. Start LiteLLM gateway
echo "Starting litellm on ${HOST}:${GATEWAY_PORT}..."
export LITELLM_MASTER_KEY
export LITELLM_LOCAL_MODEL_COST_MAP=True
nohup litellm \
  --config "$PROJECT_ROOT/gateway/config.yaml" \
  --host "$HOST" \
  --port "$GATEWAY_PORT" \
  > "$PROJECT_ROOT/logs/litellm.log" 2>&1 &
echo $! > "$PROJECT_ROOT/logs/litellm.pid"

wait_for_http "litellm" "http://${HOST}:${GATEWAY_PORT}/health/liveliness" 60

# 3. Start Open WebUI
echo "Starting open-webui on ${HOST}:${WEBUI_PORT}..."
DATA_DIR="$OPEN_WEBUI_DATA_DIR" \
  HOST="$HOST" \
  PORT="$WEBUI_PORT" \
  OPENAI_API_BASE_URL="http://${HOST}:${GATEWAY_PORT}/v1" \
  OPENAI_API_KEY="$LITELLM_MASTER_KEY" \
  WEBUI_AUTH=true \
  ENABLE_OLLAMA_API=false \
  nohup open-webui serve --host "$HOST" --port "$WEBUI_PORT" \
    > "$PROJECT_ROOT/logs/open-webui.log" 2>&1 &
echo $! > "$PROJECT_ROOT/logs/open-webui.pid"

wait_for_http "open-webui" "http://${HOST}:${WEBUI_PORT}/health" 90

echo "All Phase 1 services started on ${HOST}:"
echo "  llama-server: http://${HOST}:${LLAMA_PORT}"
echo "  litellm:      http://${HOST}:${GATEWAY_PORT}"
echo "  open-webui:   http://${HOST}:${WEBUI_PORT}"
