# Probe kernels for Enzyme on oneAPI (task B6). Each probe differentiates one kernel pattern
# and compares the derivative with an analytic reference computed on the host.
#
#   julia --project=<env> ka_probes.jl <probe> <Forward|Reverse> <Float32|Float64> [cpu]
#
# With `cpu` the probe runs on KernelAbstractions' `CPU()` backend with `Array`. In KA 0.10
# that is the PoCL back end, which compiles kernels to SPIR-V too, so it shares failures with
# oneAPI. With `host` the probe runs as plain Julia loops over the same per-item bodies (no
# KernelAbstractions), which checks the probe and its reference. In both, the native `@oneapi`
# probes (deferred, launch, tape) run a host analogue.
# The last line of output is `RESULT: <pass|wrong result|error|n/a> ...`.
using Test, KernelAbstractions, Enzyme, oneAPI
import oneAPI: GPUCompiler

const N = 256   # work items
const WG = 64   # work-group size where one is fixed

host(x) = Array(x)
dev(ArrayT, x) = ArrayT(x)
isgpu(ArrayT) = ArrayT !== Array

# `rtol` scaled to the element type; the references are computed in Float64
function check(name, got, want, ::Type{T}) where {T}
    got = Float64.(host(got)); want = Float64.(want)
    rtol = T === Float32 ? 1.0e-4 : 1.0e-10
    ok = all(isapprox.(got, want; rtol, atol = rtol))
    if !ok
        bad = findfirst(.!isapprox.(got, want; rtol, atol = rtol))
        err = maximum(abs.(got .- want) ./ max.(abs.(want), 1))
        println("MISMATCH $name: first bad index $bad got $(got[bad]) want $(want[bad]); max rel err $err")
    else
        println("ok $name")
    end
    return ok
end

sync(backend) = KernelAbstractions.synchronize(backend)
sync(::Nothing) = nothing
# host mode: run `body!(I, args...)` for every item
hostloop(body!, n, args...) = (for I in 1:n; body!(I, args...); end; nothing)

# --- 1. ka_suite ---------------------------------------------------------------------------
# Reverse runs the whole suite (reverse and forward parts); Forward only its forward part
# (`supports_reverse = false`). KA's suite takes the back end as a type.
function probe_ka_suite(backend, ArrayT, T, mode)
    backend === nothing && (println("RESULT: n/a (needs a KA backend)"); exit(0))
    include(joinpath(pkgdir(KernelAbstractions), "test", "extensions", "enzyme.jl"))
    ts = @testset "KA Enzyme suite $mode $T" begin
        Base.invokelatest(enzyme_testsuite, typeof(backend), ArrayT, mode === Reverse, T)
    end
    return true  # a failing testset throws
end

# --- 2. bounds: no @inbounds --------------------------------------------------------------
@inline bounds_body!(I, A) = (A[I] *= A[I]; nothing)
@kernel function bounds_k!(A)
    bounds_body!(@index(Global, Linear), A)
end
function bounds_caller(A, backend)
    bounds_k!(backend)(A, ndrange = size(A)); sync(backend); return
end
bounds_caller(A, ::Nothing) = hostloop(bounds_body!, length(A), A)
function probe_bounds(backend, ArrayT, T, mode)
    a = T.(1:N) ./ T(N)
    A = dev(ArrayT, copy(a)); dA = dev(ArrayT, ones(T, N))
    Enzyme.autodiff(mode, bounds_caller, Duplicated(A, dA), Const(backend)); sync(backend)
    return check("bounds dA", dA, 2 .* Float64.(a), T) & check("bounds A", A, Float64.(a) .^ 2, T)
end

# --- 3. math: sin, cos, exp, sqrt, x^y ----------------------------------------------------
@inline function math_body!(I, Y, A, B)
    @inbounds begin
        a = A[I]; b = B[I]
        Y[I] = sin(a) + cos(a) * exp(a) + sqrt(a) + a^b
    end
    return nothing
end
@kernel function math_k!(Y, A, B)
    math_body!(@index(Global, Linear), Y, A, B)
end
function math_caller(Y, A, B, backend)
    math_k!(backend)(Y, A, B, ndrange = size(A)); sync(backend); return
