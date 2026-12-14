#!/usr/bin/env bash
# Run every B6 probe (probes/ka_probes.jl) x mode x element type, each in its own process
# under the GPU lock, and print a summary table.
#
#   scripts/ka-probes.sh [probe...]               # default: all probes, on the GPU
#   TARGET=host scripts/ka-probes.sh [probe...]   # plain Julia loops: validates the probes
#   TARGET=cpu scripts/ka-probes.sh [probe...]    # KA's CPU() backend (PoCL, also SPIR-V)
#
# Environment: $ENV (default $ENZYME_ONEAPI_WORK/envs/b6, built with probes/ka_enzyme_setup.jl),
# logs in $LOGDIR (default $ENZYME_ONEAPI_WORK/logs/B6), per-run timeout $TIMEOUT (default 900 s).
set -uo pipefail
. "$(dirname "$0")/../env.sh"

ENV="${ENV:-$ENZYME_ONEAPI_WORK/envs/b6}"
LOGDIR="${LOGDIR:-$ENZYME_ONEAPI_WORK/logs/B6}"
TIMEOUT="${TIMEOUT:-900}"
TARGET="${TARGET:-gpu}"
[ $# -gt 0 ] || set -- ka_suite bounds math gather dynloop localmem deferred launch tape

mkdir -p "$LOGDIR"
suffix=""; extra=""; run=gpu
if [ "$TARGET" != gpu ]; then suffix="-$TARGET"; extra="$TARGET"; run=""; fi

summary="$LOGDIR/summary$suffix.txt"
: > "$summary"
for p in "$@"; do
    for mode in Forward Reverse; do
        for T in Float32 Float64; do
            log="$LOGDIR/$p-$mode-$T$suffix.log"
            start=$(date +%s)
            # the lock is taken outside the timeout, so waiting for CI does not count
            $run timeout -k 30 "$TIMEOUT" $JULIA --project="$ENV" \
                "$ENZYME_ONEAPI_ROOT/probes/ka_probes.jl" "$p" "$mode" "$T" $extra > "$log" 2>&1
            rc=$?
            secs=$(( $(date +%s) - start ))
            res=$(grep '^RESULT:' "$log" | tail -1 | sed 's/^RESULT: //')
            if [ $rc -eq 124 ] || [ $rc -eq 137 ]; then
                res="hang (timeout ${TIMEOUT}s)"
            elif [ -z "$res" ]; then
                sig=$(grep -m1 -E 'signal \(|Segmentation|Aborted|LLVM ERROR|terminate called|Assertion' "$log")
                res="crash (exit $rc) ${sig}"
            fi
            printf '%-9s %-7s %-7s %5ss  %s\n' "$p" "$mode" "$T" "$secs" "${res:0:200}" | tee -a "$summary"
        done
    done
done
echo "summary: $summary"
