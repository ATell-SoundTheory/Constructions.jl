# # Brocard points
#
# Inside every triangle there is a point Ω₁ with ∠Ω₁AB = ∠Ω₁BC = ∠Ω₁CA, and a point Ω₂ with
# the same property in the other direction; the common angle is the Brocard angle ω, with
# cot ω = cot A + cot B + cot C. In barycentric coordinates, Ω₁ = 1/b² : 1/c² : 1/a² and
# Ω₂ = 1/c² : 1/a² : 1/b², which is a weighted sum of projective points.

include(joinpath(@__DIR__, "common.jl"))

function construction()
    @construction begin
        A = P2.Point(-1.4, -0.7)
        B = P2.Point(1.5, -0.6)
        C = P2.Point(-0.1, 1.3)
        abc = sides($A, $B, $C)
        Ω1 = let (a, b, c) = $abc; barycentric((1 / b^2, 1 / c^2, 1 / a^2), ($A, $B, $C)) end
        Ω2 = let (a, b, c) = $abc; barycentric((1 / c^2, 1 / a^2, 1 / b^2), ($A, $B, $C)) end
        angles1 = (angle($Ω1, $A, $B), angle($Ω1, $B, $C), angle($Ω1, $C, $A))
        ω = acot(cot(angle($B, $A, $C)) + cot(angle($C, $B, $A)) + cot(angle($A, $C, $B)))
    end
end

"Draws the construction `C` into the axis `ax`."
function scene!(ax, C)
    polygon!(ax, C[:A], C[:B], C[:C]; color = :steelblue, linewidth = 2.5)
    for v in (:A, :B, :C)
        segment!(ax, C[v], C[:Ω1]; color = :firebrick, linewidth = 1.5)
        segment!(ax, C[v], C[:Ω2]; color = :seagreen, linewidth = 1.5, linestyle = :dash)
    end
    draw!(ax, C[:A], C[:B], C[:C]; color = :steelblue)
    draw!(ax, C[:Ω1]; color = :firebrick, markersize = 12)
    draw!(ax, C[:Ω2]; color = :seagreen, markersize = 12)
    labels!(ax, C, :A, :B, :C, :Ω1, :Ω2)
    ax
end

function figure(C)
    fig, ax = canvas(; limits = (-2.0, 2.1, -1.5, 2.0))
    scene!(ax, C)
    fig
end

if abspath(PROGRAM_FILE) == @__FILE__
    C = construction()
    println("angles at Ω₁: ", C[:angles1], ", Brocard angle: ", C[:ω])
    save_next_to(@__FILE__, figure(C))
end
