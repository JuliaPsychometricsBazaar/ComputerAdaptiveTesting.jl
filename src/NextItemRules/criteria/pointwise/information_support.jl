# Expected information ignores the recorded outcome. Custom history
# functions and observed information receive the original category label.
history_information(f, ir, outcome, θ) = f(ir, outcome, θ)
history_information(::Union{typeof(expected_item_information), typeof(expected_item_information_factor)},
        ir, outcome, θ) =
    expected_item_information_factor(ir, θ)

function responses_information(item_bank::AbstractItemBank, responses::BareResponses, θ;
        information_func = observed_item_information)
    d = domdims(item_bank)
    total = zeros(d, d)
    for (i, outcome) in zip(responses.indices, responses.values)
        ir = ItemResponse(item_bank, i)
        add_information!(total, history_information(information_func, ir, outcome, θ))
    end
    total
end
