mutable struct LaplaceAbilityTracker{AbilityEstimatorT <: DistributionAbilityEstimator} <:
       AbilityTracker
    ability_estimator::AbilityEstimatorT
    optimizer::OneDimOptimOptimizer
    cur_ability::Union{Normal, Nothing}
end

function LaplaceAbilityTracker(ability_estimator, optimizer)
    @warn "LaplaceAbilityTracker is a work in progress, and will not accelerate anything yet."
    LaplaceAbilityTracker(ability_estimator, optimizer, nothing)
end

laplace_precision(logdensity, mode) =
    -DI.second_derivative(logdensity, DI.AutoForwardDiff(), mode)

function track!(responses, tracker::LaplaceAbilityTracker)
    logdensity = logpdf(tracker.ability_estimator, responses)
    mode = tracker.optimizer(logdensity)
    tracker.cur_ability = Normal(mode, inv(sqrt(laplace_precision(logdensity, mode))))
end
