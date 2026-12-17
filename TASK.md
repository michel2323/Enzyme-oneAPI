# Tasks

Status: `[ ]` todo · `[~]` in progress · `[x]` done and check passed · `[!]` blocked · `[-]` dropped.
Every task has one **Check** with a pass criterion. A task is done only when its check passed
and the result is recorded in `STATE.md`. Agents are Opus 5.5 at medium effort (`PLAN.md` §7).
Subtasks (`E4.1`, …) each have their own box; the task's box is checked when all of them are.
Problems that come up outside a task go to `ISSUE.md` (`I1`, …) and are linked from the task that owns them.

Shorthand: `$W` = `/storage/users/mschanen/git/Enzyme-oneAPI`, `$S` = `/tmp/mschanen/enzyme-oneapi`
(builds, logs, lock), `$D` = `/tmp/mschanen/julia_depots/enzyme-oneapi` (depot prefix),
`GPU` = `flock $S/gpu.lock`.

## Dependency graph

```
B1 ─┬─ B2 ──────────────┐
    ├─ B3 ── B4         ├─ (baseline recorded)
    └─ B5 ── B6 ────────┘
E4 ── E6                                needs B4, B6;  first, on top of the WIP patch (I2, I1)
E0 ── E1 ── E2 ── E3 ── (E4) ── E5      needs B3, B4;  probes from B6
O1 ── O2 ── O3 ── O4                    needs B5;  O2 needs J1;  O3 needs J5
J1 ── J2 ── J3 ── J4                    needs B2, B6;  J2 needs E1..E5;  J3 needs O2
J5                                      needs B6 (I3); independent of the E stack
K1                                      needs O1
X1 (after O1) ── X2 (after J3)
R0 gates every push;  R1..R13 one per PR, after its tasks
```

Parallel lanes once Phase B is done: {E0…E5}, {O1, J1}, then {O2, J2}.

Order (2026-12-15): **E4 → E6 → E5 → J5**. E4 is the only one of these without an open upstream
PR and the first change with a visible effect (I7). E5 and J5 test open upstream PRs on oneAPI
instead of implementing (`STATE.md`, "Open upstream PRs that overlap the plan"). E0–E3 are
packaging and review of code that exists.

Before starting any task that writes code: search upstream for an open PR covering it and
record the result in `STATE.md`.

---

## Phase B: baseline and CI reproduction

### B1. Toolchain and workspace
- Agent `env` · Depends: none · Size S
- Do: `juliaup add 1.11`; confirm `julia +1.10`, `+1.11`, `+1.12`, `+1` (1.13) start. Create
  `$S/{build,logs}` and `$S/gpu.lock`. Create worktrees `wt/Enzyme-base` (`origin/main` of
  Enzyme), `wt/oneAPI.jl` (`origin/main` of oneAPI.jl), clone KernelAbstractions.jl to
  `wt/KernelAbstractions.jl` (done 2026-12-14). Do not touch `oneAPI.jl/` (`lapack-info`) or the uncommitted
  changes in `Enzyme/`.
- Check: `for v in 1.10 1.11 1.12 1; do julia +$v -e 'println(VERSION, " ", Base.libllvm_version)'; done`
  prints LLVM 15, 16, 18, 20; `git -C wt/Enzyme-base status --short` is empty.
- [x] 2026-12-14: 1.11.9 installed; LLVM 15/16/18/20 confirmed; `wt/Enzyme-base` @ `95d7c9196`, `wt/Enzyme.jl-base` @ `652d8bc6`, `wt/KernelAbstractions.jl` cloned

### B2. Enzyme.jl CI with the packaged libEnzyme
- Agent `env` · Depends: B1 · Size M (CI allows 120 min per job)
- Do: recipe "Enzyme.jl, packaged libEnzyme" (`PLAN.md` §4) on `Enzyme.jl` `main`, Julia 1.13
  and 1.10, depot `$D-packaged`. Save logs to `$S/logs/B2-<julia>.log`.
- Check: both runs finish; the summary line (tests passed / failed / errored / broken) is
  recorded in `STATE.md` as the baseline. Failures on pristine `main` are listed by test name,
  not fixed.
- [x] 2026-12-14: 1.10 green (182207 pass, 60 broken); 1.13 229481 pass, 56 broken, 1 error (`advanced` segfault on pristine `main`). See `STATE.md` baselines

### B3. Enzyme.jl CI with a locally built libEnzyme (pristine Enzyme)
- Agent `env` · Depends: B1 · Size M
- Do: recipe "Enzyme.jl, local libEnzyme" with `wt/Enzyme-base/enzyme`, Julia 1.13 then 1.10,
  depot `$D-local-base`. Keep `LocalPreferences.toml` out of git.
