# AI Workbench — Final Plan (v2.1)

**Pitch:** One self-hosted chat and coding workbench with swappable model backends (laptop, serverless GPU, hosted API) and measured speed and cost.

**Date:** 27 December 2026\
**Note:** The name drops "kaggle" because Kaggle is no longer the server.

---

## 1. Why This Plan Replaced v1

| \# | Problem in v1 | Why it matters | Fix in v2.1 |
| --- | --- | --- | --- |
| 1 | API, chat UI, and editors tunneled out of Kaggle | Kaggle prohibits LLM endpoints and service hosting; staff explicitly name tunneled APIs, chatbots, and proxies. A password does not change this. | No tunnels or serving on Kaggle. |
| 2 | Image-editing studio served from Kaggle | Image generation services fall under the same restriction. | Deferred to a later, non-Kaggle add-on. |
| 3 | "Single-user use" treated as compliant | The notice makes no single-user carve-out. Users running the repo would risk account action. | Use backends meant for serving (local + Modal + hosted API). |
| 4 | "About 50 free hours a week" as core promise | Depended on using Kaggle as a server. | Removed. |
| 5 | Too much scope (GPU, TPU, 5 UIs, SSH, image, audio) | Hard to finish, test, or maintain. | Focused v0.1 with phased gates. |
| 6 | Unmeasured speeds and scores | Estimates can be misread as guarantees. | Publish only our own measured benchmarks. |
| 7 | Unchecked engine flags | Flags like `--cache-reuse` require arguments; unverified compile flags break builds. | Verify every flag against `llama-server --help`. |
| 8 | `@latest` installs | Upstream updates can silently break the workbench. | Pin all versions. |
| 9 | Expectation of frontier-level quality from 27–35B models | Smaller open models lag on hard reasoning and large multi-file coding. | Keep an opt-in hosted API route for hard tasks. |

