# which math op in the `math` probe fails: one kernel per op
# julia math_ops.jl <cpu|gpu> <Forward|Reverse> <Float32|Float64>
using KernelAbstractions, Enzyme, oneAPI
const OPS = (sin = sin, cos = cos, exp = exp, sqrt = sqrt, powc = x -> x^1.5f0, powi = x -> x^3, log = log)
@kernel function op_k!(Y, A, f)
    I = @index(Global, Linear)
    @inbounds Y[I] = f(A[I])
end
caller(Y, A, f, b) = (op_k!(b)(Y, A, f, ndrange = size(A)); KernelAbstractions.synchronize(b); nothing)
@kernel function pow_k!(Y, A, B)
    I = @index(Global, Linear)
    @inbounds Y[I] = A[I]^B[I]
end
pcaller(Y, A, B, b) = (pow_k!(b)(Y, A, B, ndrange = size(A)); KernelAbstractions.synchronize(b); nothing)
b, AT = ARGS[1] == "cpu" ? (CPU(), Array) : (oneAPIBackend(), oneArray)
mode = ARGS[2] == "Forward" ? Forward : Reverse
T = ARGS[3] == "Float32" ? Float32 : Float64
for (name, f) in pairs(OPS)
    A = AT(fill(T(0.7), 64)); Y = AT(zeros(T, 64)); dA = AT(ones(T, 64)); dY = AT(ones(T, 64))
    r = try
        Enzyme.autodiff(mode, caller, Duplicated(Y, dY), Duplicated(A, dA), Const(f), Const(b))
        "ok dA[1]=$(Array(dA)[1]) dY[1]=$(Array(dY)[1])"
    catch e
        "FAIL $(typeof(e)): " * first(split(sprint(showerror, e), '\n'))[1:min(end, 150)]
    end
    println(rpad(name, 6), r)
end
A = AT(fill(T(0.7), 64)); B = AT(fill(T(1.5), 64)); Y = AT(zeros(T, 64))
r = try
    Enzyme.autodiff(mode, pcaller, Duplicated(Y, AT(ones(T, 64))), Duplicated(A, AT(ones(T, 64))), Duplicated(B, AT(ones(T, 64))), Const(b)); "ok"
catch e
    "FAIL $(typeof(e)): " * first(split(sprint(showerror, e), '\n'))[1:min(end, 150)]
end
println("a^b   ", r)
