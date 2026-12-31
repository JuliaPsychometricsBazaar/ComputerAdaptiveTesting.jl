# ---
# title: How abilities converge on simulated MIRT data
# id: ability_convergence_mirt
# execute: false
# ---

#md # How abilities converge on simulated MIRT data

using Random: Xoshiro
using FittedItemBanks
using FittedItemBanks.DummyData: dummy_full
using ComputerAdaptiveTesting
using ComputerAdaptiveTesting.Aggregators: PosteriorAbilityEstimator, MeanAbilityEstimator
using ComputerAdaptiveTesting.TerminationConditions: FixedLength
using ComputerAdaptiveTesting.NextItemRules: DRuleItemCriterion
using ComputerAdaptiveTesting.Sim: auto_responder
using PsychometricsBazaarBase.Integrators: MultiDimFixedGKIntegrator
using Makie
using AdaptiveTestPlots

@automakie()

# Generate ten 4PL items for two ability dimensions. Each column of
# `abilities` and the matching column of `responses` describe one testee.
dims = 2
item_bank, abilities, responses = dummy_full(Xoshiro(42), ItemBank4PL, dims;
    num_questions = 10, num_testees = 2)

# Estimate the posterior mean after each response and select the next
# item using the determinant of the information matrix.
integrator = MultiDimFixedGKIntegrator(fill(-6.0, dims), fill(6.0, dims), 31)
ability_estimator = MeanAbilityEstimator(PosteriorAbilityEstimator(; ncomp = dims), integrator)
rules = CatRules(ability_estimator, DRuleItemCriterion(ability_estimator), FixedLength(9))

# Plot the estimate for each dimension against the simulated value (dashed).
fig = Figure()
for (i, answers) in enumerate(eachcol(responses))
    estimates = Vector{Float64}[]
    loop = CatLoop(; rules, get_response = auto_responder(answers),
        new_response_callback = (history, _) -> push!(estimates, ability_estimator(history)))
    run_cat(loop, item_bank)
    for d in 1:dims
        ax = Axis(fig[i, d]; title = "Testee $i, dimension $d",
            xlabel = "Items answered", ylabel = "Ability")
        lines!(ax, [estimate[d] for estimate in estimates])
        hlines!(ax, abilities[d, i]; linestyle = :dash)
    end
end
fig
