#!/usr/bin/env bash
# J5: run a probe in the environment of scripts/prealloc-setup.sh, logging to
# $ENZYME_ONEAPI_WORK/logs/prealloc/<label>.log. GPU runs (`gpu` anywhere in the arguments)
# take the GPU lock; the timeout starts after the lock is taken.
#
#   scripts/prealloc-run.sh <label> <probe file> [args...]
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export JULIA="${JULIA:-julia +1}"
export JULIA_DEPOT_PATH="${DEPOT_PREFIX:-/tmp/$USER/julia_depots/enzyme-oneapi-local}-prealloc"
. "$root/env.sh"
export JULIA_NUM_PRECOMPILE_TASKS=${JOBS:-8}
label=$1; probe=$2; shift 2
env="$ENZYME_ONEAPI_WORK/envs/prealloc"
log="$ENZYME_ONEAPI_WORK/logs/prealloc/$label.log"
lock=()
case " $* " in *" gpu "*) lock=(flock "$ENZYME_ONEAPI_WORK/gpu.lock") ;; esac
start=$(date +%s)
"${lock[@]}" timeout -k 30 "${TIMEOUT:-2400}" $JULIA --project="$env" "$probe" "$@" > "$log" 2>&1
rc=$?
echo "$label: exit $rc after $(( $(date +%s) - start )) s, log $log"
exit $rc
