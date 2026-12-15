# Enzyme on Intel GPUs: oneAPI.jl support on par with CUDA.jl and AMDGPU.jl

Written 2026-12-07. Companion files: `TASK.md` (checkable task list), `STATE.md` (current
state, updated after every task). Paths are relative to `/storage/users/mschanen/git/Enzyme-oneAPI`.

## 1. Goal and acceptance

Differentiate GPU kernels on Intel GPUs with Enzyme, to the level CUDA.jl and AMDGPU.jl have
today, and deliver it upstream as an ordered stack of PRs.

The primary acceptance target is **KernelAbstractions**: one backend-agnostic Enzyme test
suite, the same code on all three GPU back ends.

| # | Acceptance criterion | Where it runs |
|---|---|---|
| A1 | KA's `enzyme_testsuite(backend, ArrayT, true, T)` passes forward and reverse, `T = Float32` and `Float64` | oneAPI on headroom, AMDGPU on pinwheel, CUDA on upstream Buildkite |
| A2 | The local probe kernels (math built-ins, shared scalar read, dynamic loop, `@localmem` + `@synchronize`, bounds-checked access; task B6) pass on oneAPI. KA's shared suite is not extended (decided 2026-12-11) | probes on headroom |
| A3 | `Enzyme.jl/test/oneapi.jl` passes: native `@oneapi` kernels with `autodiff_deferred`, `tape_type` with a oneAPI parent job, and `Enzyme.autodiff` through a `@oneapi` launch | headroom; Buildkite queue `oneapi` |
| A4 | Enzyme lit suite: no regressions on LLVM 15 and 16, new SPIR-V tests pass | headroom |
| A5 | Enzyme.jl CI reproduced locally (packaged and locally built libEnzyme) with no new failures against the recorded baseline | headroom |

## 2. What "like CUDA and AMDGPU" consists of

GPU support in the Enzyme stack has four layers. The state of each for SPIR-V:

| Layer | CUDA / AMDGPU | oneAPI / SPIR-V today |
|---|---|---|
| **Enzyme (C++)**: target knowledge | `nvptx`/`amdgcn` cases for atomic accumulation, no-`realloc`, shared-memory shadow zeroing, barriers, thread ids, math names (`__nv_*`, `__ocml_*`, `air.*`) | None upstream. Uncommitted WIP in `Enzyme/` covers target recognition, `realloc`, built-ins, shadow zeroing. Barriers and math names not started. |
| **Enzyme.jl**: compiler glue | Device error path for `ptx`/`amdgcn` triples; `mark_gpu_intrinsics!` for PTX and GCN; `process_module` for GCN and Metal | No SPIR-V case anywhere in `src/`. Draft EnzymeAD/Enzyme.jl#3405 (July, stale base) covers part of it. |
| **Back end**: `EnzymeCoreExt` | `compiler_job_from_backend`, rules for `cufunction`/`hipfunction`, kernel launches (`meta_fn`, `meta_augf`, `meta_revf`), array constructors, `make_zero` | JuliaGPU/oneAPI.jl#771 (merged 2026-12-14): only `compiler_job_from_backend` and `synchronize` inactive. |
| **Tests and CI** | `test/cuda.jl` on Buildkite, `test/amdgpu.jl` on CSCS, KA Enzyme jobs for CUDA and AMDGPU | None. Draft JuliaGPU/KernelAbstractions.jl#986 adds a KA job for oneAPI (unblocked, #771 merged). |

Two facts from the upstream PRs change the priorities of this morning's roadmap
(`~/.claude/plans/enzyme-supports-cuda-and-clever-kettle-of-8ddff118-*.md`):

1. **KA's current Enzyme suite already passes on an Arc A770**, forward and reverse in Float32,
   with Enzyme 0.13.221, oneAPI.jl#771 and SPIRVIntrinsics 1.6.2 (claim in #771, not yet
   reproduced here). So the stack is not blocked on Enzyme C++; the C++ work is about
   correctness and coverage beyond the trivial `A[I] *= A[I]` kernel. Each C++ PR therefore
   needs a Julia-level probe that fails before and passes after, not only a lit test.