end
math_caller(Y, A, B, ::Nothing) = hostloop(math_body!, length(A), Y, A, B)
function probe_math(backend, ArrayT, T, mode)
    a = T.(range(0.5, 2.0; length = N)); b = T.(range(0.5, 1.5; length = N))
    A = dev(ArrayT, a); B = dev(ArrayT, b); Y = dev(ArrayT, zeros(T, N))
    ad = Float64.(a); bd = Float64.(b)
    dYda = cos.(ad) .- sin.(ad) .* exp.(ad) .+ cos.(ad) .* exp.(ad) .+ 0.5 ./ sqrt.(ad) .+ bd .* ad .^ (bd .- 1)
    dYdb = ad .^ bd .* log.(ad)
    if mode === Reverse
        dY = dev(ArrayT, ones(T, N)); dA = dev(ArrayT, zeros(T, N)); dB = dev(ArrayT, zeros(T, N))
        Enzyme.autodiff(Reverse, math_caller, Duplicated(Y, dY), Duplicated(A, dA), Duplicated(B, dB), Const(backend))
        sync(backend)
        return check("math dA", dA, dYda, T) & check("math dB", dB, dYdb, T)
    else
        dY = dev(ArrayT, zeros(T, N)); dA = dev(ArrayT, ones(T, N)); dB = dev(ArrayT, ones(T, N))
        Enzyme.autodiff(Forward, math_caller, Duplicated(Y, dY), Duplicated(A, dA), Duplicated(B, dB), Const(backend))
        sync(backend)
        y = sin.(ad) .+ cos.(ad) .* exp.(ad) .+ sqrt.(ad) .+ ad .^ bd
        return check("math dY", dY, dYda .+ dYdb, T) & check("math Y", Y, y, T)
    end
end

# --- 4. gather: every work item reads x[1] ------------------------------------------------
@inline gather_body!(I, Y, X) = (@inbounds Y[I] = X[1] * X[1]; nothing)
@kernel function gather_k!(Y, X)
    gather_body!(@index(Global, Linear), Y, X)
end
function gather_caller(Y, X, backend)
    gather_k!(backend)(Y, X, ndrange = size(Y)); sync(backend); return
end
gather_caller(Y, X, ::Nothing) = hostloop(gather_body!, length(Y), Y, X)
function probe_gather(backend, ArrayT, T, mode)
    x1 = T(1.5)
    Y = dev(ArrayT, zeros(T, N)); X = dev(ArrayT, T[x1, 0, 0, 0])
    if mode === Reverse
        dY = dev(ArrayT, ones(T, N)); dX = dev(ArrayT, zeros(T, 4))
        Enzyme.autodiff(Reverse, gather_caller, Duplicated(Y, dY), Duplicated(X, dX), Const(backend))
        sync(backend)
        # sum over N work items of 2*x1
        return check("gather dX", dX, [2 * N * Float64(x1), 0, 0, 0], T)
    else
        dY = dev(ArrayT, zeros(T, N)); dX = dev(ArrayT, T[1, 0, 0, 0])
        Enzyme.autodiff(Forward, gather_caller, Duplicated(Y, dY), Duplicated(X, dX), Const(backend))
        sync(backend)
        return check("gather dY", dY, fill(2 * Float64(x1), N), T)
    end
end

# --- 5. dynloop: data-dependent trip count ------------------------------------------------
# s <- s^2/2 + 1/2 iterated n[I] times; ds_{k+1}/ds_k = s_k, so the tape has to hold every s_k
@inline function dynloop_body!(I, A, n)
    @inbounds begin
        s = A[I]
        for _ in 1:n[I]
            s = s * s / 2 + one(s) / 2
        end
        A[I] = s
    end
    return nothing
end
@kernel function dynloop_k!(A, @Const(n))
    dynloop_body!(@index(Global, Linear), A, n)
end
function dynloop_caller(A, n, backend)
    dynloop_k!(backend)(A, n, ndrange = size(A)); sync(backend); return
end
dynloop_caller(A, n, ::Nothing) = hostloop(dynloop_body!, length(A), A, n)
function probe_dynloop(backend, ArrayT, T, mode)
    a = T.(range(0.1, 0.9; length = N)); n = Int32[1 + (i % 17) for i in 1:N]
    ref = map(a, n) do a, n
        s = Float64(a); d = 1.0
        for _ in 1:n
            d *= s; s = s * s / 2 + 0.5
        end
        d
    end
    A = dev(ArrayT, copy(a)); nd = dev(ArrayT, n); dA = dev(ArrayT, ones(T, N))
    Enzyme.autodiff(mode, dynloop_caller, Duplicated(A, dA), Const(nd), Const(backend)); sync(backend)
    return check("dynloop dA", dA, ref, T)
end

# --- 6. localmem: @localmem + @synchronize ------------------------------------------------
# y[I] = x[J]^2 * x[I] with J the mirror of I within its work group, exchanged through local memory
@kernel function localmem_k!(Y, X)
    i = @index(Local, Linear)
    I = @index(Global, Linear)
    buf = @localmem eltype(X) (WG,)
    @inbounds begin
        buf[i] = X[I] * X[I]
        @synchronize
        Y[I] = buf[WG - i + 1] * X[I]
    end
