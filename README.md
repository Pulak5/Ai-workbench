# ai-workbench (Phase 1)

Local-only offline chat stack: `llama-server` → `litellm` gateway → `open-webui`.

All services bind strictly to `127.0.0.1` with zero cloud fallbacks (`ALLOW_CLOUD_FALLBACK=false`).

## Pinned Versions

- `llama-server`: CUDA 12.8 prebuilt `b13792` (`backends/local/bin/llama-server`)
- Model: `qwen2.5-1.5b-instruct-q4_k_m.gguf` (`1.1G`, `models/qwen2.5-1.5b-instruct-q4_k_m.gguf`)
- `litellm[proxy]`: `1.115.1` (`/home/pulak-sarkar/.local/bin/litellm`)
- `open-webui`: `0.14.3` (`/home/pulak-sarkar/.local/bin/open-webui`)

## Quickstart

1. Review `.env` (generated from `.env.example` with `LITELLM_MASTER_KEY` via `openssl rand -hex 24`).
2. Start all services:
   ```bash
   ./scripts/start.sh
   ```
3. Run the smoke test:
   ```bash
   ./scripts/smoke_test.sh
   ```
4. Check localhost-only bindings:
   ```bash
   ss -tulpn | grep -E ':(8001|4000|3000)\b'
   ```
5. Stop all services:
   ```bash
   ./scripts/stop.sh
   ```

## Endpoints

- `llama-server`: `http://127.0.0.1:8001`
- `litellm`: `http://127.0.0.1:4000` (models: `local-chat`, `local-fast`)
- `open-webui`: `http://127.0.0.1:3000`

## Offline Mode & First-Boot Note

On first boot without cached embeddings, Open WebUI attempts to download `sentence-transformers/all-MiniLM-L6-v2` from HuggingFace and stalls retrying DNS if offline.
- Run the first `open-webui` initialization once with network access (or pre-populate the HuggingFace cache), then uncomment `HF_HUB_OFFLINE=1` in `.env` for offline restarts.
- `scripts/start.sh` sets `LITELLM_LOCAL_MODEL_COST_MAP=True` to avoid LiteLLM's startup fetch of the remote model cost map.
