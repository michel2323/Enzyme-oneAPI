# Run one probe N times in a single process and count wrong results (for intermittent failures):
#   julia --project=<env> ka_repeat.jl <probe> <Forward|Reverse> <Float32|Float64> <gpu|cpu> <N>
# Prints one line per wrong run and `REPEAT: <wrong>/<N> wrong`.
include(joinpath(@__DIR__, "ka_probes.jl"))
probe = PROBES[ARGS[1]]; mode = ARGS[2] == "Forward" ? Forward : Reverse
T = getfield(Base, Symbol(ARGS[3])); n = parse(Int, ARGS[5])
backend, ArrayT = ARGS[4] == "cpu" ? (CPU(), Array) : (oneAPIBackend(), oneArray)
wrong = 0
for i in 1:n
    ok = probe(backend, ArrayT, T, mode)
    ok || (global wrong += 1; println("run $i wrong"))
end
println("REPEAT: $wrong/$n wrong")