2. **Atomic accumulation is already on in the Julia pipeline.** Enzyme.jl passes
   `atomicAdd = true` for every non-native target (`src/compiler.jl:6836`); the C++
   `isGPUArch` check only sets the default for the clang/opt plugin path (`Enzyme.cpp:1448`).
   GPUCompiler's `lower_atomics!` with `SPIRVAtomics` then selects native SPIR-V atomics or a
   compare-and-swap loop. So P1's `isGPUArch` change is not a correctness fix for oneAPI.jl;
   what P1 changes for Julia is `realloc` handling and skipping atomics on allocas. B6 probe
   `gather` is expected to pass already and is kept as a regression check.

## 3. Toolchain: which LLVM for what

Three different LLVMs are involved. Mixing them up is what made this morning's lit run show
about 800 failures.

| Use | LLVM | Source | Notes |
|---|---|---|---|
| libEnzyme for Julia | Julia's own: 1.10 → 15.0.7, 1.12 → 18.1.7, 1.13 → 20.1.8 (verified on headroom); 1.11 → 16 (not installed, verify in B1) | `LLVM_full_jll@<major.minor>` picked by `Enzyme.jl/deps/build_local.jl` | "Julia versions are tightly coupled": one libEnzyme per Julia minor. Never the system LLVM. |
| Enzyme lit tests | 15 and 16 only | CI uses apt `llvm-15-dev`/`llvm-16-dev` on ubuntu-22.04 (`Enzyme/.github/workflows/enzyme-ci.yml`) | headroom has only `/usr/lib/llvm-18`, which is not in the CI matrix. Use `LLVM_full_jll@15` and `@16` as documented in `Enzyme.jl/docs/src/dev_docs.md` ("Building Enzyme against Julia's LLVM"), with `-DLLVM_EXTERNAL_LIT=$LLVM_DIR/tools/lit/lit.py`. |
| SPIR-V code generation | 23 (external library) | `SPIRV_LLVM_Backend_jll` 23 on the rolling driver stack, `SPIRV_LLVM_Translator_jll` 23 with `ONEAPI_LTS=1` | Independent of Julia's LLVM. GPUCompiler has no target machine for SPIR-V (`llvm_machine(::SPIRVCompilerTarget) = nothing`). |

Triples Enzyme sees: `spirv64-unknown-unknown-unknown` (LLVM back end, default) and
`spir64-unknown-unknown` (Khronos translator, LTS). Both must be recognised. Check that LLVM 15
(Julia 1.10) parses the `spirv64` arch and the optional `v1.x` sub-arch.

Julia package versions that have to resolve together (registry, 2026-12-07): Enzyme 0.13.221
(main is 0.13.222, needs Enzyme_jll 0.0.312, GPUCompiler 2.23+), GPUCompiler 2.26.0,
KernelAbstractions 0.10.9 (GPUCompiler 2.25+), oneAPI 2.11.0 (GPUCompiler 2.26, SPIRVIntrinsics
1.6), SPIRVIntrinsics 1.6.2, CUDA 6.6.0, AMDGPU 2.13.1.

## 4. Reproducing CI locally

Each recipe below mirrors one CI job. Phase B runs them on pristine upstream first to record a
baseline, then every later task compares against that baseline.

**Enzyme.jl, packaged libEnzyme** (`.github/workflows/CI.yml`, job `test`):
```bash
cd Enzyme.jl
# Julia 1.10 only: [sources] is ignored, so develop the sub-packages first
julia +1.10 --project=. -e 'using Pkg; Pkg.develop([PackageSpec(; path) for path in ("lib/EnzymeCore", "lib/EnzymeTestUtils")]); Pkg.instantiate()'
julia +$V --project=. -e 'using Pkg; Pkg.test(; test_args=["--verbose"])'
```

**Enzyme.jl, local libEnzyme** (same job with `libEnzyme: local`; also `Enzyme/.github/workflows/enzyme-julia.yml`):
```bash
julia +$V --project=deps -e 'using Pkg; Pkg.instantiate()'
julia +$V --project=deps deps/build_local.jl ../Enzyme/enzyme     # LLVM_full_jll, RelWithDebInfo
cp LocalPreferences.toml test/
julia +$V --project=. -e 'using Pkg; Pkg.test(; test_args=["--verbose"])'   # prints "Testing against <libEnzyme path>"
```
`build_local.jl` keeps one build per (LLVM major, assertions) in the depot's scratch space and
deletes the previous one. A/B comparisons need one depot per variant.

