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

## Measured Performance (Phase 1)

- **VRAM**: `1208 MiB / 4096 MiB` (NVIDIA GeForce RTX 2050)
- **RAM**: `7.6Gi` available (of `14Gi` total)
- **Generation speed (`llama-server.log`)**:
  - Title generation (task 58 / 264 prompt tokens): `44.18 tok/s`
  - Task 95 (`15` eval tokens): `45.88 tok/s` (`327.19 ms` total)
  - Task 113 (`10` prompt tokens): `254.84 tok/s` prompt eval, `43.47 tok/s` eval (`62.25 ms` total)
  - Task 126 (`10` eval tokens): `45.39 tok/s` (`221.40 ms` total)

## Open WebUI Built-in Tool Injection Fix (10,927 Tokens → Normal)

In Open WebUI `0.14.3` (`open_webui/utils/middleware.py:2473-2476`), `use_builtin_tools` defaults to `True` for normal chat sessions unless `params.function_calling == "legacy"`. Without this, Open WebUI injects ~10,600 tokens of built-in tool schemas into a single `"hi"` request (`10,927` tokens total, exceeding `LOCAL_CONTEXT_SIZE=4096`).

**Fix applied** (no Open WebUI source changes, no context-size bloat):
- Set `models.default_params = {"function_calling": "legacy"}` in `data/open-webui/webui.db` (also configurable via Open WebUI **Admin Settings → Models → Default Parameters**).
- Restart Open WebUI after changing the DB so the new default parameter is loaded.

## Offline Mode & First-Boot Note

On first boot without cached embeddings, Open WebUI attempts to download `sentence-transformers/all-MiniLM-L6-v2` from HuggingFace and stalls retrying DNS if offline.
- Run the first `open-webui` initialization once with network access (or pre-populate the HuggingFace cache), then uncomment `HF_HUB_OFFLINE=1` in `.env` for offline restarts.
- `scripts/start.sh` sets `LITELLM_LOCAL_MODEL_COST_MAP=True` to avoid LiteLLM's startup fetch of the remote model cost map.
