"""
    Constructions

A small dependency-graph framework for named constructions.

A [`Construction`](@ref) maps names to elements. *Placed* elements hold values given by the
user; *constructed* elements hold values computed by a rule from other elements. Changing
an element recomputes everything that depends on it, in dependency order.

```julia
using Constructions
C = @construction begin
    A = 1
    B = 2
    S = \$A + \$B          # constructed: recomputed when A or B changes
end
C[:A] = 5                # S becomes 7
```

Every change is a transaction: if a rule throws or a redefinition would create a cycle,
the construction is restored to its previous state and the error is rethrown (or, with
`Construction(on_error = :undefine)`, failing elements become [`Undefined`](@ref)).
Changes can be grouped with [`batch!`](@ref), observed with [`on_change`](@ref), and, with
Makie, explored interactively with [`interact!`](@ref).
"""
module Constructions

export Construction, ConstructionsError, RuleError, Undefined
export place!, construct!, modify!, redefine!, batch!
export dependency_order, dependencies, dependents, isplaced, isconstructed, isundefined
export on_change, remove_callback!, observable, interact!
export @place, @construct, @modify, @replace, @remove, @construction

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

The rule of the constructed element `name` threw `exception`.
"""
struct RuleError <: Exception
    name::String
    exception::Any
end
function Base.showerror(io::IO, e::RuleError)
    print(io, "RuleError: the rule for \"", e.name, "\" failed: ")
    showerror(io, e.exception)
end

"""
    Undefined(reason)

The value of an element that cannot be computed, as in dynamic geometry when two lines
that should intersect become parallel. `reason` is a [`RuleError`](@ref), the name of an
undefined dependency, or anything a rule chooses.

Elements become undefined when their rule returns an `Undefined` (always), or when their
rule throws in a `Construction(on_error = :undefine)`. Elements depending on an undefined
element are undefined too, without calling their rules; they become defined again as soon
as their inputs are.
"""
struct Undefined
    reason::Any
end
Undefined() = Undefined(nothing)
function Base.show(io::IO, u::Undefined)
    print(io, "Undefined(")
    if u.reason isa RuleError
        print(io, "rule for \"", u.reason.name, "\" failed: ", sprint(showerror, u.reason.exception))
    elseif u.reason isa AbstractString
        print(io, "depends on undefined \"", u.reason, "\"")
    elseif u.reason !== nothing
        show(io, u.reason)
    end
    print(io, ")")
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

# Rules written with the expression syntax; `text` is shown instead of `rule(deps...)`.
struct ExprRule{F}
    f::F
    text::String
end
(r::ExprRule)(args...) = r.f(args...)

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
    Callback

Handle returned by [`on_change`](@ref); pass it to [`remove_callback!`](@ref).
"""
struct Callback
    name::String
    f::Any
end

"""
    Construction(; on_error = :throw)

An empty construction. Elements are added with [`place!`](@ref) and [`construct!`](@ref)
(or [`@construction`](@ref) and the other macros) and accessed by name, `C["A"]` or
`C[:A]`.

A construction behaves like a dictionary from names to values in insertion order:
`keys`, `values`, `pairs`, iteration, `length`, `haskey`, `get`, `C[name] = value`
(place or modify) and `delete!` (which also removes all dependents) are supported.

`on_error` decides what happens when a rule throws: with `:throw` the change is undone and
a [`RuleError`](@ref) is thrown; with `:undefine` the element becomes [`Undefined`](@ref).
"""
mutable struct Construction
    elements::Dict{String,AbstractElement}
    order::Vector{String}
    on_error::Symbol
    depth::Int                              # > 0 inside a transaction
    pending::Set{String}                    # modified placed elements awaiting propagation
    touched::Set{String}                    # elements set in the current transaction
    callbacks::Dict{String,Vector{Callback}}
    observables::Dict{String,Any}           # used by the Observables extension
end
function Construction(; on_error::Symbol = :throw)
    on_error in (:throw, :undefine) || throw(ArgumentError("on_error must be :throw or :undefine"))
    Construction(Dict{String,AbstractElement}(), String[], on_error, 0, Set{String}(), Set{String}(),
                 Dict{String,Vector{Callback}}(), Dict{String,Any}())
end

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

Removes the element `name` and, recursively, every element that depends on it, together
with their callbacks.
"""
function Base.delete!(C::Construction, n)
    s = name(_element(C, n))
    _transaction(C) do
        _flush!(C)
        for t in _closure(C, [s])
            e = C.elements[t]
            for d in requires(e)
                haskey(C.elements, d) && delete!(C.elements[d].required_by, t)
            end
            delete!(C.elements, t)
            delete!(C.callbacks, t)
            delete!(C.observables, t)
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
    isundefined(C, name)

Whether the value of `name` is [`Undefined`](@ref).
"""
isundefined(C::Construction, n) = C[n] isa Undefined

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

