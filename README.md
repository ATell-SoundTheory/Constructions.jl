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

julia> C = @construction begin
           A = 1
           B = 2
           S = $A + $B          # $X refers to element X
           T = $S^2
       end
Construction with 4 elements:
  A = 1
  B = 2
  S = A + B → 3
  T = S ^ 2 → 9

julia> C[:A] = 10;               # S and T update

julia> C[:T]
144
```

Interactive geometry with [CliffordGeometry.jl](https://github.com/ATell-SoundTheory/CliffordGeometry.jl)
and Makie: drag `A`, `B` or `P`, and the triangle centers and the Euler line follow.

```julia
using GLMakie, Constructions, CliffordGeometry.PGA2D

C = Construction(on_error = :undefine)
@construction C begin
    A = Point(0, 0)
    B = Point(4, 0)
    P = Point(1, 3)
    O = circumcenter($A, $B, $P)
    H = orthocenter($A, $B, $P)
    euler = $O ∨ $H
end
fig = Figure(); ax = Axis(fig[1, 1]; aspect = DataAspect(), limits = (-2, 6, -2, 5))
interact!(ax, C; draw = draw!, position = coordinates, place = Point)
fig
```

## Features

- Function API (`place!`, `construct!`, `modify!`, `redefine!`, `delete!`) and the
  dictionary interface (`C[name]`, `C[name] = value`, `keys`, iteration, …); macros
  `@construction`, `@construct`, `@place`, `@modify`, `@replace`, `@remove`.
- Transactions: a failing rule or a dependency cycle leaves the construction unchanged.
- `batch!` and `modify!(C, "A" => a, "B" => b)` apply several changes with one
  recomputation.
- `Construction(on_error = :undefine)`: elements whose rules fail become `Undefined`, as in
  dynamic geometry, and recover when their inputs do.
- `on_change` callbacks, `observable(C, name)` with Observables.jl, and `interact!` for
  dragging elements in Makie.
- `dependencies`, `dependents` and `dependency_order` to inspect the graph.

The [Gallery](https://ATell-SoundTheory.github.io/Constructions.jl/dev/generated/gallery/) shows
classical constructions (Euler line, Simson line, Miquel point, Brocard points, Apollonius
circles, a CAD fillet, …) built from the scripts in [`examples`](examples).

See the [Quickstart](https://ATell-SoundTheory.github.io/Constructions.jl/dev/quickstart/),
[Interactivity](https://ATell-SoundTheory.github.io/Constructions.jl/dev/interactive/) and
[API](https://ATell-SoundTheory.github.io/Constructions.jl/dev/api/) pages.

## Plotting

With Plots.jl loaded, `plot(C)` draws all elements that have a Plots recipe, labeled by
name, in dependency order.
