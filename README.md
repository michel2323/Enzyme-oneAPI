# Enzyme on oneAPI.jl: workspace

Everything needed to work on and debug Enzyme support for oneAPI.jl (Intel GPUs) on a new
machine: the plan, the test probes, the local Enzyme changes that are not upstream yet, and a
script that fetches the upstream repositories at the right revisions.

## Requirements

- Linux with an Intel GPU and a working Level Zero driver. oneAPI.jl ships its own driver
  stack (NEO, IGC) as Julia artifacts; on systems with an older system driver, such as
  Aurora, set `ONEAPI_LTS=1` (see `oneAPI.jl/docs/src/lts.md`).
- Julia 1.10 or newer (1.13 is what most runs here used), `git`, `flock`.
- Only for building Enzyme yourself: `cmake`, `ninja`, a C++ compiler.

## Setup

```bash
git clone https://github.com/michel2323/Enzyme-oneAPI.git && cd Enzyme-oneAPI
./setup.sh
```

Enzyme, Enzyme.jl and oneAPI.jl are git submodules, so each commit of this repository pins
the exact commit of all three. `setup.sh` checks them out and leaves existing checkouts alone.

| Submodule | Upstream | After `setup.sh` |
|---|---|---|
| `Enzyme/` | EnzymeAD/Enzyme | pinned commit (detached), with `patches/enzyme-spirv-wip.patch` applied to the working tree |
| `Enzyme.jl/` | EnzymeAD/Enzyme.jl | pinned commit (detached) |
| `oneAPI.jl/` | JuliaGPU/oneAPI.jl | pinned commit, on branch `vc/enzyme` (PR #771) when the pin is that branch's tip |

Plain `git clone --recurse-submodules` also works, but skips the branch and the patch.

To see what is pinned: `git submodule status`. To move to a newer state recorded on another
machine: `git pull`, then `git submodule update` (after committing or discarding local changes
in the submodules; re-apply the Enzyme patch if it changed).

## Check that it works

```bash
scripts/ka-suite.sh Float32 Float64
```

This runs KernelAbstractions' Enzyme suite (forward and reverse mode) on the GPU, with
oneAPI.jl from the checkout and Enzyme from the registry. Expected: 10 of 10 tests pass per
type. Use `Float32` only on GPUs without native double precision. Logs go to
`$ENZYME_ONEAPI_WORK/logs`.

To run the "oneAPI Enzyme" step of KernelAbstractions' Buildkite pipeline
(JuliaGPU/KernelAbstractions.jl#986) the way CI does, against oneAPI.jl `main`:

```bash
git clone https://github.com/JuliaGPU/KernelAbstractions.jl wt/KernelAbstractions.jl   # then check out the branch to test
scripts/ka-ci-step.sh                          # JULIA="julia +1.10" for another version
```

To run a test file of oneAPI.jl itself:

```bash
. ./env.sh
cd "$ONEAPI_JL_DIR"
gpu $JULIA --project=. -e 'using Pkg; Pkg.test(; test_args=["--quickfail", "extensions/enzyme"])'
```

## Settings

`env.sh` holds the defaults; override any of them from the environment.

| Variable | Default | Meaning |
|---|---|---|
| `JULIA` | `julia` | Julia command, e.g. `julia +1.10` with juliaup |
| `JULIA_DEPOT_PATH` | `/tmp/$USER/julia_depots/enzyme-oneapi-gpu` | depot for all runs; node-local, lost on reboot |
| `ENZYME_ONEAPI_WORK` | `/tmp/$USER/enzyme-oneapi` | environments, logs, GPU lock |
| `ONEAPI_JL_DIR` | `wt/oneAPI.jl` if present, else `oneAPI.jl` | checkout under test |

## What is where

- `PLAN.md`, `TASK.md`, `STATE.md`: design and PR stack, tasks, current state. `STATE.md`
  describes the machine the work started on; paths and hardware differ elsewhere.
- `ISSUE.md`: problems found along the way that are not yet a planned change.
- `CLAUDE.md`: orientation for Claude Code sessions in this folder.
- `probes/`: the Julia scripts behind `scripts/ka-suite.sh`.
- `patches/enzyme-spirv-wip.patch`: SPIR-V changes to Enzyme's C++ that exist nowhere else.
  They were only ever built against LLVM 18 and are not needed for the KA suite, which
  passes with the registered Enzyme. Building them for Julia is described in `PLAN.md` §4
  ("Enzyme.jl, local libEnzyme"); that recipe has not been run yet.

## Recording a new state

After changing branches or commits in the checkouts, or editing `Enzyme/`:

```bash
scripts/pin.sh            # pins the three current commits, rewrites the Enzyme patch
git diff --cached         # review
git commit -m "..." && git push
```

`pin.sh` warns when a commit is not on the submodule's remote: another machine cannot fetch
it until it is pushed there. Enzyme's local changes are not committed anywhere, which is why
they travel as a patch on top of the pinned commit.

On the machine this started on, `oneAPI.jl/` is an unrelated checkout and the work happens
in the worktree `wt/oneAPI.jl`; `pin.sh` pins from there, and `setup.sh` never moves an
existing checkout. `git config submodule.oneAPI.jl.ignore all` keeps `git status` quiet there.
