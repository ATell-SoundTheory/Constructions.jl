using Documenter
using Constructions

const EXAMPLES = joinpath(@__DIR__, "..", "examples")
const GENERATED = joinpath(@__DIR__, "src", "generated")

# The gallery: example scripts (rendered here, in this order) and their animations.
const GALLERY = [
    "triangle_centers",
    "triangle_orthic",
    "triangle_simson_line",
    "triangle_miquel",
    "triangle_symmedians",
    "triangle_brocard",
    "triangle_apollonius",
    "lie_apollonius",
    "cad_fillet_rectangle",
]

include(joinpath(EXAMPLES, "animations.jl"))   # load_example, animate, animations (and common.jl)

# Splits an example script into its title, description and code (without the header comment,
# the include of common.jl and the command-line entry point).
function parse_example(name)
    lines = readlines(joinpath(EXAMPLES, name * ".jl"))
    title = strip(chopprefix(lines[1], "# #"))
    i = 2
    description = String[]
    while i <= length(lines) && startswith(lines[i], "#")
        push!(description, strip(chopprefix(lines[i], "#")))
        i += 1
    end
    code = filter(l -> !occursin("common.jl", l), lines[i:end])
    stop = findfirst(l -> startswith(l, "if abspath(PROGRAM_FILE)"), code)
    stop === nothing || (code = code[1:stop-1])
    title, strip(join(description, "\n")), strip(join(code, "\n"))
end

function render_gallery()
    mkpath(GENERATED)
    md = IOBuffer()
    println(md, """
        # Gallery

        Classical constructions built with Constructions.jl and
        [CliffordGeometry.jl](https://github.com/ATell-SoundTheory/CliffordGeometry.jl): points and
        lines in plane-based geometric algebra (`P2 = CliffordGeometry.PGA2D`), circles in conformal
        geometric algebra (`C2 = CliffordGeometry.CGA2D`) and oriented circles in Lie sphere geometry
        (`L2 = CliffordGeometry.LSG2D`). Every element is defined from the ones it
        depends on, so moving an input updates the whole figure. The figures are rendered from the
        scripts in the
        [`examples`](https://github.com/ATell-SoundTheory/Constructions.jl/tree/main/examples)
        directory, which use the helpers in `examples/common.jl`.
        """)
    animated = ("triangle_centers", "triangle_simson_line", "cad_fillet_rectangle", "lie_apollonius")
    for name in GALLERY
        m = load_example(name)
        C = Base.invokelatest(m.construction)
        Mk.save(joinpath(GENERATED, name * ".png"), Base.invokelatest(m.figure, C))
        title, description, code = parse_example(name)
        image = name in animated ? name * ".gif" : name * ".png"
        println(md, "## ", title, "\n\n", description, "\n\n![", title, "](", image, ")\n\n```julia\n", code, "\n```\n")
    end
    write(joinpath(GENERATED, "gallery.md"), take!(md))
    animations(GENERATED)
end

render_gallery()

DocMeta.setdocmeta!(Constructions, :DocTestSetup, :(using Constructions); recursive = true)

makedocs(;
    modules = [Constructions],
    authors = "Andreas Tell <atell@soundtheory.com> and contributors",
    repo = Remotes.GitHub("ATell-SoundTheory", "Constructions.jl"),
    sitename = "Constructions.jl",
    format = Documenter.HTML(;
        prettyurls = get(ENV, "CI", "false") == "true",
        canonical = "https://ATell-SoundTheory.github.io/Constructions.jl",
        edit_link = "main",
        size_threshold = 400_000,
    ),
    pages = [
        "Home" => "index.md",
        "Quickstart" => "quickstart.md",
        "Gallery" => "generated/gallery.md",
        "Interactivity" => "interactive.md",
        "API" => "api.md",
    ],
)

deploydocs(;
    repo = "github.com/ATell-SoundTheory/Constructions.jl",
    devbranch = "main",
)
