# State

Last updated: 2026-12-11.
Update this file after every task: the task's check result, changed SHAs, new findings.

## Where things stand

oneAPI.jl#771 (= P6) is open, no longer a draft, mergeable, and waiting for review/merge.
Its head is `a30c180` (rebased 2026-12-11 onto `main` at `7a58ce6`, 1 ahead, 0 behind; pushed
with a lease over `280940b2`). `wt/oneAPI.jl` (branch `enzyme/1-ka`) matches it. `main` now
requires GPUCompiler 2.28.

Tested on headroom before the push, Julia 1.13.4, GPUCompiler 2.28.1, Enzyme 0.13.221:
KA Enzyme suite 10/10 for Float32 and Float64 (`scripts/ka-suite.sh`); `Pkg.test` of
`extensions/enzyme`, `kernelabstractions`, `kernelinterface` 11684 pass, 6 broken, 0 fail.
Not run on Julia 1.10 this time.

CI on `a30c180`: Buildkite build 2071, ALCF, Documentation all pending when last checked
(2026-12-11). Result of the previous head `280940b2`:

| Check | Result |
|---|---|
| ALCF / LTS stack (Aurora), pipeline 80186 | pass |
| Documentation, Buildkite approval | pass |
| Buildkite build 2058, Julia 1.13 | **fail**: one GPUArrays test, `gpuarrays/linalg/core`, `permutedims(x, (3, 1, 2))` on `Float32` 4×5×6. Other Julia versions did not run (steps "ignored"; reason not determined). |

The Buildkite failure is judged unrelated to the PR (subagent investigation, 2026-12-11, not
re-verified): `main` at the same base commit passed that test with identical package versions
(build 2057), and the extension is not loaded when it runs. `main` itself is flaky on
Buildkite (`onemkl` `getrf_batched!`, `level-zero` "GC-safe blocking calls", hangs on 1.10 and
1.11 cancelled at 2 h). A rebase would only help by triggering a re-run. Logs:
`/tmp/claude-16339/s/667759692743/scratchpad/bk/` (session scratch, may be gone).

The user posted two comments on #771: the rebase note with the results table (2026-12-07) and
"good to merge once CI is green" with next steps (2026-12-09). The next steps stated there, in
order: KA#986; Enzyme C++ SPIR-V target; Enzyme.jl error path / intrinsic marking / oneAPI CI
job; oneAPI.jl native `@oneapi` rules and the 1 KiB heap.

Decisions:
- D1 settled: update existing PRs rather than open new ones.
- 2026-12-09: the user does not want to extend KA's shared Enzyme suite. Task K2 and PR P12
  were removed from `PLAN.md` and `TASK.md` on 2026-12-11 (numbering kept, so there is no
  P12 / R12). Acceptance criterion A2 now refers to the local B6 probes on oneAPI. Failing cases for the Enzyme / Enzyme.jl steps would
  then come from local probe kernels and each repo's own tests.

This folder is now a git repository, public at https://github.com/michel2323/Enzyme-oneAPI,
with Enzyme, Enzyme.jl and oneAPI.jl as submodules (see `README.md`; `./setup.sh` restores a
machine, `scripts/pin.sh` records the current commits and the Enzyme patch). headroom was
rebooted around 2026-12-10 and `/tmp` was wiped; the depot and logs under `/tmp/mschanen` were
recreated on 2026-12-11.

