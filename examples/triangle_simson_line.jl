# # Simson line
#
# For a point P on the circumcircle of a triangle, the feet of the perpendiculars from P to
# the three sides are collinear. Here P is driven by an angle `t`; the third foot lies on
# the line through the first two for every value of `t`.

include(joinpath(@__DIR__, "common.jl"))

function construction()
    @construction begin
        A = P2.Point(-1.2, -0.5)
        B = P2.Point(1.3, -0.6)
        C = P2.Point(-0.1, 1.2)
        t = 2.4
        circ = circle3($A, $B, $C)
        P = let (x, y) = C2.coordinates(center($circ)), r = radius($circ)
            P2.Point(x + r * cos($t), y + r * sin($t))
        end
        Fa = project($P, $B ∨ $C)
        Fb = project($P, $C ∨ $A)
        Fc = project($P, $A ∨ $B)
        simson = $Fa ∨ $Fb
        offset = distance($Fc, $simson)     # zero up to rounding
    end
end

"Draws the construction `C` into the axis `ax`."
function scene!(ax, C)
    draw!(ax, C[:circ]; color = :gray70, linewidth = 1.5)
    # the sides, extended, since the feet may lie outside the triangle
    draw!(ax, C[:A] ∨ C[:B], C[:B] ∨ C[:C], C[:C] ∨ C[:A]; color = :gray85, linewidth = 1)
    polygon!(ax, C[:A], C[:B], C[:C]; color = :steelblue, linewidth = 2.5)
    for f in (:Fa, :Fb, :Fc)
        segment!(ax, C[:P], C[f]; color = :gray50, linestyle = :dash)
    end
    draw!(ax, C[:simson]; color = :firebrick, linewidth = 2)
    draw!(ax, C[:A], C[:B], C[:C]; color = :steelblue)
    draw!(ax, C[:Fa], C[:Fb], C[:Fc]; color = :firebrick)
    draw!(ax, C[:P]; color = :purple)
    labels!(ax, C, :A, :B, :C, :P, :Fa, :Fb, :Fc)
    ax
end

function figure(C)
    fig, ax = canvas(; limits = (-2.4, 2.2, -2.0, 2.3))
    scene!(ax, C)
    fig
end

if abspath(PROGRAM_FILE) == @__FILE__
    C = construction()
    println("distance of the third foot from the Simson line: ", C[:offset])
    save_next_to(@__FILE__, figure(C))
end
