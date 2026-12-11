# Interactivity

## Dragging points with Makie

With Makie loaded, [`interact!`](@ref) draws a construction into an axis, redraws elements
whenever they change, and lets you drag placed elements with the mouse. Everything that
depends on a dragged element follows; moves that would make a rule fail are ignored (or,
with `Construction(on_error = :undefine)`, the affected elements disappear until they are
defined again).

With [CliffordGeometry.jl](https://github.com/ATell-SoundTheory/CliffordGeometry.jl):

```julia
using GLMakie                         # or WGLMakie in the browser
using Constructions, CliffordGeometry.PGA2D

C = Construction(on_error = :undefine)
@construction C begin
    A = Point(0, 0)
    B = Point(4, 0)
    P = Point(1, 3)
    O = circumcenter($A, $B, $P)
    H = orthocenter($A, $B, $P)
    G = centroid($A, $B, $P)
    euler = $O ∨ $H
end

fig = Figure()
ax = Axis(fig[1, 1]; aspect = DataAspect(), limits = (-2, 6, -2, 5))
interact!(ax, C; draw = draw!, position = coordinates, place = Point,
          style = Dict("O" => (; color = :red), "H" => (; color = :blue), "euler" => (; color = :gray)))
fig
```

Drag `A`, `B` or `P`: the circumcenter, orthocenter, centroid and the Euler line through
them follow.

`interact!` works with any values: by default `(x, y)` tuples are drawn as markers and other
values through their Makie recipes; the `draw`, `position` and `place` keywords adapt it to
other types.

## Observables

For your own reactive plots, [`observable`](@ref)`(C, name)` returns an `Observable` that
follows an element (with Observables.jl or Makie loaded), and [`on_change`](@ref) registers
plain callbacks.

## Pluto.jl

In Pluto, keep the construction in one cell, change placed elements with `modify!` in cells
bound to sliders (`@bind`), and plot in a final cell; [`batch!`](@ref) or `modify!` with
several pairs keeps multi-slider updates to one recomputation.

## Exported HTML demo

If the documentation build generated it, an interactive triangle demo (WGLMakie) is
available here: [assets/interactive_triangle/index.html](assets/interactive_triangle/index.html).
