# State

Last updated: 2026-12-15.
Update this file after every task: the task's check result, changed SHAs, new findings.

## Where things stand

**oneAPI.jl#771 (= P6) is merged** (2026-12-14 06:49 UTC, by maleadt, merge commit `ce771f8`
on top of `main` `7a58ce6`; PR head was `a30c180`). All checks were green on that head:
Buildkite build 2071 (Julia 1.10 and 1.13, validation), ALCF pipeline 80569, Documentation.
`oneAPIBackend` now has `EnzymeCore.compiler_job_from_backend` on `main`; it is not in a
registered release yet (check `Project.toml` version / the registry before relying on it).

Unblocked by the merge: K1 (KA#986, an open draft, see K1 below;
it can point at oneAPI.jl `main` until a release), X1, and F6 (re-test OpenCL.jl#621). None
started.

The submodule pin for `oneAPI.jl` is still `a30c180` (branch `vc/enzyme`), whose tree is the
merged change; `wt/oneAPI.jl` (branch `enzyme/1-ka`) matches it. Move both to `main` when
starting O2. Worktree `wt/oneAPI-main` (#810, merged) can be removed.

Last local test of that commit (headroom, Julia 1.13.4, GPUCompiler 2.28.1, Enzyme 0.13.221):
KA Enzyme suite 10/10 for Float32 and Float64 (`scripts/ka-suite.sh`); `Pkg.test` of
`extensions/enzyme`, `kernelabstractions`, `kernelinterface` 11684 pass, 6 broken, 0 fail.

The earlier Buildkite failure on head `280940b2` (build 2058, `gpuarrays/linalg/core`
`permutedims`) did not recur on 2071, consistent with it being a flake.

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

Phase B (baseline) ran 2026-12-14, all local, nothing pushed. B1, B2, B4, B6 done (sections
"B6 probe matrix" and "Baselines"); B3 (Enzyme.jl against a local libEnzyme) and X1 not started;
B5 is covered by the O1/K1 runs. In short: 22 of 34 probe cells pass; the failures are math
built-ins (all modes), `malloc` in reverse mode of dynamic loops, a wrong reverse result with
`@localmem`, and host-side `autodiff` over `@oneapi` launches. The SPIR-V patch is lit-clean on
LLVM 15/16. Probes against a local libEnzyme with the SPIR-V patch: no cell changes, and `@localmem`
reverse is intermittent with and without it (section "Probes against a local libEnzyme").
Root causes found (section "Root causes of the two kernel failures"): the SPIR-V barrier is
not mirrored in the reverse pass (E4), and Enzyme's cache `malloc` is not mapped to a SPIR-V
device allocator (J2/O4). Next: implement E4 in `wt/Enzyme-spirv` with a lit test and re-run
`localmem`. Not started.

2026-12-15: side findings are now tracked in `ISSUE.md` (I1–I9; I1 is the split-mode shadow
zeroing). `TASK.md` got subtasks for E4, and the new tasks E6 (I1) and J5 (`malloc` mapping, I3).
Working order: E4 → E6 → J5 → E5/J2.

2026-12-15, after searching upstream PRs (table "Open upstream PRs that overlap the plan"):
E5 is covered by Enzyme#3954 and the `malloc` problem by Enzyme#4154 + Enzyme.jl#4255 +
KA#1015, all by vchuravy and all from the last two weeks. Those tasks changed from "implement"
to "test the open PR on oneAPI". E4 (barrier) has no PR and stays ours. New working order:
E4 → E6 → test #3954 (E5) → test the preallocated-tape stack on oneAPI (J5).

E4 is implemented locally and fixes `@localmem` reverse on oneAPI (section "E4: barrier
mirroring"); PoCL remains wrong for another reason (I10), which E6 traced to the missing
shadow zeroing in split mode (`ISSUE.md` I1: the reverse kernel's shadow starts with the
forward kernel's primal buffer on PoCL; the Max 1100 hands out clean memory). So `@localmem`
reverse needs two Enzyme fixes: the barrier (PR being prepared) and the zeroing (E6.4, not
written; nothing goes upstream about it before a fix and PR exist).

Upstream PRs for Enzyme and Enzyme.jl go on branches in the upstream repositories, not a
fork (user, 2026-12-14; `gh` reports push access to both).

### J5 (2026-12-15): preallocated-tape stack passes on PoCL, reads zeros on oneAPI

Stack, all local, nothing pushed: Enzyme#4154 head `25838159` (`wt/Enzyme-4154`),
Enzyme.jl#4255 head `7145a560` (`wt/Enzyme.jl-4255`, Enzyme 0.13.222, EnzymeCore 0.8.29),
KA#1015 head `bbc65c4a` (`wt/KA-1015`, KA 0.10.9, includes #1012), oneAPI.jl `main` `edd7aaf`
(`wt/oneAPI-prealloc`, branch `enzyme/prealloc`, oneAPI 2.11.0). Julia 1.13.4, libEnzyme built
for LLVM 20 with `scripts/prealloc-setup.sh` (depot `enzyme-oneapi-local-prealloc`, env
`envs/prealloc`). Runs with `scripts/prealloc-run.sh`; logs in `logs/prealloc/`.

| Run | Float32 | Float64 |
|---|---|---|
| PoCL: `enzyme_preallocated_tape_testsuite(CPU, Array)` | 5/5 | 5/5 (with the suite: 28/28) |
| PoCL: `probes/ka_dynloop_arg.jl` (n = 0, 1, 17) | pass | not run |
| oneAPI, trait as in the PR (false): prealloc testsuite | 0/5: 4× `malloc`, `while` test gets the `malloc` error | not run |
| oneAPI, trait enabled: prealloc testsuite | 3/5: N = 0, 1 and `while` error pass; N = 7, 100 wrong | same |
| oneAPI, trait enabled: `enzyme_testsuite(oneAPIBackend, oneArray, true, T)` | 23/23 | 23/23 (also 23/23 with trait off) |
| oneAPI, trait enabled: `ka_dynloop_arg.jl` | n = 0 ok; n = 1, 17: dA = 0 | same |
| oneAPI, trait enabled: `ka_probes_prealloc.jl dynloop Reverse` | `EnzymePreallocatedTapeError` (size depends on a load of `n[I]`), as designed | same |
| oneAPI, trait off: `ka_probes.jl dynloop Reverse` | `malloc` | not run |

The trait was enabled from the probe scripts (`PREALLOC_ONEAPI=1`, a method added to
`KernelAbstractions.EnzymeExt.preallocated_tape` via `Base.get_extension`); no package changed.

Root cause of the wrong values (IR from `DUMP_IR=1`): the buffer is `ptr %tapebuffer` in
address space 0 (Enzyme#4154 `FunctionUtils.cpp`, `getInt8PtrTy`), and the caches carved out
of it, the tape pointer returned by the augmented forward pass and the reverse pass's loads
are all `ptr` (AS 0). On SPIR-V AS 0 is Function (private) memory, so the forward kernel's
cache stores and the reverse kernel's loads go to per-work-item private memory; the reverse
pass reads zeros (the results match the adjoint with every cached `s_k = 0` exactly). On
PoCL every address space is host memory, so it works there; KA#1015 states this limit.
Enabling the trait is not enough: the fix needs Enzyme to put the buffer and caches in a
global/generic address space on SPIR-V (see `ISSUE.md` I3).

### J5.2 (2026-12-15): address-space change, local; oneAPI passes 5/5

Local commits on branches `oneapi-addrspace`, one on top of each exact PR head, authored as
the user, no attribution. Pushed 2026-12-15 as branches `oneapi-addrspace` on the three
upstream repositories (user's decision: separate branches, no PR, not on the author's PR branches). The PR heads had not moved and none of them
deals with the address space (#4154 lists it as an open point).

| Worktree | Commit | Parent (PR head) | Change |
|---|---|---|---|
| `wt/Enzyme-4154` | `ea2db2d83` | `25838159` | buffer, `__enzyme_tape_alloc` placeholder, cache pointer types and anonymous tape use `DataLayout::getDefaultGlobalsAddressSpace()` (`G<n>`, 0 if absent); new lit test `ReverseMode/prealloc-tape-addrspace.ll` |
| `wt/Enzyme.jl-4255` | `11e62aa7` | `7145a560` | `TapeBuffer{AS}`; thunk argument type from the buffer; `addrspacecast!` on the inline-ABI path |
| `wt/KA-1015` | `6525354c` | `bbc65c4a` | public hook `supports_preallocated_tape(::Backend)`, true for `POCLBackend` and (in `ext/oneAPIExt.jl`) `oneAPIBackend`; `tape_slice` passes the device array's pointer |

SPIR-V (`-G1`) gets AS 1, the address space of `oneDeviceArray`; host and PTX stay at 0;
AMDGPU (`G1`) would get 1 (not tested). oneAPI.jl needs no change.

| Run (Julia 1.13.4, libEnzyme from `ea2db2d83`) | Float32 | Float64 |
|---|---|---|
| oneAPI: prealloc testsuite (trait from KA's `oneAPIExt`) | 5/5 (was 3/5) | 5/5 (was 3/5) |
| oneAPI: `enzyme_testsuite(oneAPIBackend, oneArray, true, T)` | 23/23 | 23/23 |
| oneAPI: `ka_dynloop_arg.jl`, n = 0, 1, 17, 100 | pass | pass |
| oneAPI: original `dynloop` probe | `EnzymePreallocatedTapeError`, by design | same |
| PoCL: prealloc testsuite | 5/5 | 5/5 (with the suite: 28/28) |
| PoCL: `enzyme_testsuite` | 23/23 | (in the 28/28) |
| Enzyme.jl `test/preallocated_tape.jl`, host | 7/7 | |

Lit (`run_lit_4154.sh`, logs `logs/J5.2-lit-*`): LLVM 15 `check-enzyme-bench` has the same
single failure as the PR head (`blas/trsm_r.ll`). All `prealloc-tape*` tests are gated on
LLVM ≥ 17, so 15 and 16 check nothing; on LLVM 21 (`LLVM_full_jll` 21.1.8) 9/9 pass and the
new test fails on the PR head. On LLVM 20 four of the PR's own prealloc tests fail on the
`captures(none)` spelling, independent of this change. Not run: full lit on 16 and 21.

Limits: a stack allocation moved to the heap (`enzyme_fromstack`) is not placed in the
buffer on SPIR-V/PoCL (address spaces differ) and gives `EnzymePreallocatedTapeError`
(inferred, no test hits it). Trip counts from array contents still error, by design.
Subagent results; summary rows of the logs in `logs/prealloc/J5.2-*` checked, runs not repeated.

### K1 (2026-12-14): KA#986 step passes locally; the author rebased the PR themself

`wt/KernelAbstractions.jl`, branch `enzyme-ci-oneapi` @ `a35efd48`: KA `main` (`18e02d2f`) plus
the one remaining #986 commit (`ad06ed57`, cherry-picked cleanly; the other 20 commits of the
PR branch are already on `main` through #826 and the CUDA/AMDGPU CI change). Two adaptations:
the "intermediate releases" condition got `&& build.branch !~ /^ci\/pr-/` like every other
step since KA#1006, and the commit message now says oneAPI.jl `main` implements the hook
since #771. Diff against `main`: 57 added lines in `.buildkite/pipeline.yml`.

`scripts/ka-ci-step.sh` runs the step's commands (without `--code-coverage`) with oneAPI.jl
`main` (`edd7aaf`) cloned by KA's `develop_backend.jl`, on headroom:

| Julia | Element type | Result |
|---|---|---|
| 1.13.4 | Float64 | 10/10 pass |
| 1.10.12 | Float64 | 10/10 pass |

Enzyme 0.13.222 (registry), KA 0.10.9 and KernelInterface 0.4.8 from the checkout
(`check_sources.jl` confirmed), oneAPI 2.11.0 from `main`. Logs:
`/tmp/mschanen/enzyme-oneapi/logs/K1-{1,1.10}.log`. Not run: Julia 1.11/1.12.

The author (vchuravy) rebased #986 themself on 2026-12-14 16:06 UTC to `f4750bb4` (KA `main`
`7b012e0d`), so the approved force-push of the local rebase was not made (lease failed).
Instead, at the user's request, the `ci/pr-` condition went on top as a separate commit,
`18ebd164` (authored by the user, fast-forward push, 2026-12-14). Valentin's commit and its
message are untouched. #986 head is `18ebd164`, mergeable, still a draft; the step as pushed
was not re-run locally (same commands as the tested local rebase).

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
| `Enzyme/` (submodule) | `main` @ `1e20f703a` | 64 behind upstream `main` (`165f497f4`, 2026-12-14); upstream changed `Utils.cpp`/`Utils.h` heavily | **Uncommitted SPIR-V WIP**, see below; saved as `patches/enzyme-spirv-wip.patch`, which still applies cleanly to upstream `165f497f4` (checked with `git apply --check`, not built). `enzyme/build/` (git-ignored): Release build against system LLVM 18. |
| `Enzyme.jl/` (submodule) | `main` @ `75b93bf2` (v0.13.222) | 42 behind upstream `main` (`0d34a12a`, 2026-12-14) | clean |
| `oneAPI.jl/` (submodule path, the user's checkout) | `lapack-info` @ `240b7fc` | far behind `main` (`edd7aaf`, 2026-12-14, contains #771) | untracked scratch files. Not to be used for this work. The submodule pin (`a30c180`) is taken from `wt/oneAPI.jl`. |
| `wt/oneAPI.jl` (worktree) | `enzyme/1-ka` @ `a30c180` | the merged #771 head; 1 commit before `ce771f8` on `main` | clean |
| `wt/oneAPI-main` (worktree) | `fix-fft-opencl` @ `d351cbd` | merged as #810 | can be removed |
| `wt/KernelAbstractions.jl` (clone, git-ignored, not a submodule) | `enzyme-ci-oneapi` | KA `main` (`18e02d2f`) + the #986 commit | see K1 |

Notes:
- All four upstream repositories (Enzyme, Enzyme.jl, oneAPI.jl, KernelAbstractions.jl) use `main` as the default branch.
- Remotes in `oneAPI.jl/`: `origin` (JuliaGPU), `mine` (michel2323), `exanauts`, `alexis`.
- Forks are not used for this work (user, 2026-12-14); PR branches go to the upstream repositories.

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

What was verified (2026-12-14, B4): on LLVM 15 and 16 the patch changes no existing lit test and its two tests pass. Earlier: built against **LLVM 18**; lit run with and without the change gave
identical failure lists (about 800 CHECK mismatches on both sides, because LLVM 18 is not a
tested version) except the two new tests, which pass only with the change.
On the GPU (2026-12-14): a libEnzyme with the patch passes KA's suite and changes no probe result; it fixes neither `dynloop` reverse (`malloc`) nor `localmem` reverse.

## Upstream work that this plan builds on

| Item | State (2026-12-07 unless dated) | Relevance |
|---|---|---|
| JuliaGPU/KernelAbstractions.jl#826 "Enzyme support for KA 0.10" | merged 2026-11-18, in KA 0.10.9 | KA's `EnzymeExt` and `test/extensions/enzyme.jl` (`enzyme_testsuite`); CUDA and AMDGPU Enzyme jobs in KA's Buildkite |
| JuliaGPU/oneAPI.jl#771 "EnzymeCore extension for KA's Enzyme support" (vchuravy, branch `vc/enzyme`) | **merged 2026-12-14** as `ce771f8` (head `a30c180`) | = P6. KA suite passes forward+reverse on Arc A770 (author) and Max 1100 (O1). |
| JuliaGPU/KernelAbstractions.jl#986 "[CI] Test the Enzyme extension on oneAPI" | open draft, head `18ebd164` (author's rebase + `ci/pr-` condition), mergeable (2026-12-14) | = P7, unblocked: #771 merged |
| JuliaGPU/OpenCL.jl#642, #615 (SPIRVIntrinsics built-ins: `enzyme_type`, `nofree`) | merged, SPIRVIntrinsics 1.6.2 registered | Julia-side workaround for what E2 teaches Enzyme natively |
| JuliaGPU/OpenCL.jl#621 (same extension for OpenCL.jl) | open draft; reverse fails with a `SimpleGVN` assertion | F6 |
| EnzymeAD/Enzyme.jl#3405 "Support SPIR-V device targets" (vchuravy) | open draft since July, base `vc/gpucompiler-2.0` | Overlaps J1/J2. Reports an LLVM SPIR-V back end crash in `selectExtractVal` on reverse-mode tapes (F1). |
| EnzymeAD/Enzyme.jl#4154 "GPU error paths call GPUCompiler's legacy reporting functions" | open issue | J1. Affects every back end with throw sites, oneAPI included. |
| EnzymeAD/Enzyme.jl#4132 "Autodiff fails for OpenCL maths built-ins" | open issue | E5 |
| EnzymeAD/Enzyme.jl#3658, #4141, #3706 | open PRs touching GPU error reporting and deferred codegen | read before J1 |
| EnzymeAD/Enzyme (C++) | ~~no SPIR-V issue or PR found~~ superseded 2026-12-15, see the table below | |

### Open upstream PRs that overlap the plan (searched 2026-12-15)

Searched open PRs in EnzymeAD/Enzyme, EnzymeAD/Enzyme.jl, KernelAbstractions.jl, GPUCompiler.jl,
oneAPI.jl, OpenCL.jl for spirv, barrier, opencl, malloc, sharedmem, oneapi, pocl, enzyme. Only
titles, descriptions, file lists and check counts were read, not the diffs.

| PR | State | Covers | Effect on the plan |
|---|---|---|---|
| EnzymeAD/Enzyme#3954 "Differentiate OpenCL (SPIR-V) math built-ins" (vchuravy, `vc/opencl-math`) | open, not a draft, mergeable, under review by wsmoses; 6 checks failing (LLVM 15/16 jobs, "Deterministic IR emission order") | Itanium-mangled OpenCL built-ins in `PreserveNVVM.cpp`, `sinh`/`cosh` patterns; float, double, half. Not: `tgamma`, `lgamma`, pointer/integer-argument built-ins, vector overloads | **= E5 / P5. Do not implement.** Test it against the `math` probe instead (E5 reworded) |
| EnzymeAD/Enzyme#4154 "Add a preallocated tape for reverse mode" (vchuravy) | open, created 2026-12-15, CI pending | caches and split-mode tape taken from a caller-provided buffer, no `malloc`/`free`; `<fn>.tapesize` | **replaces J5's approach** (I3) |
| EnzymeAD/Enzyme.jl#4255 "Add `set_preallocated_tape` for reverse mode" (vchuravy) | open draft, needs Enzyme_jll with #4154 | Julia side of #4154 | same |
| JuliaGPU/KernelAbstractions.jl#1015 "EnzymeExt: preallocate the tape of kernels on the CPU back end" | open draft, stacked on #1012 | uses the above for `POCLBackend` only; data-dependent trip counts give `EnzymePreallocatedTapeError` | oneAPI would need the same rule enabled for `oneAPIBackend`; `dynloop` as written (trip count from array contents) stays unsupported by design |
| JuliaGPU/KernelAbstractions.jl#1012 "Enzyme: add a feature matrix of tests for the CPU back end" | open, not a draft | 286 cells on PoCL, failing ones recorded as broken. Lists "`@localmem`, reverse: wrong adjoint" as a new, unexplained finding | independent confirmation of I2; overlaps the B6 probes. No fix for it anywhere |
| JuliaGPU/KernelAbstractions.jl#1016 "Enzyme: test and benchmark kernels of community packages" | open draft | kernels from Oceananigans, Molly, Trixi, … | later test target |
| EnzymeAD/Enzyme#3819 "[GPU] Zero shared memory shadow globals across multiple threads" (wsmoses) | open since 2026-11-12, 5 checks failing | rewrites the combined-mode zeroing in `EnzymeLogic.cpp` for NVPTX and AMDGCN | touches the same code as the WIP patch's E3 part (conflict likely); does not address split mode (I1) |
| EnzymeAD/Enzyme#4142 "Pass heap-allocated reverse tapes by caller-owned pointer" (wsmoses) | open, conflicting | tape ownership | read before touching tape code |
| EnzymeAD/Enzyme.jl#3405 "Report Enzyme errors on SPIR-V device targets" | open draft, updated 2026-12-15, now based on `main` | `emit_error` for `spir*`, `coerce_ptr!` | = most of J1 |

**Nothing open or closed mirrors the SPIR-V barrier in the reverse pass** (searched all states
for barrier, ControlBarrier, work_group_barrier, localmem, synchronize). E4 is new work.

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
5. ~~Does `LLVM_full_jll` ship `lit.py` and `FileCheck` for 15 and 16?~~ Yes, under `tools/` (B4).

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

## B6 probe matrix (2026-12-14)

What fails today with released software. headroom (Max 1100), Julia 1.13.4, Enzyme 0.13.222,
Enzyme_jll 0.0.314, KernelAbstractions 0.10.9, GPUCompiler 2.29.0, SPIRVIntrinsics 1.6.2,
oneAPI.jl `main` `edd7aaf` (contains #771). Probes: `probes/ka_probes.jl`, driver
`scripts/ka-probes.sh` (one process per cell). Logs `/tmp/mschanen/enzyme-oneapi/logs/B6/`.
Subagent result; two cells re-run by the main session and reproduced (`math` Forward Float32: same error; `localmem` Reverse Float32: wrong result again, but the first bad index was 97 instead of 1, so the wrong values vary between runs).

| Probe | Fwd F32 | Fwd F64 | Rev F32 | Rev F64 | Cause of the failure | Fix belongs to |
|---|---|---|---|---|---|---|
| `ka_suite` (KA's own suite) | pass | pass | pass | pass | | |
| `bounds` (no `@inbounds`) | pass | pass | pass | pass | | |
| `math` (`sin`, `cos`, `exp`, `sqrt`, `log`, `^` with float exponent) | compile error | compile error | compile error | compile error | no derivative for the OpenCL built-ins SPIRVIntrinsics calls (`_Z3sinf`, …); each op fails alone, `x^3` passes (verified) | E5 / J2 |
| `gather` (all items read `x[1]`) | pass | pass | pass | pass | | |
| `dynloop` (data-dependent trip count) | pass | pass | compile error | compile error | Enzyme's cache uses `malloc`: "unsupported call to the Julia runtime (call to malloc)" in `aug_fwd` (verified); whether `realloc` appears too was not checked | E1 and/or O3/O4 |
| `localmem` (`@localmem` + `@synchronize`) | pass | pass | **wrong result** | **wrong result** | reverse returns `x[J]^2`, missing the term through the work-group buffer (cause guessed) | E3 / E4 |
| `deferred` (`@oneapi` kernel calling `autodiff_deferred`) | pass | pass | pass | pass | | |
| `launch` (host `autodiff` of a function that does `@oneapi`) | compile error | compile error | compile error | compile error | no rule, so Enzyme differentiates `zefunction` and the compiler cache (verified) | O2 |
| `tape` (`tape_type` + `autodiff_deferred_thunk`) | n/a | n/a | compile error | compile error | only because the kernel uses `exp`; with `y^3` it passes (verified) | same as `math` |

First error lines: `math` forward: `InvalidIRError … unsupported allocation of an object with
references (EnzymeNoDerivativeError)` and `jl_throw`; `math` reverse: `Enzyme internal error:
cannot relocate ejl_jl_nothing` (`relocate_julia_value_globals!`, `src/compiler.jl:1470`), so
the user sees a compiler error instead of a clean "no derivative" message (J1). `launch`
forward: `EnzymeRuntimeActivityError` in `oneAPI.zefunction`; reverse: `EnzymeInternalError …
Illegal replace ficticious phi`.

Findings against the plan's expectations:
- `bounds` passes: the device error path works in derivatives (an out-of-bounds launch throws
  the normal `KernelException` under forward and reverse `autodiff`). Enzyme.jl#4154 does not
  reproduce with this release, so J1's scope shrinks to the "no derivative" path.
- KA 0.10's `CPU()` is the PoCL back end, also SPIR-V: `math` and `dynloop` reverse fail there
  the same way and `localmem` reverse is wrong there too (different value). These are SPIR-V
  problems, not oneAPI ones, and PoCL can serve as a GPU-free test target.
- Probe logic was validated in a "host" mode (plain Julia loops, no KA): all cells pass.
- Not run: Julia 1.10, a local libEnzyme with the SPIR-V patch (the next thing to try for
  `dynloop` and `localmem`).

## Probes against a local libEnzyme (2026-12-14)

`scripts/probes-local-enzyme.sh <name> <Enzyme> <Enzyme.jl> <oneAPI.jl> [probe...]` builds
libEnzyme with `deps/build_local.jl` (Julia 1.13.4, LLVM 20) in its own depot and runs the
probes. Enzyme.jl `652d8bc6` (0.13.223), oneAPI.jl `edd7aaf`. Logs
`/tmp/mschanen/enzyme-oneapi/logs/probes-{spirv,base}/`.

- **`spirv`** = upstream Enzyme `95d7c9196` + `patches/enzyme-spirv-wip.patch` (`wt/Enzyme-spirv`), all probes.
- **`base`** = upstream Enzyme `95d7c9196` (`wt/Enzyme-base`), probes `math`, `dynloop`, `localmem`.

Result: **the patch changes no cell of the matrix.** Everything that passed with the released
libEnzyme still passes with both builds. `math` (all), `dynloop` reverse (`call to malloc`),
`launch` (all) and `tape` fail with the same errors.

`localmem` reverse is **intermittent with and without the patch**. Wrong / total runs:

| Build | Float32 | Float64 |
|---|---|---|
| `spirv` (patched) | 2 / 4 | 0 / 4 |
| `base` (upstream) | 3 / 4 | 1 / 4 |
| released Enzyme_jll 0.0.314 | 2 / 2 | 1 / 1 |

When wrong, the result is missing the term through the work-group buffer, and the first bad
index is a multiple of 32 plus 1 (1, 33, 65, 97, 193), i.e. whole work-groups. So the patch's
shadow zeroing for work-group memory (E3) does not fix this case, or is not reached; the
sample is too small to say it helps. Not investigated: whether the shadow buffer is
uninitialised, shared wrongly between work-groups, or raced. Do not claim E3 fixes
`@localmem` until this is understood.

## Root causes of the two kernel failures (2026-12-14, from Enzyme's IR)

IR printed with `probes/ka_dump_ir.jl` (`Enzyme.API.printall!`), patched and upstream builds,
Reverse Float32. Both builds produce the same structure.

**`localmem` reverse: the reverse kernel has no barrier.** The primal calls
`_Z22__spirv_ControlBarrierjjj(2, 2, 784)` between writing and reading `@local_memory`. In
`diffe…gpu_localmem_k…` the block that mirrors it (`invertL169.i`) is empty: `invertok71.i`
adds into `@local_memory_shadow` (`atomicrmw fadd`) and `invertok52.i` reads the same shadow
with nothing in between. So a work item can read its shadow slot before its partner wrote it,
which is exactly the missing term and explains the intermittency. In the source,
`AdjointGenerator.h` (about line 4845) re-emits barriers in the reverse pass only for the
`nvvm_barrier*`, `nvvm_membar*` and `amdgcn_s_barrier` intrinsics; on SPIR-V the barrier is
a plain function call, handled by neither upstream nor the patch (the patch only *creates*
one for shadow zeroing). This is E4, and it is the fix for this probe.

Second, unconfirmed issue in the same kernel: the shadow of work-group memory is zeroed only
in `ReverseModeCombined` (`EnzymeLogic.cpp` about line 4787). KA differentiates in split mode
(augmented forward and reverse are two kernels), so the patch's zeroing code (E3) is never
reached there and `@local_memory_shadow` starts uninitialised in the reverse kernel. Not shown
to cause wrong values here (the errors seen are a missing term, not garbage), and it would
affect CUDA/AMDGPU the same way; not tested. Tracked as `ISSUE.md` I1, task E6.

**`dynloop` reverse: Enzyme's `malloc` has no SPIR-V counterpart.** The augmented forward
kernel contains `%…_malloccache = call ptr @malloc(i64 …)` (`!enzyme_cache_alloc`) for the
per-iteration cache; no `realloc`. That is what Enzyme emits on every GPU target (`forceMalloc`).
It works on CUDA because `malloc` is a PTX intrinsic for GPUCompiler (`ptx.jl`:
`ptx_intrinsics`); for SPIR-V nothing resolves the symbol, and GPUCompiler rejects it. Enzyme.jl
only maps the other way (`gpu_malloc` → `malloc` before Enzyme runs, `validation.jl:1053`).
The fix is on the Julia side: map Enzyme's `malloc`/`free` to the back end's runtime
allocator after Enzyme (J2), plus the 1 KiB device heap in oneAPI.jl (O4). The Enzyme C++
patch cannot fix it; its `ReplaceReallocs` part matters only once a `realloc` shows up.

Consequence for the PR stack: E1 (target recognition) and E3 (zeroing) have no observable
effect on any probe today; E4 (mirror the SPIR-V barrier) is the first Enzyme change with a
user-visible fix, and E5/J2 (math built-ins) fixes the most common failure.

## E4: barrier mirroring (2026-12-15, local, uncommitted in `wt/Enzyme-spirv`)

Change (subagent; diff read by the main session only for `CallDerivatives.cpp`): helpers
`isSPIRVBarrierName` and `isGPUBarrierCall` in `Utils.{h,cpp}`; the calls
`_Z22__spirv_ControlBarrierjjj`, `_Z7barrierj`, `_Z18work_group_barrierj`,
`_Z18work_group_barrierj12memory_scope` are treated like the NVVM/AMD barrier intrinsics at
the sites in `Utils.h`, `Utils.cpp`, `EnzymeLogic.cpp`, `GradientUtils.cpp`,
`ActivityAnalysis.cpp`, `DifferentialUseAnalysis.cpp`, and mirrored in the reverse pass in
`handleKnownCallDerivatives` (`CallDerivatives.cpp`). Test `ReverseMode/spirv-barrier.ll`
(combined and split mode). Saved with the WIP patch as `patches/enzyme-spirv-wip+e4.patch`.

Lit, LLVM 15 and 16: the new test fails on upstream and passes with the fix; the three CI
targets give the baseline's failure list (three `gcpres*`), enzyme-bench 1301 pass.
`nvvm-barrier-args.ll` runs only on LLVM > 20, so the refactored NVVM path was not exercised.

Device, Julia 1.13.4, Enzyme.jl `652d8bc6`, oneAPI.jl `a30c180` (`wt/oneAPI.jl`), `localmem`
Reverse, 50 launches in one process (`probes/ka_repeat.jl`), wrong / total:

| Build | oneAPI Float32 | oneAPI Float64 | PoCL Float32 |
|---|---|---|---|
| upstream `95d7c9196` (`base`) | 13 / 50 | 3 / 50 | 50 / 50 |
| WIP patch + barrier fix (`e4`) | **0 / 50** | **0 / 50** | 50 / 50 |

The barrier fix removes the wrong result on the Intel GPU. On PoCL the result is wrong in
every run with both builds, with a constant, too large value (`ISSUE.md` I10); that is a
different defect, probably the missing shadow zeroing (I1), and is E6. Not done yet: the
other probes against this build, the IR check that the barrier sits between shadow write and
read, Julia 1.10. Logs `/tmp/mschanen/enzyme-oneapi/logs/probes-{e4,base}/repeat-*.log`.

## E6.4: split-mode shadow zeroing (2026-12-15, local, not pushed)

Commit `7597bafa6` on local branch `spirv-shadow-zero` (`wt/Enzyme-zeroing`), on top of the
barrier commit `9853f35f2`, authored as the user, no attribution. No open upstream PR fixes
split mode (#3819 is combined mode only).

- The combined-mode zeroing block in `CreatePrimalAndGradient` also runs for
  `ReverseModeGradient`, on NVPTX, AMDGCN and SPIR/SPIR-V (not Metal: the block is
  `llvm_unreachable` there). Work-item (0,0,0) zeroes the reachable shadows, then a barrier.
- SPIR-V needed more: `isGPUArch` excludes it, so the shadow was an `addrspace(3)` global with
  a zero initializer that a device never applies, and combined mode did not zero either. New
  `isSPIRVArch`, `hasGPUSharedMemory`, `createSPIRVLocalInvocationId`,
  `createSPIRVWorkgroupBarrier`; `isGPUArch` unchanged (atomics are P1). PoCL in KA 0.10 is
  SPIR-V (`spirv64`), so this is the path that fixes it. Overlaps P1 (`isSPIRVArch`) and P3.
- Tests: new `sharedmem-split.ll` (NVPTX) and `spirv-sharedmem-split.ll`; both fail on the
  barrier-only build. Lit 15 and 16: 120+1 xfail, 44, enzyme-bench 1314 pass / 10 xfail /
  1 fail (`blas/trsm_r.ll`, as on upstream).

| `localmem` Reverse, 50 launches, wrong | Float32 | Float64 |
|---|---|---|
| PoCL, barrier only | 50 | not run |
| PoCL, with zeroing | 0 | 0 |
| oneAPI, with zeroing | 0 | 0 |

Matrix on oneAPI (ka_suite, bounds, gather, deferred, localmem; both modes, both types): all
pass (`logs/probes-zeroing/summary.txt`). `ka_localmem_stale.jl`: 0/3 wrong in every variant
on PoCL and oneAPI. Subagent runs; commit, lit counts, repeat lines and matrix checked in the logs.

Open: the entry barrier sits inside KA's `if __validindex(ctx)`, like the kernel's own
barrier; a partly valid work-group is untested. A split reverse function for a nested call
that reaches the shared global would zero mid-pass (combined mode has the same hazard).
Not tested: CUDA/AMDGPU devices, LLVM above 20, `spir64`.

## Baselines (filled in by Phase B)

| Task | Result |
|---|---|
| B2 Enzyme.jl packaged, 1.13 / 1.10 | 2026-12-14, upstream `652d8bc6` (Enzyme 0.13.223, Enzyme_jll 0.0.315, GPUCompiler 2.29.0), `--jobs=7`, no coverage. **1.10.12:** 182207 pass, 0 fail, 0 error, 60 broken (22.5 min). **1.13.4:** 229481 pass, 0 fail, **1 error**, 56 broken (17.9 min): `advanced` segfaults at `test/advanced.jl:680` ("Broadcast noalias", reverse `autodiff` of `bc1_loss_function`), reproduced standalone, so the rest of `advanced` is not counted on 1.13. Not compared with upstream CI (its run for that commit was pending). Subagent result, not re-verified. Logs `/tmp/mschanen/enzyme-oneapi/logs/B2-*.log`; worktrees `wt/Enzyme.jl-base`, `wt/Enzyme.jl-base-110`. |
| B3 Enzyme.jl local libEnzyme, 1.13 / 1.10 | — |
| B4 lit LLVM 15 / 16 | 2026-12-14, upstream `95d7c9196`, `LLVM_full_jll` 15.0.7+14 and 16.0.6+6, the three targets of CI's `build-linux` job. Base, both versions: typeanalysis 120 pass + 1 xfail; activityanalysis 44 pass; enzyme-bench 1298 pass, 10 xfail, **3 fail** (`ReverseMode/gcpres.ll`, `gcpres-multiend.ll`, `gcpres-multiend-loop.ll`: Enzyme assertion in `handleKnownCallDerivatives`, `CallDerivatives.cpp:2830`). Those 3 pass in upstream CI (apt LLVM), so they are the known baseline of this toolchain; cause not established. **With `patches/enzyme-spirv-wip.patch`** (applies cleanly, worktree `wt/Enzyme-spirv`): no test changes status, the two new tests (`realloc_spirv.ll`, `spirv_sharedmem.ll`) pass on 15 and 16, no new compiler warnings. Subagent result, not re-verified. Logs `/tmp/mschanen/enzyme-oneapi/logs/B4-lit-*`; driver `/tmp/mschanen/enzyme-oneapi/run_lit.sh`. |
| B5 oneAPI.jl on headroom | — |
| B6 failure matrix | done 2026-12-14, see "B6 probe matrix" |

## Log

- 2026-12-18: #4178 and #4243 rebased onto `main` `d83006a00` and force-pushed: `spirv-barrier` = `a53e306ec` (was `36945f8e8`), `spirv-shadow-zero` = `89532c860` + `6d26b9ec5` (was `f07f961c2` + `4f092e03a`); local backups `spirv-barrier-pre-rebase2`, `spirv-shadow-zero-pre-rebase2`. No conflicts. On both tips: clang-format 16 and the three lint scripts clean; lit 15/16: 121+1 xfail, 48, enzyme-bench 1348 pass / 9 xfail / 0 fail (barrier) and 1351 pass / 9 xfail / 0 fail (zeroing). Device runs not repeated. The lit lines in the two PR descriptions still name `blas_diffuse.ll` as a failure (stale).
- 2026-12-18: GitHub recheck. No answer yet from wsmoses on #4243; no comments or reviews on #4178; #4154, #4255, #1015, #3954, #3819 unchanged. CI #4178 (`36945f8e8`): 34 pass / 14 fail: lit 15/16 ×6 only `ReverseMode/blas_diffuse.ll`, Integration 15–21 ×7 only `vecselect_batch.c`, and `cscs/MI300` (no log read; also fails on #4238, passes on #4242). Format and lint pass. CI #4243 (`4f092e03a`): 26 pass / 5 fail (lit 15/16, only `blas_diffuse.ll`), 1 queued. Both test failures are fixed on `main` since our base `5990b2b28`: #4244 (`vecselect_batch.c` not run at -O0) and #4246 (`blas_diffuse.ll` updated); Integration is green on `main`. `main` is `d83006a00` (6 commits ahead; #4101 and #4247 touch `EnzymeLogic.cpp`); both branches merge cleanly (`git merge-tree`). Not rebased yet.
- 2026-12-17: E6.6: pushed `4f092e03a` as second commit on #4243 (`spirv-shadow-zero`); description updated; reply to the review posted (text in `prs/E6-reply.md`, edited by the user: no question about the C API). Device on `4f092e03a`: `localmem` Reverse 0/50 on PoCL and oneAPI in both types, stale probe 0 wrong. Open: CI, reviewer's answer.
- 2026-12-17: #4243 review (wsmoses): zero only in the top-level derivative, split or joint. Analysis (Fable high subagent): nested derivatives zero too, with the PR in split mode and on `main` already in combined mode when a call becomes a combined sub-derivative (`AdjointGenerator.h` `subMode`); shown in IR (`logs/e6-toplevel-demo/`), not on a device. Prototype, local only: `4f092e03a` on branch `spirv-shadow-zero-toplevel` (`wt/Enzyme-zeroing-toplevel`), on top of `f07f961c2`: `topLevel` field in `ReverseCacheKey`, true from `Enzyme.cpp` and the C API (signature unchanged), false from nested callers, cleared on targets without GPU shared memory; new `ReverseMode/sharedmem-subcall.ll`. Lit 15/16: 121+1 xfail, 48, enzyme-bench 1346 pass / 9 xfail / 1 fail (`blas_diffuse.ll`). No Enzyme.jl change needed. Device run pending. Reply to the reviewer drafted, not posted.
- 2026-12-17: E6.5: opened draft EnzymeAD/Enzyme#4243 (`spirv-shadow-zero`, `f07f961c2`), stacked on #4178. On that commit: clang-format 16 and the three lint scripts clean; lit 15/16: 121+1 xfail, 48, enzyme-bench 1345 pass / 9 xfail / 1 fail (`blas_diffuse.ll`, from `main`); `localmem` Reverse 50 launches: PoCL 0/50 and 0/50, oneAPI 0/50 and 0/50 (Float32, Float64); `ka_localmem_stale.jl` 0 wrong everywhere; the four `localmem` matrix cells pass. #4178's PoCL sentence now points to #4243.
- 2026-12-17: #4178 rebased onto `main` `5990b2b28` and force-pushed: `36945f8e8` (was `9853f35f2`; local backup branch `spirv-barrier-pre-rebase`). The Format and emission-order failures were caused by the PR indirectly: removing the unbalanced-brace `#if` blocks changes how clang-format 16 (CI's version, not 15) and `check_emission_order.py` parse the rest of the file. Fixed in the commit (attribute arrays in `Utils.h` reformatted; `CreateStore(lookupM, lookupM)` in `GradientUtils.cpp` bound to locals). Local: clang-format 16 clean, `check_emission_order.py`, `check_llvm_api.py`, `check_llvm_coding_standards.py` clean; lit 15/16: 121+1 xfail, 48, enzyme-bench 1343 pass / 9 xfail / 1 fail (`ReverseMode/blas_diffuse.ll`, fails in CI on #4238/#4239 too). Device repeats not rerun after the rebase. Zeroing commit rebased locally on top (branch `spirv-shadow-zero`, backup `spirv-shadow-zero-pre-rebase`), lit not rerun.
- 2026-12-17: GitHub recheck. Enzyme#4178: draft, no comments or reviews, 29 pass / 19 fail. 15 of the failures are the same jobs that failed on every PR of that evening (#4177, #4179–#4181): lit 15/16 `blas/trsm_r.ll` + `blas/trsv_r.ll`, Integration 15–21 `blas_trmv_rev.c`, Julia 1.10/1.11 `linear_algebra_rules.jl:779`. The other 4 (Format ×2, Deterministic IR emission order ×2) flag lines that are not ours (`Utils.h:2762`, `GradientUtils.cpp:3547`, `Utils.cpp:2768`); the lint also fails on the base `aeded78cf`. No failure in a file or test of the PR. `main` is now `5990b2b28`, 59 commits ahead, merges cleanly; current PRs (#4238) still fail lit 15/16 and Integration, so a rebase would not make it green. Enzyme.jl#3405 and KA#986 merged. #4154, #4255, #1015 heads unchanged, no reply about the `oneapi-addrspace` branches; KA#1015 now conflicts with `main`. #3954 and #3819 unchanged.
- 2026-12-15: E6.4: zeroing fix committed locally (`7597bafa6`); PoCL `localmem` reverse 50/50 wrong → 0/50 in Float32 and Float64.
- 2026-12-15: E4.5: opened draft PR EnzymeAD/Enzyme#4178 (`spirv-barrier`, `9853f35f2`, base `aeded78cf`; `main` is now `1fa152900`, BLAS-only changes, merges cleanly). CI to be compared with `main`.
- 2026-12-15: pushed `oneapi-addrspace` to Enzyme, Enzyme.jl and KernelAbstractions.jl (one commit each on the preallocated-tape PR heads).
- 2026-12-15: J5.2: address-space change written as local commits on the three preallocated-tape PR heads; oneAPI prealloc testsuite 5/5 in Float32 and Float64. Nothing pushed.
- 2026-12-15: barrier PR prepared locally: `9853f35f2` on `spirv-barrier` (base upstream `aeded78cf`), verified standalone; description in `prs/P4.md`. Not pushed. On `aeded78cf` the three `gcpres*` lit tests pass and `blas/trsm_r.ll` fails with this toolchain (pristine too).
- 2026-12-15: J5 (subagent): the preallocated-tape stack passes on PoCL; on oneAPI the tape buffer is in address space 0 (private memory), so cached values are lost. Follow-up subagent is changing the address space locally on top of the three PR heads.
- 2026-12-15: E6.1/E6.2 done (subagent): the missing shadow zeroing in split mode (I1) is the cause of the PoCL failure (I10); not observable on the Max 1100. Next for it: E6.4 (fix), E6.3 (AMDGPU) with X1.
- 2026-12-15: user decisions: open an Enzyme PR for the barrier fix; report the zeroing issue only together with a fix and PR; add `oneAPIBackend` support to the preallocated-tape rule. Barrier change isolated onto upstream `aeded78cf` (`wt/Enzyme-barrier`, `patches/enzyme-spirv-barrier.patch`); verification running.
- 2026-12-15: E4.1–E4.3 done (subagent), E4.4 on oneAPI: 0/100 wrong with the barrier fix vs 16/100 upstream. PoCL still wrong 50/50 (I10).
- 2026-12-15: searched upstream for overlapping PRs: Enzyme#3954 (= E5), Enzyme#4154 / Enzyme.jl#4255 / KA#1015 (= J5), Enzyme#3819 (touches E3's code), KA#1012 (confirms I2). No PR for the barrier (E4).
- 2026-12-15: created `ISSUE.md` (I1–I9); `TASK.md`: E4 split into E4.1–E4.4, new E6 and J5, checks of E1/E3 and scope of J1 adjusted to the findings.
- 2026-12-14: root causes from IR: no barrier in the reverse kernel on SPIR-V (`localmem`); unmapped `malloc` (`dynloop`).
- 2026-12-14: probes against local libEnzyme (patched and upstream): the SPIR-V patch changes no probe result; `localmem` reverse is intermittent on both.
- 2026-12-14: B6 done: probe matrix recorded (22/34 pass; four distinct failure causes).
- 2026-12-14: B4 done: lit baseline on LLVM 15/16 (3 `gcpres*` failures on pristine upstream with `LLVM_full_jll`); the SPIR-V patch changes nothing else and its 2 tests pass.
- 2026-12-14: B2 done: Enzyme.jl baseline green on 1.10; on 1.13 one pre-existing segfault in `advanced`.
- 2026-12-14: pushed `18ebd164` to KA#986. Started Phase B (B1 done; B2, B4, B6 running in subagents).
- 2026-12-14: K1: #986 rebased locally onto KA `main` (`a35efd48`), oneAPI Enzyme step 10/10 on Julia 1.13 and 1.10. Not pushed. Refreshed the repository table; Enzyme WIP patch still applies to upstream `main`.
- 2026-12-14: #771 merged (`ce771f8`); CI on `a30c180` was fully green (Buildkite 2071, ALCF 80569). K1, X1, F6 unblocked.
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
