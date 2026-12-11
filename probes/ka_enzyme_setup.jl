# Environment for KernelAbstractions' Enzyme suite on oneAPI: oneAPI.jl from a local checkout,
# everything else from the registry. Usage: julia --project=<env> ka_enzyme_setup.jl <oneAPI.jl path>
using Pkg
Pkg.develop(PackageSpec(; path = ARGS[1]))
Pkg.add(["KernelAbstractions", "Enzyme", "Test"])
Pkg.status()
Pkg.precompile()
