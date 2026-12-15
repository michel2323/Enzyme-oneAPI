# J5: KernelAbstractions' Enzyme tests with a preallocated tape (KA#1015) on a back end.
#
#   julia --project=<env> ka_prealloc_suite.jl <prealloc|suite|both> <Float32|Float64> <cpu|gpu>
#
# `prealloc` runs `enzyme_preallocated_tape_testsuite` from KA#1015's test/extensions/enzyme.jl,
# `suite` the existing `enzyme_testsuite`. `cpu` is KA's `CPU()` (PoCL) with `Array`, `gpu` is
# `oneAPIBackend` with `oneArray`.
using Test, KernelAbstractions, Enzyme, oneAPI
which, Tname, where = ARGS
const T = getfield(Base, Symbol(Tname))
backend, ArrayT = where == "cpu" ? (CPU, Array) : where == "gpu" ? (oneAPIBackend, oneArray) :
    error("target $where")
@info "Versions" VERSION Enzyme = pkgversion(Enzyme) KernelAbstractions = pkgversion(KernelAbstractions) oneAPI = pkgversion(oneAPI) has_prealloc = isdefined(Enzyme.EnzymeCore, :set_preallocated_tape)
ext = Base.get_extension(KernelAbstractions, :EnzymeExt)
# PREALLOC_ONEAPI=1 enables the preallocated tape for oneAPIBackend from here, to try it
# without changing a package.
if get(ENV, "PREALLOC_ONEAPI", "0") == "1"
    @eval ext preallocated_tape(::$oneAPIBackend) = isdefined(EnzymeCore, :set_preallocated_tape)
end
@info "preallocated_tape(backend())" ext.preallocated_tape(backend())
include(joinpath(pkgdir(KernelAbstractions), "test", "extensions", "enzyme.jl"))
@testset "$which $Tname $where" begin
    if which in ("suite", "both")
        enzyme_testsuite(backend, ArrayT, true, T)
    end
    if which in ("prealloc", "both")
        enzyme_preallocated_tape_testsuite(backend, ArrayT, T)
    end
end
