#!/usr/bin/env bash
# Clone the upstream repositories this workspace needs, at the revisions it was developed
# against, and apply the local Enzyme changes. Safe to re-run: existing checkouts are left
# alone.
#
#   ./setup.sh            # clone over HTTPS
#   GIT_BASE=git@github.com: ./setup.sh     # clone over SSH
#
# Override a revision with ENZYME_REF, ENZYME_JL_REF or ONEAPI_JL_REF.
set -euo pipefail
cd "$(dirname "$0")"

GIT_BASE="${GIT_BASE:-https://github.com/}"

# Pins. Enzyme's must stay the base of patches/enzyme-spirv-wip.patch.
ENZYME_REF="${ENZYME_REF:-1e20f703abc788b05c5dd5f09b872ceae3e78dda}"
ENZYME_JL_REF="${ENZYME_JL_REF:-75b93bf2cd19d9d07b697f6191744758389cf318}"
# The PR branch of JuliaGPU/oneAPI.jl#771; use `main` once it is merged.
ONEAPI_JL_REF="${ONEAPI_JL_REF:-vc/enzyme}"

clone() {  # clone <dir> <org/repo> <ref>
    local dir=$1 repo=$2 ref=$3
    if [ -e "$dir/.git" ]; then
        echo "== $dir: exists at $(git -C "$dir" rev-parse --short HEAD), left as is"
        return 1
    fi
    echo "== $dir: cloning $repo at $ref"
    git clone --quiet "${GIT_BASE}${repo}.git" "$dir"
    if git -C "$dir" show-ref --verify --quiet "refs/remotes/origin/$ref"; then
        git -C "$dir" switch --quiet -c "$ref" --track "origin/$ref" 2>/dev/null ||
            git -C "$dir" switch --quiet "$ref"
    else
        git -C "$dir" switch --quiet --detach "$ref"
    fi
}

if clone Enzyme EnzymeAD/Enzyme "$ENZYME_REF"; then
    echo "   applying patches/enzyme-spirv-wip.patch (uncommitted SPIR-V work)"
    git -C Enzyme apply ../patches/enzyme-spirv-wip.patch
fi
clone Enzyme.jl EnzymeAD/Enzyme.jl "$ENZYME_JL_REF" || true
clone oneAPI.jl JuliaGPU/oneAPI.jl "$ONEAPI_JL_REF" || true

echo
if command -v "${JULIA:-julia}" >/dev/null; then
    "${JULIA:-julia}" --version
else
    echo "No julia on PATH. Install juliaup (https://github.com/JuliaLang/juliaup) or load a module."
fi
echo "Next: scripts/ka-suite.sh Float32     (see README.md)"
