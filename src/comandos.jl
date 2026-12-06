# =============================================================================
#  comandos.jl -- os comandos LaTeX que o pacote oferece ao modelo
#
#  São injetados DEPOIS do preâmbulo do modelo e com `\providecommand`, então
#  um modelo que já define o seu `\questao` ou `\resposta` continua mandando.
#  Quem não define, ganha estes de graça.
# =============================================================================

"""
    _conta_questoes(corpo) -> Int

Conta os `\\questao` de um corpo já montado. É a "passada inicial" que permite
à tabela de pontuação saber quantas colunas ter, mesmo quando ela aparece na
capa, antes da primeira questão.

O `(?![A-Za-z])` evita contar um `\\questaozinha` da vida como `\\questao`.
"""
_conta_questoes(corpo::AbstractString) = count(r"\\questao(?![A-Za-z])", corpo)

# O contador só é criado se o modelo ainda não criou um com esse nome.
const _DEF_CONTADOR = raw"""
\makeatletter
\@ifundefined{c@numquestao}{\newcounter{numquestao}}{}
\makeatother"""

const _DEF_QUESTAO = raw"""
\providecommand{\questao}{\addtocounter{numquestao}{1} \ \\ \noindent
            {\bf {\boldmath $\thenumquestao.\!\!^a$} Quest\~ao: }}"""

const _DEF_RESPOSTA =
    raw"\providecommand{\resposta}[1]{\bigskip \noindent " *
    raw"\textcolor{gray}{\underline{Resposta:} #1}\medskip}"

"""
    _def_tabela_pontuacao(n; largura="1.5cm") -> String

Define `\\tabeladepontuacao`, a tabela em que o professor lança os pontos: uma
coluna por questão mais a do total. `n` vem da contagem dos `\\questao`.

A largura das células é um argumento opcional do comando, então
`\\tabeladepontuacao` usa o padrão e `\\tabeladepontuacao[2cm]` alarga.

Sem questão nenhuma o comando existe, mas não produz nada — assim um modelo
que o use por engano não quebra a compilação com "undefined control sequence".
"""
function _def_tabela_pontuacao(n::Integer; largura::AbstractString = "1.5cm")
    n < 1 && return "\\providecommand{\\tabeladepontuacao}[1][$largura]{}"

    colunas = "|" * repeat("c|", n + 2)          # rótulo + n questões + total
    cabecalho = "\\hline Questão & " *
                join(["Q$i" for i in 1:n], " & ") * " & Total \\\\ \\hline"
    celulas = join(fill("\\hspace{#1}", n + 1), " & ")
    linha(rotulo, fim) = "        $rotulo & $celulas \\\\$fim"

    return """
    \\providecommand{\\tabeladepontuacao}[1][$largura]{%
    \\begin{center}
        \\begin{tabular}{$colunas}
            $cabecalho
    $(linha("", ""))
    $(linha("Pontos", ""))
    $(linha("", " \\hline"))
        \\end{tabular}
    \\end{center}
    \\vspace{1cm}
    }"""
end

"""
    _comandos_latex(n_questoes; largura_pontuacao="1.5cm") -> String

O bloco inteiro que entra no preâmbulo depois do preâmbulo do modelo.
"""
function _comandos_latex(n_questoes::Integer; largura_pontuacao::AbstractString = "1.5cm")
    return "% ==== comandos do GeraProvas (o modelo pode definir os seus) ====\n" *
           _DEF_CONTADOR * "\n" *
           _DEF_QUESTAO * "\n" *
           _DEF_RESPOSTA * "\n" *
           _def_tabela_pontuacao(n_questoes; largura = largura_pontuacao) * "\n"
end
