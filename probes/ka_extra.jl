# Follow-up checks for B6 on the GPU: (a) bounds checks really exist and what an
# out-of-bounds access does in the derivative; (b) the tape probe without `exp`.
using KernelAbstractions, Enzyme, oneAPI, Test
import oneAPI: GPUCompiler
T = ARGS[1] == "Float32" ? Float32 : Float64
b = oneAPIBackend()

@kernel function bounds_k!(A)
    I = @index(Global, Linear)
    A[I] *= A[I]
end
oob_caller(A, n, b) = (bounds_k!(b)(A, ndrange = n); KernelAbstractions.synchronize(b); nothing)

function tryrun(name, f)
    r = try
        f(); "no error"
    catch e
        "$(typeof(e)): " * first(split(sprint(showerror, e), '\n'))[1:min(end, 200)]
    end
    println(rpad(name, 28), r)
end

A = oneArray(ones(T, 64))
tryrun("primal OOB (n=65)", () -> oob_caller(A, 65, b))
for mode in (Forward, Reverse)
    A = oneArray(ones(T, 64)); dA = oneArray(ones(T, 64))
    tryrun("$mode OOB (n=65)", () -> Enzyme.autodiff(mode, oob_caller, Duplicated(A, dA), Const(65), Const(b)))
end
# GPU still usable afterwards?
tryrun("after: in-bounds Reverse", () -> begin
    A = oneArray(ones(T, 64)); dA = oneArray(ones(T, 64))
    Enzyme.autodiff(Reverse, oob_caller, Duplicated(A, dA), Const(64), Const(b))
    @assert all(Array(dA) .== 2)
end)

# tape without exp: x[1] = y[1]^3 (no math built-ins)
function cube_store!(x, y)
    x[1] = y[1] * y[1] * y[1]
    return nothing
end
const tmode = ReverseSplitModified(ReverseSplitWithPrimal, Val((true, true, true)))
function c_aug!(tape, x, dx, y, dy, ::Val{TT}) where {TT}
    fwd, _ = autodiff_deferred_thunk(tmode, TT, Const{typeof(cube_store!)}, Const{Nothing}, Duplicated{typeof(x)}, Duplicated{typeof(y)})
    tape[1] = fwd(Const(cube_store!), Duplicated(x, dx), Duplicated(y, dy))[1]
    return nothing
end
function c_rev!(tape, x, dx, y, dy, ::Val{TT}) where {TT}
    _, rev = autodiff_deferred_thunk(tmode, TT, Const{typeof(cube_store!)}, Const{Nothing}, Duplicated{typeof(x)}, Duplicated{typeof(y)})
    rev(Const(cube_store!), Duplicated(x, dx), Duplicated(y, dy), tape[1])
    return nothing
end
tryrun("tape (y^3, no exp)", () -> begin
    x = oneArray(zeros(T, 1)); dx = oneArray(ones(T, 1)); y = oneArray(T[0.7]); dy = oneArray(zeros(T, 1))
    mi = GPUCompiler.methodinstance(typeof(() -> return), Tuple{})
    job = GPUCompiler.CompilerJob(mi, oneAPI.compiler_config(oneAPI.device()))
    DV = typeof(kernel_convert(x))
    TT = Enzyme.tape_type(job, tmode, Const{typeof(cube_store!)}, Const{Nothing}, Duplicated{DV}, Duplicated{DV})
    println("  tape type ", TT)
    tape = oneArray{TT}(undef, 1)
    @oneapi c_aug!(tape, x, dx, y, dy, Val(TT)); oneAPI.synchronize()
    @oneapi c_rev!(tape, x, dx, y, dy, Val(TT)); oneAPI.synchronize()
    println("  x=", Array(x)[1], " (want ", T(0.7)^3, ") dy=", Array(dy)[1], " (want ", 3 * T(0.7)^2, ")")
end)
