# JTX — Julia + LaTeX para o VS Code

Extensão local que ensina o VS Code a lidar com os modelos `.jtx` do
[GeraProvas.jl](../README.md).

## O que ela resolve

Um modelo de prova é LaTeX com blocos de Julia no meio. Se o arquivo for `.tex`,
o VS Code (e o LaTeX Workshop) tenta ler o Julia como LaTeX: realce errado e uma
chuva de erros de lint inventados. Se for `.jl`, o LaTeX é que vira lixo.

A extensão registra `.jtx` como uma **linguagem própria**, com uma gramática que
combina as duas:

| Região | Realce |
|---|---|
| corpo da prova | LaTeX |
| `%%VARIAVEIS%%` … `%%FIM%%` | Julia |
| `%%CONFIG%%` … `%%FIM%%` | Julia |
| `<<expressão>>` | Julia, **em qualquer lugar** — inclusive dentro de `\textbf{}` e `\[...\]` |
| `%%COMANDO%%` / `%%NOTAS%%` | esmaecido (é descartado na geração) |

Como `.jtx` não é `latex`, o LaTeX Workshop não o inspeciona: **acabam os erros
de lint falsos**. O `%%…%%` ainda é comentário LaTeX válido, então o arquivo
continua legível por qualquer outra ferramenta.

## Rodar no REPL

Com um `.jtx` aberto:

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
"jtx.comando": "using GeraProvas; gera_provas(raw\"${file}\"; compilar = true)",
"jtx.comandoComRespostas": "using GeraProvas; gera_provas(raw\"${file}\"; respostas = true, compilar = true)",
"jtx.salvarAntes": true
```

Variáveis disponíveis: `${file}`, `${fileDirname}`, `${fileBasename}`,
`${fileBasenameNoExtension}`, `${workspaceFolder}`.

## Instalação

Requer a extensão **julialang.language-julia** (é declarada como dependência, o
VS Code instala sozinho se faltar).

### Opção 1 — copiar a pasta (mais simples, não precisa de nada)

```bash
cp -r vscode-jtx ~/.vscode/extensions/jtx-geraprovas-0.0.1
```

No Windows: `%USERPROFILE%\.vscode\extensions\jtx-geraprovas-0.0.1`.
Reinicie o VS Code. Não há passo de build: a extensão é JavaScript puro.

### Opção 2 — empacotar em `.vsix`

```bash
cd vscode-jtx
npx --yes @vscode/vsce package
code --install-extension jtx-geraprovas-0.0.1.vsix
```

### Opção 3 — desenvolver

Abra a pasta `vscode-jtx` no VS Code e aperte `F5`.

## Sem instalar a extensão

Dá para ter um resultado parcial só com configuração. Em
`.vscode/settings.json` do seu diretório de provas:

```jsonc
{
  // realce de LaTeX no arquivo todo (o Julia fica feio, mas legível)
  "files.associations": { "*.jtx": "latex" },
  // e tire o .jtx da mira do linter de LaTeX
  "latex-workshop.latex.watch.files.ignore": ["**/*.jtx"]
}
```

E, para rodar, uma tarefa em `.vscode/tasks.json` (ver o exemplo em
[`../.vscode/tasks.json`](../.vscode/tasks.json)). A diferença é que a tarefa
abre um Julia novo a cada execução — daí o ganho real da extensão, que fala com
o REPL que já está quente.

## Estrutura

```
vscode-jtx/
├── package.json                      manifesto: linguagem, gramáticas, comandos
├── language-configuration.json       comentários, pares, dobra dos blocos %%…%%
├── extension.js                      os três comandos (JavaScript puro)
├── icon.svg
└── syntaxes/
    ├── jtx.tmLanguage.json           LaTeX + blocos Julia
    └── jtx-interp.injection.json     <<…>> como Julia, injetado em todo nível
```
