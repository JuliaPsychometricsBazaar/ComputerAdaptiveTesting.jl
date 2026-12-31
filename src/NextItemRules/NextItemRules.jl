"""
This module implements the next item selection rules, which form the main part
of CAT.

## Bibliography

[1] Linden, W. J., & Pashley, P. J. (2009). Item selection and ability
estimation in adaptive testing. In Elements of adaptive testing (pp. 3-30).
Springer, New York, NY.
"""
module NextItemRules

using DocStringExtensions: FUNCTIONNAME, TYPEDEF, TYPEDFIELDS
using PsychometricsBazaarBase.Parameters
using LinearAlgebra: det, tr, cholesky, Symmetric, issuccess
using Random: AbstractRNG, Xoshiro

using ..Responses: BareResponses
using ..ConfigBase
import PsychometricsBazaarBase: power_summary
using PsychometricsBazaarBase: PsychometricsBazaarBase
using PsychometricsBazaarBase.ConfigTools: @requiresome, @returnsome,
                                           find1_instance, find1_type
using PsychometricsBazaarBase.Integrators: Integrator, intval
using PsychometricsBazaarBase: Integrators
using PsychometricsBazaarBase.Optimizers: Optimizer
import DifferentiationInterface as DI
using PsychometricsBazaarBase.IndentWrappers: indent
import PsychometricsBazaarBase.IntegralCoeffs
using FittedItemBanks: AbstractItemBank, DiscreteDomain, DomainType,
                       CdfItemBank, GuessAndSlipItemBank,
                       expected_item_information, observed_item_information,
                       expected_item_information_factor, RankOneInformation, add_information!,
                       ResponseType, BooleanResponse,
                       ItemResponse, OneDimContinuousDomain, domdims, item_params,
                       resp, resp_vec, log_resp, log_resp_vec, responses, subset_view
using ..Aggregators
using ..Aggregators: covariance_matrix, get_dist_est_and_integrator

using Base.Threads
using Base.Order
using StaticArrays: SVector
import Base: show

export ExpectationBasedItemCriterion, AbilityVariance, init_thread
export NextItemRule, ItemCriterionRule
export UrryItemCriterion, InformationItemCriterion
export LikelihoodWeightedItemCriterion, PointItemCriterion
export LikelihoodWeightedItemCategoryCriterion, PointItemCategoryCriterion
export ObservedInformationPointwiseItemCategoryCriterion
export RawEmpiricalInformationPointwiseItemCategoryCriterion
export EmpiricalInformationPointwiseItemCategoryCriterion
export TotalItemInformation
export RandomNextItemRule
export FixedRuleSequencer, MemoryNextItemRule, FixedFirstItem
export ExhaustiveSearch, RandomesqueStrategy
export preallocate
export compute_criteria, compute_criterion, compute_multi_criterion
export best_item
export PointResponseExpectation, DistributionResponseExpectation
export MatrixScalarizer, DeterminantScalarizer, TraceScalarizer
export AbilityCovarianceStateMultiCriterion, StateMultiCriterion, ItemMultiCriterion
export InformationMatrixCriteria
export ScalarizedStateCriterion, ScalarizedItemCriterion
export DRuleItemCriterion, TRuleItemCriterion
export ObservedInformationPointwiseItemCriterion
export RawEmpiricalInformationPointwiseItemCriterion
export EmpiricalInformationPointwiseItemCriterion

public should_minimize
public PointwiseNextItemRule, PointwiseFirstNextItemRule
public WeightedStateMultiCriterion, WeightedItemMultiCriterion
public GreedyForcedContentBalancer
public PosteriorExpectedKLInformationItemCriterion
public alt_expected_1d_item_information, alt_expected_mirt_item_information, alt_expected_mirt_3pl_item_information

# Prelude
include("./prelude/abstract.jl")
include("./prelude/next_item_rule.jl")
include("./prelude/criteria.jl")
include("./prelude/preallocate.jl")

# Selection strategies
include("./strategies/random.jl")
include("./strategies/randomesque.jl")
include("./strategies/sequential.jl")
include("./strategies/exhaustive.jl")
include("./strategies/pointwise.jl")
include("./strategies/balance.jl")

# Combinators
include("./combinators/expectation.jl")
include("./combinators/scalarizers.jl")
include("./combinators/likelihood.jl")

# Criteria
include("./criteria/item/information.jl")
include("./criteria/item/urry.jl")
include("./criteria/state/ability_variance.jl")
include("./combinators/grid_mepv.jl")
include("./criteria/pointwise/information_special.jl")
include("./criteria/pointwise/information_support.jl")
include("./criteria/pointwise/information.jl")
include("./criteria/pointwise/kl.jl")

# Porcelain
include("./porcelain/porcelain.jl")

end
