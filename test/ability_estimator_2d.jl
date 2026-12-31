using ComputerAdaptiveTesting
using ComputerAdaptiveTesting.Aggregators
using FittedItemBanks
using ComputerAdaptiveTesting.Responses
using ComputerAdaptiveTesting.NextItemRules
using ComputerAdaptiveTesting.TerminationConditions
using ComputerAdaptiveTesting.Sim
using PsychometricsBazaarBase.Integrators
using PsychometricsBazaarBase.Optimizers
using Distributions: MvNormal, ScalMat

"""
First 4 questions are centered on ability 1.
The next ones are used to sanity check information/variance.
"""
function mk_dummy_2d_data()
    item_bank = ItemBank2PL(
        [0.8, 0.9, 1.1, 1.2, 0.99, 0.0, 0.99, 0.99],
        [1.0 1.0 1.0 1.0 1.0 1.0 2.0 1.0;
         1.0 1.0 1.0 1.0 1.0 1.0 1.0 2.0]
    )
    responses = BareResponses(
        ResponseType(item_bank),
        [1, 2, 3, 4],
        [false, false, true, true]
    )
    (item_bank, responses)
end

item_bank_2d, responses_2d = mk_dummy_2d_data()
tracked_responses_2d = TrackedResponses(responses_2d, item_bank_2d, NullAbilityTracker())

integrator_2d = AbilityIntegrator(MultiDimFixedGKIntegrator([-6.0, -6.0], [6.0, 6.0], 61))
optimizer_2d = AbilityOptimizer(MultiDimOptimOptimizer(
    [-6.0, -6.0], [6.0, 6.0], NelderMead()))
lh_est_2d = LikelihoodAbilityEstimator()
pa_est_2d = PosteriorAbilityEstimator(MvNormal([1.0, 1.0], ScalMat(2, 0.2)))
eap_2d = MeanAbilityEstimator(pa_est_2d, integrator_2d)
map_2d = ModeAbilityEstimator(pa_est_2d, optimizer_2d)
mle_mean_2d = MeanAbilityEstimator(lh_est_2d, integrator_2d)
mle_mode_2d = ModeAbilityEstimator(lh_est_2d, optimizer_2d)

@testset "abilest_2d" begin
    @testset "Estimator: 2 dim MAP" begin
        @test map_2d(tracked_responses_2d)≈[1.0, 1.0] atol=0.001
    end

    @testset "Estimator: 2 dim EAP" begin
        @test eap_2d(tracked_responses_2d)≈[1.0, 1.0] atol=0.001
    end

    @testset "Estimator: 2 mle mean" begin
        ans = mle_mean_2d(tracked_responses_2d)
        @test ans[1] - ans[2]≈0.0 atol=0.001
    end

    @testset "Estimator: 2 mle mode" begin
        ans = mle_mode_2d(tracked_responses_2d)
        @test ans[1] + ans[2]≈2.0 atol=0.001
    end

    @testset "One-row banks retain vector abilities and category labels" begin
        θ = 0.4
        for model in (a -> ItemBank2PL([0.3], a),
                a -> GRMItemBank(; thresholds = [[-0.5, 1.0]], discriminations = a))
            scalar = ItemResponse(model([1.2]), 1)
            bank = model(reshape([1.2], 1, 1))
            info = NextItemRules.expected_item_information(ItemResponse(bank, 1), [θ])
            @test size(info) == (1, 1)
            @test only(info) ≈ NextItemRules.expected_item_information(scalar, θ)
        end
        bank = GRMItemBank(; thresholds = [[-0.5, 1.0]], discriminations = reshape([1.2, 0.7], 2, 1))
        history = BareResponses(ResponseType(bank), [1], [3])
        ability = [0.4, -0.5]
        @test NextItemRules.responses_information(bank, history, ability) ≈
              observed_item_information(ItemResponse(bank, 1), 3, ability)
    end

    @testset "3PL information under both linear parameterizations" begin
        bank = ItemBank3PL([0.3], reshape([1.2, 0.7], 2, 1), 0.2)
        θ = [0.4, -0.5]
        expected = expected_item_information(ItemResponse(bank, 1), θ, AutomaticOnly())
        for model in (bank, reparameterize(SlopeIntercept, bank))
            ir = ItemResponse(model, 1)
            @test NextItemRules.alt_expected_mirt_3pl_item_information(ir, θ) ≈ expected
        end
    end

    @testset "2 dim information higher closer to current estimate" begin
        information_matrix_criteria = InformationMatrixCriteria(mle_mean_2d)
        information_criterion = ScalarizedItemCriterion(
            information_matrix_criteria, DeterminantScalarizer())

        # Item closer to the current estimate (1, 1)
        close_item = 5
        # Item further from the current estimate
        far_item = 7

        close_info = compute_criterion(
            information_criterion, tracked_responses_2d, close_item)
        far_info = compute_criterion(information_criterion, tracked_responses_2d, far_item)

        @test close_info > far_info
    end

    @testset "2 dim variance smaller closer to current estimate" begin
        covariance_state_criterion = AbilityCovarianceStateMultiCriterion(
            lh_est_2d, integrator_2d)
        variance_criterion = ScalarizedStateCriterion(
            covariance_state_criterion, DeterminantScalarizer())
        variance_item_criterion = ExpectationBasedItemCriterion(
            mle_mean_2d, variance_criterion)

        # Item closer to the current estimate (1, 1)
        close_item = 5
        # Item further from the current estimate
        far_item = 6

        close_var = compute_criterion(
            variance_item_criterion, tracked_responses_2d, close_item)
        far_var = compute_criterion(variance_item_criterion, tracked_responses_2d, far_item)

        @test close_var < far_var
    end

    @testset "2 dim variance is whack with trace scalarizer" begin
        covariance_state_criterion = AbilityCovarianceStateMultiCriterion(
            lh_est_2d, integrator_2d)
        variance_criterion = ScalarizedStateCriterion(
            covariance_state_criterion, TraceScalarizer())
        variance_item_criterion = ExpectationBasedItemCriterion(
            mle_mean_2d, variance_criterion)

        # Item closer to the current estimate (1, 1)
        close_item = 5
        # Item further from the current estimate
        far_item = 6

        close_var = compute_criterion(
            variance_item_criterion, tracked_responses_2d, close_item)
        far_var = compute_criterion(variance_item_criterion, tracked_responses_2d, far_item)

        @test far_var < close_var
    end
end
