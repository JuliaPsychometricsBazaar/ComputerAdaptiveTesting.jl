"""
This calculates the pointwise information criterion for an item response model.
"""
struct ObservedInformationPointwiseItemCategoryCriterion <: PointwiseItemCategoryCriterion end

function compute_criterion(
    ::ObservedInformationPointwiseItemCategoryCriterion,
    ir::ItemResponse,
    ability,
    category
)
    p = resp(ir, category, ability)
    iszero(p) && return zero(p)
    -p * observed_item_information(ir, category, ability)
end

function power_summary(io::IO, ::ObservedInformationPointwiseItemCategoryCriterion)
    println(io, "Observed pointwise item-category information")
end

"""
See EmpiricalInformationPointwiseItemCategoryCriterion for more details.
"""
struct RawEmpiricalInformationPointwiseItemCategoryCriterion <: PointwiseItemCategoryCriterion end

function compute_criterion(
    ::RawEmpiricalInformationPointwiseItemCategoryCriterion,
    ir::ItemResponse,
    ability,
    category
)
    logp, score = DI.value_and_derivative(
        x -> log_resp(ir, category, x), DI.AutoForwardDiff(), ability)
    logp == -Inf ? zero(score) : -abs2(exp(logp / 2) * score)
end

function power_summary(io::IO, ::RawEmpiricalInformationPointwiseItemCategoryCriterion)
    println(io, "Raw empirical pointwise item-category information")
end

"""
In equation 10 of [1] we see that we can compute information using 2nd derivatives of log likelihood or 1st derivative squared.
For single categories, we need to an extra term which disappears when we calculate the total see [2].
For this reason
`RawEmpiricalInformationPointwiseItemCategoryCriterion`
computes without this factor, while
`EmpiricalInformationPointwiseItemCategoryCriterion`
computes with it.

So in general, only use the former with `TotalItemInformation`

[1]
``Information Functions of the Generalized Partial Credit Model''
Eiji Muraki
https://doi.org/10.1177/014662169301700403

[2]
https://mark.reid.name/blog/fisher-information-and-log-likelihood.html
"""
struct EmpiricalInformationPointwiseItemCategoryCriterion <: PointwiseItemCategoryCriterion end

function compute_criterion(
    ::EmpiricalInformationPointwiseItemCategoryCriterion,
    ir::ItemResponse,
    ability,
    category
)
    raw = compute_criterion(RawEmpiricalInformationPointwiseItemCategoryCriterion(),
        ir, ability, category)
    raw + DI.second_derivative(x -> resp(ir, category, x), DI.AutoForwardDiff(), ability)
end

function power_summary(io::IO, ::EmpiricalInformationPointwiseItemCategoryCriterion)
    println(io, "Empirical pointwise item-category information")
end

const InformationCategoryCriterion = Union{
    ObservedInformationPointwiseItemCategoryCriterion,
    RawEmpiricalInformationPointwiseItemCategoryCriterion,
    EmpiricalInformationPointwiseItemCategoryCriterion}

function compute_criterion_vec(c::InformationCategoryCriterion, ir::ItemResponse, ability)
    map(k -> compute_criterion(c, ir, ability, k), responses(ir))
end

struct TotalItemInformation{PointwiseItemCategoryCriterionT <: PointwiseItemCategoryCriterion} <: PointwiseItemCriterion
    pcic::PointwiseItemCategoryCriterionT
end

# The three category decompositions sum to the same Fisher information.
compute_criterion(::TotalItemInformation{<:InformationCategoryCriterion},
    ir::ItemResponse, ability) = -expected_item_information(ir, ability)

function compute_criterion(
    tii::TotalItemInformation,
    ir::ItemResponse,
    ability
)
    sum(compute_criterion_vec(tii.pcic, ir, ability))
end

function power_summary(io::IO, rule::TotalItemInformation)
    if rule.pcic isa ObservedInformationPointwiseItemCategoryCriterion
        println(io, "Observed pointwise item information")
    elseif rule.pcic isa RawEmpiricalInformationPointwiseItemCategoryCriterion
        println(io, "Raw empirical pointwise item information")
    elseif rule.pcic isa EmpiricalInformationPointwiseItemCategoryCriterion
        println(io, "Empirical pointwise item information")
    else
        print(io, "Total ")
        power_summary(io, rule.pcic)
    end
end
