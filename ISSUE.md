# Issues

Problems found along the way that are not (yet) a planned change: things observed but not
confirmed, defects outside the current task, and oddities of the toolchain. Planned work lives
in `TASK.md`; what was measured lives in `STATE.md`. An issue links to both.

Add an entry when something comes up that could be forgotten otherwise. Keep the entry short:
what was seen, how sure we are, what would settle it, which task owns it.

Status: **open** (not understood or not fixed) · **confirmed** (reproduced, cause known, fix
planned) · **fixed** (check passed, say where) · **dropped** (with the reason).
Confidence: *observed* (seen in a run or in emitted IR) · *read* (from source code only) ·
*guess*.

| # | Issue | Status | Confidence | Task |
|---|---|---|---|---|
| I1 | Shadow of work-group memory is not zeroed in split mode | fixed locally (`7597bafa6`) | observed (PoCL) | E6.4 |
| I2 | SPIR-V barrier is not mirrored in the reverse kernel | fixed locally (oneAPI), not upstream | observed | E4 (no upstream PR) |
| I3 | Enzyme's cache `malloc` has no SPIR-V counterpart | confirmed | observed | J5 (upstream: Enzyme#4154, Enzyme.jl#4255, KA#1015) |
| I4 | No derivative for OpenCL math built-ins | confirmed | observed | E5 (upstream: Enzyme#3954) |
| I5 | A missing derivative on the device shows up as an internal compiler error | open | observed | J1 (upstream: Enzyme.jl#3405) |
| I6 | Host `autodiff` over an `@oneapi` launch has no rules | confirmed | observed | O2 |
| I7 | The SPIR-V patch (E1, E3) changes no probe result | open | observed | E0, E1, E3 |
| I8 | Three `gcpres*` lit tests fail on pristine Enzyme with `LLVM_full_jll` | open | observed | none |
| I9 | Enzyme.jl `advanced` segfaults on Julia 1.13 on pristine `main` | open | observed | none |
| I10 | `@localmem` reverse is deterministically wrong on PoCL, with and without the barrier fix | fixed locally with I1 | observed | E6.4 |

---

## I1. Shadow of work-group memory is not zeroed in split mode

- **Found:** 2026-12-14, while reading Enzyme's source for I2.
- **What:** Enzyme zeroes the shadow of work-group (shared) memory only in
  `ReverseModeCombined` (`EnzymeLogic.cpp`, about line 4787). KernelAbstractions differentiates
  in split mode: augmented forward and reverse are two separate kernels. So the zeroing is never
  emitted there, and `@local_memory_shadow` starts with whatever the device left in it when the
  reverse kernel begins. The reverse kernel accumulates into that buffer (`atomicrmw fadd`), so
  stale contents would be added to the derivative.
- **Affects:** every GPU back end in split mode, not only SPIR-V. The zeroing that the WIP
  patch adds for SPIR-V (E3) sits in the same combined-mode code and is not reached from KA
  either.
- **Not shown:** that it produces wrong values. The wrong `localmem` results seen so far are a
  missing term (explained by I2), not garbage. Drivers often hand out zeroed work-group memory,
  which would hide this.
- **To settle:** (1) fix I2 first so the race does not mask it; (2) confirm from the IR of both
  kernels that no store of zero to the shadow exists; (3) a probe that makes stale contents
  visible, e.g. a kernel that writes only part of the buffer, launched after a kernel that fills
  work-group memory with non-zero values; (4) the same probe on AMDGPU (pinwheel) to see
  whether it is a general Enzyme issue.
- **Where a fix would go:** Enzyme (zero the shadow at the start of the reverse kernel in
  split mode, followed by a barrier), or KA's Enzyme extension. Undecided.
- **Upstream:** Enzyme#3819 (open) rewrites the combined-mode zeroing for NVPTX and AMDGCN; it
  does not mention split mode. Any fix here has to be written against that PR's code.

- **2026-12-15, E6.1/E6.2 (subagent, not re-run):** confirmed. The shadow global is created with
  an undef initializer (`GradientUtils.cpp` ~6319, "TODO this needs initialization by entry");
  the only zeroing is under `key.mode == ReverseModeCombined` (`EnzymeLogic.cpp` ~4779). KA
  requests `ReverseSplitWithPrimal`, i.e. `ReverseModePrimal` + `ReverseModeGradient`. In the IR
  the reverse kernel adds into the shadow, hits the barrier, reads the slot and only then
  stores zero to it. **Observed on PoCL:** with a zero seed (`dY = 0`, so `dX` must be 0) the
  first work-group returns `2x·s` with `s` equal to the primal buffer `x²` that the *augmented
  forward kernel's last work-group* left in work-group memory; later work-groups are clean
  because each slot is reset after it is read. Wrong in every run, 1, 2 and 4 work-groups.
  **Not observed on the Max 1100:** exact zeros, 5/5, so that driver clears or relocates the
  memory between kernels. Probe `probes/ka_localmem_stale.jl`, logs
  `/tmp/mschanen/enzyme-oneapi/logs/e6/`. Not run: Float64, AMDGPU/CUDA (E6.3).
- **Fix (not written):** extend the zeroing in `CreatePrimalAndGradient` to
  `ReverseModeGradient`. Caveats: the barrier after the zeroing sits in a per-work-item body
  that KA calls under `__validindex`; Enzyme#3819 rewrites the same block.
- **Fix (2026-12-15, local, not pushed):** commit `7597bafa6`, branch `spirv-shadow-zero`
  (`wt/Enzyme-zeroing`), on top of the barrier commit. PoCL `localmem` reverse: 0/50 wrong in
  Float32 and Float64 (`STATE.md`, E6.4). PR waits for the user's go-ahead.

## I2. SPIR-V barrier is not mirrored in the reverse kernel

- **Found:** 2026-12-14, from the IR of the `localmem` probe (`STATE.md`, "Root causes").
- **What:** the primal calls `_Z22__spirv_ControlBarrierjjj(2, 2, 784)` between writing and
  reading the `@localmem` buffer. In the reverse kernel the mirrored block is empty, so one
  work item reads its shadow slot while its partner may not have written it yet. Enzyme
  re-emits barriers in reverse only for the `nvvm_barrier*`, `nvvm_membar*` and
  `amdgcn_s_barrier` intrinsics (`AdjointGenerator.h`, about line 4845).
- **Effect:** `@localmem` + `@synchronize` kernels return a wrong reverse-mode derivative,
  intermittently (wrong in 5 of 8 Float32 runs and 1 of 8 Float64 runs across the patched and
  upstream builds). Same on PoCL (`CPU()` in KA 0.10).
- **Upstream:** KA#1012 (open) lists "`@localmem`, reverse: wrong adjoint" on PoCL as a new,
  silent, unexplained failure. No PR in any state touches barrier mirroring for SPIR-V
  (searched 2026-12-15).
- **Fix:** E4. 2026-12-15, local build with the fix, 50 reverse launches per type in one
  process on the Max 1100: 0/50 wrong (Float32), 0/50 (Float64); upstream build, same test:
  13/50 and 3/50. PoCL is not fixed by it (I10).

## I3. Enzyme's cache `malloc` has no SPIR-V counterpart

- **Found:** 2026-12-14, from the IR of the `dynloop` probe.
- **What:** for a loop whose trip count depends on data, the augmented forward kernel
  allocates its cache with `malloc` (`!enzyme_cache_alloc`). GPUCompiler knows `malloc` as an
  intrinsic for PTX only; for SPIR-V nothing resolves it and the kernel is rejected
  ("unsupported call to the Julia runtime (call to malloc)"). Enzyme.jl maps only
  `gpu_malloc` → `malloc` before Enzyme runs (`src/compiler/validation.jl:1053`), not back.
- **Upstream (2026-12-15):** being solved differently, without device allocation: Enzyme#4154
  (preallocated tape), Enzyme.jl#4255 (`set_preallocated_tape`), KA#1015 (uses it for
  `POCLBackend`). The device-heap approach (KA#991) was closed in its favour. A trip count
  taken from array contents, as in the `dynloop` probe, is reported as
  `EnzymePreallocatedTapeError` there, by design.
- **Fix:** not ours to write. J5 tests that stack on oneAPI and enables the KA rule for
  `oneAPIBackend`. The mapping of `malloc` to a device allocator and O3/O4 are on hold.
- **Open:** how AMDGPU resolves the same `malloc` (to be read in X1).
- **J5 result (2026-12-15, observed):** with the stack and the KA rule enabled for
  `oneAPIBackend`, kernels compile and run but loop caches read back as zero (`STATE.md`, J5).
  The tape buffer and every cache pointer are AS 0, which is private memory on SPIR-V.
  Needed upstream, in order: Enzyme#4154 gives the buffer parameter, the
  `__enzyme_tape_alloc` placeholder and the cache pointer types the target's global or generic
  address space (e.g. `DataLayout::getDefaultGlobalsAddressSpace()`, which is 1 for
  GPUCompiler's SPIR-V layout `...-G1`, or 4 = generic); Enzyme.jl#4255 takes the pointer type
  of `TapeBuffer` and of the thunk's last `ccall` argument (`compiler.jl`, `LLVMPtr{UInt8, 0}`)
  from the derivative instead of fixing AS 0; KA#1015 passes the device array's own pointer
  (AS 1 for `oneArray`) instead of `reinterpret(LLVMPtr{UInt8, 0}, addr)`, and makes the
  backend trait extendable (it is internal to `EnzymeExt` today).
- **Fix (2026-12-15, local, not pushed):** one commit on top of each PR head (branches
  `oneapi-addrspace`); the oneAPI prealloc testsuite goes from 3/5 to 5/5 in Float32 and
  Float64 (`STATE.md`, J5.2). Open: how it reaches the author (`TASK.md` J5.4); stack
  allocations moved to the heap are not covered.

## I4. No derivative for OpenCL math built-ins

- **Found:** B6 (2026-12-14). Known upstream as Enzyme.jl#4132.
- **What:** `sin`, `cos`, `exp`, `sqrt`, `log`, and `^` with a float exponent fail to compile
  in forward and reverse mode, each on its own. SPIRVIntrinsics lowers them to Itanium-mangled
  OpenCL built-ins (`_Z3sinf`, …) that Enzyme has no derivative for. `x^3` passes. Same on PoCL.
- **Upstream:** Enzyme#3954 (open, in review) adds exactly these names in `PreserveNVVM.cpp`.
- **Fix:** not ours to write. E5 tests #3954 against the `math` probe on oneAPI.

## I5. A missing derivative on the device shows up as an internal compiler error

- **Found:** B6, `math` probe.
- **What:** forward mode reports `InvalidIRError … unsupported allocation of an object with
  references (EnzymeNoDerivativeError)` plus `jl_throw`; reverse mode reports `Enzyme internal
  error: cannot relocate ejl_jl_nothing` (`relocate_julia_value_globals!`,
  `src/compiler.jl:1470`). Neither tells the user which function lacks a derivative.
- **Note:** the out-of-bounds path works (`bounds` probe passes), so Enzyme.jl#4154 does not
  reproduce on this release. J1's scope is this "no derivative" path.

## I6. Host `autodiff` over an `@oneapi` launch has no rules

- **Found:** B6, `launch` probe.
- **What:** Enzyme differentiates through `oneAPI.zefunction` and the compiler cache. Forward:
  `EnzymeRuntimeActivityError`; reverse: `EnzymeInternalError … Illegal replace ficticious phi`.
- **Fix:** O2 (port the launch rules from AMDGPU's extension).

## I7. The SPIR-V patch (E1, E3) changes no probe result

- **Found:** 2026-12-14, probes against patched and upstream libEnzyme.
- **What:** `patches/enzyme-spirv-wip.patch` is lit-clean and its two tests pass, but every
  probe gives the same result with and without it. Reasons: Enzyme.jl already requests atomic
  accumulation for every non-native target; `realloc` never appears; the zeroing is not reached
  in split mode (I1).
- **Consequence:** the checks of E1 and E3 that refer to probes cannot pass as written (now
  reworded in `TASK.md`). The PRs for those parts need lit tests, or a clang/opt-path example,
  as their evidence, and a decision whether they go up before a change with a visible effect.

## I8. Three `gcpres*` lit tests fail on pristine Enzyme with `LLVM_full_jll`

- **Found:** B4.
- **What:** `ReverseMode/gcpres.ll`, `gcpres-multiend.ll`, `gcpres-multiend-loop.ll` hit an
  assertion in `handleKnownCallDerivatives` (`CallDerivatives.cpp:2830`) on LLVM 15 and 16.
  They pass in upstream CI (apt LLVM). Cause not established; probably an assertions-enabled
  LLVM build.
- **Handling:** treated as the baseline of this toolchain. Any other lit failure is a finding.
- **2026-12-15:** on upstream `aeded78cf` these three pass; instead `ReverseMode/blas/trsm_r.ll`
  fails (value-name mismatch in a `CHECK`), on pristine upstream too. Upstream CI for that
  commit had not finished when checked.

## I9. Enzyme.jl `advanced` segfaults on Julia 1.13 on pristine `main`

- **Found:** B2, upstream `652d8bc6`, packaged Enzyme_jll 0.0.315.
- **What:** `test/advanced.jl:680` ("Broadcast noalias", reverse `autodiff` of
  `bc1_loss_function`) segfaults; reproduced standalone. Julia 1.10 is green.
- **Open:** not compared with upstream CI (its run for that commit was pending) and not
  reported. Unrelated to SPIR-V.

## I10. `@localmem` reverse is deterministically wrong on PoCL, with and without the barrier fix

- **Found:** 2026-12-15, E4.4 (`probes/ka_repeat.jl`, 50 launches in one process, Float32, `CPU()`).
- **What:** 50 of 50 wrong on the upstream build and 50 of 50 with the barrier fix. The value at
  index 1 is the same in every run of a build (2.128 upstream, 2.875 with the fix, expected
  1.305), so this is not the race of I2: the result is too large, not missing a term.
- **Guess:** I1. PoCL may reuse one block of work-group memory for successive work-groups, so a
  shadow that is never zeroed carries the previous work-group's adjoints over. Not checked.
  KA#1012 reports the same cell as "wrong adjoint" on PoCL.
- **Settled 2026-12-15:** it is I1, with a different mechanism than guessed: the stale data is
  the forward kernel's primal buffer, not adjoints of earlier work-groups (a single work-group
  launch fails too). The two constants are reproduced by arithmetic: 2.875 = correct value +
  2·x·stale with the barrier fix; 2.128 on upstream, where the partner's term is also missing.
