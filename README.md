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
git clone <this repository> Enzyme-oneAPI && cd Enzyme-oneAPI
./setup.sh
```

`setup.sh` clones three repositories next to this file and leaves existing ones alone:

| Directory | Upstream | Revision |
|---|---|---|
| `Enzyme/` | EnzymeAD/Enzyme | pinned commit, plus `patches/enzyme-spirv-wip.patch` applied to the working tree |
| `Enzyme.jl/` | EnzymeAD/Enzyme.jl | pinned commit |
| `oneAPI.jl/` | JuliaGPU/oneAPI.jl | branch `vc/enzyme` (PR #771); use `ONEAPI_JL_REF=main ./setup.sh` once it is merged |

## Check that it works

```bash
scripts/ka-suite.sh Float32 Float64
```

This runs KernelAbstractions' Enzyme suite (forward and reverse mode) on the GPU, with
oneAPI.jl from the checkout and Enzyme from the registry. Expected: 10 of 10 tests pass per
type. Use `Float32` only on GPUs without native double precision. Logs go to
`$ENZYME_ONEAPI_WORK/logs`.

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
- `CLAUDE.md`: orientation for Claude Code sessions in this folder.
- `probes/`: the Julia scripts behind `scripts/ka-suite.sh`.
- `patches/enzyme-spirv-wip.patch`: SPIR-V changes to Enzyme's C++ that exist nowhere else.
  They were only ever built against LLVM 18 and are not needed for the KA suite, which
  passes with the registered Enzyme. Building them for Julia is described in `PLAN.md` §4
  ("Enzyme.jl, local libEnzyme"); that recipe has not been run yet.

## Keeping the patch current

After changing `Enzyme/`, regenerate the patch from the workspace root:

```bash
( cd Enzyme && git add -N . && git diff HEAD ) > patches/enzyme-spirv-wip.patch
```

If `Enzyme/` moves to a newer upstream commit, update `ENZYME_REF` in `setup.sh` to match.
