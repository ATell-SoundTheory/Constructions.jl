# Shared helpers for the examples: geometry from CliffordGeometry.jl (PGA2D for points and
# lines, CGA2D for circles) and drawing with Makie.
#
# Run an example from the repository root, e.g.
#   julia --project=examples examples/triangle_centers.jl
# which saves a PNG next to the script (use GLMakie instead of CairoMakie for a window).

using Constructions
using CliffordGeometry
import CliffordGeometry.PGA2D as P2
import CliffordGeometry.CGA2D as C2
import CairoMakie as Mk

# Conversions between the plane-based and the conformal model.
cga(p::P2.Point) = C2.Point(P2.coordinates(p)...)
pga(p::C2.Point) = P2.Point(C2.coordinates(p)...)

"Circle through three PGA2D points (a CGA2D circle)."
circle3(a, b, c) = C2.Circle(cga(a), cga(b), cga(c))

"Circle with a PGA2D center and radius."
circle(c::P2.Point, r) = C2.Circle(cga(c), r)

"The point `a + t (b - a)` on the segment from `a` to `b`."
lerp(a::P2.Point, b::P2.Point, t) = P2.Point(((1 - t) .* P2.coordinates(a) .+ t .* P2.coordinates(b))...)

"The point with barycentric weights `ws` with respect to the points `ps`."
barycentric(ws, ps) = P2.Point(sum(w * multivector(normalize(p)) for (w, p) in zip(ws, ps)))

"Side lengths `(a, b, c)` opposite to the vertices `A`, `B`, `C`."
sides(A, B, C) = (distance(B, C), distance(C, A), distance(A, B))

# ---------------------------------------------------------------------------------------
# Drawing

_xy(p) = Mk.Point2f(P2.coordinates(p)...)

"Draws the polygon through `ps` (closed) as line segments."
polygon!(ax, ps...; kw...) = Mk.lines!(ax, Mk.Point2f[_xy.(ps)..., _xy(first(ps))]; kw...)

"Draws a segment between two points."
segment!(ax, p, q; kw...) = Mk.lines!(ax, [_xy(p), _xy(q)]; kw...)

"Labels points with their names, slightly offset."
function labels!(ax, C, names...; offset = (6, 6), kw...)
    for n in names
        C[n] isa Undefined && continue
        Mk.text!(ax, _xy(C[n]); text = String(n), offset, fontsize = 16, kw...)
    end
end

"A square figure with an equal-aspect axis and no decorations."
function canvas(; limits = (-2, 2, -2, 2), size = (640, 560), title = "")
    fig = Mk.Figure(; size)
    ax = Mk.Axis(fig[1, 1]; aspect = Mk.DataAspect(), limits, title)
    Mk.hidedecorations!(ax)
    Mk.hidespines!(ax)
    fig, ax
end

"Saves `fig` next to the calling script, as `name.png`."
save_next_to(file, fig) = (path = splitext(file)[1] * ".png"; Mk.save(path, fig); println("saved ", path))
