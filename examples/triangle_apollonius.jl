# # Apollonius circles and isodynamic points
#
# The points X with |XB| = k |XC| form a circle. In conformal geometry it is simply
# B̂ - k² Ĉ, where B̂ and Ĉ are the normalized conformal points (X ⋅ B̂ = -|XB|²/2). Choosing
# k = |AB| / |AC| gives the Apollonius circle through A; the three Apollonius circles of a
# triangle meet in two points, the isodynamic points.

include(joinpath(@__DIR__, "common.jl"))

"The circle of points X with |XP| = k |XQ| (a line for k = 1)."
apollonius(P, Q, k) = C2.Circle(multivector(normalize(cga(P))) - k^2 * multivector(normalize(cga(Q))))

function construction()
    @construction begin
        A = P2.Point(-0.9, 1.0)
        B = P2.Point(-1.2, -0.7)
        C = P2.Point(1.4, -0.6)
        apA = apollonius($B, $C, distance($A, $B) / distance($A, $C))
        apB = apollonius($C, $A, distance($B, $C) / distance($B, $A))
        apC = apollonius($A, $B, distance($C, $A) / distance($C, $B))
        isodynamic = points($apA ∧ $apB)
        offset = maximum(p -> distance(p, $apC), $isodynamic)
    end
end

"Draws the construction `C` into the axis `ax`."
function scene!(ax, C)
    # a family of circles |XB| = k |XC|
    for k in (0.4, 0.6, 0.8, 1.0, 1.25, 1.67, 2.5)
        draw!(ax, apollonius(C[:B], C[:C], k); color = :gray85, linewidth = 1)
    end
    for (c, col) in ((:apA, :tomato), (:apB, :seagreen), (:apC, :mediumpurple))
        draw!(ax, C[c]; color = col, linewidth = 2)
    end
    polygon!(ax, C[:A], C[:B], C[:C]; color = :steelblue, linewidth = 2.5)
    draw!(ax, C[:A], C[:B], C[:C]; color = :steelblue)
    draw!(ax, C[:isodynamic]...; color = :black, markersize = 11)
    labels!(ax, C, :A, :B, :C)
    ax
end

function figure(C)
    fig, ax = canvas(; limits = (-6.4, 2.8, -3.9, 3.9), size = (760, 640))
    scene!(ax, C)
    fig
end

if abspath(PROGRAM_FILE) == @__FILE__
    C = construction()
    println("distance of the isodynamic points from the third circle: ", C[:offset])
    save_next_to(@__FILE__, figure(C))
end
