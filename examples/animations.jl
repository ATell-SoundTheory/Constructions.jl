# Animations of some of the examples: a placed element changes from frame to frame, and
# the construction recomputes everything that depends on it.
#
#   julia --project=examples examples/animations.jl     # writes GIFs into examples/

include(joinpath(@__DIR__, "common.jl"))

"Loads an example script into its own module (they all define `construction` and `scene!`)."
function load_example(name)
    m = Module(Symbol(name))
    Core.eval(m, :(include(path) = Base.include($m, path)))
    Base.include(m, joinpath(@__DIR__, name * ".jl"))
    m
end

"Records `frames` frames of an example; `update!(C, t)` changes the construction for `t` in [0, 1)."
function animate(name, file, update!; frames = 90, framerate = 30)
    m = load_example(name)
    C = Base.invokelatest(m.construction)
    fig = Base.invokelatest(m.figure, C)
    ax = fig.content[1]
    Mk.record(fig, file, range(0, 1; length = frames + 1)[1:end-1]; framerate) do t
        Base.invokelatest(update!, C, t)
        empty!(ax)
        Base.invokelatest(m.scene!, ax, C)
    end
    println("saved ", file)
end

function animations(dir = @__DIR__)
    # a vertex moving on an ellipse: the Euler line and nine-point circle follow
    animate("triangle_centers", joinpath(dir, "triangle_centers.gif"), (C, t) ->
        (C[:C] = P2.Point(-0.3 + 0.9 * cos(2π * t), 0.6 + 0.7 * sin(2π * t))))
    # P travelling once around the circumcircle
    animate("triangle_simson_line", joinpath(dir, "triangle_simson_line.gif"), (C, t) -> (C[:t] = 2π * t))
    # a growing fillet radius; beyond half the height the fillets are undefined
    animate("cad_fillet_rectangle", joinpath(dir, "cad_fillet_rectangle.gif"), (C, t) ->
        modify!(C, :r => 1.05 * sin(π * t), :angle => 0.35 + 0.5 * sin(2π * t)))
    # one circle circling and breathing: the eight tangent circles follow
    animate("lie_apollonius", joinpath(dir, "lie_apollonius.gif"), (C, t) ->
        modify!(C, :C => P2.Point(0.1 + 0.5 * cos(2π * t), 1.4 + 0.3 * sin(2π * t)), :rC => 0.65 + 0.2 * sin(4π * t)))
end

if abspath(PROGRAM_FILE) == @__FILE__
    animations()
end
