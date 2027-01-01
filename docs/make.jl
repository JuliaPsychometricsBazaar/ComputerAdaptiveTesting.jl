using ComputerAdaptiveTesting
using Documenter
using Documenter.Remotes: GitHub

DocMeta.setdocmeta!(ComputerAdaptiveTesting,
    :DocTestSetup,
    :(using ComputerAdaptiveTesting);
    recursive = true)

format = Documenter.HTML(prettyurls = get(ENV, "CI", "false") == "true",
    canonical = "https://JuliaPsychometricsBazaar.github.io/ComputerAdaptiveTesting.jl")

makedocs(;
    modules = [ComputerAdaptiveTesting],
    authors = "Frankie Robertson",
    repo = GitHub("JuliaPsychometricsBazaar", "ComputerAdaptiveTesting.jl"),
    sitename = "ComputerAdaptiveTesting.jl",
    format = format,
    pages = [
        "Getting started" => "index.md",
        "Guides" => [
            "Creating a CAT" => "creating_a_cat.md",
            "Using your CAT" => "using_your_cat.md",
        ],
        "Examples" => "examples.md",
        "References" => [
            "Stateful interface" => "stateful.md",
            "API reference (all docstrings)" => "api.md",
        ],
        "Contributing" => "contributing.md",
    ],
    checkdocs_ignored_modules = [ComputerAdaptiveTesting.Compat],
    linkcheck = true)

# Preserve bookmarks to the former DemoCards pages.
for name in ("irfs", "ability_convergence_3pl", "ability_convergence_mirt", "vocab_iq", "perf_plots")
    url = "https://juliapsychometricsbazaar.github.io/learn/examples/$name/"
    dir = mkpath(joinpath(@__DIR__, "build", "examples", "examples", name))
    write(joinpath(dir, "index.html"), """
        <!doctype html>
        <title>Example moved</title>
        <meta http-equiv="refresh" content="0; url=$url">
        <link rel="canonical" href="$url">
        <a href="$url">Open this example on JuliaPsychometricsBazaar</a>
        """)
end

deploydocs(;
    repo = "github.com/JuliaPsychometricsBazaar/ComputerAdaptiveTesting.jl",
    devbranch = "main",)
