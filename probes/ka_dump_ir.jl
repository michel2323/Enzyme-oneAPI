# Print the IR Enzyme sees and produces for a probe on oneAPI (to stderr/stdout; redirect it):
#   julia --project=<env> ka_dump_ir.jl <probe> <Forward|Reverse> <Float32|Float64> > log 2>&1
# Uses Enzyme.API.printall!, because GPUCompiler's compile hooks cannot be used here: Enzyme
# calls them in its own compiler world, where a hook defined by this script does not exist.
include(joinpath(@__DIR__, "ka_probes.jl"))
probe = PROBES[ARGS[1]]; mode = ARGS[2] == "Forward" ? Forward : Reverse
T = getfield(Base, Symbol(ARGS[3]))
Enzyme.API.printall!(true)
try
    probe(oneAPIBackend(), oneArray, T, mode)
catch e
    println("ERROR: ", firstline(e))
end