Sources: [Kaggle notice](https://www.kaggle.com/discussions/product-feedback/766456), [summary with staff reply](https://dev.to/furkangozukara/free-gpu-for-comfyui-on-kaggle-2026-rules-setup-speeds-3jk4)

---

## 2. Goals and Non-Goals

**Goals:**

* One chat UI (Open WebUI, pinned version; verify its custom license terms before rebranding).
* One OpenAI-compatible API gateway (LiteLLM).
* Swap backends without changing the client (VS Code, Continue, Cline, Open WebUI).
* Honest, measured speed and cost numbers (including serverless container uptime).
* Safe, tested backup and restore.

**Non-goals for v0.1:**

* Kaggle serving or tunneling
* TPU backend
* Image or audio editing studio
* Remote SSH server
* Multi-user hosting

---

## 3. Architecture

```text
Browser / Editor (VS Code + Continue or Cline)
                    |
        Gateway (LiteLLM) on laptop
        (127.0.0.1, ALLOW_CLOUD_FALLBACK=false)
          |            |              |
    Local model    Modal GPU     Hosted API
    (llama.cpp)   (vLLM or       (opt-in hard
    3–4B quant     llama.cpp)     tasks only)

Kaggle: strictly separate notebooks for offline batch benchmarks and fine-tuning only.
```

| Component | Choice | Rationale |
| --- | --- | --- |
| Chat UI | Open WebUI (pinned version) | Full chat UX, file RAG, history, previews. |
| Gateway | LiteLLM (pinned version) | Unified OpenAI API, retries, spend caps, logging. |
| Local Coding | Local VS Code + Continue or Cline | Pointed at `http://127.0.0.1:<port>/v1`. |
| Storage | Local folder + Git for code | Simple, private, easy to back up. |
| OS Support | Ubuntu / WSL2 (`scripts/start.sh`) or cross-platform `scripts/start.py` | Clean support for dual-boot Windows 11 + Ubuntu. |

---

## 4. Backends

### 4.1 Laptop (`backends/local/`)

* **Target hardware:** RTX 2050 (4 GB VRAM) + 16 GB RAM.
* **Role:** Small quantized models (\~3–4B) for chat titles, follow-up suggestions, quick questions, and offline use.
* **16 GB RAM discipline:** Run Open WebUI and LiteLLM natively (lean config, avoid heavy Docker overhead when not needed). Keep Open WebUI's local embedding model lightweight or disabled until RAG is actively used.
* **Note:** A 27–35B model will not fit in 4 GB VRAM and would be slow or fail on 16 GB RAM.

### 4.2 Modal Serverless GPU (`backends/modal/`)

* **Role:** Main open-source coding and chat model.
* **Budget:** Free plan includes **\$30/month** credit. At listed GPU rates this is roughly 35–55 T4 or L4 hours—less once CPU and RAM charges are included. Always check [current Modal pricing](https://modal.com/pricing).
* **24 GB L4 headroom:** Target **\~14–16 GB** for model weights (rather than 18–20 GB) to leave comfortable room for CUDA context, compute buffers, and KV cache during 16K–32K+ coding prompts (or verify quantized KV cache explicitly before raising weight size).
* **Phase 2 decision:** Pick **one** concrete default Modal model and **one** serving engine (`vLLM` or `llama.cpp`) before writing deployment code so Phase 2 stays tightly scoped.
* **Persistence:** Store weights in a Modal Volume so containers do not re-download them on every cold start.

### 4.3 Hosted API

* **Role:** Hard reasoning, complex debugging, and large multi-file coding tasks.
* **Guardrails:** Explicit spending limit and **opt-in only** (`ALLOW_CLOUD_FALLBACK=false` by default).

---

## 5. Speed & Cost Optimization

1. **Prefix-cache-friendly prompts:** Keep system prompts and tool definitions identical between turns; append changing content at the end.
2. **Offload housekeeping:** Route chat titles and follow-up suggestions to the small local 3–4B model.
3. **Always stream replies** to minimize perceived latency.
4. **Modal Volume caching:** Persist model weights in a Modal Volume across container restarts.
5. **Tuned `scaledown_window`:** Balance cold-start frequency against idle billing—every idle minute waiting still bills GPU + CPU + RAM. Use a shorter window (e.g., 60–180s) for sporadic chatting and a longer window only during active coding bursts.
6. **Context discipline:** Cap context length to what the task actually needs.
7. **Cold-start timeout handling:** Raise LiteLLM and client read timeouts explicitly so requests do not abort at 30–60s during Modal spin-up, and provide a small pre-warm command/ping before starting a work session.

---

## 6. Usability Features

* **Three routing modes:** **Fast**, **Think**, and **Auto** (starting with simple rules such as prompt length and keywords).
* **Privacy-safe aliases:** Split routes cleanly into `local-only`, `modal`, and `auto-cloud` so `Auto` never silently sends private code to a hosted API.
* **Rich chat:** File Q&A, web search, and inline previews for HTML and diagrams.
* **Sandboxed code execution:** Execute code only inside an isolated sandbox (e.g., browser-side Pyodide or a locked-down container with no host-mounted secrets).
* **Transparency:** Show a "model is warming up" notice during cold starts, plus which backend answered and what the request/session cost.

---

## 7. Security & Privacy

* Bind all local services (`LiteLLM`, `Open WebUI`, local `llama-server`) to **`127.0.0.1`**.
* Require a bearer token on the Modal endpoint.
* Keep all API keys in `.env`, listed in `.gitignore`, and excluded from backups.
* Default **`ALLOW_CLOUD_FALLBACK=false`** so failed or cold Modal/local requests never silently fall back to a hosted API.
* Never send private data or secrets to a hosted API unless you explicitly choose a cloud-enabled route.

---

## 8. Repository Layout

```text
ai-workbench/
├── gateway/
│   └── config.yaml              # LiteLLM routes, timeouts, spend limits, fallbacks
├── backends/
│   ├── local/                   # llama.cpp launch scripts & pinned flags
│   └── modal/                   # Modal app, Volume setup, token auth, warmup script
├── benchmarks/
│   ├── questions.jsonl          # 30 frozen eval prompts (with objective coding checks)
│   └── run_bench.py             # Measures TTFT, tok/s, cold start, uptime cost, quality
├── notebooks/
│   └── kaggle_eval.ipynb        # Strictly self-contained batch eval / fine-tuning only
├── scripts/
│   ├── start.sh                 # Ubuntu/WSL2 launcher (or start.py for cross-platform)
│   ├── backup.sh                # Safe backup (stops Open WebUI or uses SQLite .backup)
│   └── restore.sh               # Clean-folder restore & verification script
├── .env.example                 # Template with ALLOW_CLOUD_FALLBACK=false
└── README.md                    # Setup guide + measured benchmark table
```

---

## 9. Phased Roadmap

| Phase | Work | Done When |
| --- | --- | --- |
| **1** | Local 3–4B model + LiteLLM gateway + Open WebUI | You can chat offline with acceptable RAM usage on 16 GB. |
| **2** | Modal backend (one chosen model/engine) with bearer token & warmup | Switching between local and Modal works in the UI without timeouts. |
| **3** | Opt-in hosted fallback, spending cap, safe `backup.sh` + `restore.sh` | A full restore into a clean folder succeeds (SQLite DB intact). |
| **4** | Frozen `questions.jsonl` + `run_bench.py` + Fast/Think/Auto modes | `README.md` contains a measured table (speed, cost, quality). |
| **5** | Web search, isolated code sandbox, and MCP tools | Each feature has one working, documented demo. |

---

## 10. What to Measure

* **Time to First Token (TTFT)**
* **Decode speed (`tok/s`)**
* **Cold-start time** (Modal spin-up from zero)
* **Cost per session** — **both** per-token hosted cost **and** Modal container wall-clock runtime seconds (GPU + CPU + RAM uptime)
* **Answer quality** on 30 frozen questions in `benchmarks/questions.jsonl` (including objective pass/fail checks for the coding subset)

---

## 11. Risks & Mitigations

| Risk | Mitigation |
| --- | --- |
| Modal free credit runs out | Set spending caps; fall back to local model (no silent cloud fallback). |
| Idle `scaledown_window` drains credit | Measure container seconds; keep window short for casual chat. |
| Slow cold start / client timeouts | Pre-warm command before work sessions; raise LiteLLM/client read timeouts. |
| Prices or limits change | Keep backends decoupled and replaceable behind LiteLLM. |
| Scope grows again | Do not start Phase $N+1$ until Phase $N$'s "Done when" criteria pass. |