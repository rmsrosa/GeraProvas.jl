# =============================================================================
#  alternativas.jl -- questões de múltipla escolha
# =============================================================================

"""
    _lista_mc(opcoes) -> String

Lista vertical, uma alternativa por linha, rotulada (a), (b), (c), ...
"""
function _lista_mc(opcoes)
    itens = join(["  \\item $o" for o in opcoes], "\n")
    return "\\begin{enumerate}[label=(\\alph*), itemsep=3pt]\n" * itens *
           "\n\\end{enumerate}\n"
end

"""
    _grade_mc(opcoes, colunas) -> String

Grade de `colunas` colunas preenchida **por linha**: com seis alternativas em
três colunas, (a) (b) (c) ficam na primeira linha e (d) (e) (f) na segunda.

É um `tabular` de colunas `p`, e não `multicols`, por duas razões: `multicols`
preenche coluna a coluna (a primeira linha sairia `(a) (c) (e)`) e equilibra as
alturas, o que embaralha a leitura de rótulos em sequência. As colunas têm
larguras iguais, somando `\\linewidth`, com `1em` de respiro entre elas, e o
texto longo de uma alternativa quebra dentro da sua célula.
"""
function _grade_mc(opcoes, colunas::Integer)
    n = length(opcoes)
    letras = 'a':'z'
    # `\raggedright` por celula: uma coluna estreita justificada estica os
    # espacos e a linha parece centrada. Com ele o texto fica alinhado a
    # esquerda, que e como se le uma lista de alternativas.
    celulas = ["\\raggedright ($(letras[i])) $(opcoes[i])" for i in 1:n]
    respiro = colunas - 1                      # 1em entre colunas vizinhas
    larg = respiro == 0 ? "\\linewidth" :
           "\\dimexpr(\\linewidth-$(respiro)em)/$colunas\\relax"
    col = join(fill("p{$larg}", colunas), "@{\\hspace{1em}}")
    linhas = String[]
    for i in 1:colunas:n
        push!(linhas, "  " * join(celulas[i:min(i + colunas - 1, n)], " & "))
    end
    # O `\par` e indispensavel: sem ele o tabular entra no meio do paragrafo da
    # questao, e a grade comeca deslocada para a direita e transborda a margem.
    return "\\par\\smallskip\\noindent\\begin{tabular}{@{}" * col * "@{}}\n" *
           join(linhas, " \\tabularnewline[3pt]\n") * "\n\\end{tabular}\\par\\smallskip\n"
end

"""
    _ambiente_mc(opcoes, colunas, ordenacao) -> String

Escolhe a disposição das alternativas já formatadas: lista simples com uma
coluna; com mais de uma, grade preenchida por linha com
`ordenacao = :horizontal` e `multicols` (coluna a coluna, equilibrado) com
`ordenacao = :vertical`.
"""
function _ambiente_mc(opcoes, colunas::Integer, ordenacao::Symbol)
    ordenacao in (:horizontal, :vertical) ||
        error("alternativas: `ordenacao` deve ser :horizontal ou :vertical, " *
              "recebi :$ordenacao.")
    colunas < 1 && error("alternativas: `colunas` deve ser >= 1, recebi $colunas.")
    colunas == 1 && return _lista_mc(opcoes)
    ordenacao === :horizontal && return _grade_mc(opcoes, colunas)
    # `\raggedright` pelo mesmo motivo da grade; `\interlinepenalty` impede que
    # uma alternativa de varias linhas seja partida na virada de coluna, com o
    # resto dela aparecendo no alto da coluna seguinte, acima da proxima letra.
    return "\\begin{multicols}{$colunas}\n\\raggedright\\interlinepenalty=10000\n" *
           _lista_mc(opcoes) * "\\end{multicols}\n"
end

"""
    alternativas(correta, distratores...; embaralhar=true, colunas=1, ordenacao=:horizontal, rng=Random.default_rng())

Monta uma questão de múltipla escolha. Recebe a alternativa CORRETA seguida dos
distratores. Remove duplicatas, embaralha e devolve uma `NamedTuple`:

- `.latex`  -> o ambiente `enumerate` já formatado (a, b, c, ...)
- `.letra`  -> a letra da alternativa correta (`"a"`, `"b"`, ...), para o gabarito
- `.indice` -> a posição (1, 2, ...) da correta

Exemplo dentro do bloco `%%VARIAVEIS%%`:

    mc = alternativas(soma, soma+1, soma-1, a*b)
    push!(gabarito, "Q2" => mc.letra)

e no corpo do modelo: `<<mc.latex>>`.

Com `colunas > 1` as alternativas saem em grade. `ordenacao = :horizontal` (o
padrão) numera **ao longo das linhas** -- com seis alternativas em três
colunas, (a) (b) (c) na primeira linha e (d) (e) (f) na segunda.
`ordenacao = :vertical` numera descendo as colunas, com `multicols`,
que preenche coluna a coluna e equilibra as alturas: aí a primeira linha sai
(a) (c) (e), o que serve para alternativas longas, em que ler cada coluna de
cima a baixo é mais natural.
"""
function alternativas(correta, distratores...;
                      embaralhar::Bool = true,
                      colunas::Integer = 1,
                      ordenacao::Symbol = :horizontal,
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
    return (latex = _ambiente_mc(map(_fmt_opcao, dispostas), colunas, ordenacao),
            letra = string(letras[pos_correta]),
            indice = pos_correta)
end

"""
    alternativas_fixas(opcoes, correta; colunas=1, ordenacao=:horizontal)

Mantém `opcoes` sempre na mesma ordem (igual para todos os alunos) e muda
apenas qual é a correta. `correta` deve ser um dos valores de `opcoes`.
Devolve `(latex, letra, indice)`. `colunas` e `ordenacao` funcionam como em
[`alternativas`](@ref).
"""
function alternativas_fixas(opcoes, correta; colunas::Integer = 1,
                            ordenacao::Symbol = :horizontal)
    idx = findfirst(o -> isequal(o, correta), opcoes)
    idx === nothing && error("A resposta correta ($correta) não está entre as opções: $opcoes")
    length(opcoes) > 26 && error("alternativas_fixas: no máximo 26 opções (a..z).")
    letras = 'a':'z'
    return (latex = _ambiente_mc(map(_fmt_opcao, opcoes), colunas, ordenacao),
            letra = string(letras[idx]),
            indice = idx)
end