Next: read the CI result of `a30c180`, then K1 (KA#986 against the merged or updated branch), X1 (AMDGPU reference on pinwheel),
Phase B (B2–B4, B6). None of these has been started or approved.

## Side fix: oneAPI.jl#810 (merged 2026-12-09)

The `fft` test failed on oneAPI.jl `main` from 2026-12-05 21:31 UTC, when
`oneAPI_Support_jll` 0.12.0 was registered: `commit failed (-1)` on Aurora, a hang until the
2 h timeout on Buildkite. Cause: oneMKL's `libmkl_sycl_dft.so.6` opens `libOpenCL.so.1` by
name and calls `clGetPlatformIDs`; #804 (`c8dd61f`) dropped `OpenCL` from the support
library's link line, so the 0.12 JLL no longer depends on `OpenCL_jll`. #804's own CI still
resolved 0.11.1 and passed. Fix (#810, commit `d351cbd`, branch `fix-fft-opencl`, worktree
`wt/oneAPI-main`): depend on `OpenCL_jll` and import it in `lib/support/Support.jl`.
headroom has a system `libOpenCL.so.1`, so the failure only reproduces with it hidden
(`unshare -r -m` + bind mount); then `main` prints `Intel oneMKL FATAL ERROR: Error on loading
function 'clGetPlatformIDs'` and hangs, and the fix passes `fft` 203/203 on Julia 1.13.4.

## Machines

| Host | GPU | Role | Verified |
|---|---|---|---|
| headroom (this host) | Intel Data Center GPU Max 1100 (`2c:00.0`), 40 cores, 251 GB | oneAPI runs, all builds | oneAPI.jl 2.11.0 runs kernels on it (O1); native Float64. |
| pinwheel | 2× AMD Instinct MI210 | AMDGPU reference | `ssh pinwheel` works non-interactively from headroom; same home directory; `julia` on PATH. AMDGPU.jl not yet run. |
| CUDA | none found locally | upstream Buildkite only | — |

headroom also runs GitHub Actions runners (3 listeners, 1 job active when checked), so the GPU
is shared with CI. `/tmp` is node-local with 2.6 TB free; home is NFS at 94 %.

## Toolchain on headroom

| Tool | State |
|---|---|
| Julia (juliaup) | 1.10.12 (LLVM 15.0.7), 1.12.7 (LLVM 18.1.7), 1.13.4 default (LLVM 20.1.8), 1.7.3. **1.11 not installed.** Channel name `1.13` is not installed; use `julia +1`. |
| System LLVM | only `/usr/lib/llvm-18`. Not in Enzyme's lit CI matrix (15, 16). |
| `lit` | no Python module; this morning's build used `/usr/lib/llvm-18/build/utils/lit/lit.py` |
| cmake 3.28.3, ninja | present |
| `gh` | authenticated as `michel2323` |
| git over SSH | the forwarded agent was dead on 2026-12-09; `git -c credential.helper='!gh auth git-credential'` over HTTPS works |
| `~/.julia` | has GPUCompiler ≤ 2.19, KA ≤ 0.10.4, AMDGPU 2.10.0, CUDA 5.9.6, oneAPI; no Enzyme, no Metal. Older than what the stack needs; the plan uses fresh depots. |

## Repositories

| Checkout | Branch @ SHA | vs upstream | Working tree |
|---|---|---|---|
| `Enzyme/` | `main` @ `1e20f703a` | 5 behind `origin/main` (`25e8102f4`); upstream touched `Utils.h` | **Uncommitted SPIR-V WIP**, see below. `enzyme/build/` (git-ignored): Release build against system LLVM 18. |
| `Enzyme.jl/` | `main` @ `75b93bf2` (v0.13.222 unreleased) | equal to `origin/main` | clean |
| `oneAPI.jl/` | `lapack-info` @ `240b7fc` (remote `alexis`) | 1 ahead, 54 behind `origin/main` (`0fce60c`, v2.11.0) | untracked scratch files (`mwe*.jl`, `broadcasting*.jl`, `.cursor/`, …). Not to be used for this work; use a worktree from `origin/main`. |

Notes:
- oneAPI.jl's default branch is `main`. The local `origin/master` and `origin/HEAD` refs are
  stale (`b1e6d25`). `origin` was fetched in this session.
- Remotes in `oneAPI.jl/`: `origin` (JuliaGPU), `mine` (michel2323), `exanauts`, `alexis`.
- Forks: `michel2323/oneAPI.jl` exists. `michel2323/Enzyme` and `michel2323/Enzyme.jl` do not.
- KernelAbstractions.jl is not checked out yet (B1).
- Worktrees of `oneAPI.jl/`: `wt/oneAPI.jl` (`enzyme/1-ka` @ `697c74b`, behind the PR branch), `wt/oneAPI-main` (`fix-fft-opencl` @ `d351cbd`, merged upstream as #810; can be removed).
- oneAPI.jl `origin/main` has moved past `0fce60c` (#810, #809, #811, #805, #806); local refs were not re-fetched.

## The uncommitted WIP in `Enzyme/`

From a session this morning in `~/git/Enzyme` (before the checkout moved here).

Files: `enzyme/Enzyme/{ActivityAnalysis.cpp, EnzymeLogic.cpp, TypeAnalysis/TypeAnalysis.cpp, Utils.cpp, Utils.h}`
(+134/−32), new tests `enzyme/test/Enzyme/ReverseMode/{spirv_sharedmem.ll, realloc_spirv.ll}`.

| Piece | Maps to | Status |
|---|---|---|
| `isSPIRVArch`, SPIR-V in `isGPUArch` (turns on atomic accumulation) | E1 / P1 | written |
| `forceMalloc`, `ReplaceReallocs` ×3, no atomics on allocas, read-only address spaces 2 and 7 | E1 / P1 | written, `realloc_spirv.ll` |
| `__spirv_BuiltIn*` globals constant and integer-typed; OpenCL `get_*_id` and `__spirv_BuiltIn` functions inactive | E2 / P2 | written, no dedicated test |
| `createSPIRVLocalInvocationId`, `createSPIRVWorkgroupBarrier`, shadow zeroing branch | E3 / P3 | written, `spirv_sharedmem.ll` |
| Barrier calls inside kernels | E4 / P4 | not started |
| OpenCL math names | E5 / P5 | not started |

What was verified: built against **LLVM 18**; lit run with and without the change gave
identical failure lists (about 800 CHECK mismatches on both sides, because LLVM 18 is not a
tested version) except the two new tests, which pass only with the change.
What was not verified: LLVM 15/16 (the CI versions), any Julia build, anything on the GPU.

## Upstream work that this plan builds on

| Item | State (2026-12-07 unless dated) | Relevance |
|---|---|---|
| JuliaGPU/KernelAbstractions.jl#826 "Enzyme support for KA 0.10" | merged 2026-11-18, in KA 0.10.9 | KA's `EnzymeExt` and `test/extensions/enzyme.jl` (`enzyme_testsuite`); CUDA and AMDGPU Enzyme jobs in KA's Buildkite |
| JuliaGPU/oneAPI.jl#771 "EnzymeCore extension for KA's Enzyme support" (vchuravy, branch `vc/enzyme`) | 2026-12-11: open, ready for review, mergeable, head `280940b2`; see "Where things stand" | = P6. KA suite passes forward+reverse on Arc A770 (author) and Max 1100 (O1). |
| JuliaGPU/KernelAbstractions.jl#986 "[CI] Test the Enzyme extension on oneAPI" | open draft (2026-12-11, last updated 2026-12-02) | = P7, waits for #771 |
| JuliaGPU/OpenCL.jl#642, #615 (SPIRVIntrinsics built-ins: `enzyme_type`, `nofree`) | merged, SPIRVIntrinsics 1.6.2 registered | Julia-side workaround for what E2 teaches Enzyme natively |
| JuliaGPU/OpenCL.jl#621 (same extension for OpenCL.jl) | open draft; reverse fails with a `SimpleGVN` assertion | F6 |
| EnzymeAD/Enzyme.jl#3405 "Support SPIR-V device targets" (vchuravy) | open draft since July, base `vc/gpucompiler-2.0` | Overlaps J1/J2. Reports an LLVM SPIR-V back end crash in `selectExtractVal` on reverse-mode tapes (F1). |
| EnzymeAD/Enzyme.jl#4154 "GPU error paths call GPUCompiler's legacy reporting functions" | open issue | J1. Affects every back end with throw sites, oneAPI included. |
| EnzymeAD/Enzyme.jl#4132 "Autodiff fails for OpenCL maths built-ins" | open issue | E5 |
| EnzymeAD/Enzyme.jl#3658, #4141, #3706 | open PRs touching GPU error reporting and deferred codegen | read before J1 |
| EnzymeAD/Enzyme (C++) | no SPIR-V issue or PR found | E-stream is new work |

Registry versions: Enzyme 0.13.221, EnzymeCore 0.8.29, Enzyme_jll 0.0.312, GPUCompiler 2.26.0,
KernelAbstractions 0.10.9, oneAPI 2.11.0, SPIRVIntrinsics 1.6.2, LLVM.jl 10.8.3, CUDA 6.6.0,
AMDGPU 2.13.1, SPIRV_LLVM_Backend_jll 23.1.4+7, SPIRV_LLVM_Translator_jll 23.1.4+5.

## Known from reading code (not yet from running it)

- Enzyme.jl `src/` has no SPIR-V case: `emit_error` (`src/jlrt.jl:1292`) takes the host
  `jl_throw` path for `spir*` triples; `mark_gpu_intrinsics!` (`src/llvm/attributes.jl:1071`)
  handles only PTX and GCN; `process_module` (`src/compiler.jl:6839`) only GCN and Metal.
- Enzyme.jl's default test run deletes `metal`, `cuda`, `amdgpu`, `common` from the suite;
  GPU files run only as separate CI jobs (Buildkite: CUDA, Metal; CSCS GitLab: AMDGPU).
- oneAPI.jl `main`: device `malloc` is a per-work-item bump arena of `HEAP_SIZE = 1024` bytes,
  reserved only when the kernel uses it, no `free` (`src/device/runtime.jl:39`).
- oneAPI.jl picks the SPIR-V path from `oneL0.LTS[]` (`ONEAPI_LTS`, default off = LLVM back end).
- Enzyme.jl sets `parallel = true` (passed to Enzyme as `atomicAdd`) for every non-native
  target (`src/compiler.jl:6836`), so reverse-mode accumulation is atomic on SPIR-V without
  the C++ `isGPUArch` change. This morning's claim that Intel GPU kernels get racy plain adds
  applies to the clang/opt plugin path, not to Enzyme.jl.
- KA's Enzyme extension allocates the reverse tape on the host (`allocate(backend, TapeType, nthreads)`)
  and runs the augmented forward and the reverse as two kernels, so the suite needs no device `malloc`.
- GPUCompiler: `llvm_machine(::SPIRVCompilerTarget) = nothing`; atomics are lowered by
  `lower_atomics!` according to `SPIRVAtomics`.
- `Enzyme/enzyme/Enzyme/PreserveNVVM.cpp:1167` holds the math-name table for `__nv_*`,
  `__ocml_*`, `air.*`; no OpenCL-mangled names.

## Open questions

1. ~~Does KA's suite pass on the Max 1100 with #771 rebased, in Float32 and Float64?~~ Yes, on Julia 1.13 and 1.10 (O1).
2. Which probes fail, and how? (B6) This sets the scope of J2 and decides O4 and F1–F3.
3. Does the PTX/GCN math-name mechanism reach the Julia pipeline through C++ or through
   `mark_gpu_intrinsics!`? (E5)
4. Is the `selectExtractVal` back end crash from #3405 still present in SPIRV_LLVM_Backend_jll 23.1.4? (B6 → F1)
5. Does `LLVM_full_jll` ship `lit.py` and `FileCheck` for 15 and 16? (B4)

## O1 results (2026-12-07)

Branch `enzyme/1-ka` in `wt/oneAPI.jl`: `origin/main` (`0fce60c`) + the #771 commit
cherry-picked as `697c74b`. **Pushed to the PR branch `vc/enzyme` on 2026-12-07** (force-with-lease over `1f9b28c`, at your request). One conflict, in the `[compat]` block of `Project.toml`; resolved by
keeping main's `GPUArrays = "12.4"` and `GPUCompiler = "2.26"` and adding `EnzymeCore = "0.8"`.

Environment (depot `/tmp/mschanen/julia_depots/enzyme-oneapi-gpu`, project
`/tmp/mschanen/enzyme-oneapi/envs/ka-oneapi`): Enzyme 0.13.221 with Enzyme_jll 0.0.310
(packaged libEnzyme, no SPIR-V changes), KernelAbstractions 0.10.9, GPUCompiler 2.26.0,
SPIRVIntrinsics 1.6.2, NEO 26.35.39758, libigc 2.41.5, SPIRV_LLVM_Backend 23.1.4+7 (rolling
stack, LLVM back end). Device reports native `float64 = true`, `float16 = true`, `bfloat16 = true`.

Scripts: `probes/ka_enzyme_setup.jl`, `probes/ka_enzyme_oneapi.jl`. Logs: `/tmp/mschanen/enzyme-oneapi/logs/O1-*`.

| Run | Julia | Result |
|---|---|---|
| `enzyme_testsuite(oneAPIBackend, oneArray, true, Float32)` | 1.13.4 | 10/10 pass |
| `enzyme_testsuite(oneAPIBackend, oneArray, true, Float64)` | 1.13.4 | 10/10 pass |
| same, Float32 | 1.10.12 | 10/10 pass |
| same, Float64 | 1.10.12 | 10/10 pass |
| `Pkg.test` of `extensions/enzyme`, `kernelabstractions`, `kernelinterface` | 1.13.4 | 11684 pass, 6 broken, 0 fail |

This suite covers `A[I] *= A[I]` and `A[I] *= B` kernels with `@inbounds`, forward and reverse,
static and dynamic ndrange, type arguments, strong zero. It does not cover math built-ins,
bounds-checked access, shared reads, dynamic loops, `@localmem` or `@synchronize` (B6).

## Baselines (filled in by Phase B)

| Task | Result |
|---|---|
| B2 Enzyme.jl packaged, 1.13 / 1.10 | — |
| B3 Enzyme.jl local libEnzyme, 1.13 / 1.10 | — |
| B4 lit LLVM 15 / 16 | — |
| B5 oneAPI.jl on headroom | — |
| B6 failure matrix | — |

## Log

- 2026-12-11: rebased #771 onto current `main` and pushed `a30c180` (KA suite 10/10 ×2 on 1.13 first). Made this folder a public git repository with submodules.
- 2026-12-11: removed K2 / P12 (extended KA suite) from the plan at the user's request.
- 2026-12-11: subagent investigated the Buildkite failure on #771 (`permutedims`, judged unrelated flake; rebase not a fix). Wrote `CLAUDE.md` for this folder.
- 2026-12-09: #810 merged; the user rebased #771 onto it (`280940b2`), marked it ready and posted the "good to merge" comment. ALCF green on the new head.
- 2026-12-08: diagnosed the `fft` failure on `main` (missing OpenCL loader since `oneAPI_Support_jll` 0.12.0), reproduced on headroom, opened #810.
- 2026-12-07/08: CI on `697c74b`: Actions runs failed at startup (GitHub-side), re-run; ALCF and Buildkite then failed only in `fft`.
- 2026-12-07 morning: SPIR-V WIP written in `Enzyme/`, tested on LLVM 18 only (earlier session).
- 2026-12-07: O1 done: Julia 1.10 runs 10/10 ×2, `Pkg.test` subset green; pushed `697c74b` to `vc/enzyme` (#771).
- 2026-12-07: O1 started: rebased #771 locally, KA Enzyme suite 10/10 in Float32 and Float64 on Julia 1.13.4.
- 2026-12-07: surveyed the three checkouts, CI configs and upstream PRs; wrote `PLAN.md`,
  `TASK.md`, `STATE.md`. Fetched `origin` in `oneAPI.jl/` and `origin main` in `Enzyme/`
  (remote-tracking refs only; no branch or working tree changed).
