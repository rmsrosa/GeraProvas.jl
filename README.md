<p align="center">
  <img src="logo.svg" alt="JLX — LaTeX com Julia dentro" width="150">
</p>

# GeraProvas.jl

Gera provas **personalizadas por aluno** — uma por página do PDF — a partir de um
modelo único que mistura LaTeX e Julia. Todos os alunos recebem as **mesmas
perguntas com números diferentes**, e o gabarito de todas as versões sai junto.

```julia
using GeraProvas
gera_provas("ED_20262_prova2.jlx")
```

```
✓ 65 prova(s) (55 com nome, 10 em branco) em: ED_20262_prova2_questoes.tex
✓ Via com as resoluções em: ED_20262_prova2_respostas.tex
✓ Gabarito em: ED_20262_prova2_gabarito.tex
✓ PDF gerado: ED_20262_prova2_questoes.pdf
✓ PDF com as resoluções gerado: ED_20262_prova2_respostas.pdf
✓ PDF do gabarito gerado: ED_20262_prova2_gabarito.pdf
```

---

## Instalação

O pacote não está no registro geral, mas o repositório é público — então
`Pkg.add` pela URL basta, sem clonar nada e sem credenciais:

```julia
using Pkg
Pkg.activate(joinpath(homedir(), "provas"))   # um ambiente só para as provas
Pkg.add(url = "https://github.com/rmsrosa/GeraProvas.jl")
```

> Julia não expande `~` em caminhos: `Pkg.activate("~/provas")` cria um
> diretório chamado `~`. Use `homedir()`, `expanduser("~/provas")` ou o caminho
> completo.

Depois, em cada sessão, só `using GeraProvas`. Para trazer as novidades do
repositório mais tarde, `Pkg.update()`.

Para compilar os PDFs é preciso ter `latexmk` ou `pdflatex` no `PATH`. Sem eles,
o pacote escreve os `.tex` e avisa.

### Se você for mexer no pacote

`Pkg.add` instala uma cópia somente-leitura em `~/.julia/packages`, presa a um
commit. Para editar o código do pacote, use `develop` — e note que ele **já
clona para você**, em `~/.julia/dev/GeraProvas`:

```julia
using Pkg
Pkg.develop(url = "https://github.com/rmsrosa/GeraProvas.jl")
```

Só vale clonar à mão se você quiser o repositório em um lugar específico:

```bash
git clone https://github.com/rmsrosa/GeraProvas.jl.git ~/src/GeraProvas.jl
```

```julia
Pkg.develop(path = joinpath(homedir(), "src", "GeraProvas.jl"))
```

Nos dois casos o pacote fica editável no lugar: um `git pull` já atualiza o que
o Julia carrega, sem reinstalar.

| | `add` | `develop` |
|---|---|---|
| precisa clonar? | não | não (`url=`) ou sim (`path=`) |
| onde fica | `~/.julia/packages` (somente leitura) | `~/.julia/dev` ou onde você clonou |
| dá para editar | não | sim |
| como atualizar | `Pkg.update()` | `git pull` |

### Os exemplos

Eles vão junto no pacote instalado, inclusive via `add`. Para copiá-los para a
sua pasta de trabalho:

```julia
using GeraProvas
cp(joinpath(pkgdir(GeraProvas), "exemplos"), joinpath(homedir(), "provas", "exemplos"))
```

---

## O arquivo de modelo (`.jlx`)

Um `.jlx` é LaTeX comum com blocos delimitados por marcadores que também são
comentários LaTeX válidos — por isso o arquivo continua "parecendo" LaTeX:

| Marcador | Conteúdo |
|---|---|
| `%%CONFIG%%` … `%%FIM%%` | parâmetros de geração, em Julia |
| `%%PREAMBULO%%` … `%%FIM%%` | pacotes e macros extras |
| `%%VARIAVEIS%%` … `%%FIM%%` | código Julia executado **para cada aluno** |
| `%%COMANDO%%` / `%%NOTAS%%` … `%%FIM%%` | anotações suas, descartadas |
| qualquer outra coisa | o corpo da prova, repetido por aluno |