# ---------------------------------------------------------------------------------------
# Transactions, propagation and notification

# Runs `f` as a transaction: pending modifications are propagated at the end; if anything
# throws, the construction is restored and the error rethrown. After a successful outermost
# transaction, callbacks of changed elements are called. Nested calls join the outer
# transaction.
function _transaction(f, C::Construction)
    C.depth > 0 && return f()
    elements = Dict(n => _copylinks(e) for (n, e) in C.elements)
    order = copy(C.order)
    C.depth = 1
    result = try
        r = f()
        _flush!(C)
        r
    catch
        empty!(C.elements)
        merge!(C.elements, elements)
        empty!(C.order)
        append!(C.order, order)
        empty!(C.pending)
        empty!(C.touched)
        rethrow()
    finally
        C.depth = 0
    end
    _notify!(C, elements)
    result
end

function _notify!(C::Construction, before)
    touched = collect(C.touched)
    empty!(C.touched)
    for n in _toposort(C, filter(t -> haskey(C.elements, t), touched))
        v = C[n]
        old = get(before, n, nothing)
        old !== nothing && isequal(value(old), v) && continue
        for cb in copy(get(C.callbacks, n, Callback[]))
            cb.f(v)
        end
    end
end

_set!(C::Construction, n::String, e::AbstractElement) = (C.elements[n] = e; push!(C.touched, n); e)

function _evaluate(C::Construction, e::ConstructedElement)
    if !(e.rule isa ReadsConstruction)
        args = [value(C.elements[d]) for d in e.requires]
        i = findfirst(a -> a isa Undefined, args)
        i === nothing || return Undefined(e.requires[i])
    end
    try
        e.rule isa ReadsConstruction ? e.rule.f(C) : e.rule(args...)
    catch err
        C.on_error === :undefine && return Undefined(RuleError(e.name, err))
        throw(RuleError(e.name, err))
    end
end

# Recomputes `names` (if constructed) and everything that depends on them.
function _propagate!(C::Construction, names)
    for n in _toposort(C, _closure(C, names))
        e = C.elements[n]
        e isa ConstructedElement && _set!(C, n, _withvalue(e, _evaluate(C, e)))
    end
end

function _flush!(C::Construction)
    isempty(C.pending) && return
    names = collect(C.pending)
    empty!(C.pending)
    _propagate!(C, names)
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
    _transaction(C) do
        _set!(C, s, PlacedElement(s, v, Set{String}()))
        push!(C.order, s)
    end
    v
end

"""
    construct!(C, name, rule, deps...) -> value

Adds a constructed element whose value is `rule(C[deps[1]], C[deps[2]], ...)` and is
recomputed whenever one of its dependencies changes. If the rule throws, nothing is added
and a [`RuleError`](@ref) is thrown (or the element becomes [`Undefined`](@ref) with
`on_error = :undefine`).
"""
function construct!(C::Construction, n, rule, deps...)
    s = _checknew(C, _name(n))
    ds = _deps(C, deps)
    _transaction(C) do
        _flush!(C)
        _set!(C, s, ConstructedElement(s, nothing, Set{String}(), ds, rule))
        push!(C.order, s)
        _link!(C, s, ds)
        _propagate!(C, [s])
    end
    C[s]
end

"""
    modify!(C, name, value) -> value
    modify!(C, name1 => value1, name2 => value2, ...)

Changes the value of placed elements and recomputes their dependents (once, for all given
elements). If a dependent's rule fails, the construction is left unchanged and the
[`RuleError`](@ref) is rethrown.
"""
function modify!(C::Construction, n, v)
    e = _element(C, n)
    e isa PlacedElement || throw(ArgumentError("Element $(name(e)) is a constructed element; use redefine! to change it."))
    _transaction(C) do
        _set!(C, name(e), _withvalue(C.elements[name(e)], v))
        push!(C.pending, name(e))
    end
    v
end
function modify!(C::Construction, changes::Pair...)
    batch!(C) do
        for (n, v) in changes
            modify!(C, n, v)
        end
    end
    nothing
end

"""
    batch!(f, C)

Calls `f()` and treats all changes it makes to `C` as one: modified placed elements are
propagated together at the end (inside `f`, constructed elements still show their old
values), callbacks fire once, and if anything fails, all of the changes are undone.

```julia
batch!(C) do
    C["A"] = Point(0, 1)
    C["B"] = Point(2, 3)
end
```
"""
function batch!(f, C::Construction)
    _transaction(C) do
        f()
    end
    nothing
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
        _flush!(C)
        for d in requires(C.elements[s])
            delete!(C.elements[d].required_by, s)
        end
        e = newelement()
        _set!(C, s, e)
        _link!(C, s, requires(e))
        _propagate!(C, [s])
    end
