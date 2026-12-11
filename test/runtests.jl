using Constructions
using Test
using Aqua
using Observables
import Makie

@testset "Constructions.jl" begin
    @testset "place/construct basics" begin
        C = Constructions.Construction()
        vA = @place C "A" 1
        vB = @place C "B" 2
        @test vA == 1
        @test vB == 2
        # Construct S = A + B
    vS = @construct(C, "S", +, "A", "B")
        @test vS == 3
        # Topological order: A,B before S
        order = Constructions.dependency_order(C)
        iA = findfirst(==("A"), order)
        iB = findfirst(==("B"), order)
        iS = findfirst(==("S"), order)
        @test iA < iS
        @test iB < iS
    end

    @testset "modify propagates" begin
        C = Constructions.Construction()
        @place C "A" 1
        @place C "B" 2
    @construct(C, "S", +, "A", "B")  # S=3
        @modify C "A" 5                 # S should become 7
        @test C["S"] == 7
    end

    @testset "modify propagates transitively" begin
        C = Constructions.Construction()
        @place C "A" 1
        @construct(C, "B", x -> 2x, "A")
        @construct(C, "C", x -> x + 100, "B")
        @construct(C, "D", +, "B", "C")
        @modify C "A" 5
        @test C["B"] == 10
        @test C["C"] == 110
        @test C["D"] == 120
    end

    @testset "replace placed and constructed" begin
        C = Constructions.Construction()
        @place C "A" 1
        @place C "B" 2
    @construct(C, "S", +, "A", "B")  # 3
        # Replace placed B -> 10
        rB = @replace C "B" 10
        @test rB == 10
        @test C["S"] == 11
        # Replace constructed S rule: S = A*B
    rS = @replace(C, "S", *, "A", "B")
        @test rS == 10
        @test C["S"] == 10
    end

    @testset "remove cascades" begin
        C = Constructions.Construction()
        @place C "A" 1
        @place C "B" 2
    @construct(C, "S", +, "A", "B")
        # Removing A removes S as dependent
        @remove C "A"
        @test_throws ArgumentError C["A"]
        @test_throws ArgumentError C["S"]
        # B still exists
        @test C["B"] == 2
    end

    @testset "errors" begin
        C = Constructions.Construction()
        @place C "A" 1
        @test_throws ArgumentError @place C "A" 99
    @test_throws ArgumentError @construct(C, "S", +, "A", "ZzzUnknown")
    @construct(C, "S", +, "A") # construct S=A
        # modifying constructed should error
        @test_throws ArgumentError @modify C "S" 123
    end

    @testset "cycles are detected" begin
        C = Constructions.Construction()
        @place C "A" 1
        # Build a valid chain first: X <- A, Y <- X
        @construct(C, "X", x->x+1, "A")
        @construct(C, "Y", y->y+1, "X")
        # Making X depend on Y would create a cycle: rejected, the graph is unchanged
        @test_throws Constructions.ConstructionsError @replace(C, "X", y->y+1, "Y")
        @test C["X"] == 2 && C["Y"] == 3
        # Redefining X in terms of A again works
        order = Constructions.dependency_order(C)
        @test findfirst(==("A"), order) < findfirst(==("X"), order) < findfirst(==("Y"), order)
        @test C["Y"] == (C["X"] + 1)
    end

    @testset "function API and collection interface" begin
        C = Construction()
        @test place!(C, "A", 1) == 1
        @test place!(C, :B, 2) == 2
        @test construct!(C, "S", +, "A", "B") == 3
        @test construct!(C, "T", *, "S", "S") == 9
        @test haskey(C, "S") && haskey(C, :S) && !haskey(C, "X")
        @test length(C) == 4 && keys(C) == ["A", "B", "S", "T"]
        @test collect(C) == ["A" => 1, "B" => 2, "S" => 3, "T" => 9]
        @test values(C) == [1, 2, 3, 9] && get(C, "X", :none) === :none
        C["A"] = 10
        @test C["S"] == 12 && C["T"] == 144
        C["N"] = 0
        @test C["N"] == 0
        @test_throws ArgumentError (C["S"] = 1)
        @test modify!(C, "B", 0) == 0 && C[:T] == 100
        @test isplaced(C, "A") && isconstructed(C, "S")
        @test dependencies(C, "T") == ["S"] && dependencies(C, "A") == String[]
        @test dependents(C, "A") == ["S"]
        @test dependents(C, "A"; transitive = true) == ["S", "T"]
        @test redefine!(C, "S", -, "A", "B") == 10
        @test C["T"] == 100
        @test redefine!(C, "S", 3) == 3 && isplaced(C, "S") && C["T"] == 9
        delete!(C, "S")
        @test !haskey(C, "S") && !haskey(C, "T") && keys(C) == ["A", "B", "N"]
        @test_throws ArgumentError place!(C, 1, 1)
    end

    @testset "rules and dependencies are captured once" begin
        calls = Ref(0)
        factory() = (calls[] += 1; x -> x + 1)
        C = Construction()
        @place C "A" 1
        @construct(C, "S", factory(), "A")
        @modify C "A" 2
        @modify C "A" 3
        @test calls[] == 1 && C["S"] == 4
        dep = "A"
        @place C "B" 100
        @construct(C, "I", identity, dep)
        dep = "B"
        @modify C "A" 7
        @test C["I"] == 7
    end

    @testset "failed changes roll back" begin
        C = Construction()
        @place C "A" 1
        @construct(C, "B", x -> x + 1, "A")
        @construct(C, "D", x -> x > 3 ? error("too big") : x, "A")
        err = try
            @modify C "A" 5
        catch e
            e
        end
        @test err isa RuleError && err.name == "D" && err.exception isa ErrorException
        @test occursin("the rule for \"D\" failed: too big", sprint(showerror, err))
        @test C["A"] == 1 && C["B"] == 2 && C["D"] == 1

        # a failing redefinition keeps the element and its dependents
        @construct(C, "E", x -> 2x, "B")
        @test_throws RuleError @replace(C, "B", x -> error("boom"), "A")
        @test C["B"] == 2 && C["E"] == 4 && dependents(C, "B") == ["E"]

        # a failing construction adds nothing
        @test_throws RuleError @construct(C, "F", x -> sqrt(-x), "A")
        @test !haskey(C, "F") && dependents(C, "A") == ["B", "D"]

        # a rejected cycle leaves the graph intact
        @test_throws ConstructionsError redefine!(C, "B", identity, "E")
        @test_throws ConstructionsError redefine!(C, "B", identity, "B")
        @test dependency_order(C) == ["A", "B", "D", "E"] && C["E"] == 4
    end

    @testset "dependency order is deterministic" begin
        C = Construction()
        for n in ("z", "y", "x")
            @place C n 1
        end
        @construct(C, "w", +, "x", "z")
        @construct(C, "v", identity, "y")
        @test dependency_order(C) == ["z", "y", "x", "w", "v"]
    end

    @testset "display" begin
        C = Construction()
        @place C "A" 1
        @construct(C, "S", +, "A", "A")
        @construct(C, "T", x -> x^2, "S")
        @test sprint(show, C) == "Construction(3 elements)"
        @test sprint(show, MIME("text/plain"), C) ==
              "Construction with 3 elements:\n  A = 1\n  S = +(A, A) → 2\n  T = λ(S) → 4"
        @test sprint(show, MIME("text/plain"), Construction()) == "Construction with 0 elements"
    end

    @testset "deprecated API" begin
        C = Construction()
        Constructions.place_element!(C, "A", 1)
        Constructions.construct_element!(C, "S", C -> C["A"] + 1, Set(["A"]))
        @test C["S"] == 2
        Constructions.modify_placed_element!(C, "A", 5)
        @test C["S"] == 6
        Constructions.replace_element!(C, "S", C -> 2C["A"], Set(["A"]))
        @test C["S"] == 10
        Constructions.replace_element!(C, "A", 1)
        @test C["S"] == 2
        Constructions.remove_element!(C, "A")
        @test isempty(C)
    end

    @testset "expression DSL" begin
        θ = 2
        C = @construction begin
            A = 1
            B = 10
            S = $A + $B
            T = $S * θ + $A          # θ is captured from the caller's scope
        end
        @test C["S"] == 11 && C["T"] == 23
        @test isplaced(C, :A) && isconstructed(C, :T)
        @test dependencies(C, :T) == ["S", "A"]
        @test sprint(show, MIME("text/plain"), C) ==
              "Construction with 4 elements:\n  A = 1\n  B = 10\n  S = A + B → 11\n  T = S * θ + A → 23"
        @modify C A = 2
        @test C[:T] == 26
        @place C D = 5
        @construct C E = max($D, $("A"))
        @test C[:E] == 5
        @construct C F = -$("B")
        @test C[:F] == -10 && dependencies(C, :F) == ["B"]
        @replace C S = $A - $B
        @test C[:S] == -8 && C[:T] == -14
        @replace C S = 0
        @test isplaced(C, :S) && C[:T] == 2
        @construction C begin
            G = $D + 1
            H = 100
        end
        @test C[:G] == 6 && C[:H] == 100
        @test_throws RuleError @construction C begin
            I = 1
            J = $I + "x"
        end
        @test !haskey(C, :I) && !haskey(C, :J)   # the whole block was rolled back
    end

    @testset "batches" begin
        C = Construction()
        @place C "A" 1
        @place C "B" 2
        calls = Ref(0)
        construct!(C, "S", (a, b) -> (calls[] += 1; a + b), "A", "B")
        calls[] = 0
        modify!(C, "A" => 10, "B" => 20)
        @test C["S"] == 30 && calls[] == 1
        batch!(C) do
            C["A"] = 100
            C["B"] = 200
            @test C["S"] == 30           # propagated at the end of the batch
        end
        @test C["S"] == 300 && calls[] == 2
        # the batch is one transaction
        construct!(C, "R", a -> a > 1000 ? error("too big") : a, "A")
        @test_throws RuleError batch!(C) do
            C["B"] = 1
            C["A"] = 5000
        end
        @test C["A"] == 100 && C["B"] == 200 && C["S"] == 300
        # structural changes inside a batch see propagated values
        batch!(C) do
            C["A"] = 1
            construct!(C, "U", identity, "S")
        end
        @test C["U"] == 201
    end

    @testset "undefined elements" begin
        C = Construction(on_error = :undefine)
        @place C "x" 4.0
        @construct C r = sqrt($x)
        @construct C s = $r + 1
        @construct C n = $x > 10 ? Undefined("too large") : $x
        @test C["s"] == 3
        C["x"] = -1.0
        @test isundefined(C, "r") && isundefined(C, "s")
        @test C["r"].reason isa RuleError && C["r"].reason.exception isa DomainError
        @test C["s"].reason == "r"
        @test occursin("depends on undefined \"r\"", sprint(show, C["s"]))
        C["x"] = 16.0
        @test C["s"] == 5 && !isundefined(C, "r")
        @test isundefined(C, "n") && C["n"].reason == "too large"
        # a rule can return Undefined also when errors throw
        D = Construction()
        @place D "a" 1
        @construct D b = $a > 1 ? Undefined() : $a
        D["a"] = 2
        @test isundefined(D, "b")
        @test_throws ArgumentError Construction(on_error = :ignore)
    end

    @testset "callbacks and observables" begin
        C = @construction begin
            A = 1
            B = 2
            S = $A + $B
            P = $A * 0
        end
        seen = Pair{String,Any}[]
        hS = on_change(v -> push!(seen, "S" => v), C, "S")
        on_change(v -> push!(seen, "P" => v), C, "P")
        on_change(v -> push!(seen, "A" => v), C, "A")
        C["A"] = 5
        @test seen == ["A" => 5, "S" => 7]       # P did not change
        empty!(seen)
        modify!(C, "A" => 1, "B" => 6)           # S stays 7
        @test seen == ["A" => 1]
        empty!(seen)
        @test_throws ArgumentError redefine!(C, "S", +, "A", "nope")
        @test isempty(seen)                      # failed changes notify nobody
        remove_callback!(C, hS)
        C["B"] = 0
        @test isempty(filter(p -> p.first == "S", seen))
        obs = observable(C, "S")
        @test obs isa Observable && obs[] == 1 && observable(C, "S") === obs
        log = Any[]
        on(v -> push!(log, v), obs)
        C["A"] = 41
        @test obs[] == 41 && log == [41]
        delete!(C, "A")
        @test isempty(C.callbacks) || !haskey(C.callbacks, "S")
    end

    @testset "Makie interaction" begin
        Ext = Base.get_extension(Constructions, :ConstructionsMakieExt)
        C = @construction begin
            A = (0.0, 0.0)
            B = (4.0, 2.0)
            M = (($A[1] + $B[1]) / 2, ($A[2] + $B[2]) / 2)
            Q = $M[2] > 1.5 ? error("too high") : $M
        end
        fig = Makie.Figure()
        ax = Makie.Axis(fig[1, 1]; limits = (-1, 5, -1, 3))
        it = interact!(ax, C; style = Dict("M" => (; color = :red)))
        @test length(ax.scene.plots) == 4 && it.draggable == ["A", "B"]
        @test Ext._pick(it, (3.95, 2.05)) == "B" && Ext._pick(it, (2.0, 2.0)) === nothing
        Ext._moveto!(it, "B", (2.0, 2.0))
        @test C["M"] == (1.0, 1.0) && length(ax.scene.plots) == 4
        Ext._moveto!(it, "B", (2.0, 4.0))          # makes Q's rule fail: ignored
        @test C["B"] == (2.0, 2.0)
    end

    @testset "Aqua" begin
        Aqua.test_all(Constructions)
    end

    @testset "show is non-throwing" begin
        C = Constructions.Construction()
        @place C "A" 1
        @place C "B" 2
        @construct(C, "S", +, "A", "B")
        str = sprint(show, MIME("text/plain"), C)
        @test occursin("A", str)
        @test occursin("S", str)
    end
end
