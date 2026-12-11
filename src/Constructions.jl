"""
    Constructions

A small dependency-graph framework for named constructions.

A [`Construction`](@ref) maps names to elements. *Placed* elements hold values given by the
user; *constructed* elements hold values computed by a rule from other elements. Changing
an element recomputes everything that depends on it, in dependency order.

```julia
using Constructions
C = Construction()
place!(C, "A", 1)
place!(C, "B", 2)
construct!(C, "S", +, "A", "B")    # S = A + B = 3
C["A"] = 5                          # S becomes 7
```

Every change is a transaction: if a rule throws or a redefinition would create a cycle,
the construction is restored to its previous state and the error is rethrown.
"""
module Constructions

export Construction, ConstructionsError, RuleError
export place!, construct!, modify!, redefine!
export dependency_order, dependencies, dependents, isplaced, isconstructed
export @place, @construct, @modify, @replace, @remove

"""
    ConstructionsError(msg)

Error in the structure of a construction, such as a dependency cycle.
"""
struct ConstructionsError <: Exception
    msg::String
end
Base.showerror(io::IO, e::ConstructionsError) = print(io, "ConstructionsError: ", e.msg)

"""
    RuleError(name, exception)

The rule of the constructed element `name` threw `exception`. The construction is left
unchanged.
"""
struct RuleError <: Exception
    name::String
    exception::Any
end
function Base.showerror(io::IO, e::RuleError)
    print(io, "RuleError: the rule for \"", e.name, "\" failed: ")
    showerror(io, e.exception)
end

abstract type AbstractElement end

# The former name of `AbstractElement`.
const AbstractGeometricElement = AbstractElement

struct PlacedElement <: AbstractElement
    name::String
    value::Any
    required_by::Set{String}
end

struct ConstructedElement <: AbstractElement
    name::String
    value::Any
    required_by::Set{String}
    requires::Vector{String}   # in argument order; may repeat a name
    rule::Any                  # called with the values of `requires`
end

# Rules of the legacy API, which receive the whole construction.
struct ReadsConstruction
    f::Any
end

name(e::AbstractElement) = e.name
value(e::AbstractElement) = e.value
required_by(e::AbstractElement) = e.required_by
requires(e::ConstructedElement) = e.requires
requires(::PlacedElement) = String[]

_withvalue(e::PlacedElement, v) = PlacedElement(e.name, v, e.required_by)
_withvalue(e::ConstructedElement, v) = ConstructedElement(e.name, v, e.required_by, e.requires, e.rule)
_copylinks(e::PlacedElement) = PlacedElement(e.name, e.value, copy(e.required_by))
_copylinks(e::ConstructedElement) = ConstructedElement(e.name, e.value, copy(e.required_by), e.requires, e.rule)

"""
    Construction()

An empty construction. Elements are added with [`place!`](@ref) and [`construct!`](@ref)
(or the corresponding macros) and accessed by name, `C["A"]`. Names are strings; symbols
are accepted and converted.

A construction behaves like a dictionary from names to values in insertion order:
`keys`, `values`, `pairs`, iteration, `length`, `haskey`, `get`, `C[name] = value`
(place or modify) and `delete!` (which also removes all dependents) are supported.
"""
struct Construction
    elements::Dict{String,AbstractElement}
    order::Vector{String}
end
Construction() = Construction(Dict{String,AbstractElement}(), String[])

_name(n::AbstractString) = String(n)
_name(n::Symbol) = String(n)
_name(n) = throw(ArgumentError("element names must be strings or symbols, got $(repr(n))"))

function _element(C::Construction, n)
    s = _name(n)
    haskey(C.elements, s) || throw(ArgumentError("Element $s not found."))
    C.elements[s]
end

# ---------------------------------------------------------------------------------------
# Collection interface