**Enzyme.jl GPU job** (`.buildkite/pipeline.yml`, CUDA step; the oneAPI step will have this shape):
```bash
JULIA_PKG_PRECOMPILE_AUTO=false julia +$V -e 'using Pkg
    Pkg.develop([PackageSpec(; path) for path in (".", "lib/EnzymeCore", "lib/EnzymeTestUtils")])
    Pkg.add("oneAPI"); Pkg.status()'
julia +$V test/oneapi.jl
```
CI matrix: 1.10, 1.11, 1.12, 1.13 required; 1.14 is soft-fail and out of scope. Locally:
1.13 on every change, 1.10 before each PR, 1.11/1.12 once per stack.

**Enzyme lit** (`enzyme-ci.yml`, job `build-linux`, LLVM 15 and 16, Release):
```bash
LLVM_DIR=$(julia +1.10 -e 'using LLVM_full_jll; print(LLVM_full_jll.artifact_dir)')   # 15; julia +1.11 for 16
cmake -G Ninja -S Enzyme/enzyme -B $BUILD/lit-15 -DCMAKE_BUILD_TYPE=Release \
      -DLLVM_DIR=$LLVM_DIR/lib/cmake/llvm -DLLVM_EXTERNAL_LIT=$LLVM_DIR/tools/lit/lit.py
export LIT_OPTS=-j16      # lit otherwise uses every core
ninja -C $BUILD/lit-15 && ninja -C $BUILD/lit-15 check-typeanalysis check-activityanalysis check-enzyme-bench
```
Verified 2026-12-14 (B4): CI's "make check-enzyme" step runs `check-enzyme-bench`; the
artifact has its tools under `tools/` (`opt`, `FileCheck`, `lit/lit.py`), no `bin/`. Get the
artifact from an environment with `LLVM_full_jll` added at Julia's own LLVM `major.minor`
(`julia +1.10` → 15, `julia +1.11` → 16). With this toolchain three `ReverseMode/gcpres*`
tests fail on pristine upstream; compare against that baseline, not against zero.

**KA Enzyme job** (KernelAbstractions `.buildkite/pipeline.yml`, `cuda_enzyme` / `amdgpu_enzyme`):
```julia
using oneAPI   # or AMDGPU, CUDA
include(joinpath(pkgdir(KernelAbstractions), "test", "extensions", "enzyme.jl"))
enzyme_testsuite(oneAPIBackend, oneArray, true, Float32)
```

## 5. Workstreams

**B. Baseline and failure matrix.** Reproduce the CI jobs on pristine upstream, then run a set
of probe kernels on oneAPI to learn what actually fails. The matrix decides which of the tasks
below are required, and each fix is checked against its probe.

**E. Enzyme C++ (EnzymeAD/Enzyme).** Split the WIP into reviewable PRs, add barriers and
OpenCL math names. Keep `isSPIRVArch(TT)` as the single predicate.

