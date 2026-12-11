# Constructions.jl

[![Dev](https://img.shields.io/badge/docs-dev-blue.svg)](https://ATell-SoundTheory.github.io/Constructions.jl/dev)
[![Build Status](https://github.com/ATell-SoundTheory/Constructions.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/ATell-SoundTheory/Constructions.jl/actions/workflows/CI.yml?query=branch%3Amain)

A small dependency-graph framework for named constructions. *Placed* elements hold values
you give; *constructed* elements are computed by rules from other elements. When an input
changes, everything that depends on it is recomputed in dependency order. Every change is a
transaction: if a rule fails, the construction is left exactly as it was.

It is type-agnostic and works for numbers, geometric objects (for example from
[CliffordGeometry.jl](https://github.com/ATell-SoundTheory/CliffordGeometry.jl)) or
anything else.

## Example

```julia
julia> using Constructions

julia> C = Construction();

julia> place!(C, "A", 1); place!(C, "B", 2);

julia> construct!(C, "S", +, "A", "B")     # S = A + B
3

julia> construct!(C, "T", x -> x^2, "S");

julia> C["A"] = 10;                         # S and T update

julia> C
Construction with 4 elements:
  A = 10
  B = 2
  S = +(A, B) → 12
  T = λ(S) → 144
```

With geometry:

```julia
using Constructions, CliffordGeometry.PGA2D

C = Construction()
C["P1"] = Point(0, 0); C["P2"] = Point(4, 0); C["P3"] = Point(1, 3)
construct!(C, "O", circumcenter, "P1", "P2", "P3")
construct!(C, "H", orthocenter, "P1", "P2", "P3")
construct!(C, "Euler", ∨, "O", "H")       # the Euler line
C["P3"] = Point(2, 2)                      # O, H and the Euler line follow
```

The macros `@place`, `@construct`, `@modify`, `@replace` and `@remove` are shorthands for
`place!`, `construct!`, `modify!`, `redefine!` and `delete!`. See the
[Quickstart](https://ATell-SoundTheory.github.io/Constructions.jl/dev/quickstart/) and
[API](https://ATell-SoundTheory.github.io/Constructions.jl/dev/api/).

## Plotting

With Plots.jl loaded, `plot(C)` draws all elements that have a Plots recipe, labeled by
name, in dependency order.