Base.getindex(C::Construction, n) = value(_element(C, n))
Base.haskey(C::Construction, n::Union{AbstractString,Symbol}) = haskey(C.elements, _name(n))
Base.get(C::Construction, n, default) = haskey(C, n) ? C[n] : default
Base.length(C::Construction) = length(C.order)
Base.isempty(C::Construction) = isempty(C.order)
Base.keys(C::Construction) = copy(C.order)
Base.values(C::Construction) = [value(C.elements[n]) for n in C.order]
Base.pairs(C::Construction) = [n => value(C.elements[n]) for n in C.order]
Base.iterate(C::Construction, i = 1) = i > length(C.order) ? nothing : (C.order[i] => value(C.elements[C.order[i]]), i + 1)
Base.eltype(::Type{Construction}) = Pair{String,Any}

"""
    C[name] = value

Places a new element, or modifies a placed one (see [`modify!`](@ref)). Constructed
elements cannot be assigned; use [`redefine!`](@ref).
"""
function Base.setindex!(C::Construction, v, n)
    haskey(C, n) ? modify!(C, n, v) : place!(C, n, v)
    C
end

"""
    delete!(C::Construction, name)

Removes the element `name` and, recursively, every element that depends on it.
"""
function Base.delete!(C::Construction, n)
    s = name(_element(C, n))
    _transaction(C) do
        for t in _closure(C, [s])
            e = C.elements[t]
            for d in requires(e)
                haskey(C.elements, d) && delete!(C.elements[d].required_by, t)
            end
            delete!(C.elements, t)
        end
        filter!(t -> haskey(C.elements, t), C.order)
    end
    C
end

"""
    isplaced(C, name)

Whether `name` is a placed element, holding a given value.
"""
isplaced(C::Construction, n) = _element(C, n) isa PlacedElement

"""
    isconstructed(C, name)

Whether `name` is a constructed element, computed by a rule.
"""
isconstructed(C::Construction, n) = _element(C, n) isa ConstructedElement

"""
    dependencies(C, name) -> Vector{String}

The elements that `name` is computed from (empty for placed elements).
"""
dependencies(C::Construction, n) = unique(requires(_element(C, n)))

"""
    dependents(C, name; transitive = false) -> Vector{String}

The elements computed directly from `name`, or with `transitive = true` all elements
that depend on it, in dependency order.
"""
function dependents(C::Construction, n; transitive::Bool = false)
    s = name(_element(C, n))
    set = transitive ? setdiff!(_closure(C, [s]), [s]) : required_by(C.elements[s])
    _toposort(C, set)
end

# ---------------------------------------------------------------------------------------
# Graph algorithms

# `names` together with all their transitive dependents.
function _closure(C::Construction, names)
    result = Set{String}(names)
    stack = collect(names)
    while !isempty(stack)
        for d in required_by(C.elements[pop!(stack)])
            d in result || (push!(result, d); push!(stack, d))
        end
    end
    result
end

# The elements of `subset` in dependency order (dependencies within `subset` first, ties in
# insertion order). Throws a ConstructionsError if they contain a cycle.
function _toposort(C::Construction, subset)
    pending = Dict(n => count(d -> d in subset, unique(requires(C.elements[n]))) for n in subset)
    result = String[]
    while !isempty(pending)
        ready = [n for n in C.order if get(pending, n, -1) == 0]
        isempty(ready) && throw(ConstructionsError("dependency cycle among $(sort!(collect(keys(pending))))"))
        for n in ready
            delete!(pending, n)
            push!(result, n)
            for d in required_by(C.elements[n])
                haskey(pending, d) && (pending[d] -= 1)
            end
        end
    end
    result
end

"""
    dependency_order(C::Construction) -> Vector{String}

All element names, ordered so that every element comes after the elements it depends on
(ties in insertion order).
"""
dependency_order(C::Construction) = _toposort(C, keys(C.elements))

# Runs `f`; if it throws, restores the construction to its previous state and rethrows.
function _transaction(f, C::Construction)
    elements = Dict(n => _copylinks(e) for (n, e) in C.elements)
    order = copy(C.order)
    try
        return f()
    catch
        empty!(C.elements)
        merge!(C.elements, elements)
        empty!(C.order)
        append!(C.order, order)
        rethrow()
    end
