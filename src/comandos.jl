# =============================================================================
#  comandos.jl -- os comandos LaTeX que o pacote oferece ao modelo
#
#  São injetados DEPOIS do preâmbulo do modelo e com `\providecommand`, então
#  um modelo que já define o seu `\questao` ou `\resposta` continua mandando.
#  Quem não define, ganha estes de graça.
# =============================================================================

# -----------------------------------------------------------------------------
#  Bloco que entra ANTES do preâmbulo do modelo
#
#  Vem antes porque o modelo precisa PODER CHAMAR `\title[curto]{longo}` e
#  `\subtitle`, e porque assim ele ainda pode redefinir `\maketitle` se quiser
#  outro formato de abertura.
#
#  `\author` e `\date` são os do próprio LaTeX e não são tocados: o `\maketitle`
#  daqui apenas lê `\@author` e `\@date`. Já `\title` PRECISA ser redefinido,
#  porque o do `article` não aceita o `[curto]` (ele engole o `[` como argumento
#  e imprime o resto como texto), e `\subtitle` simplesmente não existe lá.
# -----------------------------------------------------------------------------
const _COMANDOS_ANTES = raw"""
% ==== GeraProvas: dados da prova e abertura ====
\makeatletter
% \@title e \@author NAO sao vazios por padrao: o article os define com uma
% mensagem de erro dentro ("No \author given"). Com \providecommand eles
% continuariam assim, a comparacao com vazio falharia e o subtitulo sairia com
% um hifen solto no fim. Um \gdef simples resolve, e o \title/\author do modelo
% sobrescreve depois. \@date fica como esta, que ja vale \today.
\gdef\@title{}
\gdef\@author{}
\providecommand{\@date}{\today}

\def\gpvazio{}
\def\gptitulocurto{}
\def\gpsubtitulo{}
\def\gpsubtitulocurto{}
\def\gpnote{}
\def\gpnome{}
\def\gpmatricula{}
\def\gpversao{}

% O \title do article não aceita [curto]; aqui passa a aceitar, e continua
% alimentando \@title para quem mais leia esse campo.
\renewcommand{\title}[2][]{%
  \gdef\@title{#2}%
  \def\gptemp{#1}%
  \ifx\gptemp\gpvazio \gdef\gptitulocurto{#2}\else\gdef\gptitulocurto{#1}\fi}

% \subtitle não existe no article.
\newcommand{\subtitle}[2][]{%
  \gdef\gpsubtitulo{#2}%
  \def\gptemp{#1}%
  \ifx\gptemp\gpvazio \gdef\gpsubtitulocurto{#2}\else\gdef\gpsubtitulocurto{#1}\fi}

% O recado ao aluno, impresso ao fim da abertura.
\newcommand{\note}[1]{\gdef\gpnote{#1}}

% Dados do aluno da vez; o gerador emite isto antes de cada prova. Como vem
% antes do corpo, e tambem o lugar certo para zerar a contagem de questoes:
% assim cada prova recomeca em 1 sem o modelo precisar lembrar de um
% \setcounter, e vale mesmo para modelo que nao usa \maketitle.
\newcommand{\setaluno}[3]{%
  \gdef\gpnome{#1}\gdef\gpmatricula{#2}\gdef\gpversao{#3}%
  \setcounter{numquestao}{0}}

% Cabeçalho das páginas seguintes. Redefina se quiser outro arranjo.
\newcommand{\cabecalhoesquerda}{%
  \gpsubtitulocurto
  \ifx\gpsubtitulocurto\gpvazio\else\ifx\gptitulocurto\gpvazio\else\ - \fi\fi
  \gptitulocurto}
% Numeracao por PROVA, nao do documento: cada prova recomeca em 1/N. O gerador
% emite \gpfimprova ao fim de cada uma; com os dois \label, N sai da diferenca.
% Precisa de duas passadas do LaTeX, que o latexmk ja faz.
\newcounter{gpprova}
\newcommand{\gppaginicio}{\getpagerefnumber{gpini\arabic{gpprova}}}
\newcommand{\gppagfim}{\getpagerefnumber{gpfim\arabic{gpprova}}}
\newcommand{\gpnumpagina}{\number\numexpr\value{page}-\gppaginicio+1\relax}
\newcommand{\gptotpaginas}{\number\numexpr\gppagfim-\gppaginicio+1\relax}
\newcommand{\gppaginacao}{\gpnumpagina/\gptotpaginas}
\newcommand{\gpfimprova}{\label{gpfim\arabic{gpprova}}}

\newcommand{\cabecalhodireita}{%
  \@date\ifx\gpversao\gpvazio\else\ - Versão: \gpversao\fi}

% A capa nao leva cabecalho, mas leva a paginacao centrada no rodape.
\fancypagestyle{gpcapa}{%
  \fancyhf{}%
  \fancyfoot[C]{\gppaginacao}%
  \renewcommand{\headrulewidth}{0pt}%
  \renewcommand{\footrulewidth}{0pt}}

% A paginação fica numa linha só dela, acima do cabeçalho, bem na margem.
\fancyhf{}
\fancyhead[L]{\strut\\\cabecalhoesquerda}
\fancyhead[R]{\gppaginacao\\\cabecalhodireita}
\renewcommand{\headrulewidth}{0pt}
\setlength{\headheight}{28pt}

% A capa não leva cabeçalho; as páginas seguintes, sim.
\renewcommand{\maketitle}{%
  \pagestyle{fancy}\stepcounter{gpprova}\thispagestyle{gpcapa}%
  \label{gpini\arabic{gpprova}}%
  \begin{center}
    {\Large \textbf{\@title}} \medskip

    \ifx\gpsubtitulo\gpvazio
      \ifx\@author\gpvazio\else{\large \@author} \medskip\fi
    \else
      {\large \gpsubtitulo\ifx\@author\gpvazio\else\ - \@author\fi} \medskip
    \fi

    \@date \medskip

    Versão: \textbf{\gpversao} \medskip
  \end{center}
  \noindent Nome: \textbf{\ifx\gpnome\gpvazio\underline{\hspace{9.2cm}}\else\gpnome\fi}%
  \hfill Matrícula: \textbf{\ifx\gpmatricula\gpvazio\underline{\hspace{3cm}}\else\gpmatricula\fi}\\[0.4em]
  \noindent Assinatura: \underline{\hspace{\dimexpr\linewidth-2.6cm\relax}}
  \ifx\gpnote\gpvazio\else

  \bigskip\noindent \gpnote
  \fi
  \bigskip
}
\makeatother
"""

