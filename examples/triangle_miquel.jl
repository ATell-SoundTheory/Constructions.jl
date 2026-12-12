# # Miquel point
#
# Choose points D, E, F on the sides BC, CA, AB. The circles through (A, E, F), (B, F, D)
# and (C, D, E) meet in one point, the Miquel point M. The circles are conformal objects:
# two of them intersect with `∧` in a point pair, which contains F and M.

include(joinpath(@__DIR__, "common.jl"))

function construction()
    @construction begin
        A = P2.Point(-1.3, -0.6)
        B = P2.Point(1.4, -0.7)
        C = P2.Point(0.1, 1.3)
        u = 0.4                                # positions along the sides
        v = 0.35
        w = 0.7
        D = lerp($B, $C, $u)
        E = lerp($C, $A, $v)
        F = lerp($A, $B, $w)
        cA = circle3($A, $E, $F)
        cB = circle3($B, $F, $D)
        cC = circle3($C, $D, $E)
        M = let pts = points($cA ∧ $cB)        # F and the Miquel point
            pga(argmax(p -> distance(p, cga($F)), pts))
        end
        offset = distance(cga($M), $cC)       # M lies on the third circle
    end
end

"Draws the construction `C` into the axis `ax`."
function scene!(ax, C)
    for (c, col) in ((:cA, :tomato), (:cB, :seagreen), (:cC, :mediumpurple))
        draw!(ax, C[c]; color = col, linewidth = 2)
    end
    polygon!(ax, C[:A], C[:B], C[:C]; color = :steelblue, linewidth = 2.5)
    draw!(ax, C[:A], C[:B], C[:C]; color = :steelblue)
    draw!(ax, C[:D], C[:E], C[:F]; color = :black, markersize = 9)
    draw!(ax, C[:M]; color = :firebrick, markersize = 14)
    labels!(ax, C, :A, :B, :C, :D, :E, :F, :M)
    ax
end

function figure(C)
    fig, ax = canvas(; limits = (-2.0, 2.1, -1.6, 2.0))
    scene!(ax, C)
    fig
end

if abspath(PROGRAM_FILE) == @__FILE__
    C = construction()
    println("distance of M from the third circle: ", C[:offset])
    save_next_to(@__FILE__, figure(C))
end
