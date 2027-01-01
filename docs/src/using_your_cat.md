# Using your CAT

```@meta
CurrentModule = ComputerAdaptiveTesting
```

After [Creating a CAT](@ref), you can simulate responses or run an interactive
test. See the [Examples](@ref demo-page) for complete scripts and notebooks.

When you've set up your CAT using [`CatRules`](@ref), you can wrap it in a [`CatLoop`](@ref) and run it with [`run_cat`](@ref).

```@docs; canonical=false
CatLoop
run_cat
```

## Simulating CATs

You might like to use a response memory or simulated responses to simulate your CAT using `auto_responder`:

```@docs; canonical=false
Sim.auto_responder
```

In case your data is different you might like to modify the implementation:

```@example
function auto_responder(responses)
    function (index, label_)
        responses[index]
    end
end
```

## Integrating into a user-facing application

A simple interactive implementation of `get_response(...)` is `prompt_response`:

```@docs; canonical=false
Sim.prompt_response
```

For other types of interactivity you can modify the implementation:

```@example
function prompt_response(index_, label)
    println("Response for $label > ")
    parse(Int8, readline())
end
```
