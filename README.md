# NInfer on DGX Spark (GB10)

The **NInfer** inference engine with DGX Spark (GB10, `sm_121a`) support, serving scripts and
measured benchmark results.

NInfer is a C++/CUDA inference engine for selected model checkpoints and GPUs. This repository
is derived from the NInfer source tree at
[iamwavecut/ninfer-all](https://github.com/iamwavecut/ninfer-all), which consolidates the NInfer
fork family's features; it carries the full engine source plus the GB10 work described below.

## Hardware and software

| | |
|---|---|
| Device | NVIDIA DGX Spark, NVIDIA GB10 (`sm_121a`, compute capability 12.1) |
| CPU / memory | aarch64, 128 GiB unified memory |
| Driver | native Linux driver |
| CUDA | 13.0 (`nvcc 13.0.88`) |
| CMake | 3.28.3 |

`sm_121a` builds and runs with CUDA 13.0 on this line. (Other NInfer lines use newer toolkits;
nothing here depends on them.)

## Status

- GB10 support (architecture admission in CMake, CUDA version floors, compute capability 12.1
  in the Qwen3.5-family target check) is carried by this repository's commits; the public
  `ninfer-all` master does not have it yet.
- The Qwen4 family runs on GB10 through this build; the artifact used for the measurements
  starts and serves.

## Contents

- The full NInfer engine source (`src/`, `include/`, `apps/`, `tests/`, `tools/`,
  `third_party/`, `docs/`, ...).
- `scripts/run-spark-256k.sh`, `scripts/run-spark-512k.sh`, `scripts/run-spark-1m.sh` - serve the
  Qwen4-35B-A3B NVFP4 artifact at 256K / 512K / 1M context on port 8080, under the public model
  id `ninfer/local-8080`, so clients elsewhere need no per-host settings.
- [BENCHMARKS.md](BENCHMARKS.md) - measured decode, prefill, concurrency, long-context and
  startup results.

## Model

Model artifacts are not included in this repository; download them separately from
Hugging Face (below).

The measurements use `Qwen4-35B-A3B-NVFP4-Abliterated-ninfer-v3.ninfer` (23.4 GB,
[WaveCut/Qwen4-35B-A3B-NVFP4-Abliterated-NInfer-v3](https://huggingface.co/WaveCut/Qwen4-35B-A3B-NVFP4-Abliterated-NInfer-v3))
with its n-gram table, `Qwen4-35B-A3B-ngram-table-IQ4_NL-ninfer-v3.ninfer` (11.5 GB) or
`Qwen4-35B-A3B-ngram-table-Q8_0-ninfer-v3.ninfer` (21.8 GB). Both tables share the model's hash
constants and geometry, so either row format loads; the model validates the hash constants, not
the table's values.

## Build

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CUDA_ARCHITECTURES=121a
cmake --build build -j
```

Dependencies: a CUDA toolkit (13.0 or newer for `121a`), CMake 3.28+, Ninja, `hwloc >= 2.5`,
`liburing >= 2.5`, FFmpeg development libraries, libjpeg and libcurl. See the NInfer docs in
`docs/` for details.

## License

Apache-2.0, the same license as the NInfer project. See [LICENSE](LICENSE).
