# E6.2: does a stale (never zeroed) shadow of `@localmem` explain the wrong `localmem` reverse
# result (ISSUE.md I1, I10)? Reuses `localmem_k!` / `localmem_caller` from ka_probes.jl and
# varies the number of work-groups, the seed `dY`, and what ran on the device before.
#
#   julia --project=<env> ka_localmem_stale.jl <cpu|gpu> <Float32|Float64> [reps]
#
# Reverse of y[I] = buf[WG-i+1] * x[I], buf[i] = x[I]^2 with seed dY:
#   dX[I] = dY[I] * x[J]^2 + 2 x[I] * dY[J] * x[J]     (J = mirror of I in its work-group)
# If the shadow slot dbuf[i] starts at s[i] instead of 0, the reverse of `buf[i] = x[I]^2`
# adds 2 x[I] * s[i], so s[i] = (got - want) / (2 x[I]) is printed for every wrong index.
include(joinpath(@__DIR__, "ka_probes.jl"))

mirror(I) = (I - 1) ÷ WG * WG + (WG - (I - 1) % WG)

function reference(x, dy)
    xd = Float64.(x); dyd = Float64.(dy); n = length(x); J = mirror.(1:n)
    return dyd .* xd[J] .^ 2 .+ 2 .* xd .* dyd[J] .* xd[J]
end

# fills a work-group buffer of `len` elements with `v`; the read keeps it from being removed
const FILL_LEN = 4 * WG
@kernel function fill_local_k!(A, v)
    i = @index(Local, Linear)
    I = @index(Global, Linear)
    len = FILL_LEN
    buf = @localmem eltype(A) (FILL_LEN,)
    @inbounds begin
        for k in i:WG:len
            buf[k] = v
        end
        @synchronize
        A[I] = buf[len - i + 1]
    end
end
function fill_local(backend, ArrayT, T, v, n)
    A = dev(ArrayT, zeros(T, n))
    fill_local_k!(backend, WG)(A, T(v), ndrange = n); sync(backend)
    return all(host(A) .== T(v))
end

# one reverse run; returns (wrong?, err vector, inferred stale s)
function run_rev(backend, ArrayT, T, n, dy)
    x = T.(range(0.5, 1.5; length = n))
    Y = dev(ArrayT, zeros(T, n)); X = dev(ArrayT, x)
    dY = dev(ArrayT, T.(dy)); dX = dev(ArrayT, zeros(T, n))
    Enzyme.autodiff(Reverse, localmem_caller, Duplicated(Y, dY), Duplicated(X, dX), Const(backend)); sync(backend)
    got = Float64.(host(dX)); want = reference(x, dy)
    rtol = T === Float32 ? 1.0e-4 : 1.0e-10
    bad = .!isapprox.(got, want; rtol, atol = rtol)
    err = got .- want
    s = err ./ (2 .* Float64.(x))
    return any(bad), bad, err, s, got, want, Float64.(x)
end

fmt(v) = join((string(round(a; sigdigits = 5)) for a in v), " ")

function report(tag, n, res; verbose = true)
    wrong, bad, err, s, got, want, x = res
    nwg = n ÷ WG
    perwg = [count(bad[(g * WG + 1):((g + 1) * WG)]) for g in 0:(nwg - 1)]
    println("$tag n=$n wg=$nwg: ", wrong ? "WRONG" : "ok", "  wrong per WG = $perwg  max|err| = $(maximum(abs, err))")
    if wrong && verbose
        for g in 0:(nwg - 1)
            r = (g * WG + 1):((g + 1) * WG)
            any(bad[r]) || continue
            println("  WG $g  err[1:8]  = ", fmt(err[r][1:8]))
            println("  WG $g  s[1:8]    = ", fmt(s[r][1:8]), "   s[57:64] = ", fmt(s[r][57:64]))
        end
    end
    return wrong
end

function main_stale(args)
    where = args[1]; T = args[2] == "Float64" ? Float64 : Float32
    reps = length(args) >= 3 ? parse(Int, args[3]) : 3
    backend, ArrayT = where == "cpu" ? (CPU(), Array) : (oneAPIBackend(), oneArray)
    @info "localmem_stale" target = where T reps VERSION Enzyme = pkgversion(Enzyme) KernelAbstractions = pkgversion(KernelAbstractions)
    where == "gpu" && println("device: ", oneAPI.properties(oneAPI.device()).name)

    # warm-up / compile, n = 256 as in probe_localmem
    report("warmup ones", 256, run_rev(backend, ArrayT, T, 256, ones(256)))

    for n in (64, 128, 256)
        # (a)/(b) seed ones; several reps to see whether the error is constant
        w = 0
        for r in 1:reps
            w += report("ones r$r", n, run_rev(backend, ArrayT, T, n, ones(n)); verbose = r == 1)
        end
        println("SUMMARY ones n=$n: $w/$reps wrong")
        # zero seed: correct dX is exactly 0, anything else comes from the shadow's initial contents
        w = 0
        for r in 1:reps
            w += report("zeros r$r", n, run_rev(backend, ArrayT, T, n, zeros(n)); verbose = r == 1)
        end
        println("SUMMARY zeros n=$n: $w/$reps wrong")
        # large seed, then zero seed: does a previous launch's adjoint carry over?
        report("big(1e3)", n, run_rev(backend, ArrayT, T, n, fill(1.0e3, n)); verbose = false)
        report("zeros after big", n, run_rev(backend, ArrayT, T, n, zeros(n)))
        # (d) fill work-group memory with a large value right before the differentiated launch
        w = 0
        for r in 1:reps
            filled = fill_local(backend, ArrayT, T, 1.0e4, n)
            w += report("zeros after fill(1e4) r$r (fill ok=$filled)", n, run_rev(backend, ArrayT, T, n, zeros(n)); verbose = r == 1)
        end
        println("SUMMARY zeros-after-fill n=$n: $w/$reps wrong")
        w = 0
        for r in 1:reps
            fill_local(backend, ArrayT, T, 1.0e4, n)
            w += report("ones after fill(1e4) r$r", n, run_rev(backend, ArrayT, T, n, ones(n)); verbose = r == 1)
        end
        println("SUMMARY ones-after-fill n=$n: $w/$reps wrong")
    end
    # one-hot seeds in a single work-group: which shadow slots are affected by which seed
    n = 64
    for k in (1, 2, 33, 64)
        dy = zeros(n); dy[k] = 1
        res = run_rev(backend, ArrayT, T, n, dy)
        report("onehot k=$k", n, res; verbose = false)
        wrong, bad, err, s, got, want, x = res
        nz = findall(!iszero, got)
        println("  onehot k=$k: nonzero got at ", nz, " values ", fmt(got[nz]), "  want nonzero at ", findall(!iszero, want), " ", fmt(want[findall(!iszero, want)]))
    end
    return
end

abspath(PROGRAM_FILE) == (@__FILE__) && main_stale(ARGS)