end

function _evaluate(C::Construction, e::ConstructedElement)
    try
        e.rule isa ReadsConstruction ? e.rule.f(C) : e.rule((value(C.elements[d]) for d in e.requires)...)
    catch err
        throw(RuleError(e.name, err))
    end
end

# Recomputes `names` (if constructed) and everything that depends on them.
function _propagate!(C::Construction, names)
    for n in _toposort(C, _closure(C, names))
        e = C.elements[n]
        e isa ConstructedElement && (C.elements[n] = _withvalue(e, _evaluate(C, e)))
    end
end

function _checknew(C::Construction, s::String)
    haskey(C.elements, s) && throw(ArgumentError("Name $s is already used in the construction."))
    s
end

function _deps(C::Construction, deps)
    ds = String[_name(d) for d in deps]
    unknown = filter(d -> !haskey(C.elements, d), ds)
    isempty(unknown) || throw(ArgumentError("Unknown dependencies: $(join(unique(unknown), ", "))"))
    ds
end

function _link!(C::Construction, s::String, deps)
    for d in deps
        push!(C.elements[d].required_by, s)
    end
end

# ---------------------------------------------------------------------------------------
# Building and changing constructions

"""
    place!(C, name, value) -> value

Adds a placed element holding `value`.
"""
function place!(C::Construction, n, v)
    s = _checknew(C, _name(n))
    C.elements[s] = PlacedElement(s, v, Set{String}())
    push!(C.order, s)
    v
end

"""
    construct!(C, name, rule, deps...) -> value

Adds a constructed element whose value is `rule(C[deps[1]], C[deps[2]], ...)` and is
recomputed whenever one of its dependencies changes. Throws a [`RuleError`](@ref) (and adds
nothing) if the rule fails.
"""
function construct!(C::Construction, n, rule, deps...)
    s = _checknew(C, _name(n))
    ds = _deps(C, deps)
    _transaction(C) do
        C.elements[s] = ConstructedElement(s, nothing, Set{String}(), ds, rule)
        push!(C.order, s)
        _link!(C, s, ds)
        _propagate!(C, [s])
    end
    C[s]
end

"""
    modify!(C, name, value) -> value

Changes the value of a placed element and recomputes its dependents. If a dependent's rule
fails, the construction is left unchanged and the [`RuleError`](@ref) is rethrown.
"""
function modify!(C::Construction, n, v)
    e = _element(C, n)
    e isa PlacedElement || throw(ArgumentError("Element $(name(e)) is a constructed element; use redefine! to change it."))
    _transaction(C) do
        C.elements[name(e)] = _withvalue(C.elements[name(e)], v)
        _propagate!(C, [name(e)])
    end
    v
end

"""
    redefine!(C, name, value) -> value
    redefine!(C, name, rule, deps...) -> value

Turns an existing element into a placed element holding `value`, or into a constructed
element with a new rule and dependencies, keeping its dependents. A redefinition that would
make an element depend on itself throws a [`ConstructionsError`](@ref) and changes nothing.
"""
function redefine!(C::Construction, n, v)
    e = _element(C, n)
    _redefine!(C, name(e)) do
        PlacedElement(name(e), v, required_by(e))
    end
    v
end
function redefine!(C::Construction, n, rule, dep, deps...)
    e = _element(C, n)
    ds = _deps(C, (dep, deps...))
    _redefine!(C, name(e)) do
        ConstructedElement(name(e), nothing, required_by(e), ds, rule)
    end
    C[n]
end

function _redefine!(newelement, C::Construction, s::String)
    _transaction(C) do
        for d in requires(C.elements[s])
            delete!(C.elements[d].required_by, s)
        end
        e = newelement()
        C.elements[s] = e
        _link!(C, s, requires(e))
        _propagate!(C, [s])
    end
end

# ---------------------------------------------------------------------------------------
# Display

