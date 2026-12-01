# =============================================================================
#  alternativas.jl -- questões de múltipla escolha
# =============================================================================

function _ambiente_mc(itens::AbstractString, colunas::Integer)
    corpo = "\\begin{enumerate}[label=(\\alph*), itemsep=3pt]\n" * itens * "\n\\end{enumerate}\n"
    return colunas > 1 ?
        "\\begin{multicols}{$colunas}\n" * corpo * "\\end{multicols}\n" : corpo
end

"""
    alternativas(correta, distratores...; embaralhar=true, colunas=1, rng=Random.default_rng())

Monta uma questão de múltipla escolha. Recebe a alternativa CORRETA seguida dos
distratores. Remove duplicatas, embaralha e devolve uma `NamedTuple`:

- `.latex`  -> o ambiente `enumerate` já formatado (a, b, c, ...)
- `.letra`  -> a letra da alternativa correta (`"a"`, `"b"`, ...), para o gabarito
- `.indice` -> a posição (1, 2, ...) da correta

Exemplo dentro do bloco `%%VARIAVEIS%%`:

    mc = alternativas(soma, soma+1, soma-1, a*b)
    push!(gabarito, "Q2" => mc.letra)

e no corpo do modelo: `<<mc.latex>>`.
"""
function alternativas(correta, distratores...;
                      embaralhar::Bool = true,
                      colunas::Integer = 1,
                      rng::Random.AbstractRNG = Random.default_rng())
    opcoes = Any[correta]
    for d in distratores
        any(o -> isequal(o, d), opcoes) && continue   # evita alternativas repetidas
        push!(opcoes, d)
    end
    n = length(opcoes)
    n > 26 && error("alternativas: no máximo 26 opções (a..z), recebi $n.")
    ordem = embaralhar ? shuffle(rng, 1:n) : collect(1:n)
    dispostas = opcoes[ordem]
    pos_correta = findfirst(==(1), ordem)     # onde foi parar a opção original 1
    letras = 'a':'z'
    itens = join(["  \\item $(_fmt_opcao(o))" for o in dispostas], "\n")
    return (latex = _ambiente_mc(itens, colunas),
            letra = string(letras[pos_correta]),
            indice = pos_correta)
end

"""
    alternativas_fixas(opcoes, correta; colunas=1)

Mantém `opcoes` sempre na mesma ordem (igual para todos os alunos) e muda
apenas qual é a correta. `correta` deve ser um dos valores de `opcoes`.
Devolve `(latex, letra, indice)`.
"""
function alternativas_fixas(opcoes, correta; colunas::Integer = 1)
    idx = findfirst(o -> isequal(o, correta), opcoes)
    idx === nothing && error("A resposta correta ($correta) não está entre as opções: $opcoes")
    length(opcoes) > 26 && error("alternativas_fixas: no máximo 26 opções (a..z).")
    letras = 'a':'z'
    itens = join(["  \\item $(_fmt_opcao(o))" for o in opcoes], "\n")
    return (latex = _ambiente_mc(itens, colunas),
            letra = string(letras[idx]),
            indice = idx)
end
