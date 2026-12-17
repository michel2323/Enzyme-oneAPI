# E6: EnzymeAD/Enzyme#4243, branch `spirv-shadow-zero` ← `spirv-barrier` (draft, stacked on #4178)

Title: Zero the shadow of shared memory in the split reverse pass

---

Stacked on #4178; only the last two commits belong to this PR.

Shared (work-group) memory starts undefined in every kernel launch. Enzyme creates its shadow without an initializer and zeroes it on entry to the derivative, but only in `ReverseModeCombined`. KernelAbstractions uses split mode and launches the augmented forward pass and the reverse pass as two kernels. The reverse kernel then accumulates into whatever the shared memory held before.

On PoCL that is the primal buffer the forward kernel left there, so the reverse-mode result of a kernel with `@localmem` is wrong in every launch. On an Intel GPU the memory happens to be zero.

## Changes

- The zeroing block in `CreatePrimalAndGradient` also runs for `ReverseModeGradient`, in the same way as in combined mode: work-item (0, 0, 0) stores zero to the reachable shadows, then all work-items pass a barrier. Only on NVPTX, AMDGPU and SPIR-V. Metal is left out, because the block is `llvm_unreachable` for it.
- Only the top-level derivative zeroes. `ReverseCacheKey` gets a `topLevel` field: true for `__enzyme_autodiff`, `__enzyme_reverse` and requests through the C API (signature unchanged), false for derivatives requested from `AdjointGenerator` and `GetOrCreateShadowFunction`. The derivative of a call inside the kernel no longer zeroes what its caller has accumulated. This also applies to combined mode, where a call that becomes a combined sub-derivative zeroes on `main` today. On targets without GPU shared memory the flag is cleared.
- SPIR and SPIR-V were not covered in either mode: `isGPUArch` excludes them, so the shadow of address space 3 memory got a zero initializer, which work-group memory cannot have. New `isSPIRVArch` and `hasGPUSharedMemory`, used at the shadow creation in `invertPointerM` and in the zeroing block. `isGPUArch` itself is unchanged.
- For SPIR-V, work-item 0 is found with `__spirv_BuiltInLocalInvocationId` and the barrier is `__spirv_ControlBarrier(Workgroup, Workgroup, SequentiallyConsistent | WorkgroupMemory)`.

## Tests

- New `ReverseMode/sharedmem-split.ll` (NVPTX, split mode) and `ReverseMode/spirv-sharedmem-split.ll` (SPIR-V, combined and split mode). Both fail on #4178 and pass here.
- New `ReverseMode/sharedmem-subcall.ll` (NVPTX): a kernel that calls a helper touching the shared buffer, in combined and in split mode. The helper's derivative does not zero; the same helper requested at top level does. It fails without the second commit.
- `spirv-barrier.ll` from #4178: one `CHECK-NOT` is narrowed to the primal barrier, because the reverse function now starts with the zeroing barrier.
- Lit on LLVM 15 and 16 (`check-typeanalysis`, `check-activityanalysis`, `check-enzyme-bench`): one failure, `ReverseMode/blas_diffuse.ll`, as on #4178 and other current PRs.
- The `@localmem` kernel from #4178 with KernelAbstractions, Julia 1.13, 50 reverse-mode launches each, number of wrong results:

| | Float32 | Float64 |
|---|---|---|
| PoCL, #4178 | 50 | not run |
| PoCL, this PR | 0 | 0 |
| Intel Max 1100 (oneAPI.jl), this PR | 0 | 0 |

## Open points

- The barrier at the start of the reverse function is inside KernelAbstractions' `if __validindex(ctx)`, like the kernel's own barrier. A work-group that is only partly inside the `ndrange` is not tested.
- Top level means requested from outside Enzyme. A derivative that is nested at run time, such as a deferred thunk called inside a kernel body, still zeroes at its entry.
- #3819 rewrites the same block for combined mode. This PR changes its condition and adds the SPIR-V branches, and will need a rebase after it.
