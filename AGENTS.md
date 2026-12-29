# Workspace Rules — ai-workbench

- Follow `plan.md` strictly. Only build Phase 1 unless explicitly asked to move on.
- Project root: `~/Downloads/Kaggle_project`.
- Hardware target: Ubuntu Linux, Intel Core i5 13th Gen, NVIDIA RTX 2050 (4 GB VRAM, sm_86), 16 GB RAM. Keep memory footprint lean.
- Existing pre-installed assets (do NOT reinstall or overwrite):
  - `backends/local/bin/llama-server` (CUDA 12.8 prebuilt `b13792` + bundled `cudart` libs; pass `LD_LIBRARY_PATH` pointing to `backends/local/bin`).
  - `models/qwen2.5-1.5b-instruct-q4_k_m.gguf` (1.12 GB).
  - `uv tool` binaries: `litellm[proxy]==1.115.1` and `open-webui==0.14.3` (already in `~/.local/bin`; do NOT install them inside the active `Kaggle_project` environment or other Conda envs).
- Security defaults:
  - Bind ALL local services (`llama-server`, `litellm`, `open-webui`) strictly to `127.0.0.1` — never `0.0.0.0`.
  - Keep `ALLOW_CLOUD_FALLBACK=false` by default; no external cloud APIs or Kaggle tunnels in Phase 1.
  - Store secrets in `.env`. Never print generated secrets in docs or chat output.
- Git rules:
  - Do NOT create a `.gitignore` or run `git add` / `git commit` unless explicitly asked. Never stage `.env`, `models/`, `data/`, or `logs/`.
- Version & flag hygiene:
  - Never use `@latest` or unpinned installs.
  - Run `./backends/local/bin/llama-server --help` (with `LD_LIBRARY_PATH`) before writing any `llama-server` CLI flag.
- Do not rebrand or strip attribution from Open WebUI.
- Test every script against the live local process and report measured RAM, VRAM, and latency instead of estimates.