end

# ---------------------------------------------------------------------------------------
# Observers

"""
    on_change(f, C, name) -> Callback

Calls `f(value)` whenever the value of `name` changes: after every successful change of the
construction that gives the element a new value (compared with `isequal`), in dependency
order. Remove the callback with [`remove_callback!`](@ref); deleting the element removes it
too.
"""
function on_change(f, C::Construction, n)
    s = name(_element(C, n))
    cb = Callback(s, f)
    push!(get!(Vector{Callback}, C.callbacks, s), cb)
    cb
end

"""
    remove_callback!(C, callback)

Unregisters a callback returned by [`on_change`](@ref).
"""
function remove_callback!(C::Construction, cb::Callback)
    haskey(C.callbacks, cb.name) && filter!(c -> c !== cb, C.callbacks[cb.name])
    nothing
end

"""
    observable(C, name)

An `Observables.Observable` that follows the value of `name` (the same one on every call).
Requires Observables.jl (loaded for example by Makie).
"""
function observable end

"""
    interact!(ax, C; draw, position, place, draggable, style, names)

Draws the elements of `C` into the Makie axis `ax`, redraws them whenever they change, and
lets you drag the `draggable` placed elements (by default all placed elements) with the
mouse. Requires Makie.

- `draw(ax, value; kwargs...)` draws one value and returns its plot(s). By default `(x, y)`
  tuples and named tuples are drawn as markers and other values with `Makie.plot!`.
  With CliffordGeometry use `draw = draw!`.
- `position(value)` returns the `(x, y)` position of a draggable value; default
  `Tuple(value)`. With CliffordGeometry use `position = coordinates`.
- `place(x, y)` creates the value of a dragged element at a new position; default
  `(x, y) -> (x, y)`. With CliffordGeometry use `place = Point`.
- `style`: keyword arguments per element name for `draw`, e.g.
  `Dict("O" => (; color = :red))`.
- `names`: the elements to draw (default all; [`Undefined`](@ref) ones are skipped).

Moves that make a rule fail are ignored, so the construction always stays valid.
"""
function interact! end

# ---------------------------------------------------------------------------------------
# Display

_rulename(r::ReadsConstruction) = "rule(C)"
function _rulename(r)
    n = r isa Function ? string(nameof(r)) : string(nameof(typeof(r)))
    startswith(n, "#") ? "λ" : n
end
_ruletext(e::ConstructedElement) =
    e.rule isa ExprRule ? e.rule.text : string(_rulename(e.rule), "(", join(e.requires, ", "), ")")

Base.show(io::IO, C::Construction) = print(io, "Construction(", length(C), length(C) == 1 ? " element)" : " elements)")

function Base.show(io::IO, ::MIME"text/plain", C::Construction)
    print(io, "Construction with ", length(C), length(C) == 1 ? " element" : " elements", isempty(C) ? "" : ":")
    ctx = IOContext(io, :compact => true, :limit => true)
    for n in dependency_order(C)
        e = C.elements[n]
        print(io, "\n  ", n, " = ")
        e isa ConstructedElement && print(io, _ruletext(e), " → ")
        show(ctx, value(e))
    end
end

# ---------------------------------------------------------------------------------------
# Macros

# Expression rules: `$X` refers to the element named X (an identifier or a string literal;
# `$x` and `$(x)` parse identically, so names held in variables need the positional form);
# everything else is ordinary Julia, evaluated in the caller's scope. Returns (dependency
# names, argument symbols, body, display text).
function _exprrule(ex)
    deps, args = Any[], Symbol[]
    function body(x)
        if x isa Expr && x.head === :$
            nm = x.args[1]
            nm isa Union{Symbol,String} || error("`\$` must be followed by an element name or a string literal, got `\$($nm)`")
            key = string(nm)
            i = findfirst(isequal(key), deps)
            if i === nothing
                push!(deps, key)
                push!(args, gensym(nm isa Symbol ? nm : :dep))
                i = length(deps)
            end
            return args[i]
        end
        x isa Expr ? Expr(x.head, map(body, x.args)...) : x
    end
    shown(x) = x isa Expr && x.head === :$ ? (x.args[1] isa Symbol ? x.args[1] : Symbol(string(x.args[1]))) :
               x isa Expr ? Expr(x.head, map(shown, x.args)...) : x
    deps, args, body(ex), string(Base.remove_linenums!(shown(ex)))