- Check: the test log prints `Testing against` with a path under `$D-local-base/scratchspaces`;
  pass/fail summary equals B2's for the same Julia version, or the differences are listed.
- [ ]

### B4. Enzyme lit suite on LLVM 15 and 16
- Agent `env` · Depends: B1 · Size M
- Do: recipe "Enzyme lit" on `wt/Enzyme-base` with `LLVM_full_jll` 15 (from `julia +1.10`) and
  16 (from `julia +1.11`), builds in `$S/build/lit-{15,16}`. First confirm the artifact ships
  `opt`, `FileCheck` and `tools/lit/lit.py`; if not, record what is missing and fall back to a
  pip `lit` in a venv.
- Check: the targets `enzyme-ci.yml` runs complete on both versions; failing test names (ideally
  none) saved to `$S/logs/B4-lit-{15,16}-base.txt`. This replaces the LLVM 18 run with ~800
  mismatches as the reference.
- [x] 2026-12-14: base on 15 and 16: 3 failures (`gcpres*`, toolchain baseline); with the SPIR-V patch: identical, plus its 2 tests pass. See `STATE.md` baselines

### B5. oneAPI.jl is functional on headroom with current `main`
- Agent `env` · Depends: B1 · Size S
- Do: in `wt/oneAPI.jl` (depot `$D-gpu`): `julia +1 --project=deps deps/build_ci.jl` as its
  Buildkite step does, then `GPU julia +1 --project -e 'using oneAPI; oneAPI.versioninfo()'`
  and `GPU julia +1 --project -e 'using Pkg; Pkg.test(; test_args=["--quickfail", "execution", "kernelabstractions"])'`.
- Check: `oneAPI.functional()` is true; `versioninfo` shows the Max 1100 and whether
  Float64 is native; both test groups pass. Record driver, IGC and `ONEAPI_LTS` state.
