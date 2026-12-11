module ConstructionsPlotsExt

using Constructions
using Constructions: Undefined
using Plots

# Draws every defined element in dependency order, labeled by name.
@recipe function construction_plot_recipe(C::Constructions.Construction)
    for en in Constructions.dependency_order(C)
        C[en] isa Undefined && continue
        @series begin
            label := en
            C[en]
        end
    end
end

end