Pode haver vários blocos de cada tipo — um `%%VARIAVEIS%%` antes de cada
questão, por exemplo. Um marcador com erro de digitação é **erro**, não
silêncio.

### A ordem do documento vale

O modelo é executado de cima para baixo: cada bloco `%%VARIAVEIS%%` roda antes
do trecho de prova que vem **depois** dele, e cada `<<...>>` enxerga o valor
vigente naquele ponto. Isso deixa você reusar nomes curtos entre questões, sem
inventar `a_q1`, `a_q2`, `a_q3`:

```latex
%%VARIAVEIS%%
a = rand(2:9)
%%FIM%%
\textbf{Questão 1.} Quanto é $<<a>> + 1$?

%%VARIAVEIS%%
a = rand(2:9)      % outro `a`, sem conflito com o de cima
%%FIM%%
\textbf{Questão 2.} E $<<a>> \times 2$?
```

Em troca, o corpo só enxerga o que foi definido **acima** dele: usar em uma
questão uma variável que só é definida num bloco posterior é erro. O
`gabarito`, o `rng`, a `versao` e os helpers são criados uma vez e valem do
começo ao fim, então os `push!(gabarito, ...)` de todos os blocos se somam na
ordem.

> Deixe os sorteios nos blocos `%%VARIAVEIS%%` e mantenha os `<<...>>` puros.
> Um `rand` chamado dentro de um `<<...>>` também funciona, mas aí a ordem de
> consumo do sorteio passa a depender da posição no texto.

No corpo, `<<expressão>>` é avaliado no contexto daquele aluno:

```latex
%%VARIAVEIS%%
a, b = rand(2:9), rand(2:9)
mc = alternativas(a + b, a + b + 1, a * b)      # a 1ª é a correta
push!(gabarito, "Q1" => a + b)
push!(gabarito, "Q2" => mc.letra)
%%FIM%%

\noindent Nome: <<linha(nome, "9.2cm")>> \hfill Versão: <<versao>>

\textbf{Questão 1.} Quanto é $<<a>> + <<b>>$?

\textbf{Questão 2.} Assinale a alternativa correta:
<<mc.latex>>
```

### Dentro de `$...$`, valem as regras do `t"..."`

