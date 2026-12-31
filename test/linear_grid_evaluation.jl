module LinearGridEvaluationTests
using Test
using Distributions: Normal, Logistic, MvNormal, pdf
using FittedItemBanks
using ComputerAdaptiveTesting: Aggregators, NextItemRules
using ComputerAdaptiveTesting.Aggregators
using ComputerAdaptiveTesting.Responses
using ComputerAdaptiveTesting.NextItemRules
using ComputerAdaptiveTesting.NextItemRules: StateCriterion
using PsychometricsBazaarBase: Integrators
using PsychometricsBazaarBase.Integrators: FixedGridIntegrator, intval

function setup(::Type{T}=Float64; bank=CdfItemBank(Logistic(zero(T), one(T));
        difficulties = T[-1, 0, 1, 2], discriminations = T[1, 1.5, 0.8, 1.2]),
        grid=FixedGridIntegrator(collect(range(T(-4), T(4); length=33))),
        dist=PosteriorAbilityEstimator(Normal(zero(T), one(T)), LogSpace())) where {T}
    tracker = LogGridAbilityTracker(dist, grid, LinearEvaluation())
    integral = LogGridIntegrator(tracker)
    history = TrackedResponses(BareResponses(ResponseType(bank)), bank, tracker)
    track!(history)
    (; bank, grid, dist, tracker, integral, history)
end

# A rule unrelated to moments exercises the ordinary speculation interface.
struct AboveThreshold{D,I,T} <: StateCriterion
    dist::D
    integral::I
    threshold::T
end
NextItemRules.compute_criterion(c::AboveThreshold, h::TrackedResponses) =
    expectation(x -> x > c.threshold, 0, c.integral, c.dist, h)

struct CountingBank{B} <: AbstractItemBank
    inner::B
    log_calls::Base.RefValue{Int}
    linear_calls::Base.RefValue{Int}
end
Base.length(b::CountingBank) = length(b.inner)
FittedItemBanks.DomainType(b::CountingBank) = DomainType(b.inner)
FittedItemBanks.ResponseType(b::CountingBank) = ResponseType(b.inner)
function FittedItemBanks.resp(ir::ItemResponse{<:CountingBank}, r, x)
    ir.item_bank.linear_calls[] += 1
    resp(ItemResponse(ir.item_bank.inner, ir.index), r, x)
end
function FittedItemBanks.log_resp(ir::ItemResponse{<:CountingBank}, r, x)
    ir.item_bank.log_calls[] += 1
    FittedItemBanks.log_resp(ItemResponse(ir.item_bank.inner, ir.index), r, x)
end

function check_integrals(s, h)
    xs = Integrators.get_grid(s.grid)
    weights = pdf(s.dist, h).(xs)
    mass = sum(weights)
    reference(f) = sum(weights .* f.(xs)) / mass
    tol = eltype(s.tracker.density.weights) === Float32 ? 3e-6 : 2e-12
    @test expectation(identity, 0, s.integral, s.dist, h) ≈ reference(identity) atol=tol
    @test variance(s.integral, s.dist, h) ≈ reference(x -> (x-reference(identity))^2) rtol=tol
    @test Float64(normdenom(s.integral, s.dist, h)) ≈ mass rtol=tol
    @test Float64(intval(s.integral(x -> -one(x), 0, s.dist, h))) ≈ -mass rtol=tol
    @test Float64.(intval(s.integral(x -> [x x^2; -one(x) one(x)], 4, s.dist, h))) ≈
        mass .* reference(x -> [x x^2; -one(x) one(x)]) atol=tol
    @test expectation(x -> [x, x^2], 2, s.integral, s.dist, h) ≈ reference(x -> [x, x^2]) atol=tol
    @test expectation(identity, 0, s.integral, s.dist, h, 2normdenom(s.integral, s.dist, h)) ≈
        reference(identity)/2 atol=tol
    # Explicit denominators also change the centering mean.
    mu = reference(identity)/2
    @test variance(s.integral, s.dist, h, 2normdenom(s.integral, s.dist, h)) ≈
        reference(x -> (x-mu)^2)/2 atol=tol
    @test response_expectation(s.dist, s.integral, h, 3) ≈
        [reference(x -> resp(ItemResponse(s.bank, 3), r, x)) for r in responses(ItemResponse(s.bank, 3))] rtol=tol
end

