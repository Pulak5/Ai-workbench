#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

if [[ ! -f .env ]]; then
  echo "ERROR: .env not found." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

HOST="${HOST:-127.0.0.1}"
LLAMA_PORT="${LLAMA_PORT:-8001}"
GATEWAY_PORT="${GATEWAY_PORT:-4000}"

echo "=== 1. Direct llama-server /v1/chat/completions ==="
llama_start=$(date +%s%3N)
llama_resp=$(curl -fsS --max-time 60 "http://${HOST}:${LLAMA_PORT}/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d '{"model":"qwen2.5-1.5b-instruct","messages":[{"role":"user","content":"Reply with OK only."}],"max_tokens":16}')
llama_end=$(date +%s%3N)
echo "llama-server latency: $((llama_end - llama_start)) ms"
echo "llama-server response: $(echo "$llama_resp" | python3 -c 'import sys,json; d=json.load(sys.stdin); print(d["choices"][0]["message"]["content"].strip())')"

echo "=== 2. LiteLLM auth rejection (missing key -> expect 401) ==="
missing_status=$(curl -s -o /dev/null -w "%{http_code}" --max-time 15 "http://${HOST}:${GATEWAY_PORT}/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d '{"model":"local-chat","messages":[{"role":"user","content":"hi"}],"max_tokens":8}')
echo "Missing key HTTP status: $missing_status"

echo "=== 3. LiteLLM auth rejection (bad key -> expect 401) ==="
bad_status=$(curl -s -o /dev/null -w "%{http_code}" --max-time 15 "http://${HOST}:${GATEWAY_PORT}/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer invalid-test-key" \
  -d '{"model":"local-chat","messages":[{"role":"user","content":"hi"}],"max_tokens":8}')
echo "Bad key HTTP status: $bad_status"

echo "=== 4. LiteLLM valid key /v1/chat/completions ==="
gw_start=$(date +%s%3N)
gw_resp=$(curl -fsS --max-time 60 "http://${HOST}:${GATEWAY_PORT}/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer ${LITELLM_MASTER_KEY}" \
  -d '{"model":"local-chat","messages":[{"role":"user","content":"Reply with OK only."}],"max_tokens":16}')
gw_end=$(date +%s%3N)
echo "LiteLLM latency: $((gw_end - gw_start)) ms"
echo "LiteLLM response: $(echo "$gw_resp" | python3 -c 'import sys,json; d=json.load(sys.stdin); print(d["choices"][0]["message"]["content"].strip())')"

echo "=== 5. LiteLLM streaming check ==="
stream_full=$(curl -fsSN --max-time 60 "http://${HOST}:${GATEWAY_PORT}/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer ${LITELLM_MASTER_KEY}" \
  -d '{"model":"local-fast","messages":[{"role":"user","content":"Count 1 2 3."}],"max_tokens":16,"stream":true}')
echo "Streaming sample:"
printf '%s\n' "$stream_full" | sed -n '1,5p'

echo "=== 6. Memory & VRAM snapshot ==="
nvidia-smi --query-gpu=name,memory.used,memory.total,utilization.gpu --format=csv
free -h
