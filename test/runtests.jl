using Constructions
using Test
using Aqua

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
