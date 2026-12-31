using Random
using ComputerAdaptiveTesting
using ComputerAdaptiveTesting.Aggregators
using ComputerAdaptiveTesting.TerminationConditions
using ComputerAdaptiveTesting.Sim
using FittedItemBanks
using FittedItemBanks.DummyData: dummy_full

include("./dummy.jl")
using .Dummy

@testset "Smoke test 1d" begin
    (item_bank, abilities, true_responses) = dummy_full(
        Random.Xoshiro(42),
        ItemBank3PL;
        num_questions = 4,
        num_testees = 2
    )

    function test1d(ability_estimator, bits...)
        rules = CatRules(
            FixedLength(2),
            ability_estimator,
            bits...
        )
        for testee_idx in axes(true_responses, 2)
            responses, ability = run_cat(
                CatLoop(
                    rules = rules,
                    get_response = auto_responder(@view true_responses[:, testee_idx])
                ),
                item_bank
            )
            # Test CAT has run to termination condition
            @test length(responses.indices) == 2 && length(responses.values) == 2
            # Test ability within integral/optimization domain
            # TODO: Should mode ability estimator be made to return something in range?
            if !(ability_estimator isa ModeAbilityEstimator) &&
               !(ability_estimator isa Dummy.DummyAbilityEstimator)
                @test -6.1 < ability < 6.1
            end
        end
    end
    for (criterion_needed, mk_criterion) in Dummy.criteria_1d
        for stuff in Dummy.get_stuffs(Set(criterion_needed))
            if stuff == NamedTuple()
                continue
            end
            criterion = mk_criterion(stuff)
            test1d(stuff.est, criterion)
        end
    end
end
