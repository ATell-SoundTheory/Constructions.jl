# # Orthic triangle
#
# The feet of the three altitudes form the orthic triangle. Its vertices lie on the
# nine-point circle, and the altitudes of ABC bisect its angles, so the orthocenter H is the
# incenter of the orthic triangle.

include(joinpath(@__DIR__, "common.jl"))

function construction()
    @construction begin
        A = P2.Point(-1.3, -0.7)
        B = P2.Point(1.5, -0.6)
        C = P2.Point(0.2, 1.4)
        Ha = project($A, $B ∨ $C)        # feet of the altitudes
        Hb = project($B, $C ∨ $A)
        Hc = project($C, $A ∨ $B)
        H = orthocenter($A, $B, $C)
        I_orthic = incenter($Ha, $Hb, $Hc)
        ninepoint = circle3($Ha, $Hb, $Hc)
        offset = distance($I_orthic, $H)    # H is the incenter of the orthic triangle
    end
end

"Draws the construction `C` into the axis `ax`."
function scene!(ax, C)
    draw!(ax, C[:ninepoint]; color = :seagreen, linewidth = 1.5)
    for (v, f) in ((:A, :Ha), (:B, :Hb), (:C, :Hc))
        segment!(ax, C[v], C[f]; color = :gray60, linestyle = :dash)
    end
    polygon!(ax, C[:A], C[:B], C[:C]; color = :steelblue, linewidth = 2.5)
    polygon!(ax, C[:Ha], C[:Hb], C[:Hc]; color = :darkorange, linewidth = 2)
    draw!(ax, C[:A], C[:B], C[:C]; color = :steelblue)
    draw!(ax, C[:Ha], C[:Hb], C[:Hc]; color = :darkorange)
    draw!(ax, C[:H]; color = :firebrick)
    labels!(ax, C, :A, :B, :C, :Ha, :Hb, :Hc, :H)
    ax
end

function figure(C)
    fig, ax = canvas(; limits = (-2.0, 2.2, -1.5, 2.0))
    scene!(ax, C)
    fig
end

if abspath(PROGRAM_FILE) == @__FILE__
    C = construction()
    println("distance between H and the incenter of the orthic triangle: ", C[:offset])
    save_next_to(@__FILE__, figure(C))
end
