# Contributing

Contributions are welcome. Please discuss any larger changes in the issues
before making a pull request to avoid wasted work.

Development conventions (code style, testing, git workflow) are documented in
`AGENTS.md`
at the repository root. A devcontainer is provided in `.devcontainer/` for a
ready-made development environment.

## Running tests

You can run tests locally like so:

```
julia --project=test test/runtests.jl
```

Unfortunately, `Pkg.test()` does not work properly at the moment. See [this
issue](https://github.com/JuliaPsychometricsBazaar/ComputerAdaptiveTesting.jl/issues/52).

## Building the documentation

Run `./docs/build.sh` from the repository root to install the documentation
dependencies, check the doctests and links, and build `docs/build/index.html`.
The documentation uses your local checkout of ComputerAdaptiveTesting.

Keep package guides and short, executable examples in `docs/src/`. Contribute
examples that combine packages to the
[JuliaPsychometricsBazaar documentation repository](https://github.com/JuliaPsychometricsBazaar/juliapsychometricsbazaar.github.io).
