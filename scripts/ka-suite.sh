#!/usr/bin/env bash
# Run KernelAbstractions' Enzyme test suite on the Intel GPU, with oneAPI.jl from the local
# checkout and Enzyme, KernelAbstractions etc. from the registry.
#
#   scripts/ka-suite.sh [Float32|Float64]...     # default: Float32
#   JULIA="julia +1.10" scripts/ka-suite.sh Float32 Float64
set -euo pipefail
. "$(dirname "$0")/../env.sh"

[ $# -gt 0 ] || set -- Float32

ver=$($JULIA -e 'print(VERSION.major, ".", VERSION.minor)')
env="$ENZYME_ONEAPI_WORK/envs/ka-oneapi-$ver"
log="$ENZYME_ONEAPI_WORK/logs"

echo "oneAPI.jl: $ONEAPI_JL_DIR ($(git -C "$ONEAPI_JL_DIR" rev-parse --short HEAD))"
echo "Julia $ver, depot $JULIA_DEPOT_PATH, environment $env"

mkdir -p "$env"
$JULIA --project="$env" "$ENZYME_ONEAPI_ROOT/probes/ka_enzyme_setup.jl" "$ONEAPI_JL_DIR" \
    > "$log/ka-setup-$ver.log" 2>&1 || { tail -30 "$log/ka-setup-$ver.log"; exit 1; }

status=0
for T in "$@"; do
    out="$log/ka-$ver-$T.log"
    if gpu $JULIA --project="$env" "$ENZYME_ONEAPI_ROOT/probes/ka_enzyme_oneapi.jl" "$T" > "$out" 2>&1; then
        echo "PASS $T   ($out)"
    else
        echo "FAIL $T   ($out)"; status=1
    fi
    grep -A4 'Test Summary' "$out" | tail -5 || true
done
exit $status
