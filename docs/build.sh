#!/bin/sh
set -eu

cd "$(dirname "$0")"
julia --project=. -e 'using Pkg; Pkg.instantiate()'
julia --project=. make.jl
