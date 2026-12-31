"""
$(TYPEDEF)

`InformationItemCriterion(estimator)` selects the item with the largest expected
Fisher information at the current scalar ability estimate. The criterion returns
the negative information so that lower scores select more informative items.
"""
@kw_only struct InformationItemCriterion{AbilityEstimatorT <: PointAbilityEstimator, F} <:
       ItemCriterion
    ability_estimator::AbilityEstimatorT
    expected_item_information::F
end

function InformationItemCriterion(ability_estimator::PointAbilityEstimator)
    InformationItemCriterion(;
        ability_estimator,
        expected_item_information
    )
end

function InformationItemCriterion(bits...)
    @requiresome ability_estimator = PointAbilityEstimator(bits...)
    InformationItemCriterion(ability_estimator)
end

function power_summary(io::IO, criterion::InformationItemCriterion)
    println(io, "Maximize the expected item information")
    indent_io = indent(io, 2)
    power_summary(indent_io, criterion.ability_estimator)
    println(indent_io, "Information function: ", nameof(criterion.expected_item_information))
end

function compute_criterion(
        item_criterion::InformationItemCriterion, tracked_responses::TrackedResponses,
        item_idx)
    ability = maybe_tracked_ability_estimate(tracked_responses,
        item_criterion.ability_estimator)
    ir = ItemResponse(tracked_responses.item_bank, item_idx)
    return -item_criterion.expected_item_information(ir, ability)
end

"""
$(TYPEDEF)

`InformationMatrixCriteria(estimator)` adds each candidate's expected information
to the expected information of the administered items at the current vector
ability estimate. Use `DRuleItemCriterion(estimator)` to maximize the determinant
or `TRuleItemCriterion(estimator)` to maximize the trace.

To use observed information for past items, pass
`InformationMatrixCriteria(estimator, observed_item_information, expected_item_information_factor)`.
The history function receives `(item, outcome, ability)` and the candidate
function receives `(item, ability)`. Both can return a matrix or a
`FittedItemBanks.RankOneInformation` factor.
"""
struct InformationMatrixCriteria{AbilityEstimatorT <: AbilityEstimator, F, G} <:
       ItemMultiCriterion
    ability_estimator::AbilityEstimatorT
    known_item_information::F
    expected_item_information::G
end

function InformationMatrixCriteria(ability_estimator)
    InformationMatrixCriteria(ability_estimator,
        expected_item_information_factor, expected_item_information_factor)
end

function power_summary(io::IO, criterion::InformationMatrixCriteria)
    println(io, "Build the expected information matrix")
    indent_io = indent(io, 2)
    power_summary(indent_io, criterion.ability_estimator)
    println(indent_io, "Known information function: ", nameof(criterion.known_item_information))
    println(indent_io, "Expected information function: ", nameof(criterion.expected_item_information))
end

function accumulated_information(c::InformationMatrixCriteria, history, θ)
    responses_information(history.item_bank, history.responses, θ;
        information_func = c.known_item_information)
end

function init_thread(c::InformationMatrixCriteria, history::TrackedResponses)
    θ = maybe_tracked_ability_estimate(history, c.ability_estimator)
    accumulated_information(c, history, θ)
end

function compute_multi_criterion(c::InformationMatrixCriteria, accumulated::AbstractMatrix,
        history::TrackedResponses, item_idx)
    θ = maybe_tracked_ability_estimate(history, c.ability_estimator)
    info = c.expected_item_information(ItemResponse(history.item_bank, item_idx), θ)
    updated_information(accumulated, info)
end

should_minimize(::InformationMatrixCriteria) = false

updated_information(A, info::AbstractMatrix) = A + info
updated_information(A, info::RankOneInformation) = add_information!(copy(A), info)

# Keep the estimate and the information at that estimate together for one scan.
# Starting a new scan recomputes all past weights, including after rollback.
struct InformationScan{T, M, S}
    ability::T
    accumulated::M
    summary::S
end

const ScalarizedInformation = ScalarizedItemCriterion{<:InformationMatrixCriteria}

function init_thread(c::ScalarizedInformation, history::TrackedResponses)
    θ = maybe_tracked_ability_estimate(history, c.criteria.ability_estimator)
    A = accumulated_information(c.criteria, history, θ)
    InformationScan(θ, A, information_summary(c.scalarizer, A))
end

information_summary(::MatrixScalarizer, A) = nothing
information_summary(::TraceScalarizer, A) = tr(A)

function information_summary(::DeterminantScalarizer, A)
    # Early in a test A can be singular. Custom history functions can also
    # produce nonsymmetric or indefinite matrices. Preserve dense scoring then.
    isapprox(A, A'; rtol = size(A, 1) * eps(eltype(A))) || return nothing
    F = cholesky(Symmetric(A); check = false)
    issuccess(F) || return nothing
    determinant = det(F)
    isfinite(determinant) && determinant > 0 || return nothing
    (; lower = F.L, determinant)
end

function information_score(scalarizer, A, summary, info)
    scalarize(scalarizer, updated_information(A, info))
end

function information_score(::TraceScalarizer, A, trace, info::RankOneInformation)
    trace + sum(a -> (info.weight * a) * a, info.direction)
end

function information_score(::DeterminantScalarizer, A, summary::NamedTuple,
        info::RankOneInformation)
    # Matrix determinant lemma. Keep absolute determinants for item_criteria.
    iszero(info.weight) && return summary.determinant
    v = summary.lower \ info.direction
    result = summary.determinant * (1 + info.weight * sum(abs2, v))
    isfinite(result) ? result : det(updated_information(A, info))
end

function compute_criterion(c::ScalarizedInformation, state::InformationScan,
        history::TrackedResponses, item_idx)
    ir = ItemResponse(history.item_bank, item_idx)
    info = c.criteria.expected_item_information(ir, state.ability)
    -information_score(c.scalarizer, state.accumulated, state.summary, info)
end

function compute_criterion(c::ScalarizedInformation, history::TrackedResponses, item_idx)
    compute_criterion(c, init_thread(c, history), history, item_idx)
end
