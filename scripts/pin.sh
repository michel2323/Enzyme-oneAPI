#!/usr/bin/env bash
# Record the current state of the three checkouts in this repository: the commit each one is
# at becomes the submodule pin, and Enzyme's uncommitted changes are rewritten into
# patches/enzyme-spirv-wip.patch. Review with `git diff --cached`, then commit.
#
# oneAPI.jl is pinned from $ONEAPI_JL_DIR (see env.sh), which on the original machine is
# the worktree wt/oneAPI.jl rather than the unrelated oneAPI.jl/ checkout.
set -euo pipefail
. "$(dirname "$0")/../env.sh"
cd "$ENZYME_ONEAPI_ROOT"

pin() {  # pin <submodule path> <checkout directory>
    local path=$1 dir=$2 sha
    sha=$(git -C "$dir" rev-parse HEAD)
    git update-index --cacheinfo "160000,$sha,$path"
    printf '%-10s %s  %s\n' "$path" "${sha:0:9}" "$(git -C "$dir" log -1 --format=%s | cut -c1-60)"
    # Another machine can only fetch commits that are on the submodule's remote.
    if [ -z "$(git -C "$dir" branch -r --contains "$sha" 2>/dev/null)" ]; then
        echo "  WARNING: $sha is on no remote-tracking branch of $dir. Push it (or fetch) first."
    fi
}

pin Enzyme Enzyme
pin Enzyme.jl Enzyme.jl
pin oneAPI.jl "$ONEAPI_JL_DIR"

# Uncommitted Enzyme work, new files included, without touching Enzyme's index.
(
    cd Enzyme
    git diff HEAD
    git ls-files --others --exclude-standard -z |
        while IFS= read -r -d '' f; do git diff --no-index /dev/null "$f" || true; done
) > patches/enzyme-spirv-wip.patch
git add patches/enzyme-spirv-wip.patch
echo "patch      $(grep -c '^diff --git' patches/enzyme-spirv-wip.patch || true) files"
echo
git status --short
