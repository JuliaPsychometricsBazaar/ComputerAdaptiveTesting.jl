# ---
# title: How abilities converge on simulated 3PL data
# id: ability_convergence_3pl
# execute: false
# ---

#md # How abilities converge on simulated 3PL data

using Random: Xoshiro
using FittedItemBanks
using FittedItemBanks.DummyData: dummy_full
using ComputerAdaptiveTesting
using ComputerAdaptiveTesting.Aggregators: PosteriorAbilityEstimator, MeanAbilityEstimator
using ComputerAdaptiveTesting.TerminationConditions: FixedLength
using ComputerAdaptiveTesting.NextItemRules: AbilityVariance
using ComputerAdaptiveTesting.Sim: auto_responder, CatRecorder
using PsychometricsBazaarBase.Integrators: FixedGridIntegrator
using Makie
using AdaptiveTestPlots

@automakie()

# Generate responses for three testees on 100 scalar 3PL items.
# `abilities[i]` generated the answers in `responses[:, i]`.
item_bank, abilities, responses = dummy_full(Xoshiro(42), ItemBank3PL;
    num_questions = 100, num_testees = 3)

# Estimate the posterior mean and choose items to minimize the expected
# posterior variance.
max_questions = 99
xs = collect(range(-6, 6; length = 201))
integrator = FixedGridIntegrator(xs)
posterior = PosteriorAbilityEstimator()
ability_estimator = MeanAbilityEstimator(posterior, integrator)
rules = CatRules(ability_estimator, AbilityVariance(posterior, integrator),
    FixedLength(max_questions))

# Record the estimate and posterior density after each answer.
recordings = map(eachindex(abilities)) do i
    recorder = CatRecorder(0, max_questions; include_initial = false,
        estimate = (; type = :ability, estimator = ability_estimator),
        posterior = (; type = :ability_distribution, estimator = posterior,
            integrator = ability_estimator.integrator, points = xs),
        truth = (; type = :true_ability, value = abilities[i]))
    answers = @view responses[:, i]
    run_cat(CatLoop(; rules, recorder, get_response = auto_responder(answers)), item_bank)
    recorder.recording
end

# Compare the first testee's estimates with their simulated ability.
summary_plot(first(recordings))

# Move the slider to inspect the posterior after any number of answers.
fig = Figure()
ax = Axis(fig[1, 1]; xlabel = "Ability", ylabel = "Posterior density")
slider = Slider(fig[2, 1]; range = 1:max_questions)
density = @lift(first(recordings).posterior.data[:, $(slider.value)])
lines!(ax, xs, density)
vlines!(ax, first(abilities); linestyle = :dash)
fig
