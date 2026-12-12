# # Euler line and nine-point circle
#
# The circumcenter O, centroid G and orthocenter H of a triangle lie on one line, the Euler
# line, with GH = 2 OG. The nine-point circle passes through the midpoints of the sides and
# has its center N halfway between O and H. Every element follows when a vertex moves.

include(joinpath(@__DIR__, "common.jl"))

function construction()
    @construction begin
        A = P2.Point(-1.2, -0.6)
        B = P2.Point(1.4, -0.7)
        C = P2.Point(-0.3, 1.3)
        Mab = midpoint($A, $B)
        Mbc = midpoint($B, $C)
        Mca = midpoint($C, $A)
        O = circumcenter($A, $B, $C)
        G = centroid($A, $B, $C)
        H = orthocenter($A, $B, $C)
        N = midpoint($O, $H)
        euler = $O ∨ $H
        circumcircle = circle3($A, $B, $C)
        ninepoint = circle3($Mab, $Mbc, $Mca)
    end
end

"Draws the construction `C` into the axis `ax`."
function scene!(ax, C)
    draw!(ax, C[:circumcircle]; color = :gray70, linewidth = 1.5)
    draw!(ax, C[:ninepoint]; color = :seagreen, linewidth = 2)
    draw!(ax, C[:euler]; color = :firebrick, linewidth = 1.5)
    polygon!(ax, C[:A], C[:B], C[:C]; color = :steelblue, linewidth = 2.5)
    draw!(ax, C[:A], C[:B], C[:C]; color = :steelblue)
    draw!(ax, C[:Mab], C[:Mbc], C[:Mca]; color = :seagreen, markersize = 9)
    draw!(ax, C[:O], C[:G], C[:H], C[:N]; color = :firebrick)
    labels!(ax, C, :A, :B, :C, :O, :G, :H)
    labels!(ax, C, :N; offset = (-6, -22))
    ax
end

function figure(C)
    fig, ax = canvas(; limits = (-2.2, 2.2, -1.8, 2.0))
    scene!(ax, C)
    fig
end

if abspath(PROGRAM_FILE) == @__FILE__
    save_next_to(@__FILE__, figure(construction()))
end
