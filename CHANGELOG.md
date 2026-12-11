# Changelog

As mudanças que importam para quem usa o pacote. O formato segue o
[Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e as versões, o
[Versionamento Semântico](https://semver.org/lang/pt-BR/).

Enquanto o pacote estiver em `0.0.x` a API ainda se mexe, então mudança
incompatível entra em versão de correção mesmo — as que houver vão marcadas
abaixo. A versão no `Project.toml` é a que está em desenvolvimento; as lançadas
são as que têm tag.

## [Não lançado]

## [0.0.2] — 2026-12-11

Primeira versão usada numa prova de verdade.

### Adicionado

- O modelo é executado **na ordem do documento**: cada `<<...>>` enxerga o
  valor em vigor naquele ponto, e um bloco `%%VARIAVEIS%%` vale do lugar em que
  está em diante. Reusar um nome de variável no meio da prova passa a funcionar.
- Comandos LaTeX prontos, por `\providecommand`, então o modelo pode definir os
  seus: `\questao`, `\resposta{...}` e `\tabeladepontuacao`, que se dimensiona
  sozinha contando as `\questao` do corpo.
- Abertura programática: `\title[curto]{longo}`, `\subtitle[curto]{longo}`,
  `\note{...}` e `\maketitle`, com **cabeçalho automático** da segunda página em
  diante. Valem onde quer que apareçam antes do `\maketitle`, inclusive no corpo.
- Paginação **por prova** na margem: `1/5` centrado no rodapé da capa e
  `2/5` … `5/5` no alto à direita das demais, recomeçando a cada aluno.
- Alternativas em grade, com `colunas` e `ordenacao = :horizontal | :vertical`,
  alinhadas à esquerda e sem partir uma alternativa na virada de coluna.
- A **via do professor** sai junto com a do aluno, e o retorno de `gera_provas`
  ganhou `saida_respostas` e `pdf_respostas`.
- O gabarito traz a mesma identificação do cabeçalho da prova: subtítulo curto,
  título curto e a data do `\date`.
- CI com um job que **compila o LaTeX de verdade**, e um teste que executa os
  exemplos do README para ele não envelhecer em silêncio.

### Alterado

- **Incompatível.** A interpolação do `t"..."` passou de `$(...)` para
  `<<...>>`, a mesma do corpo, liberando o `$` para a matemática:
  `t"Seja $y' = \lambda y + <<b>> y^2$"`.
- **Incompatível.** `respostas` passou de `false` para `:auto`: com algum
  `\resposta{...}` preenchido saem as duas vias. `false` e `true` continuam
  forçando uma ou outra.
- **Incompatível.** `saida` passa a nomear sempre a via do aluno; a do professor
  tem o seu próprio `saida_respostas`. Antes, com `respostas = true`, era `saida`
  que mudava de nome.
- No corpo da prova, a matemática em `$...$`, `$$...$$`, `\(...\)` e `\[...\]`
  segue as mesmas regras do `t"..."`. Fora da matemática nada muda: `<<nome>>`,
  `<<versao>>` e `<<mc.latex>>` continuam entrando crus.
- As questões recomeçam em 1 a cada prova, sem o modelo precisar de um
  `\setcounter`.
- No gabarito, o rótulo da questão sai em negrito, dois-pontos inclusive.

### Corrigido

- O conector não fica mais pendurado quando o termo sai por ter coeficiente
  zero: `t"<<0>> x + 1"` dá `1`, e `t"<<0>> x - 1"` dá `-1`.
- Sinal duplo em interpolação dentro de chaves: `t"e^{-<<-1>> t}"` dá `e^{t}`.
- O coeficiente `1` é omitido quando multiplica um fator (`e^{-<<1>> t}` dá
  `e^{-t}`), mas **não** depois de um `\times` ou `\cdot` escrito à mão, onde
  ele é o operando do produto.
- O subtítulo não sai mais com um hífen solto no fim quando não há autor.

## [0.0.1] — 2026-12-05

Primeira versão: o script virou pacote.

### Adicionado

- `gera_provas`, que lê um modelo e escreve uma prova por aluno mais o gabarito,
  compilando com `latexmk`.
- O formato de modelo `.jlx`, com os blocos `%%CONFIG%%`, `%%PREAMBULO%%` e
  `%%VARIAVEIS%%`, e `<<...>>` no corpo.
- O `t"..."`, que resolve sinal duplo, coeficiente `1`, coeficiente `0` e
  decimais em pt-BR.
- `alternativas` e `alternativas_fixas` para múltipla escolha, com a letra da
  correta para o gabarito.
- Sementes por aluno, então inserir ou remover um aluno não mexe nas provas dos
  outros.
- Extensão do VS Code para o `.jlx`, com gramática e ícone.
- CI no LTS e na release atual do Julia, em Linux.

[Não lançado]: https://github.com/rmsrosa/GeraProvas.jl/compare/v0.0.2...HEAD
[0.0.2]: https://github.com/rmsrosa/GeraProvas.jl/compare/v0.0.1...v0.0.2
[0.0.1]: https://github.com/rmsrosa/GeraProvas.jl/releases/tag/v0.0.1
