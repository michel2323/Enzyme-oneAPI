#!/usr/bin/env bash
# Run the "oneAPI Enzyme" step of KernelAbstractions' Buildkite pipeline (KA#986) locally.
#
#   scripts/ka-ci-step.sh [KA checkout]      (default: wt/KernelAbstractions.jl)
#
# Same commands as the step, with oneAPI.jl `main` cloned by KA's develop_backend.jl, but
# without --code-coverage. JULIA selects the Julia version, e.g. JULIA="julia +1.10".
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../env.sh"
KA="$(cd "${1:-$ENZYME_ONEAPI_ROOT/wt/KernelAbstractions.jl}" && pwd)"
cd "$KA"

export JULIA_PROJECT="@oneapi_enzyme"
export JULIA_PKG_PRECOMPILE_AUTO=false
# the named environment is shared between Julia versions; start from scratch
rm -rf "${JULIA_DEPOT_PATH%%:*}/environments/oneapi_enzyme"

$JULIA -e 'using Pkg
           Pkg.develop([PackageSpec(; name="KernelAbstractions", path=pwd()),
           PackageSpec(; name="KernelInterface", path=joinpath(pwd(), "lib", "KernelInterface"))])'
$JULIA -e 'using Pkg
           Pkg.add(url="https://github.com/JuliaGPU/AcceleratedKernels.jl", rev="main")'
$JULIA .buildkite/develop_backend.jl https://github.com/JuliaGPU/oneAPI.jl main
$JULIA -e 'using Pkg
           Pkg.add(["Enzyme", "Test"])'

gpu $JULIA -e 'include(joinpath(".buildkite", "check_sources.jl"))
               using oneAPI
               include(joinpath("test", "extensions", "enzyme.jl"))
               @testset "Enzyme" begin
                   T = KernelAbstractions.supports_float64(oneAPIBackend()) ? Float64 : Float32
                   @info "Element type" T
                   enzyme_testsuite(oneAPIBackend, oneArray, true, T)
               end
               using Pkg; Pkg.status()'