No corpo, uma substituição em **modo matemático** passa pelo mesmo tratamento
do [`t"..."`](#t---expressões-com-coeficientes-aleatórios): sinal duplo somado,
coeficiente `1` omitido, termo com coeficiente zero descartado junto com o
conector que ficaria solto. Vale em `$...$`, `$$...$$`, `\(...\)` e `\[...\]`:

```latex
Com a = -1, b = 1, c = 0:

$- <<a>> t$        →  $t$          e não  $- -1 t$
$2 x - <<b>> y$    →  $2 x - y$    e não  $2 x - 1 y$
$1 + <<c>> x$      →  $1$          e não  $1 + 0 x$
$<<b>> x^2$        →  $x^2$        e não  $1 x^2$
$e^{-<<a>> t}$     →  $e^{t}$      e não  $e^{--1 t}$
```

Fora da matemática nada disso acontece: `<<nome>>`, `<<versao>>` e
`<<mc.latex>>` entram **crus**, exatamente como o valor saiu do Julia. É o que
garante que um `R$ <<preco>>` ou um nome com `-1` no meio não sejam reescritos.

> [!NOTE]
> Num `t"..."` o espaçamento do template é normalizado; no corpo ele é seu.
> Dentro de um `\[...\]` de várias linhas a indentação que você escreveu é
> preservada, para não desalinhar o ambiente.

### O bloco `%%CONFIG%%`

Guarda os parâmetros junto da prova, para gerar tudo com uma chamada só:

```julia
%%CONFIG%%
titulo     = "Prova no. 2 ED"
alunos     = "alunos.csv"
num_extras = 10
seed       = 20262
compilar   = true
%%FIM%%
```

Qualquer keyword passada a `gera_provas` **tem prioridade** sobre o `%%CONFIG%%`.

### O que está disponível dentro do modelo

| Nome | O que é |
|---|---|
| `nome`, `matricula` | do aluno, **já escapados** para LaTeX (`&`, `_`, `%`…) |
| `nome_bruto`, `matricula_bruta` | os mesmos, sem escapar |
| `indice`, `versao` | posição na lista e `versao_base + indice` |
| `rng` | gerador semeado só para este aluno |
| `gabarito` | vetor de pares; use `push!(gabarito, "Q1" => resposta)` |
| `linha(texto, "8cm")` | o texto, ou uma linha para preencher se estiver vazio |
| `num`, `num_math` | números em pt-BR (`3,5` / `3{,}5`) |
| `alternativas`, `alternativas_fixas` | múltipla escolha |
| `escape_latex` | escape manual |
| `t"..."` | o template de expressões (abaixo) |

---

### Alternativas na horizontal

Com `colunas > 1` a múltipla escolha sai em grade, preenchida **por linha**:

```julia
mc = alternativas(a + b, a + b + 1, a * b, a - b, 2a, 2b; colunas = 3)
```

Com `a, b = 8, 3` e sem embaralhar, a grade sai assim:

```
(a) 11    (b) 12    (c) 24
(d) 5     (e) 16    (f) 6
```

(`alternativas` embaralha por padrão, então a ordem muda de aluno para aluno —
é `alternativas_fixas`, ou `embaralhar = false`, que fixa a disposição.)

As colunas têm larguras iguais e somam a largura do texto, com um `1em` de
respiro entre vizinhas; uma alternativa comprida quebra dentro da sua célula, e
a última linha fica incompleta quando o número de alternativas não é múltiplo
de `colunas`. A letra do gabarito continua acompanhando a posição na grade.

Para alternativas longas, `ordenacao = :vertical` usa `multicols`, que preenche
coluna a coluna e equilibra as alturas — aí a primeira linha sai `(a) (c) (e)`,
e a leitura natural é descer cada coluna:

```julia
mc = alternativas_fixas(opcoes, certa; colunas = 2, ordenacao = :vertical)
```

Nas duas ordenações o texto fica **alinhado à esquerda**: coluna estreita com
justificação estica os espaços e a linha acaba com cara de centrada. E, em
`:vertical`, uma alternativa de várias linhas não é partida na virada de coluna
— o resto dela apareceria no alto da coluna seguinte, acima da próxima letra.

## A abertura da prova, sem escrever LaTeX

Declare os dados no `%%PREAMBULO%%` e peça a abertura com `\maketitle`:

```latex
%%PREAMBULO%%
\title[Prova no. 2 ED]{Segunda Prova de Equações Diferenciais}
\subtitle[MAE127 Equações Diferenciais]{MAE 127 - Semestre 2026/2}
\author{Prof. Ricardo M. S. Rosa}
\date{29/set/2026}
\note{\underline{Obs}: Sejam claros nas suas repostas. Boa sorte!}
%%FIM%%

\maketitle
```

O `%%PREAMBULO%%` é o lugar natural, mas não é obrigatório: esses comandos
valem onde quer que apareçam **antes do `\maketitle`**, inclusive soltos no
corpo, e tanto o cabeçalho quanto o gabarito os leem dos dois lugares (com o
preâmbulo tendo prioridade, se estiverem nos dois).

Isso monta o título, o subtítulo com o autor, a data, a versão, as linhas de
nome, matrícula e assinatura — preenchidas por aluno — e o recado do `\note`.

O texto entre colchetes é a **versão curta**, e ela serve a duas coisas:

- vai para o **cabeçalho automático**, que aparece sozinho da segunda página em
  diante de cada prova (a capa não leva cabeçalho). Não é mais preciso repetir
  um `<<cabecalho>>` depois de cada `\newpage`;
- vira o **título do gabarito**, com a mesma identificação do cabeçalho —
  subtítulo curto, título curto e, abaixo, a data do `\date` (ou `\today`, se
  o modelo não trouxer uma):

  ```latex
  \section*{Gabarito --- MAE127 Equações Diferenciais - Prova no. 2 ED}
  \noindent 29/set/2026
  ```

  Então o `titulo` do `%%CONFIG%%` deixa de ser necessário. Se você informar
  `titulo` assim mesmo, ele tem prioridade sobre os dois primeiros — e, sendo
  texto comum e não LaTeX, entra escapado; o que vem do modelo entra como está.

### Paginação por prova

Cada prova é numerada por si: `1/5` centrado no rodapé da capa e `2/5` … `5/5`
no alto à direita das demais. A prova seguinte recomeça em `1/5`.

O total sai de dois `\label` por prova, então **o LaTeX precisa de duas
passadas** — o `latexmk` já faz isso sozinho. Com `pdflatex` na mão, rode duas
vezes, ou a primeira sairá com números errados.

Para outro arranjo de cabeçalho, redefina no seu preâmbulo:

```latex
\renewcommand{\cabecalhoesquerda}{\gpsubtitulocurto}
\renewcommand{\cabecalhodireita}{Versão \gpversao\ - \gppaginacao}
```

`\gppaginacao` é o `k/N` da prova, e `\gpversao` o número da versão.

> `\author` e `\date` são os do próprio LaTeX e não são tocados — o
> `\maketitle` apenas lê o que eles guardam. Já `\title` **precisa** ser
> redefinido, porque o do `article` não aceita o `[curto]`: ele engole o `[`
> como argumento e imprime o resto como texto. E `\subtitle` não existe no
> `article`, então é criado aqui.

---

## Comandos LaTeX que já vêm prontos

Três comandos são definidos pelo pacote, então o modelo não precisa declará-los:

| Comando | O que faz |
|---|---|
| `\questao` | abre uma questão numerada: `1.ª Questão:`, `2.ª Questão:`, ... |
| `\resposta{...}` | a resolução, em cinza — é ela que `respostas = false` apaga |
| `\tabeladepontuacao` | a tabela de lançamento de pontos, com uma coluna por questão |
| `\maketitle` | a abertura da prova (ver a seção acima) |

```latex
\tabeladepontuacao

\questao Calcule $<<a>> + <<b>>$.
\resposta{$<<a+b>>$}

\questao E $<<a>> \times <<b>>$?
\resposta{$<<a*b>>$}
```

Eles entram **depois** do seu `%%PREAMBULO%%` e com `\providecommand`, então um
modelo que define o seu próprio `\questao` ou `\resposta` continua mandando —
nada quebra em modelos antigos.

### A tabela de pontuação se dimensiona sozinha

Antes de montar o documento, o pacote conta os `\questao` do corpo. É por isso
que `\tabeladepontuacao` pode ficar na **capa**, antes da primeira questão, e
ainda assim sair com o número certo de colunas. Com quatro questões:

```latex
\begin{tabular}{|c|c|c|c|c|c|}
    \hline Questão & Q1 & Q2 & Q3 & Q4 & Total \\ \hline
    ...
```

As células têm 1,5 cm por padrão. Para mudar, use o argumento opcional no
modelo — `\tabeladepontuacao[2cm]` — ou a keyword `largura_pontuacao`, que também
vale no `%%CONFIG%%`.

---

## `t"..."` — expressões com coeficientes aleatórios

O problema clássico de gerar questões com números sorteados é a aritmética de
apresentação: `+ -3x`, `1x^2`, `0x`, `2.5`. O macro `t"..."` resolve tudo isso.

```julia
a, b = 2, -4
t"<<2a>> x + <<a*b>> x^2 - <<b>> y"     # "4 x - 8 x^2 + 4 y"
```

A interpolação é `<<...>>`, a mesma do corpo do `.jlx`. Todo o resto é **LaTeX
cru**, então um `t"..."` mistura texto e matemática à vontade:

```julia
t"Seja $y' = \lambda y + <<b>> y^2$, com $a = <<a>>$."
# "Seja $y' = \lambda y - 4 y^2$, com $a = 2$."
```

Duas consequências de `t"..."` ser um literal não-padrão do Julia — ou seja, já
ser *raw*:

- **barras invertidas são literais**: escreva `\lambda`, nunca `\\lambda` (duas
  barras são a quebra de linha do LaTeX) e nunca `raw"..."`. A única sequência
  escapada é `\"`;
- **`$` passa direto** e abre/fecha modo matemático. Para um cifrão impresso,
  `\$`, como em LaTeX: `t"R\$~<<preco>>"`.

### O que ele ajeita sozinho

| Situação | Vira |
|---|---|
| sinal duplo (`+ -3`) | `- 3` |
| coeficiente `1` | some (`1 x^2` → `x^2`) |
| coeficiente `-1` | só o sinal (`- x^2`) |
| coeficiente `0` | o termo **e o seu fator** desaparecem |
| todos os termos nulos | `0` |
| decimal | vírgula protegida (`2{,}5`) |
| racional | `\frac{3}{4}` |

### Quando vale como termo, e quando é só um valor

Essa aritmética só entra onde um **termo de soma** pode começar: no início, logo
depois de um `+`/`-`, ou logo depois de algo que reinicia a conta (`=`, `(`,
`,`, `$`, ...). Depois de uma palavra, a interpolação é apenas um valor:

```julia
n = 0
t"1 + <<n>> x"            # "1"              — termo: o zero leva o `x` junto
t"<<n>> x + 1"            # "1"              — e leva o conector que sobrou
t"<<n>> x - 1"            # "-1"             — o sinal, esse fica
t"Temos <<n>> provas"     # "Temos 0 provas"  — valor: nada some, nada ganha sinal
```

É o que deixa prosa e fórmula conviverem na mesma string sem conector inventado.

### Chaves

Interpolações **dentro de chaves** são "inline": o valor entra cru, sem a
lógica de termo — não some quando é zero, que é o que você quer em expoentes e
índices.

```julia
n, a, m = 3, 2, 2
t"<<n>> x^{<<n-1>>} + <<a>> y^{<<m+1>>}"   # "3 x^{2} + 2 y^{3}"

k = 0
t"x^{<<k>>}"                               # "x^{0}"   — o zero fica
```

Duas coisas ele ainda ajeita, porque sem elas o resultado sairia errado ou
feio. Um sinal escrito antes da interpolação se combina com o sinal do valor:

```julia
b = -1
t"e^{-<<b>> t}"     # "e^{t}"      e não "e^{--1 t}"
t"x^{a-<<b>> t}"    # "x^{a+t}"    o '+' aparece onde faz falta
```

E o coeficiente `1` some quando há um fator depois dele — mas fica quando não
há, que é o caso de um expoente:

```julia
b = 1
t"e^{<<b>> t}"      # "e^{t}"
t"x^{<<b>>}"        # "x^{1}"
```

Também fica depois de um `\times`, `\cdot` ou `*` escrito à mão: ali a
interpolação é o **operando direito do produto**, não o coeficiente do que vem
em seguida, e omitir o `1` deixaria o operador sem operando:

```julia
b, tf = 1, 1
t"2 \times <<b>>^2"            # "2 \times 1^2"   e não "2 \times ^2"
t"(<<b>> \cdot <<tf>>^2)"      # "(1 \cdot 1^2)"
```

### Delimitadores e fatores

Delimitadores reiniciam a contagem de termos, então parênteses e `=` funcionam:

```julia
a, b = -5, 1
t"( \lambda + <<a>> x )( x^2 + <<2b>> x - \lambda )"
# "( \lambda - 5 x )( x^2 + 2 x - \lambda )"
```

O "fator" de um coeficiente é o monômio seguinte, inclusive composto — então com
coeficiente zero ele some inteiro:

```julia
a = 0
t"1 + <<a>> x y^m \frac{\mathrm{d} y}{\mathrm{d} x}"   # "1"
```

---

## Reprodutibilidade

`seed` fixa todo o conjunto de provas. Por padrão (`modo_seed = :por_aluno`) a
semente de cada aluno é derivada de `(seed, índice)` com SHA-256, de modo que

> **inserir, remover ou reordenar um aluno não muda as provas dos demais.**

Isso importa na prática: se um aluno aparece na véspera, você regenera o PDF sem
invalidar as versões já impressas dos outros. Use `modo_seed = :sequencial` para
o comportamento do script antigo (um único fluxo de números, em que qualquer
mexida na lista desloca tudo).

---

## Duas vias a partir do mesmo modelo

Se o modelo tem algum `\resposta{...}` preenchido, o padrão é gerar as **duas
vias**: a do aluno, com as resoluções apagadas, que é a que vai para a
impressora, e a do professor, com elas, em outro arquivo, que não atropela a
primeira:

```julia
gera_provas("prova2.jlx")    # -> prova2_questoes.tex   (aluno)
                             #    prova2_respostas.tex  (professor)
```

Sem nenhum `\resposta{...}` preenchido não há segunda via para gerar, e sai só
a do aluno. `respostas = false` faz o mesmo quando você não quer a via do
professor; `respostas = true` a força mesmo sem resolução nenhuma. As duas vias
têm o **corpo idêntico** — muda só o preâmbulo, uma apagando o `\resposta` e a
outra o mantendo —, então não há como elas divergirem.

O gabarito (`prova2_gabarito.tex`) é o mesmo nos dois casos — ele vem dos
`push!(gabarito, ...)`, não do `\resposta{...}`.

---

## `gera_provas` — parâmetros

| Keyword | Padrão | O que faz |
|---|---|---|
| `alunos` | — | caminho de arquivo, ou vetor de nomes / tuplas / `Aluno` |
| `num_extras` | `0` | provas em branco acrescentadas ao fim |
| `titulo` | do `\subtitle[...]` e do `\title[...]` | identificação no título do gabarito; vazio deduz do modelo |
| `respostas` | `:auto` | `:auto` gera a via do professor se houver `\resposta{...}` preenchido; `false` nunca, `true` sempre |
| `saida`, `saida_respostas`, `saida_gabarito` | `<radical>_questoes.tex`, `<radical>_respostas.tex`, `<radical>_gabarito.tex` | nomes de saída |
| `dir_saida` | pasta do modelo | onde escrever |
| `largura_pontuacao` | `"1.5cm"` | largura das células da `\tabeladepontuacao` |
| `idioma` | `"brazil"` | idioma do babel (`"portuges"` ou `""` se faltar o pacote) |
| `seed` | `20250101` | semente global |
| `modo_seed` | `:por_aluno` | ou `:sequencial` |
| `versao_base` | `1000` | versão do aluno `i` é `versao_base + i` |
| `escapar_nomes` | `true` | escapa `nome`/`matricula` para LaTeX |
| `compilar` | `true` | `false` escreve só os `.tex` |

Devolve uma `NamedTuple` com `saida`, `saida_respostas`, `saida_gabarito`,
`pdf`, `pdf_respostas`, `pdf_gabarito`, `alunos` e `gabaritos` — útil para
conferir no REPL (as duas de `respostas` são `nothing` quando a via do
professor não foi gerada):

```julia
r = gera_provas("prova2.jlx"; compilar = false)
r.gabaritos[1]       # (Aluno("Ana Souza", "2023001"), 1001, ["Q1" => ..., ...])
```

### Lista de alunos

Um por linha, `Nome; Matrícula` (a vírgula também separa). A matrícula é
opcional; linhas em branco, começadas por `#` e um cabeçalho `nome;matricula`
são ignorados.

---

## VS Code

A pasta [`vscode-jlx/`](vscode-jlx/) traz uma extensão que dá ao `.jlx`:

- **realce correto**: LaTeX no corpo, Julia dentro de `%%VARIAVEIS%%`/`%%CONFIG%%`
  e dentro de cada `<<...>>` — inclusive no meio de `\textbf{}` e `\[...\]`;
- **sem lint de LaTeX falso-positivo**, porque `.jlx` é uma linguagem própria e o
  LaTeX Workshop não a inspeciona;
- **`Ctrl+Alt+Enter`** (⌘⌥⏎ no Mac) envia `gera_provas("este arquivo")` direto
  para o REPL do Julia já aberto.

Instruções de instalação em [`vscode-jlx/README.md`](vscode-jlx/README.md).

---

## Exemplos

- [`exemplos/prova_exemplo.jlx`](exemplos/prova_exemplo.jlx) — mínimo, comentado.
- [`exemplos/ED_20262_prova2.jlx`](exemplos/ED_20262_prova2.jlx) — prova real de
  Equações Diferenciais, com quatro questões.

```julia
cd("exemplos")
using GeraProvas
gera_provas("prova_exemplo.jlx")
```

## Histórico de mudanças

Em [`CHANGELOG.md`](CHANGELOG.md), versão a versão, com as mudanças
incompatíveis marcadas.

## Licença

MIT.
