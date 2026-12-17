With the first commit the derivative of a call inside the kernel zeroes too, and wipes what its caller has already accumulated.

Combined mode on `main` has the same problem when a call becomes a combined sub-derivative, so I fixed both here. The second commit adds a `topLevel` field to `ReverseCacheKey`:

1. It is true for `__enzyme_autodiff`, `__enzyme_reverse` and requests through the C API.
2. It is false for derivatives requested from `AdjointGenerator` and `GetOrCreateShadowFunction`.
3. The shadow is only zeroed when it is true. On targets without GPU shared memory the flag is cleared, so nothing changes there.

The new test `sharedmem-subcall.ll` has a kernel that calls a helper touching the shared buffer, in combined and in split mode. It fails without the second commit.

