module ConstructionsMakieExt

using Constructions
using Constructions: Construction, Undefined, isplaced, dependency_order, on_change
using Makie

mutable struct Interaction
    ax::Any
    C::Construction
    draw::Any
    position::Any
    place::Any
    draggable::Vector{String}
    style::Any
    plots::Dict{String,Vector{Any}}
    dragged::Union{Nothing,String}
end

# Default drawing: (x, y) points as markers, anything else through its Makie recipe.
_draw(ax, v::Tuple{Real,Real}; kw...) = Makie.scatter!(ax, [Makie.Point2f(v...)]; kw...)
_draw(ax, v::NamedTuple{(:x, :y)}; kw...) = _draw(ax, Tuple(v); kw...)
_draw(ax, v; kw...) = Makie.plot!(ax, v; kw...)

_plots(p::AbstractVector) = Vector{Any}(p)
_plots(p) = Any[p]

function _redraw!(it::Interaction, n::String)
    for p in get(it.plots, n, Any[])
        delete!(it.ax, p)
    end
    v = it.C[n]
    it.plots[n] = v isa Undefined ? Any[] : _plots(it.draw(it.ax, v; get(it.style, n, (;))...))
end

# The draggable element closest to `pos`, if within 3% of the axis size.
function _pick(it::Interaction, pos)
    lims = it.ax.finallimits[]
    tol = 0.03 * maximum(Makie.widths(lims))
    best, dist = nothing, tol
    for n in it.draggable
        v = it.C[n]
        v isa Undefined && continue
        x, y = it.position(v)
        d = hypot(x - pos[1], y - pos[2])
        d <= dist && ((best, dist) = (n, d))
    end
    best
end

# Moves a dragged element; moves that make a rule fail are ignored.
function _moveto!(it::Interaction, n::String, pos)
    try
        it.C[n] = it.place(pos[1], pos[2])
    catch err
        err isa Constructions.RuleError || rethrow()
    end
    nothing
end

function Constructions.interact!(ax, C::Construction;
                                 draw = _draw,
                                 position = v -> Tuple(v),
                                 place = (x, y) -> (x, y),
                                 draggable = filter(n -> isplaced(C, n), keys(C)),
                                 style = Dict{String,Any}(),
                                 names = keys(C))
    it = Interaction(ax, C, draw, position, place, String.(collect(draggable)), style,
                     Dict{String,Vector{Any}}(), nothing)
    shown = Set(String.(collect(names)))
    for n in dependency_order(C)
        n in shown || continue
        _redraw!(it, n)
        on_change(_ -> _redraw!(it, n), C, n)
    end
    on(events(ax).mousebutton; priority = 2) do ev
        ev.button == Mouse.left || return Consume(false)
        if ev.action == Mouse.press && is_mouseinside(ax)
            it.dragged = _pick(it, mouseposition(ax))
            return Consume(it.dragged !== nothing)
        elseif ev.action == Mouse.release && it.dragged !== nothing
            it.dragged = nothing
            return Consume(true)
        end
        Consume(false)
    end
    on(events(ax).mouseposition; priority = 2) do _
        it.dragged === nothing && return Consume(false)
        _moveto!(it, it.dragged, mouseposition(ax))
        Consume(true)
    end
    it
end

end
