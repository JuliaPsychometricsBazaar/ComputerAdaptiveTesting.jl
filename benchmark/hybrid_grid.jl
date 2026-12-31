# Run with Julia 1.13 and the test environment. Optionally pass the CATExperiments
# fixture (a serialized named tuple with bank and ys) and an output directory:
# julia --threads=1,0 --project=test benchmark/hybrid_grid.jl [fixture.jls] [output]
using ComputerAdaptiveTesting, FittedItemBanks, Distributions
using ComputerAdaptiveTesting: Aggregators, NextItemRules, Stateful
using ComputerAdaptiveTesting.Aggregators
using ComputerAdaptiveTesting.Responses
using ComputerAdaptiveTesting.NextItemRules
using PsychometricsBazaarBase: Integrators
using Random, Statistics, Serialization, InteractiveUtils, TOML

VERSION.major == 1 && VERSION.minor == 13 || error("Use Julia 1.13 for these measurements")
const OUT = length(ARGS) >= 2 ? ARGS[2] : joinpath(homedir(), ".scratch", "hybrid-grid-benchmark")
mkpath(OUT)
function data()
    !isempty(ARGS) && return deserialize(ARGS[1])
    rng = Xoshiro(42)
    n = 100_000
    guesses, slips = 0.2rand(rng, n), 0.2rand(rng, n)
    bank = ItemBank4PL(randn(rng, n), exp.(0.3randn(rng, n)), guesses, slips)
    (; bank, ys=[true,false,false,true,true,false,false,false,false,false])
end
function makecat(mode, bank, ys)
    grid = Integrators.FixedGridIntegrator(collect(range(-4.,4.;length=33)))
    dist = PosteriorAbilityEstimator(mode === :linear ? LinSpace() : LogSpace())
    tracker = mode === :linear ? GriddedAbilityTracker(dist,grid) :
        LogGridAbilityTracker(dist,grid,mode === :hybrid ? LinearEvaluation() : LogEvaluation())
    integral = AbilityIntegrator(grid,tracker)
    point = MeanAbilityEstimator(dist,integral)
    rule = ItemCriterionRule(point,AbilityVariance(dist,integral))
    rules = preallocate(CatRules(;next_item=rule,ability_estimator=point,
        termination_condition=TerminationConditions.RunForever()))
    cat = Stateful.StatefulCat(rules,bank)
    for i in 1:10
        Stateful.add_response!(cat,i,ys[i])
    end
    cat
end
scan(cat, ::Val{:fused}) = Stateful.next_item(cat)
function scan(cat, ::Val{:generic})
    h=cat.tracked_responses[]
    c=cat.rules.next_item.criterion
    NextItemRules.exhaustive_search(c,Speculator(h,1),h,h.item_bank)[1]
end
@noinline timed_scan(cat::C, path::P) where {C, P} = @timed scan(cat, path)

function scores(cat, path)
    h=cat.tracked_responses[]; c=cat.rules.next_item.criterion
    state=path === :fused ? init_thread(c,h) : Speculator(h,1)
    [compute_criterion(c,state,h,i) for i in eachindex(h.item_bank)]
end
function dump_ir(name, cat)
    h=cat.tracked_responses[]; c=cat.rules.next_item.criterion
    state=init_thread(c,h); ir=ItemResponse(h.item_bank,11)
    args=(c.criterion,state,ir,state.scratch)
    open(joinpath(OUT,name*"-candidate.ll"),"w") do io
        code_llvm(io,NextItemRules.candidate_expected_variance,Tuple{map(typeof,args)...}; debuginfo=:source)
    end
    spec=Speculator(h,1)
    args=(c,spec,h,11)
    open(joinpath(OUT,name*"-generic.ll"),"w") do io
        code_llvm(io,compute_criterion,Tuple{map(typeof,args)...}; debuginfo=:source)
    end
end
function main()
    fixture=data(); rng=Xoshiro(20261130)
    correctness=Dict{String,Any}(); summary=Dict{String,Any}()
    open(joinpath(OUT,"samples.csv"),"w") do io
        println(io,"items,round,mode,path,seconds,bytes,compile_seconds,recompile_seconds,gc_seconds,item")
        for n in (32,1000,10000,100000)
            bank=FittedItemBanks.subset(fixture.bank,1:n)
            cats=Dict(mode=>makecat(mode,bank,fixture.ys) for mode in (:linear,:log,:hybrid))
            variants=[(mode,path) for mode in (:linear,:log,:hybrid) for path in (:fused,:generic)]
            values=Dict((mode,path)=>scores(cats[mode],path) for (mode,path) in variants)
            reference=values[(:log,:generic)]
            correctness[string(n)]=Dict(string(mode,"_",path)=>maximum(abs.((values[(mode,path)].-reference)./reference)) for (mode,path) in variants)
            selected=unique(scan(cats[mode],Val(path)) for (mode,path) in variants)
            @assert length(selected)==1
            for (mode,path) in variants
                timed_scan(cats[mode],Val(path))
            end
            GC.gc()
            samples=Dict(v=>Float64[] for v in variants)
            bytes=Dict(v=>Int[] for v in variants)
            for round in 1:15, (mode,path) in shuffle(rng,variants)
                t=timed_scan(cats[mode],Val(path))
                push!(samples[(mode,path)],t.time)
                push!(bytes[(mode,path)],t.bytes)
                println(io,join((n,round,mode,path,t.time,t.bytes,t.compile_time,t.recompile_time,t.gctime,t.value),','))
                flush(io)
            end
            summary[string(n)]=Dict(string(mode,"_",path)=>Dict("median_ms"=>1000median(samples[(mode,path)]),
                "median_bytes"=>median(bytes[(mode,path)])) for (mode,path) in variants)
            println(n," ",summary[string(n)]);flush(stdout)
            if n==1000
                for (mode,cat) in cats
                    dump_ir(string(mode),cat)
                end
            end
        end
    end
    open(joinpath(OUT,"results.toml"),"w") do io
        TOML.print(io,Dict("julia"=>string(VERSION),"summary"=>summary,"maximum_relative_error"=>correctness))
    end
end
main()