"""
    _comandos_antes() -> String

O bloco que precede o preâmbulo do modelo: metadados da prova, `\\maketitle` e
o cabeçalho automático.
"""
_comandos_antes() = _COMANDOS_ANTES

"""
    _curto_do_modelo(preambulo, comando) -> String

Tira de `\\comando[curto]{longo}` o texto curto, ou o longo se não houver
curto. É o que deixa o `%%CONFIG%%` não precisar repetir, só para o gabarito,
o que o modelo já diz no `\\title`, no `\\subtitle` e no `\\date`.
"""
function _curto_do_modelo(preambulo::AbstractString, comando::AbstractString)
    curto = Regex("\\\\" * comando * "(?![A-Za-z])\\s*\\[([^\\]]*)\\]")
    m = match(curto, preambulo)
    m !== nothing && return String(strip(m.captures[1]))
    i = findfirst(Regex("\\\\" * comando * "(?![A-Za-z])\\s*\\{"), preambulo)
    i === nothing && return ""
    aber = last(i)                      # posição da '{'
    fech = _fecha_chave(preambulo, aber)
    fech === nothing && return ""
    return String(strip(preambulo[nextind(preambulo, aber):prevind(preambulo, fech)]))
end

raw"""
    _primeiro_curto(comando, fontes) -> String

Procura `\comando` em cada fonte, na ordem, e devolve o primeiro texto achado.
O `\title`, o `\subtitle` e o `\date` valem onde quer que apareçam antes do
`\maketitle`, então nem sempre estão num bloco `%%PREAMBULO%%`: é comum
escrevê-los no corpo, e o cabeçalho da prova os imprime do mesmo jeito.
"""
function _primeiro_curto(comando::AbstractString, fontes)
    for f in fontes
        v = _curto_do_modelo(f, comando)
        isempty(v) || return v
    end
    return ""
end

_titulo_do_modelo(fontes::AbstractString...) = _primeiro_curto("title", fontes)

raw"""
    _subtitulo_do_modelo(fontes...) -> String

O mesmo para o `\subtitle`: o texto curto, ou o longo se não houver curto.
"""
_subtitulo_do_modelo(fontes::AbstractString...) = _primeiro_curto("subtitle", fontes)

raw"""
    _data_do_modelo(fontes...) -> String

A data do `\date{...}` do modelo, ou `\today` se ele não trouxer nenhuma --
que é o padrão do próprio `article`, e o que o cabeçalho da prova imprime.
"""
function _data_do_modelo(fontes::AbstractString...)
    d = _primeiro_curto("date", fontes)
    return isempty(d) ? raw"\today" : d
end

"""
    _conta_questoes(corpo) -> Int

Conta os `\\questao` de um corpo já montado. É a "passada inicial" que permite
à tabela de pontuação saber quantas colunas ter, mesmo quando ela aparece na
capa, antes da primeira questão.

O `(?![A-Za-z])` evita contar um `\\questaozinha` da vida como `\\questao`.
"""
_conta_questoes(corpo::AbstractString) = count(r"\\questao(?![A-Za-z])", corpo)

raw"""
    _fecha_chave(s, i) -> Int | nothing

Indice da chave que fecha a aberta em `i`, contando aninhamento. Uma barra
protege o caractere seguinte, entao `\{` e `\}` nao contam.
"""
function _fecha_chave(s::AbstractString, i::Integer)
    d = 0
    k = i
    while k <= lastindex(s)
        c = s[k]
        if c == '\\'
            k = nextind(s, k)
            k > lastindex(s) && break
        elseif c == '{'
            d += 1
        elseif c == '}'
            d -= 1
            d == 0 && return k
        end
        k = nextind(s, k)
    end
    return nothing
end

raw"""
    _tem_resposta(corpo) -> Bool

Diz se o corpo traz algum `\resposta{...}` com conteudo. Um `\resposta{}` vazio
nao conta: e de quem deixou o comando no lugar para preencher depois, e nao ha
via do professor que valha a pena gerar so com isso.
"""
function _tem_resposta(corpo::AbstractString)
    for m in eachmatch(r"\\resposta(?![A-Za-z])[ \t]*\{", corpo)
        i = m.offset + ncodeunits(m.match) - 1          # a '{' que abre
        j = _fecha_chave(corpo, i)
        j === nothing && continue
        dentro = corpo[nextind(corpo, i):prevind(corpo, j)]
        isempty(strip(dentro)) || return true
    end
    return false
end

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
