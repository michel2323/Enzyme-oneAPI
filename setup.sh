#!/usr/bin/env bash
# Check out the three submodules (Enzyme, Enzyme.jl, oneAPI.jl) at the commits this
# repository pins, put oneAPI.jl on its branch, and apply the uncommitted Enzyme changes.
# Safe to re-run: a submodule directory that already holds a checkout is left alone, so
# local work in it (and, on the original machine, the unrelated `oneAPI.jl/` checkout) is
# never moved.
#
#   ./setup.sh
set -euo pipefail
cd "$(dirname "$0")"

for path in Enzyme Enzyme.jl oneAPI.jl; do
    pin=$(git ls-files -s -- "$path" | awk '{print $2}')
    if [ -e "$path/.git" ]; then
        have=$(git -C "$path" rev-parse HEAD)
        if [ "$have" = "$pin" ]; then
            echo "== $path: exists, at the pinned commit ${pin:0:9}"
        else
            echo "== $path: exists at ${have:0:9}, pinned is ${pin:0:9}; left as is"
        fi
        continue
    fi

    echo "== $path: checking out ${pin:0:9}"
    git submodule update --quiet --init -- "$path"

    # A submodule checkout is detached. Attach the branch named in .gitmodules when the pin
    # is that branch's tip, so `git pull` works there.
    branch=$(git config -f .gitmodules --get "submodule.$path.branch" || true)
    if [ -n "$branch" ] && [ "$(git -C "$path" rev-parse -q --verify "origin/$branch")" = "$pin" ]; then
        git -C "$path" switch --quiet -c "$branch" --track "origin/$branch"
        echo "   on branch $branch"
    elif [ -n "$branch" ]; then
        echo "   detached: origin/$branch has moved past the pin (see scripts/pin.sh)"
    fi

    if [ "$path" = Enzyme ] && [ -s patches/enzyme-spirv-wip.patch ]; then
        echo "   applying patches/enzyme-spirv-wip.patch (uncommitted SPIR-V work)"
        git -C Enzyme apply ../patches/enzyme-spirv-wip.patch
    fi
done

echo
if command -v "${JULIA:-julia}" >/dev/null; then
    "${JULIA:-julia}" --version
else
    echo "No julia on PATH. Install juliaup (https://github.com/JuliaLang/juliaup) or load a module."
fi
echo "Next: scripts/ka-suite.sh Float32     (see README.md)"
