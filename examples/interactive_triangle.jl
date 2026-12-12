# # Interactive triangle
#
# Drag the vertices A, B and C with the mouse: the circumcircle, the Euler line and the
# triangle centers follow. Uses `interact!` from Constructions' Makie extension and needs an
# interactive Makie backend:
#
#   julia --project=examples -e 'using Pkg; Pkg.add("GLMakie")'
#   julia --project=examples -i examples/interactive_triangle.jl

include(joinpath(@__DIR__, "common.jl"))
using GLMakie

function construction()
    C = Construction(on_error = :undefine)
    @construction C begin
        A = P2.Point(-1.2, -0.6)
        B = P2.Point(1.4, -0.7)
        C = P2.Point(-0.3, 1.3)
        sides = ($A ∨ $B, $B ∨ $C, $C ∨ $A)
        O = circumcenter($A, $B, $C)
        H = orthocenter($A, $B, $C)
        G = centroid($A, $B, $C)
        euler = $O ∨ $H
        circumcircle = circle3($A, $B, $C)
    end
    C
end

# `draw!` handles CliffordGeometry objects; tuples (the sides) are drawn element by element.
draw_any!(ax, x::Tuple; kw...) = reduce(vcat, (draw!(ax, y; kw...) for y in x))
draw_any!(ax, x; kw...) = draw!(ax, x; kw...)

C = construction()
fig = Figure(size = (800, 700))
ax = Axis(fig[1, 1]; aspect = DataAspect(), limits = (-3, 3, -2.5, 2.5), title = "Drag A, B or C")
interact!(ax, C; draw = draw_any!, position = P2.coordinates, place = P2.Point,
          style = Dict("sides" => (; color = :steelblue), "circumcircle" => (; color = :gray60),
                       "euler" => (; color = :firebrick), "O" => (; color = :firebrick),
                       "H" => (; color = :firebrick), "G" => (; color = :firebrick)))
display(fig)
