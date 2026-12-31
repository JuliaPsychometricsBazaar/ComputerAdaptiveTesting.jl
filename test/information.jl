module InformationTests

using Test
using LinearAlgebra: det, tr
using FittedItemBanks
using ComputerAdaptiveTesting.Aggregators
using ComputerAdaptiveTesting.NextItemRules
using ComputerAdaptiveTesting.Responses

struct CountingEstimator{T} <: PointAbilityEstimator
    θ::T
    calls::Base.RefValue{Int}
end

function (est::CountingEstimator)(::TrackedResponses)
    est.calls[] += 1
    est.θ
end

@testset "Scalar information and category contributions" begin
    bank = ItemBank4PL([-0.5, 0.3], [1.1, 0.9], [0.2, 1.0], [0.1, 0.0])
    history = TrackedResponses(BareResponses(ResponseType(bank)), bank)
    θ = 0.4
    point = CountingEstimator(θ, Ref(0))
    ir = ItemResponse(bank, 1)
    reference = expected_item_information(ir, θ, AutomaticOnly())
    @test compute_criteria(InformationItemCriterion(point), history) ≈ [-reference, 0.0]
    for category in (ObservedInformationPointwiseItemCategoryCriterion(),
            RawEmpiricalInformationPointwiseItemCategoryCriterion(),
            EmpiricalInformationPointwiseItemCategoryCriterion())
        total = TotalItemInformation(category)
        @test compute_criterion(total, ir, θ) ≈ -reference
        @test sum(NextItemRules.compute_criterion_vec(category, ir, θ)) ≈ -reference
        @test iszero(compute_criterion(total, ItemResponse(bank, 2), θ))
    end
    observed = ObservedInformationPointwiseItemCategoryCriterion()
    @test compute_criterion(observed, ir, θ, true) ≈
          -resp(ir, true, θ) * observed_item_information(ir, true, θ)
end

@testset "Information scans" begin
    slopes = [1.0 0.0 1.0 -0.5; 0.0 1.0 0.5 1.5]
    bank = ItemBank4PL(zeros(4), slopes, 0.15, 0.05)
    history = TrackedResponses(BareResponses(ResponseType(bank)), bank)
    point = CountingEstimator([0.3, -0.2], Ref(0))
    for (rule, scalarize) in ((DRuleItemCriterion(point), det), (TRuleItemCriterion(point), tr))
        empty!(history.responses)
        for n in 0:2
            n > 0 && add_response!(history, Response(ResponseType(bank), n, isodd(n)))
            point.θ[1] = 0.3 + n
            dense = [expected_item_information(ItemResponse(bank, i), point.θ, AutomaticOnly())
                     for i in eachindex(bank)]
            A = sum(dense[1:n]; init = zeros(2, 2))
            expected = [-scalarize(A + info) for info in dense]
            point.calls[] = 0
            @test compute_criteria(rule, history) ≈ expected atol = 1e-14
            @test point.calls[] == 1
            state = init_thread(rule, history)
            @test state.accumulated ≈ A
            if scalarize === det
                @test isnothing(state.summary) == (n < 2)
            end
            @test compute_criterion(rule, state, history, 3) ≈ expected[3] atol = 1e-14
            @test state.accumulated ≈ A
            @test compute_multi_criterion(rule.criteria, init_thread(rule.criteria, history),
                history, 3) ≈ A + dense[3]
        end
        pop_response!(history)
        @test init_thread(rule, history).accumulated ≈
              expected_item_information(ItemResponse(bank, 1), point.θ)
    end
end

@testset "Absolute D and T scores with custom history and dense fallback" begin
    bank = ItemBank2PL(zeros(2), [1.0 4.0; 0.0 -8.0])
    history = TrackedResponses(BareResponses(ResponseType(bank), [1], [false]), bank)
    point = CountingEstimator(zeros(2), Ref(0))
    calls = Ref(0)
    function known(ir, value, θ)
        calls[] += 1
        @test value === false
        [3.0 1.0; 1.0 2.0]
    end
    dense(ir, θ) = expected_item_information(ir, θ, AutomaticOnly())
    for candidate in (expected_item_information_factor, dense)
        criteria = InformationMatrixCriteria(point, known, candidate)
        for (scalarizer, score) in ((DeterminantScalarizer(), -77.0), (TraceScalarizer(), -25.0))
            c = ScalarizedItemCriterion(criteria, scalarizer)
            calls[] = 0
            @test last(compute_criteria(c, history)) ≈ score
            @test calls[] == 1
            @test compute_criterion(c, history, 2) ≈ score
        end
    end
end

end
