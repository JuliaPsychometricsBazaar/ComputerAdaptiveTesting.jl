using ComputerAdaptiveTesting.Comparison: CatComparisonConfig,
    ReplayResponsesExecutionStrategy, SelfResetSystem, run_comparison

@testset "Replay response history across CAT systems" begin
    item_bank = ItemBank2PL(zeros(4), ones(4))
    replay = BareResponses(ResponseType(item_bank), [3, 1], [false, true])
    rules = CatRules(RunForever(), Dummy.DummyAbilityEstimator(0.0), RandomNextItemRule())
    builds = Dict(:rebuild => 0, :reset => 0)
    function build_cat(name, bank)
        @test bank === item_bank
        builds[name] += 1
        return Stateful.StatefulCat(rules, bank)
    end

    response_counts = Dict(:rebuild => Int[], :reset => Int[])
    function record_replay(info)
        @test info.cat isa Stateful.StatefulCat
        history = Stateful.get_responses(info.cat)
        @test info.items_answered == length(history)
        @test history.indices == replay.indices[1:info.items_answered]
        @test history.values == replay.values[1:info.items_answered]
        @test info.next_item in 1:length(item_bank)
        push!(response_counts[info.system], length(history))
    end

    config = CatComparisonConfig(;
        systems = Dict(
            :rebuild => bank -> build_cat(:rebuild, bank),
            :reset => SelfResetSystem(bank -> build_cat(:reset, bank)),
        ),
        strategy = ReplayResponsesExecutionStrategy(item_bank, replay),
        phases = (; after_next_item = record_replay),
    )
    for run in 1:2
        run_comparison(config)
        @test response_counts[:rebuild] == [0, 1, 2]
        @test response_counts[:reset] == [0, 1, 2]
        @test builds[:rebuild] == run
        @test builds[:reset] == 1
        foreach(empty!, values(response_counts))
    end
end
