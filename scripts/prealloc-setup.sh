#!/usr/bin/env bash
# J5: build libEnzyme from the preallocated-tape PR (Enzyme#4154) for $JULIA's LLVM and set up
# an environment with Enzyme.jl#4255, KernelAbstractions#1015 and a oneAPI.jl checkout.
#
#   scripts/prealloc-setup.sh [build|env|all]
#
# Paths default to the worktrees under wt/ and can be overridden: ENZYME_SRC, ENZYMEJL_SRC,
# KA_SRC, ONEAPI_SRC. Build parallelism is limited with JOBS (default 8).
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
enzyme=${ENZYME_SRC:-$root/wt/Enzyme-4154}
enzymejl=${ENZYMEJL_SRC:-$root/wt/Enzyme.jl-4255}
ka=${KA_SRC:-$root/wt/KA-1015}
oneapi=${ONEAPI_SRC:-$root/wt/oneAPI-prealloc}
export JULIA="${JULIA:-julia +1}"
export JULIA_DEPOT_PATH="${DEPOT_PREFIX:-/tmp/$USER/julia_depots/enzyme-oneapi-local}-prealloc"
. "$root/env.sh"
jobs=${JOBS:-8}
# build_local.jl builds with `--parallel Sys.CPU_THREADS`; JULIA_CPU_THREADS sets that value.
export JULIA_CPU_THREADS=$jobs JULIA_NUM_PRECOMPILE_TASKS=$jobs CMAKE_BUILD_PARALLEL_LEVEL=$jobs
env="$ENZYME_ONEAPI_WORK/envs/prealloc"
logs="$ENZYME_ONEAPI_WORK/logs/prealloc"
mkdir -p "$env" "$logs"
what=${1:-all}

if [ "$what" = build ] || [ "$what" = all ]; then
    {
        git -C "$enzyme" log -1 --format='Enzyme %H'; git -C "$enzyme" status --short
        $JULIA --project="$enzymejl/deps" -e 'using Pkg; Pkg.instantiate()'
        $JULIA --project="$enzymejl/deps" "$enzymejl/deps/build_local.jl" "$enzyme/enzyme"
        mv "$enzymejl/LocalPreferences.toml" "$env/LocalPreferences.toml"
    } > "$logs/build.log" 2>&1
fi

if [ "$what" = env ] || [ "$what" = all ]; then
    {
        for d in "$enzymejl" "$ka" "$oneapi"; do git -C "$d" log -1 --format="$d %H"; done
        $JULIA --project="$env" -e 'using Pkg
            Pkg.develop([PackageSpec(; path = ARGS[1]), PackageSpec(; path = joinpath(ARGS[1], "lib", "EnzymeCore")),
                         PackageSpec(; path = ARGS[2]), PackageSpec(; path = ARGS[3])])
            Pkg.add(["Enzyme_jll", "Test", "Adapt", "StaticArrays", "InteractiveUtils"])
            Pkg.status(); Pkg.precompile()
            using Enzyme_jll; println("libEnzyme: ", Enzyme_jll.libEnzyme_path)' "$enzymejl" "$ka" "$oneapi"
    } > "$logs/env.log" 2>&1
    grep '^libEnzyme:' "$logs/env.log"
fi
