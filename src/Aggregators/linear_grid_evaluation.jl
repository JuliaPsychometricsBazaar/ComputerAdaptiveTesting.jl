# A temporary weighted density. Its weights need not sum to one; scale preserves
# the absolute density without converting its potentially tiny mass to a float.
# LogGridWeights remains the authoritative representation of committed history.
struct LinearGridDensity{W <: AbstractVector, M}
    weights::W
    scale::M
end

grid_evaluation_policy(tracker::LogGridAbilityTracker) = tracker.evaluation
evaluation_density(::LogEvaluation, density) = density
evaluation_density(::LinearEvaluation, density::LinearGridDensity) = density
evaluation_density(::LinearEvaluation, density::LogGridWeights) =
    LinearGridDensity(density.weights, grid_mass(density))

Integrators.grid_mass(density::LinearGridDensity) = density.scale * sum(density.weights)
Integrators.scale_grid_value(value, density::LinearGridDensity) =
    Logarithmic.(value) .* grid_mass(density)
function Integrators.weighted_grid_mean(f::F, grid, density::LinearGridDensity) where {F}
    weighted_grid_sum(f, grid, density.weights) / sum(density.weights)
end
function Integrators.weighted_grid_moments(grid, density::LinearGridDensity;
        denominator=nothing)
    divisor = denominator === nothing ? nothing : denominator * sum(density.weights)
    weighted_grid_moments(grid, density.weights; denominator=divisor)
end

# The generic Speculator can change representation at its first log-backed level.
# Further levels inherit linear weights, with a separate reusable buffer per level.
function speculation_density(tracker::LogGridAbilityTracker)
    evaluation_density(tracker.evaluation, tracker.density)
end
StackedGridAbilityTracker(parent, density::LinearGridDensity, start) =
    StackedGridAbilityTracker{typeof(parent), LinearGridDensity}(
        parent, density, deepcopy(density), start)

function grid_delta_density!(scratch::LinearGridDensity, tracker::LogGridAbilityTracker,
        density, responses, start)
    parent = evaluation_density(LinearEvaluation(), density)
    if start > length(responses)
        return LinearGridDensity(copy_grid_buffer!(scratch.weights, parent.weights), parent.scale)
    end
    delta = response_view(responses.responses, start:length(responses))
    factors = grid_delta_values(AbilityLikelihood(responses.item_bank, delta),
        Integrators.get_grid(tracker.integrator))
    weights = update_grid_buffer!(scratch.weights, *, parent.weights, factors)
    LinearGridDensity(weights, parent.scale)
end

cached_evaluation_density(::GridEvaluationPolicy, tracker, est, history, backend) =
    cached_grid_density(tracker, est, history, backend)

# Without a matching cache, rebuild only committed history in log space, then
# apply the hypothetical suffix in linear space. This also covers untracked
# integrators and a different estimator used by a wrapped criterion.
function cached_evaluation_density(::LinearEvaluation, tracker, est, history, backend)
    cached = matching_evaluation_density(tracker, est, history)
    cached === nothing || return cached
    linear_history_density(response_delta_style(est), est, history, backend)
end
matching_evaluation_density(::Nothing, est, history) = nothing
function matching_evaluation_density(tracker::LogGridAbilityTracker, est, history)
    est === tracker.ability_estimator ? speculative_density(tracker, history.ability_tracker) : nothing
end
linear_history_density(::NoResponseDelta, est, history, backend) =
    evaluation_density(LinearEvaluation(), grid_density(est, history, backend))
function linear_history_density(::MultiplicativeResponseDelta, est, history, backend)
    start = pending_start(history)
    committed = TrackedResponses(response_view(history.responses, 1:(start - 1)), history.item_bank)
    parent = evaluation_density(LinearEvaluation(), grid_density(est, committed, backend))
    start > length(history) && return parent
    delta = response_view(history.responses, start:length(history))
    factors = grid_delta_values(AbilityLikelihood(history.item_bank, delta), Integrators.get_grid(backend))
    LinearGridDensity(Base.materialize(Base.Broadcast.broadcasted(*, parent.weights, factors)), parent.scale)
end

function response_expectation(::LinearEvaluation, density, grid, ir)
    map(FittedItemBanks.responses(ir)) do category
        linear_response_expectation(density, grid, ir, category)
    end
end

linear_response_expectation(density, grid, ir, category) =
    weighted_grid_mean(x -> resp(ir, category, x), grid, density)
function linear_response_expectation(density, grid,
        ir::ItemResponse{<:TabulatedDichotomousBank}, category)
    grid == FittedItemBanks.item_xs(ir) ||
        throw(ArgumentError("The integration grid must match the tabulated item bank grid"))
    values = FittedItemBanks.item_ys(ir, category)
    weighted_grid_mean(i -> values[i], eachindex(grid), density)
end
