# J5: the B6 probes (ka_probes.jl, same arguments) with the preallocated tape of KA#1015
# enabled for oneAPIBackend from here, without changing a package.
#   julia --project=<env> ka_probes_prealloc.jl <probe> <Forward|Reverse> <Float32|Float64> [cpu]
include(joinpath(@__DIR__, "ka_probes.jl"))
let ext = Base.get_extension(KernelAbstractions, :EnzymeExt)
    @eval ext preallocated_tape(::$oneAPIBackend) = isdefined(EnzymeCore, :set_preallocated_tape)
    @info "preallocated_tape(oneAPIBackend())" ext.preallocated_tape(oneAPIBackend())
end
main(ARGS)