end
function localmem_caller(Y, X, backend)
    localmem_k!(backend, WG)(Y, X, ndrange = size(X)); sync(backend); return
end
# host: one work group at a time, the barrier becomes the boundary between two loops
function localmem_caller(Y, X, ::Nothing)
    buf = zeros(eltype(X), WG)
    for g in 0:(length(X) ÷ WG - 1)
        for i in 1:WG
            @inbounds buf[i] = X[g * WG + i] * X[g * WG + i]
        end
        for i in 1:WG
            @inbounds Y[g * WG + i] = buf[WG - i + 1] * X[g * WG + i]
        end
    end
    return nothing
end
function probe_localmem(backend, ArrayT, T, mode)
    x = T.(range(0.5, 1.5; length = N)); xd = Float64.(x)
    mirror(I) = (I - 1) ÷ WG * WG + (WG - (I - 1) % WG)
    J = mirror.(1:N)
    Y = dev(ArrayT, zeros(T, N)); X = dev(ArrayT, x)
    if mode === Reverse
        dY = dev(ArrayT, ones(T, N)); dX = dev(ArrayT, zeros(T, N))
        Enzyme.autodiff(Reverse, localmem_caller, Duplicated(Y, dY), Duplicated(X, dX), Const(backend)); sync(backend)
        # dX[k] = x[J(k)]^2 (from Y[k]) + 2 x[k] x[J(k)] (from Y[J(k)])
        return check("localmem dX", dX, xd[J] .^ 2 .+ 2 .* xd .* xd[J], T)
    else
        dY = dev(ArrayT, zeros(T, N)); dX = dev(ArrayT, ones(T, N))
        Enzyme.autodiff(Forward, localmem_caller, Duplicated(Y, dY), Duplicated(X, dX), Const(backend)); sync(backend)
        return check("localmem dY", dY, 2 .* xd[J] .* xd .+ xd[J] .^ 2, T) &
            check("localmem Y", Y, xd[J] .^ 2 .* xd, T)
    end
end

# --- 7. deferred: native @oneapi kernel calling autodiff_deferred -------------------------
@inline function sq_body!(A, i)
    @inbounds A[i] = A[i] * A[i]
    return nothing
end
function sq_native!(A)
    i = get_global_id()
    if i <= length(A)
        sq_body!(A, i)
    end
    return nothing
end
function grad_sq_rev!(A, dA)
    autodiff_deferred(Reverse, Const(sq_native!), Const, Duplicated(A, dA))
    return nothing
end
function grad_sq_fwd!(A, dA)
    autodiff_deferred(Forward, Const(sq_native!), Const, Duplicated(A, dA))
    return nothing
end
function probe_deferred(backend, ArrayT, T, mode)
    a = T.(1:N) ./ T(N)
    A = dev(ArrayT, copy(a)); dA = dev(ArrayT, ones(T, N))
    if isgpu(ArrayT)
        k = mode === Reverse ? grad_sq_rev! : grad_sq_fwd!
        @oneapi groups = N ÷ WG items = WG k(A, dA)
        oneAPI.synchronize()
    else  # host analogue: the same body, one work item at a time
        for i in 1:N
            autodiff_deferred(mode, Const(sq_body!), Const, Duplicated(A, dA), Const(i))
        end
    end
    return check("deferred dA", dA, 2 .* Float64.(a), T) & check("deferred A", A, Float64.(a) .^ 2, T)
end

# --- 8. launch: host-side autodiff of a function that launches @oneapi --------------------
function sq_launch_kernel!(A)
    i = get_global_id()
    @inbounds A[i] *= A[i]
    return nothing
end
function sq_launch!(A)
    @oneapi groups = length(A) ÷ WG items = WG sq_launch_kernel!(A)
    return nothing
end
function sq_loop!(A)
    for i in eachindex(A)
        @inbounds A[i] *= A[i]
    end
    return nothing
end
function probe_launch(backend, ArrayT, T, mode)
    a = T.(1:N) ./ T(N)
    A = dev(ArrayT, copy(a)); dA = dev(ArrayT, ones(T, N))
    f = isgpu(ArrayT) ? sq_launch! : sq_loop!
    Enzyme.autodiff(mode, f, Duplicated(A, dA))
    isgpu(ArrayT) && oneAPI.synchronize()
    return check("launch dA", dA, 2 .* Float64.(a), T) & check("launch A", A, Float64.(a) .^ 2, T)
end

# --- 9. tape: tape_type with a oneAPI parent job + autodiff_deferred_thunk ---------------
# (as "tape_type with a Metal parent job" in Enzyme.jl/test/metal.jl)
function exp_store!(x, y)
    x[1] = exp(y[1]) * y[1]
    return nothing
