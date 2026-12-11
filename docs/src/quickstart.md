# Quickstart

```@meta
CurrentModule = Constructions
DocTestSetup = :(using Constructions)
```

A construction is a set of named elements. *Placed* elements hold values you give;
*constructed* elements are computed by a rule from other elements and update whenever
those change.

## Building a construction

```jldoctest quickstart
julia> using Constructions

julia> C = Construction();

julia> place!(C, "A", 1)
1

julia> place!(C, "B", 2)
2

julia> construct!(C, "S", +, "A", "B")    # S = A + B
3

julia> construct!(C, "T", x -> x^2, "S")
9

julia> C
Construction with 4 elements:
  A = 1
  B = 2
  S = +(A, B) → 3
  T = λ(S) → 9
```

A rule is any callable; it receives the values of the dependencies in the order given.

## Changing it

Assigning to a placed element (or calling [`modify!`](@ref)) recomputes everything that
depends on it, in dependency order:

```jldoctest quickstart
julia> C["A"] = 10;

julia> C["S"], C["T"]
(12, 144)
```

[`redefine!`](@ref) gives an element a new value or rule while keeping its dependents, and
`delete!` removes an element together with everything that depends on it:

```jldoctest quickstart
julia> redefine!(C, "S", *, "A", "B")    # S = A * B
20

julia> C["T"]
400

julia> delete!(C, "B");

julia> keys(C)
1-element Vector{String}:
 "A"
```

## Errors leave the construction unchanged

Every change is a transaction. If a rule throws, the change is undone and the error is
reported as a [`RuleError`](@ref) that wraps the original exception; a redefinition that
would create a dependency cycle is rejected with a [`ConstructionsError`](@ref):

```jldoctest quickstart
julia> construct!(C, "R", x -> x < 100 ? sqrt(x) : error("too large"), "A")
3.1622776601683795

julia> C["A"] = 1000
ERROR: RuleError: the rule for "R" failed: too large
[...]

julia> C["A"], C["R"]
(10, 3.1622776601683795)
```

## Expressions and macros

[`@construction`](@ref) builds a construction from assignments. On the right-hand side,
`$X` refers to the element `X`; assignments with such references become constructed
elements, the others placed elements. Everything else in the expression is ordinary Julia,
evaluated once in the caller's scope:

```jldoctest dsl
julia> scale = 10;

julia> D = @construction begin
           a = 3
           b = 4
           c = hypot($a, $b)
           d = scale * $c
       end
Construction with 4 elements:
  a = 3
  b = 4
  c = hypot(a, b) → 5.0
  d = scale * c → 50.0

julia> @construct D e = $d - $a
47.0

julia> @modify D a = 0
0

julia> D[:e]
40.0
```

The macros `@place`, `@construct`, `@modify`, `@replace` and `@remove` are shorthands for
the functions above; each also has a positional form, where operators need parentheses:

```jldoctest quickstart
julia> @place C "X" 2
2

julia> @construct(C, "Y", +, "X", "A")
12
```

## Batches

[`batch!`](@ref) and `modify!` with several pairs apply changes together: dependents are
recomputed once at the end, and if anything fails, all changes are undone.

```jldoctest quickstart
julia> modify!(C, "A" => 20, "X" => 5)

julia> C["Y"]
25
```

## Undefined elements

In dynamic geometry, an element can become undefined, for example the intersection of two
lines that are moved until they are parallel. With `on_error = :undefine`, a failing rule
makes its element [`Undefined`](@ref) instead of rejecting the change; elements depending
on it are undefined too and recover when their inputs do. Rules can also return
`Undefined(reason)` themselves.

```jldoctest undefined
julia> U = Construction(on_error = :undefine);

julia> @construction U begin
           x = 4.0
           r = sqrt($x)
           s = $r + 1
       end;

julia> U[:x] = -1.0;

julia> U[:s]
Undefined(depends on undefined "r")

julia> U[:x] = 9.0;

julia> U[:s]
4.0
```

## Observing changes

[`on_change`](@ref) registers a callback that is called with the new value whenever an
element changes:

```jldoctest quickstart
julia> h = on_change(v -> println("Y is now ", v), C, "Y");

julia> C["X"] = 1;
Y is now 21

julia> remove_callback!(C, h)
```

With Observables.jl (or Makie) loaded, [`observable`](@ref)`(C, name)` returns an
`Observable` that follows an element.

## Inspecting dependencies

```jldoctest quickstart
julia> dependencies(C, "Y")
2-element Vector{String}:
 "X"
 "A"

julia> dependents(C, "A")
2-element Vector{String}:
 "R"
 "Y"

julia> dependency_order(C)
4-element Vector{String}:
 "A"
 "X"
 "R"
 "Y"
```

## Plotting (optional)

If Plots.jl is loaded, `plot(C)` draws every element of a construction whose values have a
Plots recipe, in dependency order and labeled by name.
