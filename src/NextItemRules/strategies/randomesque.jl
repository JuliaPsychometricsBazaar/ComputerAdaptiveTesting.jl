using Base.Order: By
using QuickHeaps: BinaryHeap, FastMax
using StatsBase: sample


function randomesque(
    rng::AbstractRNG,
    objective::ItemCriterion,
    responses::TrackedResponses,
    items::AbstractItemBank,
    k::Int
)
    objective_state = init_thread(objective, responses)
    heap = BinaryHeap{Pair{Int, Float64}}(By(last, FastMax))
    sizehint!(heap, k)
    for item_idx in eachindex(items)
        if (findfirst(idx -> idx == item_idx, responses.responses.indices) !== nothing)
            continue
        end

        obj_val = compute_criterion(objective, objective_state, responses, item_idx)

        if length(heap) < k
            push!(heap, item_idx => obj_val)
        elseif obj_val < last(peek(heap))
            heap[1] = item_idx => obj_val
        end
    end
    if length(heap) >= 1
        Tuple(sample(rng, heap))
    else
        return (-1, Inf)
    end
end

"""
$(TYPEDEF)
$(TYPEDFIELDS)

http://dx.doi.org/10.1207/s15324818ame0204_6
"""
struct RandomesqueStrategy <: NextItemStrategy
    rng::AbstractRNG
    k::Int
end

RandomesqueStrategy(k::Int) = RandomesqueStrategy(Xoshiro(), k)

function best_item(
    rule::ItemCriterionRule{RandomesqueStrategy, ItemCriterionT},
    responses::TrackedResponses,
    items
) where {ItemCriterionT <: ItemCriterion}
    randomesque(rule.strategy.rng, rule.criterion, responses, items, rule.strategy.k)[1]
end

function power_summary(io::IO, rule::RandomesqueStrategy)
    println(io, "Randomesque strategy with k = $(rule.k)")
end
