# JLX — Julia + LaTeX para o VS Code

Extensão local que ensina o VS Code a lidar com os modelos `.jlx` do
[GeraProvas.jl](../README.md).

## O que ela resolve

Um modelo de prova é LaTeX com blocos de Julia no meio. Se o arquivo for `.tex`,
o VS Code (e o LaTeX Workshop) tenta ler o Julia como LaTeX: realce errado e uma
chuva de erros de lint inventados. Se for `.jl`, o LaTeX é que vira lixo.

A extensão registra `.jlx` como uma **linguagem própria**, com uma gramática que
combina as duas:

| Região | Realce |
|---|---|
| corpo da prova | LaTeX |
| `%%VARIAVEIS%%` … `%%FIM%%` | Julia |
| `%%CONFIG%%` … `%%FIM%%` | Julia |
| `<<expressão>>` | Julia, **em qualquer lugar** — inclusive dentro de `\textbf{}` e `\[...\]` |
| `%%COMANDO%%` / `%%NOTAS%%` | esmaecido (é descartado na geração) |

Como `.jlx` não é `latex`, o LaTeX Workshop não o inspeciona: **acabam os erros
de lint falsos**. O `%%…%%` ainda é comentário LaTeX válido, então o arquivo
continua legível por qualquer outra ferramenta.

## O ícone

<img src="icon-light.svg" width="64" align="right" alt="ícone JLX">

A extensão dá ao `.jlx` um ícone próprio no explorador: **JLX** com a letra do
meio rebaixada, como o E de TeX, e um ponto do Julia sobre cada letra — as duas
metades do formato em uma marca só. Há uma versão para temas claros e outra
para escuros; o VS Code escolhe sozinho.

As letras não são desenho à mão nem imitação: são os glifos da **Computer
Modern**, a fonte do próprio logo do TeX, extraídos compondo o bloco em LaTeX e
convertendo o PDF em contornos. A receita completa está num comentário dentro
de `icon-light.svg`, então a marca é reproduzível.

Uma licença poética: o peso é o **negrito** (`cmbx`) e não a regular (`cmr`) do
logo original. A 16px, que é o tamanho do explorador, as hastes finas da
regular simplesmente somem.

O ícone da linguagem só aparece quando o tema de ícones de arquivo ativo não tem
uma regra própria para a extensão, que é o caso de `.jlx` em qualquer tema.

## Rodar no REPL

Com um `.jlx` aberto:

| | |
|---|---|
| `Ctrl+Alt+Enter` (⌘⌥⏎ no Mac) | envia `gera_provas("este arquivo")` ao REPL do Julia — a via do aluno |
| botão ▷ na barra do editor | o mesmo |
| paleta → *GeraProvas: gerar a via com as respostas* | o mesmo com `respostas = true` |
| paleta → *GeraProvas: abrir o PDF gerado* | abre o `_questoes.pdf` |

O REPL é reaproveitado entre execuções (nada de pagar a precompilação de novo), e
é iniciado automaticamente se ainda não estiver aberto.

O comando enviado é configurável — por exemplo, para usar um ambiente próprio:

```jsonc
// settings.json
"jlx.comando": "using GeraProvas; gera_provas(raw\"${file}\"; compilar = true)",
"jlx.comandoComRespostas": "using GeraProvas; gera_provas(raw\"${file}\"; respostas = true, compilar = true)",
"jlx.salvarAntes": true
```

Variáveis disponíveis: `${file}`, `${fileDirname}`, `${fileBasename}`,
`${fileBasenameNoExtension}`, `${workspaceFolder}`.

## Instalação

Requer a extensão **julialang.language-julia** (é declarada como dependência, o
VS Code instala sozinho se faltar).

### Opção 1 — copiar a pasta (mais simples, não precisa de nada)

```bash
cp -r vscode-jlx ~/.vscode/extensions/jlx-geraprovas-0.0.1
```

No Windows: `%USERPROFILE%\.vscode\extensions\jlx-geraprovas-0.0.1`.
Reinicie o VS Code. Não há passo de build: a extensão é JavaScript puro.

### Opção 2 — empacotar em `.vsix`

```bash
cd vscode-jlx
npx --yes @vscode/vsce package
code --install-extension jlx-geraprovas-0.0.1.vsix
```

### Opção 3 — desenvolver

Abra a pasta `vscode-jlx` no VS Code e aperte `F5`.

## Sem instalar a extensão

Dá para ter um resultado parcial só com configuração. Em
`.vscode/settings.json` do seu diretório de provas:

```jsonc
{
  // realce de LaTeX no arquivo todo (o Julia fica feio, mas legível)
  "files.associations": { "*.jlx": "latex" },
  // e tire o .jlx da mira do linter de LaTeX
  "latex-workshop.latex.watch.files.ignore": ["**/*.jlx"]
}
```

E, para rodar, uma tarefa em `.vscode/tasks.json` (ver o exemplo em
[`../.vscode/tasks.json`](../.vscode/tasks.json)). A diferença é que a tarefa
abre um Julia novo a cada execução — daí o ganho real da extensão, que fala com
o REPL que já está quente.

## Estrutura

```
vscode-jlx/
├── package.json                      manifesto: linguagem, gramáticas, comandos
├── language-configuration.json       comentários, pares, dobra dos blocos %%…%%
├── extension.js                      os três comandos (JavaScript puro)
├── icon-light.svg                    ícone do .jlx nos temas claros
├── icon-dark.svg                     e nos escuros
└── syntaxes/
    ├── jlx.tmLanguage.json           LaTeX + blocos Julia
    └── jlx-interp.injection.json     <<…>> como Julia, injetado em todo nível
```
