# # The eight Apollonius circles
#
# Three circles have up to eight circles tangent to all of them. In Lie sphere geometry
# (`L2 = CliffordGeometry.LSG2D`) circles carry an orientation, and touching with matching
# orientations is a single linear condition on their null vectors in Cl(3,2): the circles
# tangent to three oriented circles are found by linear algebra, two for each choice of
# orientations. Trying all orientations gives the eight solutions, which follow the given
# circles as they move.

include(joinpath(@__DIR__, "common.jl"))
import CliffordGeometry.LSG2D as L2

"The counterclockwise circle with a PGA2D center and radius `r`, as a Lie cycle."
cycle(c::P2.Point, r) = L2.Circle(P2.coordinates(c)..., r)

function construction()
    @construction begin
        A = P2.Point(-1.5, -0.7)
        B = P2.Point(1.6, -0.5)
        C = P2.Point(0.1, 1.4)
        rA = 0.8
        rB = 0.55
        rC = 0.65
        a = cycle($A, $rA)
        b = cycle($B, $rB)
        c = cycle($C, $rC)
        tangent = L2.apollonius($a, $b, $c; orientations = :all)
    end
end

"Draws the construction `C` into the axis `ax`."
function scene!(ax, C)
    colors = (:tomato, :darkorange, :goldenrod, :seagreen, :teal, :steelblue, :mediumpurple, :orchid)
    for (i, s) in enumerate(C[:tangent])
        draw!(ax, L2.conformal(s); color = colors[mod1(i, length(colors))], linewidth = 1.5)
    end
    for x in (:a, :b, :c)
        draw!(ax, L2.conformal(C[x]); color = :black, linewidth = 3)
    end
    draw!(ax, C[:A], C[:B], C[:C]; color = :black, markersize = 8)
    labels!(ax, C, :A, :B, :C)
    ax
end

function figure(C)
    fig, ax = canvas(; limits = (-4.8, 4.8, -5.6, 3.6), size = (700, 670))
    scene!(ax, C)
    fig
end

if abspath(PROGRAM_FILE) == @__FILE__
    C = construction()
    println(length(C[:tangent]), " tangent circles")
    save_next_to(@__FILE__, figure(C))
end