_rulename(r::ReadsConstruction) = "rule(C)"
function _rulename(r)
    n = r isa Function ? string(nameof(r)) : string(nameof(typeof(r)))
    startswith(n, "#") ? "λ" : n
end

Base.show(io::IO, C::Construction) = print(io, "Construction(", length(C), length(C) == 1 ? " element)" : " elements)")

function Base.show(io::IO, ::MIME"text/plain", C::Construction)
    print(io, "Construction with ", length(C), length(C) == 1 ? " element" : " elements", isempty(C) ? "" : ":")
    ctx = IOContext(io, :compact => true, :limit => true)
    for n in dependency_order(C)
        e = C.elements[n]
        print(io, "\n  ", n, " = ")
        if e isa ConstructedElement
            print(io, _rulename(e.rule), "(", join(e.requires, ", "), ") → ")
        end
        show(ctx, value(e))
    end
end

# ---------------------------------------------------------------------------------------
# Macros

"""
    @place C name value

Same as [`place!`](@ref)`(C, name, value)`: adds a placed element and returns its value.
"""
macro place(C, n, v)
    :(place!($(esc(C)), $(esc(n)), $(esc(v))))
end

"""
    @construct(C, name, rule, deps...)

Same as [`construct!`](@ref)`(C, name, rule, deps...)`: adds an element computed as
`rule(C[deps[1]], ...)` and returns its value. The rule and the dependency names are
evaluated once, when the element is defined. Operators need the parenthesized form,
`@construct(C, "S", +, "A", "B")`.
"""
macro construct(C, n, rule, deps...)
    :(construct!($(esc(C)), $(esc(n)), $(esc(rule)), $(map(esc, deps)...)))
end

"""
    @modify C name value

Same as [`modify!`](@ref)`(C, name, value)`.
"""
macro modify(C, n, v)
    :(modify!($(esc(C)), $(esc(n)), $(esc(v))))
end

"""
    @replace C name value
    @replace(C, name, rule, deps...)

Same as [`redefine!`](@ref): turns an element into a placed or constructed element,
keeping its dependents, and returns its new value.
"""
macro replace(C, n, args...)
    :(redefine!($(esc(C)), $(esc(n)), $(map(esc, args)...)))
end

"""
    @remove C name

Same as `delete!(C, name)`: removes the element and everything that depends on it.
"""
macro remove(C, n)
    :(delete!($(esc(C)), $(esc(n))); nothing)
end

# ---------------------------------------------------------------------------------------
# Deprecated API of version 0.1

function place_element!(C::Construction, n::String, v)
    Base.depwarn("`place_element!` is deprecated, use `place!` instead.", :place_element!)
    place!(C, n, v)
    nothing
end
function construct_element!(C::Construction, n::String, f::Function, deps::Set{String})
    Base.depwarn("`construct_element!` is deprecated, use `construct!` with a rule of the dependency values instead.", :construct_element!)
    construct!(C, n, ReadsConstruction(f), deps...)
    nothing
end
function modify_placed_element!(C::Construction, n::String, v)
    Base.depwarn("`modify_placed_element!` is deprecated, use `modify!` instead.", :modify_placed_element!)
    modify!(C, n, v)
    nothing
end
function remove_element!(C::Construction, n::String)
    Base.depwarn("`remove_element!` is deprecated, use `delete!` instead.", :remove_element!)
    delete!(C, n)
    nothing
end
function replace_element!(C::Construction, n::String, v)
    Base.depwarn("`replace_element!` is deprecated, use `redefine!` instead.", :replace_element!)
    redefine!(C, n, v)
    nothing
end
function replace_element!(C::Construction, n::String, f::Function, deps::Set{String})
    Base.depwarn("`replace_element!` is deprecated, use `redefine!` instead.", :replace_element!)
    isempty(deps) && throw(ArgumentError("a constructed element needs at least one dependency"))
    redefine!(C, n, ReadsConstruction(f), deps...)
    nothing
end

end