**J. Enzyme.jl (EnzymeAD/Enzyme.jl).** Device error path for SPIR-V and for back ends with
throw sites (Enzyme.jl#4154 affects oneAPI, AMDGPU 2.13, CUDA 6, Metal), SPIR-V cases in the
compiler, `test/oneapi.jl`, Buildkite step.

**O. oneAPI.jl (JuliaGPU/oneAPI.jl).** Land the minimal extension (#771), then the launch and
array rules ported from AMDGPU's `AMDGPUEnzymeCoreExt`, then the device heap if reverse tapes
need it (the per-work-item arena is 1 KiB with no `free`).

**K. KernelAbstractions (JuliaGPU/KernelAbstractions.jl).** The shared suite lives in KA's
`test/extensions/enzyme.jl`. Extend it, and have Enzyme.jl's GPU test files include it from
`pkgdir(KernelAbstractions)` so there is one source of truth.

**X. Cross-backend validation.** Same suite, same commits, on oneAPI (headroom, Max 1100),
AMDGPU (pinwheel, 2× MI210, shared home, reachable with `ssh pinwheel`) and CUDA (no local
NVIDIA host found; upstream Buildkite only).

## 6. PR stack

Within a repo each PR is based on the branch of the previous one. Across repos the order is
the merge order. Branch names are proposals.

| PR | Repo | Branch ← base | Content | Tasks | Needs merged first |
|---|---|---|---|---|---|
| P1 | Enzyme | `spirv/1-gpu-target` ← `main` | `isSPIRVArch`, SPIR-V in `isGPUArch` (atomic default for the clang/opt path), no `realloc`, read-only address spaces 2 and 7; `realloc_spirv.ll` | E1 | — |
| P2 | Enzyme | `spirv/2-builtins` ← P1 | `__spirv_BuiltIn*` variables and work-item functions inactive and integer-typed; TypeAnalysis and ActivityAnalysis tests | E2 | P1 |
| P3 | Enzyme | `spirv/3-sharedmem` ← P2 | Shadow zeroing of work-group memory via `LocalInvocationId` and `__spirv_ControlBarrier`; `spirv_sharedmem.ll` | E3 | P2 |
| P4 | Enzyme | `spirv/4-barriers` ← P3 | Barrier calls in kernels recognised and mirrored in reverse; `spirv-barrier.ll`. Fixes the wrong `@localmem` reverse result (`ISSUE.md` I2); could be based on `main` and go first, decide at E0 | E4, E6 | P3 |
| P5 | Enzyme | **EnzymeAD/Enzyme#3954** (open upstream, `vc/opencl-math` ← `main`); was `spirv/5-opencl-math` ← P4 | OpenCL-mangled math built-ins (`_Z3sinf`, …) mapped to derivatives; fixes Enzyme.jl#4132 | E5 | P1 |
| P6 | oneAPI.jl | `vc/enzyme` rebased, or `enzyme/1-ka` ← `main` | #771: `compiler_job_from_backend`, `synchronize` inactive, SPIRVIntrinsics 1.6.2. **Merged 2026-12-14** (`ce771f8`) | O1 | — |
| P7 | KernelAbstractions | #986 (exists) | Buildkite job running the Enzyme suite on oneAPI | K1 | P6 |
| P8 | Enzyme.jl | `spirv/1-device-errors` ← `main` | Device error path keyed on the target, throw-site protocol, address-space-safe pointer coercion; fixes #4154, supersedes parts 2–3 of #3405 | J1 | — |
| P9 | Enzyme.jl | `spirv/2-target` ← P8 | SPIR-V cases in the compiler (only what B6 shows is needed), including the `malloc` mapping for Enzyme's caches (`ISSUE.md` I3) | J2, J5 | P8; Enzyme_jll with P1–P5 for full effect |
| P10 | oneAPI.jl | `enzyme/2-kernel-rules` ← P6 | Rules for `zefunction`, `kernel_convert`, `@oneapi` launches, `oneArray` constructors, `make_zero`; `test/extensions/enzyme.jl` | O2 | P6, P8 |
| P11 | oneAPI.jl | `enzyme/3-heap` ← P10 | Larger or configurable device heap for Enzyme jobs. Only if O3 shows tapes exhaust it. | O3, O4 | P10 |
| P13 | Enzyme.jl | `spirv/3-oneapi-ci` ← P9 | `test/oneapi.jl`, `runtests.jl` exclusion, Buildkite step on queue `oneapi`, GPU test files include KA's suite, CHANGELOG | J3, J4 | P9, P10 |

Merge order: P1 → P2 → P3 → P4 → P5 (then an Enzyme release and Enzyme_jll bump, done by the
maintainers), P6 → P7, P8 → P9, P10 → P11, P13.
There is no P12: extending KA's shared Enzyme suite was dropped on 2026-12-11; numbers were kept.
P6, P8 and P1 have no dependencies on each other and can go up in parallel.

## 7. Subagents

All implementation and review work is delegated to subagents on **Opus 5.5 at medium effort**:
`Agent(subagent_type: "general-purpose", model: "opus", effort: "medium", ...)`.
The orchestrating session keeps `STATE.md` and `TASK.md` current, runs the review gate and
does all pushing.

| Role | Tasks | Works in |
|---|---|---|
| `env` | B1–B6 | throwaway depots and build dirs under `/tmp/mschanen/enzyme-oneapi/` |
| `enzyme-cpp` | E1–E5 | `Enzyme/` (stack), `wt/Enzyme-base` (pristine `origin/main`) |
| `enzyme-jl` | J1–J4 | `Enzyme.jl/` |
| `oneapi` | O1–O4 | `wt/oneAPI.jl` (worktree from `origin/main`; the `lapack-info` checkout is left alone) |
| `ka` | K1 | `wt/KernelAbstractions.jl` |
| `xval` | X1–X2 | headroom, `ssh pinwheel` |
| `reviewer` | R-gates | read-only; gets the diff and the task's check, not the author's reasoning |

Rules for every brief:
- Name the task id, the branch and its base, the files to read first, and the exact check
  from `TASK.md`. The brief is all the context the agent has.
- One agent per repo at a time (the stacks are linear). `enzyme-cpp`, `enzyme-jl`/`oneapi` and
  `ka` can run in parallel.
- GPU runs are serialised: wrap them in `flock /tmp/mschanen/enzyme-oneapi/gpu.lock`. headroom
  also hosts the GitHub Actions runners, so a CI job may be using the GPU.
- Commit locally on the task's branch. No `git push`, no forks, no PRs, no comments on
  upstream issues.
- Return: what changed, the check's output (verbatim pass/fail lines), anything that
  contradicts this plan. A failed check is reported as failed.
- Follow repo conventions: Enzyme.jl uses Runic (`git runic main`) and avoids closures in
  compiler helpers (`Enzyme.jl/CLAUDE.md`); Enzyme uses clang-format (`format.yml`).

Review gate before a branch is proposed as a PR: a `reviewer` agent on the diff, the task's
check re-run from a clean depot, and the relevant CI recipe from section 4.

## 8. Decisions for you

None of these block Phase B. Recommendations first.

| # | Decision | Recommendation |
|---|---|---|
| D1 | oneAPI.jl#771 and KA#986 belong to vchuravy/maleadt. Rebase and push to their branch, open a superseding PR, or ask them? | **Decided 2026-12-07: rebase and push to the open PR** rather than open a new one. Done for #771. |
| D2 | Enzyme.jl#3405 (draft, base `vc/gpucompiler-2.0`) overlaps P8/P9. | Open P8 fresh against `main`, credit and link #3405, mention #4154. |
| D3 | Forks: `michel2323/Enzyme` and `michel2323/Enzyme.jl` do not exist. | Create them when P1 and P8 are ready. Nothing is pushed before you say so, per PR. |
| D4 | Where the shared suite lives. | KA's `test/extensions/enzyme.jl`; Enzyme.jl includes it. |
| D5 | CUDA validation. | Upstream Buildkite only, unless you have an NVIDIA host I can reach. |
| D6 | Depot location. | `/tmp/mschanen/julia_depots/enzyme-oneapi-*` (node-local, fast, lost on reboot), not `~/.julia`. |

## 9. Risks

- **LLVM SPIR-V back end bugs.** #3405 reports a crash in `selectExtractVal` on Enzyme's tape
  struct shape and a `spirv-val` failure on dead wrappers. Status with SPIRV_LLVM_Backend_jll
  23.1.4 unknown; B6 probes both. Fallback: flatten in GPUCompiler (`flatten_nested_insertvalue!`
  exists for the insert side) or use the translator.
- **Device heap.** Reverse mode stores tapes with `malloc`; oneAPI.jl gives each work-item
  1 KiB. KA sidesteps this for the outer tape (host-allocated tape array), but loops with
  dynamic trip counts inside a kernel allocate on device.
- **Driver stack.** The memory notes for `~/git/oneAPI.jl` record nondeterministic test
  failures on the Max 1100 with the LTS stack. Use the rolling stack (default, `ONEAPI_LTS=0`)
  and repeat any GPU check that fails once before treating it as real.
- **Release coupling.** P9 and the reverse cases of P13 need an Enzyme_jll containing
  P1–P5. Until then, CI for those runs only with a locally built libEnzyme. Gate tests on the
  Enzyme_jll version rather than leaving them red.
- **Upstream moves fast.** Enzyme `main` gained 5 commits since the checkout this morning,
  oneAPI.jl `main` is 54 commits ahead of the local branch. Rebase at the start of each task.
