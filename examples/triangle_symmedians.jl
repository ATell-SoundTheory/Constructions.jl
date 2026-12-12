# # Symmedians and the Lemoine point
#
# Reflecting a median in the angle bisector at the same vertex gives a symmedian. The three
# symmedians meet in the Lemoine point K, which has barycentric coordinates a² : b² : c².
# Reflections are part of the algebra: `reflect(line, mirror)` is a sandwich product.

include(joinpath(@__DIR__, "common.jl"))

# The symmedian through `v`, whose opposite side runs from `p` to `q`.
function symmedian(v, p, q)
    bisector = first(bisectors(v ∨ p, v ∨ q))    # the internal angle bisector
    reflect(v ∨ midpoint(p, q), bisector)
end

function construction()
    @construction begin
        A = P2.Point(-1.4, -0.7)
        B = P2.Point(1.5, -0.5)
        C = P2.Point(-0.2, 1.3)
        sA = symmedian($A, $B, $C)
        sB = symmedian($B, $C, $A)
        sC = symmedian($C, $A, $B)
        K = $sA ∧ $sB
        K_barycentric = barycentric(sides($A, $B, $C) .^ 2, ($A, $B, $C))
        offset = distance($K, $sC) + distance($K, $K_barycentric)
    end
end

"Draws the construction `C` into the axis `ax`."
function scene!(ax, C)
    for (v, p, q) in ((:A, :B, :C), (:B, :C, :A), (:C, :A, :B))
        segment!(ax, C[v], midpoint(C[p], C[q]); color = :gray60, linestyle = :dash)
        segment!(ax, C[v], C[Symbol(:s, v)] ∧ (C[p] ∨ C[q]); color = :darkorange, linewidth = 2)
    end
    polygon!(ax, C[:A], C[:B], C[:C]; color = :steelblue, linewidth = 2.5)
    draw!(ax, C[:A], C[:B], C[:C]; color = :steelblue)
    draw!(ax, C[:K]; color = :firebrick, markersize = 13)
    draw!(ax, centroid(C[:A], C[:B], C[:C]); color = :gray50)
    labels!(ax, C, :A, :B, :C, :K)
    ax
end

function figure(C)
    fig, ax = canvas(; limits = (-2.0, 2.1, -1.5, 2.0))
    scene!(ax, C)
    fig
end

if abspath(PROGRAM_FILE) == @__FILE__
    C = construction()
    println("K misses the third symmedian and the barycentric point by: ", C[:offset])
    save_next_to(@__FILE__, figure(C))
end
