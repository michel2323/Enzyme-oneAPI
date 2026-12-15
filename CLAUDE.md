# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this folder is

A git repository whose three upstream checkouts are submodules (pins recorded with `scripts/pin.sh`, restored with `./setup.sh`; see `README.md`). It is a workspace for one effort: making Enzyme differentiate
oneAPI.jl (Intel GPU, SPIR-V) kernels the way it does for CUDA and AMDGPU, delivered as
stacked upstream PRs. It holds three independent upstream checkouts plus tracking files:

- `Enzyme/` — EnzymeAD/Enzyme, the C++ LLVM plugin (sources in `enzyme/Enzyme/`, lit tests in `enzyme/test/`).
- `Enzyme.jl/` — EnzymeAD/Enzyme.jl, the Julia front end. Has its own `CLAUDE.md` (Runic formatting, no closures in runtime/compiler helpers); follow it when editing there.
- `oneAPI.jl/` — JuliaGPU/oneAPI.jl. The user's own checkout, on their branch with untracked scratch files. Do not change its branch or working tree; work in a worktree under `wt/` instead.
- `wt/` — git-ignored working copies: worktrees of `oneAPI.jl/` (`wt/oneAPI.jl`, the merged #771 commit) and a clone of KernelAbstractions.jl (`wt/KernelAbstractions.jl`, default branch `main`).
- `probes/` — small Julia scripts that run KernelAbstractions' Enzyme suite against oneAPI.
- `PLAN.md` (design, LLVM matrix, CI recipes, PR stack P1–P13, no P12), `TASK.md` (checkable tasks with dependencies), `STATE.md` (current state and log), `ISSUE.md` (problems found along the way that are not yet a planned change, `I1`…).

Read `STATE.md` first, then the next open task in `TASK.md`. Update `STATE.md` after each
task. When something comes up that is not part of the task at hand (an unconfirmed defect, a
toolchain oddity, a failing test on pristine upstream), add it to `ISSUE.md` and link it from
the task that owns it. Verify its claims about upstream PRs and CI before relying on them; they go stale quickly.

## How the pieces fit

A GPU kernel is differentiated through four layers, and a change usually has to land in
dependency order: Enzyme → `Enzyme_jll` → Enzyme.jl → oneAPI.jl / KernelAbstractions.

1. **Enzyme (C++)** transforms LLVM IR. GPU-specific behaviour is keyed on the target triple and on vendor function names (`__nv_*`, `__ocml_*`, `air.*`, barrier intrinsics). Upstream has no SPIR-V case.
2. **Enzyme.jl** drives Enzyme from Julia via GPUCompiler. For every non-native target it already requests atomic accumulation. Its device error path (`emit_error` in `src/jlrt.jl`) and `mark_gpu_intrinsics!` (`src/llvm/attributes.jl`) only handle PTX and GCN; `process_module` (`src/compiler.jl`) only GCN and Metal.
3. **oneAPI.jl** compiles Julia to SPIR-V with GPUCompiler's `SPIRVCompilerTarget`. Enzyme sees the triple `spirv64-unknown-unknown-unknown` (LLVM back end, default) or `spir64-unknown-unknown` (Khronos translator, `ONEAPI_LTS=1`). Its `ext/EnzymeCoreExt.jl` (PR #771, merged 2026-12-14, on `main`) implements `EnzymeCore.compiler_job_from_backend` for `oneAPIBackend`.
4. **KernelAbstractions** has the Enzyme extension that actually differentiates kernels: the tape is allocated on the host, and the augmented forward and reverse passes run as two device kernels. Its shared suite `test/extensions/enzyme.jl` (`enzyme_testsuite(backend, ArrayT, supports_reverse, T)`) is the cross-backend test target; it only covers simple `@inbounds` kernels.

Metal is not a precedent for SPIR-V: it uses Apple's AIR format, not SPIR-V.

## Toolchain rules

- libEnzyme for Julia must be built against that Julia's own LLVM (1.10 → 15, 1.11 → 16, 1.12 → 18, 1.13 → 20) with `Enzyme.jl/deps/build_local.jl`, never the system LLVM.
- Enzyme's lit CI runs on LLVM 15 and 16 only. The system LLVM here is 18 and gives misleading results; use `LLVM_full_jll` as described in `PLAN.md` §4.
- Julia is managed by juliaup. Installed: 1.10, 1.12, and 1.13 as the default channel `1` (`julia +1`; `julia +1.13` does not exist). 1.11 is not installed.

## Commands

Environment used for all GPU runs (node-local depot; the GPU is shared with CI runners, so serialize with the lock):

```bash
export JULIA_DEPOT_PATH=/tmp/mschanen/julia_depots/enzyme-oneapi-gpu
flock /tmp/mschanen/enzyme-oneapi/gpu.lock <command>
```

oneAPI.jl (from a worktree under `wt/`):

```bash
julia +1 --project=. -e 'using Pkg; Pkg.test(; test_args=["--quickfail", "fft"])'   # one or more test files by name
julia +1 --project=test test/runtests.jl --quickfail extensions/enzyme                # after Pkg.develop(path=".") into test/
```

KernelAbstractions' Enzyme suite on oneAPI (`scripts/ka-suite.sh` wraps this; `scripts/ka-ci-step.sh` runs the oneAPI Enzyme step of KA's Buildkite pipeline against oneAPI.jl `main`):

```bash
julia +1 --project=<env> probes/ka_enzyme_setup.jl <path to oneAPI.jl worktree>
julia +1 --project=<env> probes/ka_enzyme_oneapi.jl Float64    # or Float32
```

Enzyme.jl:

```bash
julia +1 --project=. -e 'using Pkg; Pkg.test(; test_args=["<pattern>"])'
# against a local libEnzyme:
julia +1 --project=deps deps/build_local.jl ../Enzyme/enzyme && cp LocalPreferences.toml test/
```

On Julia 1.10, `Pkg.develop` `lib/EnzymeCore` and `lib/EnzymeTestUtils` first (`[sources]` is ignored there).

Enzyme lit tests, a single test, and the other CI reproductions are in `PLAN.md` §4.

## Working conventions

- Subagents for plan tasks: `Agent(model: "opus", effort: "medium")`.
- Before implementing anything, search the upstream repositories for an open PR or issue that already covers it (`gh pr list --search`, all of Enzyme, Enzyme.jl, KernelAbstractions.jl, GPUCompiler.jl, oneAPI.jl, OpenCL.jl) and record the result in `STATE.md`. This area moves daily.
- Upstream PRs: draft, branch on the upstream repository (no fork), no Claude signature in the description and no Claude attribution in the commits.
- When an open upstream PR already covers a change, rebase and push to it rather than opening a new one. Run the tests first, say what will be pushed, and get confirmation before any push, comment or CI re-run on upstream repositories.
- `git` over SSH depends on a forwarded agent that may be dead in long sessions. `gh` stays authenticated; HTTPS with `-c credential.helper='!gh auth git-credential'` works without changing git config.
- CI for oneAPI.jl: Buildkite (public logs, `--quickfail`, 2 h job timeout that reports as "exit status -1") and an ALCF GitLab pipeline on Aurora reported as the `ALCF / LTS stack (Aurora)` status. Both have been flaky or red on `main` for reasons unrelated to this work; compare a PR's failure against `main` before attributing it to the PR.
- To reproduce a failure that depends on a system library being absent, hide it in a private mount namespace (`unshare -r -m` plus a bind mount) instead of touching the host.