@testset "Log storage with general linear evaluation" begin
    @testset "Types, integration, replacement, nesting and commits: $T" for T in (Float32, Float64, BigFloat)
        s = setup(T)
        @test s.tracker.evaluation === LinearEvaluation()
        @test s.integral.evaluation === LinearEvaluation()
        @test eltype(s.tracker.density.weights) === T
        add_response!(s.history, Response(ResponseType(s.bank), 1, true))
        add_response!(s.history, Response(ResponseType(s.bank), 2, false))
        before = deepcopy(s.tracker.density)
        check_integrals(s, s.history)
        spec = Speculator(s.history, 1)
        @test spec.responses.ability_tracker.density isa Aggregators.LinearGridDensity
        @test spec.responses.ability_tracker.scratch.weights !== s.tracker.density.weights
        for r in (true, false, true)
            replace_speculation!(spec, [3], [r])
            check_integrals(s, spec.responses)
            @test eltype(spec.responses.ability_tracker.density.weights) === T
        end
        child = Speculator(spec.responses, 1)
        replace_speculation!(child, [4], [false])
        check_integrals(s, child.responses)
        @test child.responses.ability_tracker.scratch.weights !== spec.responses.ability_tracker.scratch.weights
        check_integrals(s, spec.responses)
        empty_spec = Speculator(child.responses, 0)
        replace_speculation!(empty_spec, Int[], Bool[])
        check_integrals(s, empty_spec.responses)
        @test s.tracker.density.log_values == before.log_values
        @test s.tracker.density.weights == before.weights
        add_response!(s.history, Response(ResponseType(s.bank), 3, true))
        check_integrals(s, s.history)
        pop_response!(s.history)
        @test s.tracker.density.log_values ≈ before.log_values
        empty!(s.history)
        check_integrals(s, s.history)
    end

    @testset "General criterion and fused MEPV" begin
        for T in (Float32, Float64)
            s = setup(T)
            add_response!(s.history, Response(ResponseType(s.bank), 1, true))
            point = MeanAbilityEstimator(s.dist, s.integral)
            variance_rule = ExpectationBasedItemCriterion(PointResponseExpectation(point), AbilityVariance(s.dist, s.integral))
            prepared = init_thread(variance_rule, s.history)
            @test prepared isa NextItemRules.PreparedGridMEPV
            @test prepared.density isa Vector{T}
            @test prepared.scratch isa NTuple{2, Vector{T}}
            generic = Speculator(s.history, 1)
            log_integral = LogGridIntegrator(s.grid)
            reference = ExpectationBasedItemCriterion(PointResponseExpectation(MeanAbilityEstimator(s.dist, log_integral)),
                AbilityVariance(s.dist, log_integral))
            for i in eachindex(s.bank)
                a = compute_criterion(variance_rule, prepared, s.history, i)
                b = compute_criterion(variance_rule, generic, s.history, i)
                c = compute_criterion(reference, generic, s.history, i)
                @test a isa T
                @test a ≈ b rtol=3e-6
                @test a ≈ c rtol=3e-6
            end
            for expectation_rule in (PointResponseExpectation(point), DistributionResponseExpectation(s.dist, s.integral))
                rule = ExpectationBasedItemCriterion(expectation_rule, AboveThreshold(s.dist, s.integral, T(0.2)))
                spec = init_thread(rule, s.history)
                @test spec isa Speculator
                for i in eachindex(s.bank)
                    probs = response_expectation(expectation_rule, s.history, i)
                    expected = sum(zip(probs, responses(ItemResponse(s.bank, i)))) do (p, r)
                        h = TrackedResponses(deepcopy(s.history.responses), s.bank)
                        add_response!(h, Response(ResponseType(s.bank), i, r))
                        p * expectation(x -> x > T(0.2), 0, log_integral, s.dist, h)
                    end
                    @test compute_criterion(rule, spec, s.history, i) ≈ expected rtol=3e-6
                end
            end
        end
    end

    @testset "Untracked, mismatched estimator, configuration and promotion" begin
        s=setup(Float32)
        grid, dist = s.grid, s.dist
        @test LogGridIntegrator(grid).evaluation === LogEvaluation()
        @test AbilityIntegrator(grid, dist, LinearEvaluation()).tracker.evaluation === LinearEvaluation()
        @test AbilityTracker(LogGridAbilityTracker, dist, grid, LinearEvaluation()).evaluation === LinearEvaluation()
        @test AbilityTracker(GriddedAbilityTracker, dist, grid, LinearEvaluation()).evaluation === LinearEvaluation()
        inherited = MeanAbilityEstimator(dist, s.integral)
        @test AbilityIntegrator(inherited) === s.integral
        @test preallocate(s.integral) === s.integral
        untracked = LogGridIntegrator(grid, LinearEvaluation())
        untracked_point = MeanAbilityEstimator(dist, untracked)
        @test AbilityIntegrator(untracked_point) === untracked
        @test MeanAbilityEstimator(dist, grid, LinearEvaluation()).integrator.evaluation === LinearEvaluation()
        @test LogGridIntegrator(LinearEvaluation(), s.tracker).tracker === s.tracker
        @test_throws ArgumentError LogGridIntegrator(s.tracker, LogEvaluation())
        spec=Speculator(s.history, 1)
        replace_speculation!(spec, [1], [true])
        for integral in (LogGridIntegrator(grid, LinearEvaluation()), s.integral)
            other=PosteriorAbilityEstimator(Normal(0.5f0, 1.2f0), LogSpace())
            reference=LogGridIntegrator(grid)
            @test expectation(identity, 0, integral, other, spec.responses) ≈
                expectation(identity, 0, reference, other, spec.responses) rtol=3e-6
        end
        # A double-precision bank widens a Float32 empty-history density only
        # when its first hypothetical response is evaluated.
        mixed=setup(Float32; bank=ItemBank2PL([-1.,0.,1.,2.], [1.,1.5,0.8,1.2]))
        spec=Speculator(mixed.history, 1)
        replace_speculation!(spec, [1], [true])
        @test eltype(spec.responses.ability_tracker.density.weights) === Float64
        check_integrals(mixed, spec.responses)
        @test eltype(mixed.tracker.density.weights) === Float32
    end


    @testset "Multidimensional, nominal and tabulated grids" begin
        xs = [[x, y] for x in -2.:1.:2. for y in -2.:1.:2.]
        grid = FixedGridIntegrator(xs)
        dist = PosteriorAbilityEstimator(MvNormal(zeros(2), ones(2)), LogSpace())
        banks = (ItemBank2PL([0.], reshape([1., 0.5], 2, 1)),
            NominalItemBank(; ranks = [[-1.0, 0.0, 1.0]],
                discriminations = reshape([1.0, 0.5], 2, 1), cut_points = [[-0.5, 0.0, 0.5]]))
        for bank in banks
            s = setup(; bank, grid, dist)
            spec = Speculator(s.history, 1)
            for r in responses(ItemResponse(bank, 1))
                replace_speculation!(spec, [1], [r])
                h = spec.responses
                p = pdf(dist, h).(xs)
                p ./= sum(p)
                mu = sum(p .* xs)
                cov = sum(w * (x-mu) * (x-mu)' for (w,x) in zip(p,xs))
                @test expectation(identity, 2, s.integral, dist, h) ≈ mu atol=1e-14
                @test Aggregators.covariance_matrix(s.integral, dist, h) ≈ cov
                expected = sum(w * resp_vec(ItemResponse(bank,1),x) for (w,x) in zip(p,xs))
                @test response_expectation(dist, s.integral, h, 1) ≈ expected
            end
        end
        points = DichotomousPointsItemBank([-1.,0.,1.], reshape([0.2,0.4,0.8], :,1))
        for bank in (points, DichotomousPointsWithLogsItemBank(points))
            s=setup(; bank, grid=FixedGridIntegrator(points.xs), dist=LikelihoodAbilityEstimator(LogSpace()))
            spec=Speculator(s.history,1)
            replace_speculation!(spec,[1],[true])
            @test expectation(identity,0,s.integral,s.dist,spec.responses) ≈ 0.6/1.4
            @test response_expectation(s.dist,s.integral,spec.responses,1) ≈ [sum([0.2,0.4,0.8] .* [0.8,0.6,0.2]), sum(abs2, [0.2,0.4,0.8])] ./ 1.4
        end
        nominal = NominalItemBank(; ranks = [[-1.0, 0.0, 1.0]],
            discriminations = [1.0], cut_points = [[-0.5, 0.0, 0.5]])
        s=setup(; bank=nominal)
        point=MeanAbilityEstimator(s.dist,s.integral)
        rule=ExpectationBasedItemCriterion(PointResponseExpectation(point),AbilityVariance(s.dist,s.integral))
        prepared=init_thread(rule,s.history)
        generic=Speculator(s.history,1)
        @test compute_criterion(rule,prepared,s.history,1) ≈ compute_criterion(rule,generic,s.history,1)
    end

    @testset "Only commits evaluate native response logs" begin
        bank=CountingBank(ItemBank2PL([-1.,0.,1.,2.],ones(4)),Ref(0),Ref(0))
        s=setup(;bank)
        add_response!(s.history,Response(ResponseType(bank),1,true))
        committed_calls=bank.log_calls[]
        @test committed_calls > 0
        trackers=Aggregators.ConsAbilityTracker(s.tracker,NullAbilityTracker())
        h=TrackedResponses(s.history.responses,bank,trackers)
        spec=Speculator(h,1)
        replace_speculation!(spec,[2],[false])
        variance(s.integral,s.dist,spec.responses)
        response_expectation(s.dist,s.integral,spec.responses,3)
        child=Speculator(spec.responses,1)
        replace_speculation!(child,[4],[true])
        variance(s.integral,s.dist,child.responses)
        @test bank.log_calls[] == committed_calls
        @test bank.linear_calls[] > 0
        add_response!(s.history,Response(ResponseType(bank),2,false))
        @test bank.log_calls[] > committed_calls
    end

    @testset "Long committed history retains logs and absolute scale" begin
        s=setup()
        for i in 1:2000
            add_response!(s.history, Response(ResponseType(s.bank), 2, isodd(i)))
        end
        @test all(iszero, pdf(s.dist, s.history).(Integrators.get_grid(s.grid)))
        @test isfinite(log(normdenom(s.integral, s.dist, s.history)))
        spec=Speculator(s.history, 1)
        replace_speculation!(spec, [1], [false])
        ref=LogGridIntegrator(s.grid)
        @test variance(s.integral, s.dist, spec.responses) ≈ variance(ref, s.dist, spec.responses) rtol=1e-10
        @test log(normdenom(s.integral, s.dist, spec.responses)) ≈ log(normdenom(ref, s.dist, spec.responses))
        @test eltype(s.tracker.density.log_values) === Float64
    end
end
end
