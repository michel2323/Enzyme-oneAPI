# J5: variant of the `dynloop` probe (probes/ka_probes.jl) whose trip count is a kernel
# argument instead of array contents, so that a preallocated tape (KA#1015) can be sized on
# the host before the launch.
#
#   julia --project=<env> ka_dynloop_arg.jl <Float32|Float64> <cpu|gpu> [n...]
#
# s <- s^2/2 + 1/2 iterated n times; ds_{k+1}/ds_k = s_k, so the tape holds every s_k.
# The last line of output is `RESULT: <pass|wrong result|error> ...`.
using Test, KernelAbstractions, Enzyme, oneAPI

const N = 256

# PREALLOC_ONEAPI=1 enables the preallocated tape for oneAPIBackend from here (see
# ka_prealloc_suite.jl).
if get(ENV, "PREALLOC_ONEAPI", "0") == "1"
    let ext = Base.get_extension(KernelAbstractions, :EnzymeExt)
        @eval ext preallocated_tape(::$oneAPIBackend) = isdefined(EnzymeCore, :set_preallocated_tape)
    end
end

@kernel function dynloop_arg_k!(A, n)
    I = @index(Global, Linear)
    @inbounds begin
        s = A[I]
        for _ in 1:n
            s = s * s / 2 + one(s) / 2
        end
        A[I] = s
    end
end
function dynloop_arg_caller(A, n, backend)
    dynloop_arg_k!(backend)(A, n, ndrange = size(A))
    KernelAbstractions.synchronize(backend)
    return
end

function reference(a, n)
    s = Float64(a); d = 1.0
    for _ in 1:n
        d *= s; s = s * s / 2 + 0.5
    end
    return d
end

function run(T, backend, ArrayT, n)
    a = T.(range(0.1, 0.9; length = N))
    A = ArrayT(copy(a)); dA = ArrayT(ones(T, N))
    Enzyme.autodiff(Reverse, dynloop_arg_caller, Duplicated(A, dA), Const(n), Const(backend))
    KernelAbstractions.synchronize(backend)
    got = Float64.(Array(dA)); want = reference.(a, n)
    rtol = T === Float32 ? 1.0e-4 : 1.0e-10
    ok = all(isapprox.(got, want; rtol, atol = rtol))
    if ok
        println("ok n=$n")
    else
        bad = findfirst(.!isapprox.(got, want; rtol, atol = rtol))
        println("MISMATCH n=$n: first bad index $bad got $(got[bad]) want $(want[bad])")
    end
    return ok
end

function main(args)
    T = getfield(Base, Symbol(args[1]))
    backend, ArrayT = args[2] == "cpu" ? (CPU(), Array) : args[2] == "gpu" ? (oneAPIBackend(), oneArray) :
        error("target $(args[2])")
    ns = length(args) >= 3 ? parse.(Int, args[3:end]) : [0, 1, 17]
    # DUMP_IR=1 prints the IR that Enzyme sees and produces (see ka_dump_ir.jl)
    get(ENV, "DUMP_IR", "0") == "1" && Enzyme.API.printall!(true)
    @info "dynloop_arg" T backend ns VERSION Enzyme = pkgversion(Enzyme) KernelAbstractions = pkgversion(KernelAbstractions) oneAPI = pkgversion(oneAPI)
    results = Bool[]
    for n in ns
        try
            push!(results, run(T, backend, ArrayT, n))
        catch e
            showerror(stdout, e, catch_backtrace()); println()
            s = first(split(strip(sprint(showerror, e)), '\n'))
            println("RESULT: error n=$n: ", first(s, 300))
            exit(1)
        end
    end
    println("RESULT: ", all(results) ? "pass" : "wrong result", " (n = $(join(ns, ", ")))")
end

main(ARGS)
