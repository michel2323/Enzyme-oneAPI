#!/usr/bin/env bash
# Build libEnzyme from an Enzyme source tree for $JULIA's LLVM and run the probes against it.
#
#   scripts/probes-local-enzyme.sh <name> <Enzyme checkout> <Enzyme.jl checkout> <oneAPI.jl checkout> [probe...]
#
# <name> labels the variant (e.g. base, spirv): it gets its own depot, because
# Enzyme.jl/deps/build_local.jl keeps a single build per depot, its own environment and its
# own log directory $ENZYME_ONEAPI_WORK/logs/probes-<name>.
set -euo pipefail
name=$1; enzyme=$(cd "$2" && pwd); enzymejl=$(cd "$3" && pwd); oneapi=$(cd "$4" && pwd); shift 4
export JULIA_DEPOT_PATH="${DEPOT_PREFIX:-/tmp/$USER/julia_depots/enzyme-oneapi-local}-$name"
. "$(dirname "${BASH_SOURCE[0]}")/../env.sh"
env="$ENZYME_ONEAPI_WORK/envs/probes-$name"
logs="$ENZYME_ONEAPI_WORK/logs/probes-$name"
mkdir -p "$env" "$logs"

{
    git -C "$enzyme" log -1 --format='Enzyme %h'; git -C "$enzyme" status --short
    $JULIA --project="$enzymejl/deps" -e 'using Pkg; Pkg.instantiate()'
    $JULIA --project="$enzymejl/deps" "$enzymejl/deps/build_local.jl" "$enzyme/enzyme"
    mv "$enzymejl/LocalPreferences.toml" "$env/LocalPreferences.toml"
    $JULIA --project="$env" -e 'using Pkg
        Pkg.develop([PackageSpec(; path = ARGS[1]), PackageSpec(; path = joinpath(ARGS[1], "lib", "EnzymeCore")),
                     PackageSpec(; path = ARGS[2])])
        Pkg.add(["KernelAbstractions", "Enzyme_jll", "Test"])
        Pkg.status(); Pkg.precompile()
        using Enzyme_jll; println("libEnzyme: ", Enzyme_jll.libEnzyme_path)' "$enzymejl" "$oneapi"
} > "$logs/setup.log" 2>&1
grep '^libEnzyme:' "$logs/setup.log"

ENV="$env" LOGDIR="$logs" "$ENZYME_ONEAPI_ROOT/scripts/ka-probes.sh" "$@"
