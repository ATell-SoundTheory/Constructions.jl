# Constructions.jl

A small dependency-graph framework for named constructions. *Placed* elements hold values
you give; *constructed* elements are computed by rules from other elements. When an input
changes, everything that depends on it is recomputed in dependency order, and every change
is a transaction: if a rule fails, the construction is left exactly as it was.

```julia
using Constructions, CliffordGeometry.PGA2D

C = @construction begin
    A = Point(0, 0)
    B = Point(4, 0)
    P = Point(1, 3)
    O = circumcenter($A, $B, $P)
    H = orthocenter($A, $B, $P)
    euler = $O ∨ $H
end
C[:P] = Point(2, 2)        # O, H and the Euler line follow
```

- [Quickstart](quickstart.md): building, changing and inspecting constructions, batches,
  undefined elements and callbacks.
- [Gallery](generated/gallery.md): classical geometric constructions with
  [CliffordGeometry.jl](https://github.com/ATell-SoundTheory/CliffordGeometry.jl).
- [Interactivity](interactive.md): dragging elements with Makie, observables.
- [API](api.md).
