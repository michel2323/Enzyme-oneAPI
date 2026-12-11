# KernelAbstractions' own Enzyme test suite (test/extensions/enzyme.jl) on oneAPI.
# Usage: julia --project=<env> ka_enzyme_oneapi.jl Float32|Float64
using Test, oneAPI, KernelAbstractions, Enzyme
const T = getfield(Base, Symbol(ARGS[1]))
@info "Versions" VERSION Enzyme = pkgversion(Enzyme) KernelAbstractions = pkgversion(KernelAbstractions) oneAPI = pkgversion(oneAPI)
oneAPI.versioninfo()
@info "Element type support" oneAPI.eltype_support(oneAPI.device())
include(joinpath(pkgdir(KernelAbstractions), "test", "extensions", "enzyme.jl"))
@testset "KA Enzyme suite, oneAPI, $T" begin
    enzyme_testsuite(oneAPIBackend, oneArray, true, T)
end
