using GeraProvas
using Test

@testset "GeraProvas.jl" begin
    include("test_tstring.jl")
    include("test_formatacao.jl")
    include("test_alternativas.jl")
    include("test_comandos.jl")
    include("test_corpo_math.jl")
    include("test_modelo.jl")
    include("test_integracao.jl")
    include("test_readme.jl")
    include("test_compilacao.jl")
end
