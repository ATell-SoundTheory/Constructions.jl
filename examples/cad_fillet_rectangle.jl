# # CAD: a filleted rectangle
#
# Driving dimensions (center, width, height, rotation and fillet radius) determine a
# rectangle with rounded corners. The rectangle is placed by a rigid motion, a PGA2D motor;
# the fillet centers are the corners moved inwards by the radius, and the tangent points are
# their projections onto the sides. With `on_error = :undefine`, a radius that does not fit
# makes the fillets undefined instead of rejecting the change.

include(joinpath(@__DIR__, "common.jl"))

function fillet_center(M, w, h, r, sx, sy)
    2r <= min(w, h) || return Undefined("the fillet radius $r does not fit")
    M(P2.Point(sx * (w / 2 - r), sy * (h / 2 - r)))
end

function construction()
    C = Construction(on_error = :undefine)
    @construction C begin
        center = P2.Point(0.2, 0.1)
        width = 3.0
        height = 1.8
        angle = 0.35
        r = 0.45
        motor = P2.translation(P2.coordinates($center)...) * P2.rotation($angle)
        # corners, counterclockwise
        K1 = $motor(P2.Point(-$width / 2, -$height / 2))
        K2 = $motor(P2.Point($width / 2, -$height / 2))
        K3 = $motor(P2.Point($width / 2, $height / 2))
        K4 = $motor(P2.Point(-$width / 2, $height / 2))
        # fillet centers
        F1 = fillet_center($motor, $width, $height, $r, -1, -1)
        F2 = fillet_center($motor, $width, $height, $r, 1, -1)
        F3 = fillet_center($motor, $width, $height, $r, 1, 1)
        F4 = fillet_center($motor, $width, $height, $r, -1, 1)
        # sides and tangent points (Tij lies on the side from Ki to Kj)
        bottom = $K1 ∨ $K2
        right = $K2 ∨ $K3
        top = $K3 ∨ $K4
        left = $K4 ∨ $K1
        T12 = project($F1, $bottom); T21 = project($F2, $bottom)
        T23 = project($F2, $right);  T32 = project($F3, $right)
        T34 = project($F3, $top);    T43 = project($F4, $top)
        T41 = project($F4, $left);   T14 = project($F1, $left)
    end
    C
end

# The arc of radius `r` about `c` from `p` to `q`, counterclockwise.
function arc!(ax, c, r, p, q; kw...)
    (cx, cy), (px, py), (qx, qy) = P2.coordinates(c), P2.coordinates(p), P2.coordinates(q)
    a, b = atan(py - cy, px - cx), atan(qy - cy, qx - cx)
    b < a && (b += 2π)
    Mk.arc!(ax, Mk.Point2f(cx, cy), r, a, b; kw...)
end

"Draws the construction `C` into the axis `ax`."
function scene!(ax, C)
    polygon!(ax, C[:K1], C[:K2], C[:K3], C[:K4]; color = :gray75, linestyle = :dash)
    style = (; color = :steelblue, linewidth = 3)
    if isundefined(C, :F1)
        polygon!(ax, C[:K1], C[:K2], C[:K3], C[:K4]; style...)
    else
        for (p, q) in ((:T12, :T21), (:T23, :T32), (:T34, :T43), (:T41, :T14))
            segment!(ax, C[p], C[q]; style...)
        end
        for (f, p, q) in ((:F1, :T14, :T12), (:F2, :T21, :T23), (:F3, :T32, :T34), (:F4, :T43, :T41))
            arc!(ax, C[f], C[:r], C[p], C[q]; style...)
        end
        draw!(ax, C[:F1], C[:F2], C[:F3], C[:F4]; color = :gray50, markersize = 7)
    end
    draw!(ax, C[:center]; color = :firebrick)
    ax
end

function figure(C)
    fig, ax = canvas(; limits = (-2.4, 2.6, -2.0, 2.2))
    scene!(ax, C)
    fig
end

if abspath(PROGRAM_FILE) == @__FILE__
    save_next_to(@__FILE__, figure(construction()))
end