end

_hasref(x) = x isa Expr && (x.head === :$ || any(_hasref, x.args))

function _lhsname(lhs)
    lhs isa Symbol && return string(lhs)
    lhs isa String && return lhs
    error("the element name must be an identifier, got $lhs")
end

# `name = expr` as a call to construct! (or redefine!, with `f = :redefine!`).
function _exprcall(f, C, lhs, rhs)
    deps, args, body, text = _exprrule(rhs)
    rule = esc(:(($(args...),) -> $body))
    :($f($(esc(C)), $(_lhsname(lhs)), $ExprRule($rule, $text), $(map(esc, deps)...)))
end

"""
    @place C name value
    @place C name = value

Same as [`place!`](@ref)`(C, name, value)`: adds a placed element and returns its value.
"""
macro place(C, n, v)
    :(place!($(esc(C)), $(esc(n)), $(esc(v))))
end
macro place(C, ex)
    Meta.isexpr(ex, :(=)) || error("expected `@place C name = value`")
    :(place!($(esc(C)), $(_lhsname(ex.args[1])), $(esc(ex.args[2]))))
end

"""
    @construct C name = expression
    @construct(C, name, rule, deps...)

Adds a constructed element and returns its value. In the expression form, `\$X` refers to
the element `X` (use `\$("a name")` for names that are not identifiers, and the positional
form for names held in variables); the expression is
recomputed whenever a referenced element changes, and everything else in it is evaluated
in the caller's scope:

```julia
@construct C M = midpoint(\$A, \$B)
@construct C P = rotation(\$O, θ)(\$A)     # θ is a local variable
```

The positional form is the same as [`construct!`](@ref)`(C, name, rule, deps...)`, with
`rule(C[deps[1]], ...)`; operators need parentheses, `@construct(C, "S", +, "A", "B")`.
"""
macro construct(C, ex)
    Meta.isexpr(ex, :(=)) || error("expected `@construct C name = expression`")
    _exprcall(:construct!, C, ex.args[1], ex.args[2])
end
macro construct(C, n, rule, deps...)
    :(construct!($(esc(C)), $(esc(n)), $(esc(rule)), $(map(esc, deps)...)))
end

"""
    @modify C name value
    @modify C name = value

Same as [`modify!`](@ref)`(C, name, value)`.
"""
macro modify(C, n, v)
    :(modify!($(esc(C)), $(esc(n)), $(esc(v))))
end
macro modify(C, ex)
    Meta.isexpr(ex, :(=)) || error("expected `@modify C name = value`")
    :(modify!($(esc(C)), $(_lhsname(ex.args[1])), $(esc(ex.args[2]))))
end

"""
    @replace C name = expression
    @replace C name value
    @replace(C, name, rule, deps...)

Same as [`redefine!`](@ref): gives an element a new value or rule, keeping its dependents.
An expression with `\$`-references makes it a constructed element, one without makes it a
placed element.
"""
macro replace(C, ex)
    Meta.isexpr(ex, :(=)) || error("expected `@replace C name = expression`")
    lhs, rhs = ex.args
    _hasref(rhs) ? _exprcall(:redefine!, C, lhs, rhs) : :(redefine!($(esc(C)), $(_lhsname(lhs)), $(esc(rhs))))
end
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

"""
    @construction begin ... end
    @construction C begin ... end

Builds a construction from assignments, or adds them to `C`. Assignments whose right-hand
side refers to elements with `\$` become constructed elements; the others become placed
elements. All additions form one transaction. Returns the construction.

```julia
C = @construction begin
    A = Point(0, 0)
    B = Point(4, 0)
    M = midpoint(\$A, \$B)
    L = \$A ∨ \$B
end
```
"""
macro construction(block)
    _construction(:($Construction()), block)
end
macro construction(C, block)
    _construction(esc(C), block)
end

function _construction(C, block)
    Meta.isexpr(block, :block) || error("expected a begin ... end block")
    c = gensym(:C)
    steps = Any[]
    for ex in block.args
        ex isa LineNumberNode && (push!(steps, ex); continue)
        Meta.isexpr(ex, :(=)) || error("@construction expects assignments `name = expression`, got $ex")
        lhs, rhs = ex.args
        push!(steps, _hasref(rhs) ? _exprcall(:construct!, c, lhs, rhs) :
                     :(place!($(esc(c)), $(_lhsname(lhs)), $(esc(rhs)))))
    end
    quote
        $(esc(c)) = $C
        batch!($(esc(c))) do
            $(steps...)
        end
        $(esc(c))
    end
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
