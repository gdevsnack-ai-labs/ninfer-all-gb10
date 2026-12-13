# Benchmarks - Qwen4-35B-A3B NVFP4 on DGX Spark (GB10)

All numbers below were measured on one NVIDIA DGX Spark (GB10, `sm_121a`, compute capability
12.1, aarch64, 128 GiB unified memory), with an `sm_121a` build of the ninfer-all checkout under
CUDA 13.0 (`nvcc 13.0.88`), CMake 3.28.3.

Model: `Qwen4-35B-A3B-NVFP4-Abliterated-ninfer-v3.ninfer` (23.4 GB), n-gram table
`Qwen4-35B-A3B-ngram-table-IQ4_NL-ninfer-v3.ninfer` unless a row says otherwise. Loaded weights
are 20.9 GiB (21.7 GiB with Vision enabled).

## 1. Single-stream decode (CLI)

Code prompt, greedy, 128 new tokens, thinking off:

```
./build/apps/ninfer <model> --ngram-table <table> \
  --prompt 'Write a Python function that returns the nth Fibonacci number, with a docstring.' \
  --max-new 128 --greedy --no-thinking [options]
```

| Configuration | Decode (tok/s) |
|---|---|
| no speculation | 112.4 |
| MTP, 3 drafts | 111.6 / 129.1 / 113.0 / 113.3 (four runs) |
| MTP, 3 drafts, proposal head (`--lm-head-draft`) | 131.5 / 130.1 |
| MTP, 2 drafts, proposal head | 113.0 |
| MTP, 5 drafts | 53.0 |
| MTP, 3 drafts, KV cache FP8 | 126.7 |
| MTP, 3 drafts, proposal head, MTP experts Q4 | 130.7 |

Prose prompt, greedy, 128 new tokens (`'Write a short paragraph about the sea.'`):

| Configuration | Decode (tok/s) |
|---|---|
| no speculation | 75.8 / 76.8 |
| MTP, 2 drafts | 74.7 |
| MTP, 3 drafts | 70.1 |
| KV cache NVFP4, no speculation | 78.3 |
| n-gram I/O `mmap`, no speculation | 75.7 |

N-gram table residency (Q8_0 table, prose prompt, 64 new tokens):

| Residency | n-gram read per pass | Decode (tok/s) |
|---|---|---|
| `disk` (default) | 10.8 ms | 54.4 |
| `ram` | 10.6 ms | 52.6 |

Explicit RAM residency gave no gain: the table file already sat in the OS page cache.

## 2. Concurrency (serve, aggregate)

`ninfer-serve` with `--max-context 262144`, `--max-concurrency N`, the same 128-token coding
request sent to N lanes at once; aggregate = total completion tokens / wall time.

| Lanes | Aggregate decode (tok/s) |
|---|---|
| 1 | 98.6 |
| 2 | 145.1 |
| 4 | 185.7 |

Scaling is sub-linear, as expected for a bandwidth-bound workload.

## 3. Long context (CLI)

MTP with 3 drafts and the proposal head, 32 new tokens, prompts of repeated prose:

| Prompt tokens | Prefill (tok/s) | Decode (tok/s) |
|---|---|---|
| 34,033 | 3.08k | 75.0 |
| 102,033 | 2.95k | 74.0 |

A 1M-token prompt was not run end to end; at ~3k tok/s prefill it is roughly six minutes of
prefill alone.

## 4. Server startup (serve, 256K / 1M context)

| Configuration | Time to ready | Weights |
|---|---|---|
| 256K context | ~30 s | 20.9 GiB |
| 256K context, Vision | 30.7 s | 21.7 GiB |
| 1M context | 38.3 s | 20.9 GiB |

At 1M the server reports `context_length` 1048576 for `ninfer/local-8080`; startup planning
succeeds with the model, the KV window and the n-gram table on one device.

## 5. Method and caveats

- Every number is a single run. Run-to-run variance reached about 15% for speculative
  configurations (the same MTP-3 configuration measured 111.6 to 129.1 tok/s), so differences
  below that are not resolved by these measurements.
- Decode throughput depends on the prompt and on draft acceptance, so rows measured on different
  prompts are not directly comparable.
- Concurrency figures include the shared KV pool (`--max-context` sizes it) and the same request
  body in every lane.
- The machine was otherwise idle during the runs.
- An `--lm-head-draft` run drafts through the artifact's indexed proposal head (131,072 rows);
  without it the drafts project through the full head.
- The 1M-context entry covers startup only, not a 1M-token request.

## Reproduce

```bash
# serve (model id ninfer/local-8080, port 8080)
./scripts/run-spark-256k.sh

# single-stream CLI
./build/apps/ninfer <model> --ngram-table <table> --prompt '<prompt>' --max-new 128 --greedy \
  --no-thinking --spec mtp --draft-tokens 3 --lm-head-draft
```

## 6. Re-measured after the ninfer-all update (2026-12-13)

After rebasing the GB10 commits onto ninfer-all master `218ea0142` (93 commits, among them
Qwen4 streaming-KV, KV budget and MTP verification fixes), the same configurations were
re-measured:

| Configuration | Before | After |
|---|---|---|
| code prompt, no speculation, 128 new | 112.4 | 114.4 / 115.5 (one cold-start run at 61.7) |
| code prompt, MTP 3 drafts + proposal head | 131.5 / 130.1 | 132.4 / 132.0 / 131.9 |
| 102k prompt, MTP 3 drafts + head | prefill 2.95k, decode 74.0 | prefill 3.13k, decode 80.9 |
| concurrency 4, aggregate | 185.7 | 188.7 |

No regression was measured in the steady state. The differences (+1% to +9%) are small and mostly
within the run-to-run variance noted above; the first plain run after the build (61.7 tok/s) is a
cold-start outlier, the following two runs are the steady state.

## 7. N-gram table row format: IQ4_NL vs Q8_0

Same model and flags, only the n-gram table changed
(`ninfer-perplexity --corpus <heldout manifest> --quick`; 391,000 scored tokens, KV int8,
context/stride 4096/2048):

| | IQ4_NL (11.5 GB) | Q8_0 (21.8 GB) |
|---|---|---|
| overall perplexity | 4.66025 | 4.65806 |
| arxiv | 6.968 | 6.972 |
| github_code | 2.1554 | 2.1548 |
| own_code | 2.3238 | 2.3253 |
| synthetic_chat | 4.384 | 4.371 |
| wikipedia_en | 6.183 | 6.191 |
| wikipedia_zh | 10.792 | 10.770 |
| score rate | 1096 tok/s | 1073 tok/s |

The overall difference is 0.05%, and the per-domain differences (up to ~0.3%) do not agree in
direction; both are within quantization noise. On this device the two formats perform the same,
so the default is IQ4_NL, which uses half the memory.
