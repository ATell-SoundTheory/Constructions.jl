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

## Macros

The macros `@place`, `@construct`, `@modify`, `@replace` and `@remove` are shorthands for
the functions above. Operators as rules need the parenthesized form:

```jldoctest quickstart
julia> @place C "X" 2
2

julia> @construct(C, "Y", +, "X", "A")
12
```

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
