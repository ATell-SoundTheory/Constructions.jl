module ConstructionsObservablesExt

using Constructions
using Constructions: Construction, _element, name
using Observables

function Constructions.observable(C::Construction, n)
    s = name(_element(C, n))
    get!(C.observables, s) do
        obs = Observable{Any}(C[s])
        on_change(v -> (obs[] = v), C, s)
        obs
    end
end

end