- [x] covered by O1 and K1 (oneAPI.jl `main` runs KA's tests and Enzyme suite on the Max 1100, native Float64); `deps/build_ci.jl` not run

### B6. Probe kernels and failure matrix
- Agent `env` · Depends: B5, B2 · Size M
- Do: write `probes/ka_probes.jl`: one function per probe taking `(backend, ArrayT, T)`,
  each comparing against a CPU `Enzyme.autodiff` or finite-difference reference. Environment:
  Enzyme.jl `main` (packaged libEnzyme), oneAPI.jl `main` plus the #771 commit rebased
  locally, KernelAbstractions 0.10.9, SPIRVIntrinsics 1.6.2. Probes:
  1. `ka_suite`: KA's `enzyme_testsuite(oneAPIBackend, oneArray, true, T)`
  2. `bounds`: `A[I] *= A[I]` without `@inbounds` (device error path, Enzyme.jl#4154)
  3. `math`: `sin`, `cos`, `exp`, `sqrt`, `x^y` in a kernel (Enzyme.jl#4132)
  4. `gather`: every work-item reads `x[1]`; reverse must give `dx[1] == N` (atomic accumulation; expected to pass already)
  5. `dynloop`: loop whose trip count depends on data (cache growth, `realloc`, device heap)
  6. `localmem`: `@localmem` buffer with `@synchronize` (shared-memory shadow, barriers)
  7. `deferred`: native `@oneapi` kernel calling `autodiff_deferred` (as `test/amdgpu.jl`)
  8. `launch`: `Enzyme.autodiff(Reverse, f, Duplicated(A, dA))` where `f` does `@oneapi` (as "Reverse Kernel" in `test/cuda.jl`)
  9. `tape`: `tape_type` with a oneAPI parent job plus `autodiff_deferred_thunk` (as `test/metal.jl`)
  Run each for Forward and Reverse, `Float32` and `Float64`. A crash in one probe must not
  stop the rest (one process per probe).
- Check: `STATE.md` has the matrix probe × mode × type with pass / wrong result / compile
  error / crash and the first error line; logs in `$S/logs/B6/`. Probes 1 forward+reverse
  Float32 are expected to pass (claim in #771); anything else is a finding.
- Follow-up: the matrix decides whether J2, O3 and F1–F3 are needed.
- [x] 2026-12-14: matrix in `STATE.md` ("B6 probe matrix"); `probes/ka_probes.jl`, `scripts/ka-probes.sh`. Fails: `math` (all), `dynloop` reverse, `localmem` reverse (wrong result), `launch` (all), `tape` (via `exp`)

---

## Stream E: Enzyme C++ (repo `Enzyme/`)

Every E task: build with `LLVM_full_jll` 15 and 16, run the B4 targets, diff the failure list
against `B4-lit-*-base.txt`. Julia-level checks use depot `$D-local-wip` and the "local
libEnzyme" recipe pointed at `Enzyme/enzyme`.

### E0. Put the uncommitted WIP on branches
- Agent `enzyme-cpp` · Depends: B4 · Size S
- Do: rebase onto current `origin/main` (5 new commits, `Utils.h` touched upstream). Split the
  working-tree diff into the branches `spirv/1-gpu-target`, `spirv/2-builtins`,
  `spirv/3-sharedmem` as in `PLAN.md` §6, one commit each, each building on its own.
- Check: `git status --short` clean; `git diff origin/main spirv/3-sharedmem --stat` shows the
  same five source files and two tests as this morning's diff; each branch builds.
- [ ]

### E1. SPIR-V as a GPU target (P1)
- Agent `enzyme-cpp` · Depends: E0 · Size S
- Do: review the P1 part: `isSPIRVArch` (`spir`, `spir64`, `spirv`, `spirv32`, `spirv64`),
  `isGPUArch`, `forceMalloc`, `ReplaceReallocs` at the three call sites, alloca atomics,
  read-only address spaces 2 and 7. Add a reverse-mode lit test showing `atomicrmw fadd` for a
  `spir64` and a `spirv64` module. Confirm `Triple::isSPIRV` and the `v1.x` sub-arch on LLVM 15.
- Check: lit on 15 and 16: no test fails that passes in B4; `realloc_spirv.ll` and the new
  atomics test pass. `gather` (reverse) gives `dx[1] == N` before and after (Enzyme.jl already
  requests atomic accumulation on GPU targets).
- Note (I7): no probe changes with this part; `dynloop` never contains `realloc`, it fails on
  `malloc` (I3, J5). The evidence for this PR is the lit tests.
- [ ]

### E2. SPIR-V built-ins are inactive integers (P2)
- Agent `enzyme-cpp` · Depends: E1 · Size S
- Do: variable form (`@__spirv_BuiltIn*`, addrspace 7) and function form
  (`_Z26__spirv_BuiltInWorkgroupIdi`, …, OpenCL `get_*_id`). Add `TypeAnalysis/spirv.ll` and an
  ActivityAnalysis test, modelled on the `cuda.ll` ones. Cover the truncated-to-i32 use that
  made JuliaGPU/OpenCL.jl#642 necessary.
- Check: lit clean against baseline, new tests pass. With SPIRVIntrinsics pinned to 1.6.0
  (no `nofree`, no `enzyme_type`), B6 probe `ka_suite` reverse passes with the WIP libEnzyme
  and fails with the base one.
- [ ]

### E3. Work-group memory shadows (P3)
- Agent `enzyme-cpp` · Depends: E2 · Size S
- Do: review `createSPIRVLocalInvocationId` and `createSPIRVWorkgroupBarrier`; check the
  barrier's scope and semantics operands against what SPIRVIntrinsics emits for `barrier()`.
- Check: lit clean, `spirv_sharedmem.ll` passes; the existing `sharedmem.ll`,
  `sharedmem_two_kernels.ll`, `realloc_amdgpu.ll` still pass.
- Note (I1, I7): this code is only reached in combined reverse mode, so it has no effect
  through KernelAbstractions. E6 decides whether split mode needs the same.
- [ ]

### E4. Barriers inside kernels (P4)
- Agent `enzyme-cpp` · Depends: B4, B6 (for the PR: E3, or `main` directly, see note) · Size M
- Fixes: I2 (`@localmem` + `@synchronize` gives a wrong reverse result, intermittently).
- Upstream PR check, 2026-12-15: none in any state. KA#1012 records the same failure on PoCL.
- Work in `wt/Enzyme-spirv` (upstream `95d7c9196` + WIP patch), as a local commit on top.
- Decided 2026-12-15 (user): open a PR for this on EnzymeAD/Enzyme. It goes first, based on
  `main`, without the WIP patch: worktree `wt/Enzyme-barrier`, local branch `spirv-barrier`
  on upstream `aeded78cf`, change saved as `patches/enzyme-spirv-barrier.patch` (applies
  cleanly without P1–P3).

#### E4.5 Standalone branch and PR
- Do: lit on LLVM 15/16 and the device repeats for `wt/Enzyme-barrier`; clang-format; commit
  as the user without Claude attribution; say what will be pushed; push the branch to
  EnzymeAD/Enzyme (not a fork) and open it as a **draft** PR, description without a Claude
  signature, after the user's confirmation.
- Check: PR open, its CI compared with `main`'s.
- [~] 2026-12-15: commit `9853f35f2` on local branch `spirv-barrier` (`wt/Enzyme-barrier`, base `aeded78cf`), no attribution. Lit 15/16: only `blas/trsm_r.ll` fails, also on pristine `aeded78cf` (checked on LLVM 15). Device: 0/50 and 0/50 wrong on the Max 1100; PoCL 50/50 wrong (I1). clang-format clean. Description in `prs/P4.md`. Pushed and opened as draft EnzymeAD/Enzyme#4178 (2026-12-15). Open: compare its CI with `main`.

#### E4.1 Lit reproducer
- Do: `enzyme/test/Enzyme/ReverseMode/spirv-barrier.ll`, modelled on `nvvm-barrier-args.ll`:
  a `spirv64` function that stores to shared memory, calls
  `_Z22__spirv_ControlBarrierjjj(i32 2, i32 2, i32 784)`, then loads. `CHECK` that the reverse
  block contains the same call with the same operands. A second function for the OpenCL
  spelling (`_Z7barrierj`).
- Check: the test fails on `wt/Enzyme-base` (no barrier in the reverse block) on LLVM 15 and 16.
- [x] 2026-12-15: `spirv-barrier.ll` (combined and split mode, SPIR-V and three OpenCL spellings); fails on base on 15 (both pass managers) and 16 at the missing barrier. Subagent result

#### E4.2 Recognise barrier calls
- Do: add `isGPUBarrierCall(const CallBase &)` covering the intrinsics and the calls
  `_Z22__spirv_ControlBarrierjjj`, `_Z7barrierj`, `_Z18work_group_barrierj`; use it at every
  site that matches `nvvm_barrier*` / `amdgcn_s_barrier` (`AdjointGenerator.h` ~4845,
  `GradientUtils.cpp` ~7598, `EnzymeLogic.cpp` ~477, `Utils.h` ~1190 and ~1224,
  `ActivityAnalysis.cpp` ~465, `DifferentialUseAnalysis.cpp` ~469). List each site and what it
  decides (mirror in reverse, inactive, not cached, no unwind) in the commit message.
- Check: E4.1's test passes on LLVM 15 and 16; `nvvm-barrier-args.ll` and the `sharedmem*`
  tests still pass.
- [x] 2026-12-15: `isGPUBarrierCall` / `isSPIRVBarrierName`; mirroring in `handleKnownCallDerivatives` (`CallDerivatives.cpp`), since a plain call never reaches the intrinsic switch. Uncommitted in `wt/Enzyme-spirv`, saved as `patches/enzyme-spirv-wip+e4.patch`. `nvvm-barrier-args.ll` only runs on LLVM > 20, so the NVVM path is untested here

#### E4.3 Lit regression run
- Do: the three CI targets on LLVM 15 and 16 (`$S/run_lit.sh`).
- Check: failure list identical to `B4-lit-{15,16}-base.txt` (the three `gcpres*`, I8).
- [x] 2026-12-15: identical on 15 and 16 (enzyme-bench 1301 pass, 10 xfail, 3 fail). Logs `$S/logs/E4-lit-*`. Subagent result

#### E4.4 Probe on the device
- Do: `scripts/probes-local-enzyme.sh` with the E4 tree (Julia 1.13); dump the reverse kernel
  with `probes/ka_dump_ir.jl` and find the barrier between the shadow write and the shadow
  read. Then `localmem` Reverse 10× each for Float32 and Float64 on oneAPI, and 10× Float32 on
  PoCL (`cpu` target). Re-run the whole probe matrix once.
- Check: 0 wrong results in 30 runs (before: 5 of 8 Float32 runs wrong); no other cell of the
  matrix changes. If wrong results remain, record the rate and go to E6 before claiming a fix.
- [x] 2026-12-15: oneAPI: 0 wrong in 100 launches with the fix (50 Float32, 50 Float64, one process each); upstream build in the same test: 13/50 and 3/50. The other probes are unchanged (same passes, same errors), and the IR has the barrier between shadow write and read. PoCL stays wrong 50/50 for another reason (I10 = I1, E6.4)

- [ ] E4 (all subtasks)

### E6. Shadow of work-group memory in split mode (investigation, I1)
- Decided 2026-12-15 (user): nothing about this goes upstream until there is a fix and an
  opened PR.
- Agent `enzyme-cpp` · Depends: E4 · Size S–M
- Why: Enzyme zeroes the shadow of work-group memory only in `ReverseModeCombined`;
  KernelAbstractions uses split mode, so the reverse kernel may accumulate into stale memory.
  Read from source, not shown to produce wrong values.

#### E6.1 Confirm from IR
- Do: in the E4.4 IR dump of both kernels (augmented forward, reverse), look for any store of
  zero to `@local_memory_shadow` and for where the shadow global is created.
- Check: `ISSUE.md` I1 says "no zeroing in either kernel" or names the instruction that does it.
- [x] 2026-12-15: no zeroing in either kernel in split mode (source and IR). Subagent result

#### E6.2 Probe that shows stale contents
- Do: new probe `localmem_stale` in `probes/ka_probes.jl`: first launch a kernel that fills a
  `@localmem` buffer of the same size with a large non-zero value, then differentiate a kernel
  that uses only part of its buffer (or adds into it). Compare against the host reference.
  Run 10× on oneAPI and on PoCL, forward and reverse.
- Check: I1 is marked *observed* with the failing rate, or *dropped* with what was tried
  (drivers may zero work-group memory; say whether the test could have detected the problem).
- [x] 2026-12-15: `probes/ka_localmem_stale.jl`. PoCL: wrong in every run, stale value = forward kernel's primal buffer. Max 1100: exact zeros 5/5. Float32 only. Subagent result

#### E6.3 Same question on AMDGPU
- Do: needs the pinwheel environment from X1. Run the `localmem` and `localmem_stale` probes
  with `ROCBackend`.
- Check: result recorded in I1; tells whether this is a general Enzyme issue or SPIR-V only.
- [ ] (can wait for X1)

#### E6.4 Decide and, if needed, fix
- Do: only if E6.2 or E6.3 shows wrong values. Options: zero the shadow at the start of the
  reverse kernel in split mode (Enzyme, followed by a barrier), or zero it from KA's extension.
  Lit test in `ReverseMode/` for the chosen place.
- Check: `localmem_stale` passes 10×; lit clean against baseline. Otherwise mark `[-]`.
- [x] 2026-12-15: zeroed in the reverse function in Enzyme, commit `7597bafa6` on local branch
  `spirv-shadow-zero` (`wt/Enzyme-zeroing`, on top of `9853f35f2`). PoCL 0/50 wrong in both
  types (was 50/50); lit as baseline plus 2 new tests (`STATE.md`, E6.4).

#### E6.5 Draft PR, stacked on #4178
- Do: push `spirv-shadow-zero` to EnzymeAD/Enzyme, draft PR with base `spirv-barrier`, no
  signature; then update the PoCL sentence in #4178.
- [x] 2026-12-17: draft EnzymeAD/Enzyme#4243 (`f07f961c2`, base `spirv-barrier` `36945f8e8`),
  description in `prs/E6-zeroing.md` (no "Not tested" section, user). Lit 15/16 and the
  device repeats rerun on that commit. Open: CI compared with `main`.

#### E6.6 Review: zero only at the top level (#4243, wsmoses 2026-12-17)
- Do: `topLevel` in `ReverseCacheKey`; test with a helper call that touches the shared buffer.
- Check: lit as baseline plus the new test; device repeats unchanged; reply and push after the
  user's go-ahead.
- [x] 2026-12-17: `4f092e03a` pushed to #4243, reply posted. Lit and device clean. Open: CI and
  the reviewer's answer.

- [ ] E6 (all subtasks)

### E5. OpenCL math built-ins (P5 = EnzymeAD/Enzyme#3954, open upstream)
- Agent `enzyme-cpp` · Depends: B6 · Size S
- Not ours to implement: #3954 (vchuravy, `vc/opencl-math`) adds the Itanium-mangled OpenCL
  built-ins to `PreserveNVVM.cpp`. This task tests it on oneAPI.
- Do: worktree `wt/Enzyme-3954` at the PR head; `scripts/probes-local-enzyme.sh 3954 …` with
  probes `math` and `tape` (Julia 1.13). Note which ops still fail, if any, and whether
  Enzyme.jl needs a change for the names to take effect (`mark_gpu_intrinsics!`).
- Check: `STATE.md` has the `math` and `tape` cells with #3954 for Forward/Reverse ×
  Float32/Float64. Reporting the result on the PR needs the user's go-ahead.
- [ ]

---

## Stream O: oneAPI.jl (worktree `wt/oneAPI.jl`)

### O1. Minimal extension for KernelAbstractions (P6 = #771)
- Agent `oneapi` · Depends: B5 · Size S
- Do: rebase `origin/vc/enzyme` (commit `1f9b28c`) onto `origin/main`; resolve `Project.toml`
  (main already has GPUCompiler 2.26, SPIRVIntrinsics "1.6" → "1.6.2"). Run its
  `test/extensions/enzyme.jl` and KA's suite.
- Check: `GPU julia +1 --project -e 'using Pkg; Pkg.test(; test_args=["extensions/enzyme", "kernelabstractions", "kernelinterface"])'`
  passes; KA `enzyme_testsuite(oneAPIBackend, oneArray, true, T)` passes for `Float32` and
  `Float64` on Julia 1.13 and 1.10. Results posted to `STATE.md` for decision D1.
- [x] 2026-12-07: `697c74b` pushed to `vc/enzyme` (#771). KA suite 10/10 for Float32 and Float64 on 1.13.4 and 1.10.12; `Pkg.test` subset 11684 pass, 6 broken, 0 fail
- [x] 2026-12-14: #771 merged as `ce771f8` (head `a30c180`, rebased 2026-12-11; Buildkite 2071 and ALCF green)

### O2. Launch and array rules (P10)
- Agent `oneapi` · Depends: O1, J1 · Size L
- Do: port `AMDGPU/ext/AMDGPUEnzymeCoreExt/{AMDGPUEnzymeCoreExt,meta_kernels,array_rules}.jl`
  (in `~/.julia/packages/AMDGPU/2ss6K/ext`) and compare with CUDA's `EnzymeCoreExt.jl`:
  forward / augmented / reverse rules for `zefunction`, `kernel_convert`, `HostKernel` calls
  (`meta_fn`, `meta_augf`, `meta_revf`, tape as a `oneArray{TapeType}` sized by the launch
  configuration), `oneArray` constructors, `make_zero`/`make_zero!`, inactive rules for
  context, device and queue queries. Tests: port AMDGPU's `test/enzyme_tests.jl` into
  `test/extensions/enzyme.jl`.
- Check: the new test file passes on Julia 1.13 and 1.10; B6 probes `launch` and `deferred`
  pass forward and reverse; `Pkg.test()` of oneAPI.jl shows no new failures against B5.
- [ ]

### O3. Does the device heap limit reverse mode?
- Agent `oneapi` · Depends: J5 · Size S (investigation) · **on hold**: upstream moved to a
  preallocated tape (J5); needed only if that does not cover oneAPI
- Do: with a `malloc` mapping, run B6 probe `dynloop` with growing trip counts; inspect
  `@device_code_llvm` for `malloc` calls and their sizes; find the trip count at which the
  1 KiB arena (`src/device/runtime.jl:39`) is exhausted and what the user sees then.
- Check: `STATE.md` records the largest working tape size, the failure mode beyond it, and a
  yes/no on O4.
- [ ]

### O4. Device heap for Enzyme jobs (P11, only if O3 says yes)
- Agent `oneapi` · Depends: O3 · Size M
- Do: make the arena size a compiler parameter (`oneAPICompilerParams`, read by `add_heap!`),
  let `compiler_job_from_backend` and the launch rules request a larger one, define `free` as
  a no-op if Enzyme emits it. Report exhaustion as an error rather than a null dereference.
- Check: `dynloop` passes at 10× the O3 limit; oneAPI.jl `execution` tests unchanged; kernels
  that never allocate still reserve no arena (`uses_heap` test).
- [ ]

---

## Stream J: Enzyme.jl (repo `Enzyme.jl/`)

Every J task ends with `git runic main` and the B2 recipe restricted to the touched area
(`test_args=["<pattern>"]`); full B2 before the PR.

### J1. Device error path (P8)
- Agent `enzyme-jl` · Depends: B2, B6 · Size M
- Do: `emit_error` (`src/jlrt.jl:1292`) picks the device path with
  `occursin("ptx"|"amdgcn", triple)` and then calls GPUCompiler's legacy
  `gpu_report_exception*`. Key it on the job's target instead (anything that is not
  `NativeCompilerTarget`, or at least add `spir`/`spirv`), use GPUCompiler's
  `emit_exception!` / throw-site protocol where the back end opts in (#4154), and replace
  `ptrtoint!` on globals with an address-space-safe cast (#3405 part 3; SPIR-V and AMDGPU
  data layouts put globals in address space 1). Read #3405, #4154, #3658 and #4141 first so
  the change does not collide with them.
- Scope after B6 (I5): `bounds` already passes on oneAPI and #4154 does not reproduce there.
  What remains is the "no derivative" path: a kernel using an undifferentiable function must
  report `EnzymeNoDerivativeError` naming the function, not `cannot relocate ejl_jl_nothing`.
- Check: B6 probe `bounds` compiles and passes on oneAPI, forward and reverse; the MWE of
  #4154 passes on pinwheel with AMDGPU 2.13.1; `Pkg.test(; test_args=["errors"])` and the
  `core` tests pass on 1.13 and 1.10.
- [ ]

### J2. SPIR-V cases in the compiler (P9, scope set by B6)
- Agent `enzyme-jl` · Depends: J1, E5 · Size S–M
- Do: only what the matrix still shows failing with the E-stack libEnzyme: a SPIR-V branch in
  `mark_gpu_intrinsics!` if E5 landed Julia-side; `process_module` for `SPIRVCompilerTarget`
  if tapes or globals need it (`src/compiler.jl:6839`); `enzyme_inactive` on
  `@__spirv_BuiltIn*` in `annotate!` as a fallback for Enzyme_jll without P2. Bump the
  `Enzyme_jll` compat once a release contains P1–P5.
- Check: all B6 probes pass on oneAPI with the E-stack libEnzyme; with the packaged
  Enzyme_jll 0.0.312 the suite degrades to the documented subset, not to crashes. If nothing
  is left to do, mark `[-]` and drop P9.
- [ ]

### J5. Loop caches without device allocation (I3; upstream: Enzyme#4154, Enzyme.jl#4255, KA#1015)
- Agent `enzyme-jl` · Depends: B6 · Size M
- Not ours to implement: the open stack replaces `malloc` with a preallocated tape. KA#1015
  enables it for `POCLBackend` only (`preallocated_tape(::Backend) = false`, with a method for
  `POCLBackend`). Decided 2026-12-15 (user): we add `oneAPIBackend` support. The earlier idea
  (map `malloc` to the device allocator, then O3/O4) is on hold.

#### J5.1 Run the upstream stack on PoCL
- Do: worktrees of the three PR heads; libEnzyme from #4154 with `deps/build_local.jl`;
  KA#1015's own tests on `CPU()`.
- Check: its loop cells pass locally as the PR claims; versions and SHAs in `STATE.md`.
- [x] 2026-12-15: 5/5 Float32 and Float64 on PoCL, Julia 1.13 (`STATE.md`, J5).

#### J5.2 Same on oneAPI
- Do: find what restricts KA#1015's rule to `POCLBackend` and what `oneAPIBackend` would
  need (tape buffer as a `oneArray`, size functions on the host). Try it locally with a
  `dynloop` variant whose trip count comes from an argument, and with the original probe.
- Check: result per variant in `STATE.md`; a list of what a PR against KA or oneAPI.jl would
  contain. Nothing pushed.
- [x] 2026-12-15: with the trait enabled the caches live in AS 0 (private on SPIR-V) and read
  back as zero (`ISSUE.md` I3). Fixed locally, see J5.3.

#### J5.3 Address-space change on top of the three PR heads
- Do: buffer and caches in the data layout's globals address space (Enzyme#4154),
  `TapeBuffer{AS}` (Enzyme.jl#4255), opt-in hook and device pointer (KA#1015).
- Check: oneAPI prealloc testsuite 5/5 both types; PoCL unchanged; lit unchanged.
- [x] 2026-12-15: local branches `oneapi-addrspace` (`ea2db2d83`, `11e62aa7`, `6525354c`);
  results in `STATE.md`, J5.2.

#### J5.4 Hand the change to the PR author
- Do: the three PRs are Valentin's. Decide with the user: commits pushed to those PR branches,
  or branches/patches offered to the author. Nothing pushed before that.
- [~] 2026-12-15 (user): separate branches. Pushed `oneapi-addrspace` to EnzymeAD/Enzyme
  (`ea2db2d83`), EnzymeAD/Enzyme.jl (`11e62aa7`) and JuliaGPU/KernelAbstractions.jl (`6525354c`).
  No PR opened; the user points the author to them.

- [ ] J5 (all subtasks)

### J3. `test/oneapi.jl` and Buildkite (P13, part 1)
- Agent `enzyme-jl` · Depends: J2, O2 · Size M
- Do: `test/oneapi.jl` mirroring `test/amdgpu.jl` (mul, exp, cos kernels with
  `autodiff_deferred`), the `tape_type` parent-job test from `test/metal.jl`, the "Reverse
  Kernel" and "DDense" tests from `test/cuda.jl`, and GPUArrays linalg rules where oneMKL
  supports them. `Float32` everywhere, `Float64` behind the device capability.
  `delete!(testsuite, "oneapi")` in `test/runtests.jl`. Buildkite step copied from the CUDA
  one with `queue: "oneapi"` and `Pkg.add("oneAPI")`. CHANGELOG entry.
- Check: recipe "Enzyme.jl GPU job" passes on headroom for Julia 1.10, 1.11, 1.12, 1.13;
  `Pkg.test()` without arguments does not try to load oneAPI.
- [ ]

### J4. One KA suite for every GPU test file (P13, part 2)
- Agent `enzyme-jl` · Depends: J3 · Size S
- Do: `test/cuda.jl`, `test/amdgpu.jl`, `test/metal.jl`, `test/oneapi.jl` each
  `include(joinpath(pkgdir(KernelAbstractions), "test", "extensions", "enzyme.jl"))` and call
  `enzyme_testsuite(Backend, ArrayT, supports_reverse, T)`. Add KernelAbstractions to the GPU
  jobs' `Pkg.add`. Update `test/integration/KernelAbstractions` (still pinned to KA 0.9).
- Check: X2 passes.
- [ ]

---

## Stream K: KernelAbstractions (clone `wt/KernelAbstractions.jl`)

### K1. oneAPI job in KA's Buildkite (P7 = #986)
- Agent `ka` · Depends: O1 · Size S
- Do: run the commands of the `oneapi_enzyme` step of #986 locally against the O1 branch.
- Check: exit status 0 on Julia 1.10 and 1.13 on headroom.
- [x] 2026-12-14: rebased onto KA `main` locally (`wt/KernelAbstractions.jl`, `enzyme-ci-oneapi` @ `a35efd48`); `scripts/ka-ci-step.sh` exits 0 with 10/10 on Julia 1.13.4 and 1.10.12 against oneAPI.jl `main`
- [x] 2026-12-14: #986 rebased by its author (`f4750bb4`); pushed the `ci/pr-` condition on top as `18ebd164`. Remaining: mark ready / merge (maintainers)

---

## Stream X: cross-backend validation

### X1. Current KA suite on AMDGPU and oneAPI
- Agent `xval` · Depends: O1 · Size S
- Do: same Enzyme.jl and KA commits; `enzyme_testsuite(ROCBackend, ROCArray, true, T)` over
  `ssh pinwheel` (own depot under `/tmp/mschanen` on pinwheel), and the oneAPI run from O1.
- Check: table back end × mode × type in `STATE.md`; AMDGPU results are the reference for
  what "like AMDGPU" means in A1.
- [ ]

### X2. Final matrix
- Agent `xval` · Depends: J3 · Size M
- Do: KA's suite and the B6 probes plus `test/oneapi.jl` / `test/amdgpu.jl` on headroom and pinwheel with
  the full local stack, Julia 1.10 and 1.13. CUDA: read the Buildkite results of the opened
  PRs.
- Check: acceptance criteria A1–A5 of `PLAN.md` each marked met or not, with the log path.
- [ ]

---

## Review and publishing gates

### R0. Go-ahead for outward actions
- Owner: you. Needed before any fork, push, PR or upstream comment. Decisions D1–D6 in `PLAN.md` §8.
- [ ]

### R1–R13. One gate per PR (P1…P13; no P12)
- Agent `reviewer` · Depends: the PR's tasks
- Do: independent review of `git diff <base>...<branch>` against the task's check; re-run the
  check from a fresh depot; format check (Runic or clang-format); PR description drafted in
  `prs/P<n>.md` with what was tested where, and what was not.
- Check: reviewer reports no correctness finding left open; description file exists; you
  approved the push.
- [ ] R1 [ ] R2 [ ] R3 [ ] R4 [ ] R5 [ ] R6 [ ] R7 [ ] R8 [ ] R9 [ ] R10 [ ] R11 [ ] R13

---

## Follow-ups (opened by a condition, not scheduled)

| # | Trigger | Task |
|---|---|---|
| F1 | B6 reproduces the `selectExtractVal` crash or the `spirv-val` failure from Enzyme.jl#3405 | Reduce to an `.ll` reproducer, report against the SPIR-V back end, add a flattening workaround in GPUCompiler |
| F2 | B6 `gather` is wrong even with E1 | Check GPUCompiler `lower_atomics!` on Enzyme-emitted `atomicrmw fadd`, Float64 on devices with emulated FP64 |
| F3 | B5 or any GPU check is flaky | Repeat 5×, separate driver flakiness (memory notes of `~/git/oneAPI.jl`) from real failures before reporting |
| F4 | P1–P5 merged | Ask for an Enzyme release and Enzyme_jll bump; then remove version gates in J2 |
| F5 | O2 merged | Host-side parity with `EnzymeCUDAExt`: `ZePtr` type tree, host/device `unsafe_copyto!` rules, the "memory copies" tests of `test/cuda.jl` |
| F6 | P6 merged | OpenCL.jl#621 (same extension for `OpenCLBackend`): re-test with the E-stack, the reported `SimpleGVN` assertion may be fixed by E2 |
| F7 | A1–A3 met | Docs: GPU section of Enzyme.jl and oneAPI.jl `NEWS.md`; KA issue #492 can be closed for oneAPI |
| F8 | Julia 1.14 becomes required in Enzyme.jl CI | Add 1.14 to B2/J3 runs |