end
const exp_tape_mode = ReverseSplitModified(ReverseSplitWithPrimal, Val((true, true, true)))
function exp_aug!(tape, x, dx, y, dy, ::Val{TT}) where {TT}
    fwd, _ = autodiff_deferred_thunk(
        exp_tape_mode, TT, Const{typeof(exp_store!)}, Const{Nothing},
        Duplicated{typeof(x)}, Duplicated{typeof(y)}
    )
    tape[1] = fwd(Const(exp_store!), Duplicated(x, dx), Duplicated(y, dy))[1]
    return nothing
end
function exp_rev!(tape, x, dx, y, dy, ::Val{TT}) where {TT}
    _, rev = autodiff_deferred_thunk(
        exp_tape_mode, TT, Const{typeof(exp_store!)}, Const{Nothing},
        Duplicated{typeof(x)}, Duplicated{typeof(y)}
    )
    rev(Const(exp_store!), Duplicated(x, dx), Duplicated(y, dy), tape[1])
    return nothing
end
function probe_tape(backend, ArrayT, T, mode)
    mode === Forward && (println("RESULT: n/a (split reverse mode only)"); exit(0))
    y0 = T(0.7)
    x = dev(ArrayT, zeros(T, 1)); dx = dev(ArrayT, ones(T, 1)); y = dev(ArrayT, T[y0]); dy = dev(ArrayT, zeros(T, 1))
    if isgpu(ArrayT)
        mi = GPUCompiler.methodinstance(typeof(() -> return), Tuple{})
        job = GPUCompiler.CompilerJob(mi, oneAPI.compiler_config(oneAPI.device()))
        DV = typeof(kernel_convert(x))
        TT = Enzyme.tape_type(job, exp_tape_mode, Const{typeof(exp_store!)}, Const{Nothing}, Duplicated{DV}, Duplicated{DV})
        println("tape type: ", TT)
        tape = oneArray{TT}(undef, 1)
        @oneapi exp_aug!(tape, x, dx, y, dy, Val(TT)); oneAPI.synchronize()
        @oneapi exp_rev!(tape, x, dx, y, dy, Val(TT)); oneAPI.synchronize()
    else
        V = typeof(x)
        TT = Enzyme.tape_type(exp_tape_mode, Const{typeof(exp_store!)}, Const{Nothing}, Duplicated{V}, Duplicated{V})
        println("tape type: ", TT)
        tape = Vector{TT}(undef, 1)
        exp_aug!(tape, x, dx, y, dy, Val(TT))
        exp_rev!(tape, x, dx, y, dy, Val(TT))
    end
    yd = Float64(y0)
    return check("tape x", x, [exp(yd) * yd], T) & check("tape dy", dy, [exp(yd) * (1 + yd)], T)
end

# --- driver --------------------------------------------------------------------------------
const PROBES = Dict(
    "ka_suite" => probe_ka_suite, "bounds" => probe_bounds, "math" => probe_math,
    "gather" => probe_gather, "dynloop" => probe_dynloop, "localmem" => probe_localmem,
    "deferred" => probe_deferred, "launch" => probe_launch, "tape" => probe_tape,
)

function firstline(e)
    s = sprint(showerror, e)
    for l in split(s, '\n')
        l = strip(l)
        isempty(l) || return first(l, 400)
    end
    return string(typeof(e))
end

function main(args)
    length(args) >= 3 || error("usage: ka_probes.jl <probe> <Forward|Reverse> <Float32|Float64> [cpu]")
    probe = PROBES[args[1]]
    mode = args[2] == "Forward" ? Forward : args[2] == "Reverse" ? Reverse : error("mode $(args[2])")
    T = args[3] == "Float32" ? Float32 : args[3] == "Float64" ? Float64 : error("type $(args[3])")
    where = length(args) >= 4 ? args[4] : "gpu"
    backend, ArrayT = where == "cpu" ? (CPU(), Array) : where == "host" ? (nothing, Array) :
        where == "gpu" ? (oneAPIBackend(), oneArray) : error("target $where")
    oncpu = where != "gpu"
    @info "Probe" args[1] mode T backend VERSION Enzyme = pkgversion(Enzyme) KernelAbstractions = pkgversion(KernelAbstractions) oneAPI = pkgversion(oneAPI)
    oncpu || println("device: ", oneAPI.properties(oneAPI.device()).name)
    ok = try
        probe(backend, ArrayT, T, mode)
    catch e
        showerror(stdout, e, catch_backtrace()); println()
        kind = e isa Test.TestSetException ? "wrong result" : "error"
        println("RESULT: $kind $(typeof(e)): $(firstline(e))")
        exit(1)
    end
    println(ok ? "RESULT: pass" : "RESULT: wrong result")
    exit(ok ? 0 : 1)
end

abspath(PROGRAM_FILE) == (@__FILE__) && main(ARGS)
