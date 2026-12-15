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
| I1 | Shadow of work-group memory is not zeroed in split mode | open | read | E6 |
| I2 | SPIR-V barrier is not mirrored in the reverse kernel | confirmed | observed | E4 |
| I3 | Enzyme's cache `malloc` has no SPIR-V counterpart | confirmed | observed | J5, O3, O4 |
| I4 | No derivative for OpenCL math built-ins | confirmed | observed | E5, J2 |
| I5 | A missing derivative on the device shows up as an internal compiler error | open | observed | J1 |
| I6 | Host `autodiff` over an `@oneapi` launch has no rules | confirmed | observed | O2 |
| I7 | The SPIR-V patch (E1, E3) changes no probe result | open | observed | E0, E1, E3 |
| I8 | Three `gcpres*` lit tests fail on pristine Enzyme with `LLVM_full_jll` | open | observed | none |
| I9 | Enzyme.jl `advanced` segfaults on Julia 1.13 on pristine `main` | open | observed | none |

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
- **Fix:** E4.

## I3. Enzyme's cache `malloc` has no SPIR-V counterpart

- **Found:** 2026-12-14, from the IR of the `dynloop` probe.
- **What:** for a loop whose trip count depends on data, the augmented forward kernel
  allocates its cache with `malloc` (`!enzyme_cache_alloc`). GPUCompiler knows `malloc` as an
  intrinsic for PTX only; for SPIR-V nothing resolves it and the kernel is rejected
  ("unsupported call to the Julia runtime (call to malloc)"). Enzyme.jl maps only
  `gpu_malloc` → `malloc` before Enzyme runs (`src/compiler/validation.jl:1053`), not back.
- **Fix:** Julia side: map `malloc`/`free` to the back end's allocator after Enzyme (J5), then
  see how far oneAPI.jl's 1 KiB per-work-item arena goes (O3, O4). The C++ patch does not help;
  no `realloc` appears in this kernel.
- **Open:** how AMDGPU resolves the same `malloc` (to be read in X1).

## I4. No derivative for OpenCL math built-ins

- **Found:** B6 (2026-12-14). Known upstream as Enzyme.jl#4132.
- **What:** `sin`, `cos`, `exp`, `sqrt`, `log`, and `^` with a float exponent fail to compile
  in forward and reverse mode, each on its own. SPIRVIntrinsics lowers them to Itanium-mangled
  OpenCL built-ins (`_Z3sinf`, …) that Enzyme has no derivative for. `x^3` passes. Same on PoCL.
- **Fix:** E5 or J2, depending on where the PTX/GCN precedent takes effect.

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

## I9. Enzyme.jl `advanced` segfaults on Julia 1.13 on pristine `main`

- **Found:** B2, upstream `652d8bc6`, packaged Enzyme_jll 0.0.315.
- **What:** `test/advanced.jl:680` ("Broadcast noalias", reverse `autodiff` of
  `bc1_loss_function`) segfaults; reproduced standalone. Julia 1.10 is green.
- **Open:** not compared with upstream CI (its run for that commit was pending) and not
  reported. Unrelated to SPIR-V.
