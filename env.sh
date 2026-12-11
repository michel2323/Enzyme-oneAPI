# Source this file: `. ./env.sh`. Every setting can be overridden from the environment.
#
#   JULIA                 julia command (default: julia). With juliaup: JULIA="julia +1.10"
#   ENZYME_ONEAPI_WORK    scratch directory for environments, logs and the GPU lock
#   JULIA_DEPOT_PATH      Julia depot used for all runs of this workspace
#   ONEAPI_JL_DIR         oneAPI.jl checkout that gets tested

ENZYME_ONEAPI_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
export ENZYME_ONEAPI_ROOT

export JULIA="${JULIA:-julia}"

# Node-local by default: fast, but gone after a reboot. Point these elsewhere to keep them.
export ENZYME_ONEAPI_WORK="${ENZYME_ONEAPI_WORK:-/tmp/$USER/enzyme-oneapi}"
export JULIA_DEPOT_PATH="${JULIA_DEPOT_PATH:-/tmp/$USER/julia_depots/enzyme-oneapi-gpu}"

# On the machine this was started on, `oneAPI.jl/` is an unrelated checkout and the work
# happens in the worktree `wt/oneAPI.jl`. Elsewhere, setup.sh clones `oneAPI.jl/` directly.
if [ -z "${ONEAPI_JL_DIR:-}" ]; then
    if [ -d "$ENZYME_ONEAPI_ROOT/wt/oneAPI.jl" ]; then
        ONEAPI_JL_DIR="$ENZYME_ONEAPI_ROOT/wt/oneAPI.jl"
    else
        ONEAPI_JL_DIR="$ENZYME_ONEAPI_ROOT/oneAPI.jl"
    fi
fi
export ONEAPI_JL_DIR

mkdir -p "$ENZYME_ONEAPI_WORK/logs" "$ENZYME_ONEAPI_WORK/envs" "${JULIA_DEPOT_PATH%%:*}"

# Serialize GPU runs: `gpu <command>`.
gpu() { flock "$ENZYME_ONEAPI_WORK/gpu.lock" "$@"; }
