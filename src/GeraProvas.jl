"""
    GeraProvas

Gera provas personalizadas por aluno — uma por página do PDF — a partir de um
modelo que mistura LaTeX e Julia (arquivos `.jlx`).

Cada aluno recebe as MESMAS perguntas, com números diferentes. As questões
podem ser dissertativas ou de múltipla escolha (com as alternativas
embaralhadas), e um arquivo de gabarito é gerado junto.

```julia
using GeraProvas
gera_provas("minha_prova.jlx")
```

Veja [`gera_provas`](@ref), [`@t_str`](@ref), [`alternativas`](@ref) e o
README do pacote.
"""
module GeraProvas

using Random
using SHA

export gera_provas, ler_modelo, ler_modelo_texto, ModeloProva,
       ler_alunos, Aluno,
       alternativas, alternativas_fixas,
       num, num_math, escape_latex, linha, compilar_tex,
       @t_str

"""
    ErroModelo

Erro vindo do arquivo de modelo (bloco `%%VARIAVEIS%%`, `%%CONFIG%%` ou uma
substituição `<<...>>`), com indicação de qual prova falhou.
"""
struct ErroModelo <: Exception
    msg::String
end
Base.showerror(io::IO, e::ErroModelo) = print(io, "GeraProvas: ", e.msg)

include("tstring.jl")
include("formatacao.jl")
include("alternativas.jl")
include("comandos.jl")
include("render.jl")
include("modelo.jl")
include("compilar.jl")
include("api.jl")

end # module
