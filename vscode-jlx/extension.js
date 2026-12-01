// @ts-check
'use strict';
const vscode = require('vscode');
const path = require('path');
const fs = require('fs');

/** Substitui ${file}, ${fileDirname}, ${fileBasename}, ${workspaceFolder}. */
function expandir(template, doc) {
  const file = doc.uri.fsPath;
  const ws = vscode.workspace.getWorkspaceFolder(doc.uri);
  return template
    .replace(/\$\{file\}/g, file)
    .replace(/\$\{fileDirname\}/g, path.dirname(file))
    .replace(/\$\{fileBasename\}/g, path.basename(file))
    .replace(/\$\{fileBasenameNoExtension\}/g, path.basename(file, path.extname(file)))
    .replace(/\$\{workspaceFolder\}/g, ws ? ws.uri.fsPath : path.dirname(file));
}

const ehJulia = (t) => /julia/i.test(t.name);

/**
 * Devolve o terminal do REPL do Julia, iniciando-o se preciso.
 * Usamos o terminal em vez de uma API da extensão Julia porque ela não expõe
 * nenhum comando que aceite código arbitrário como argumento.
 */
async function replJulia() {
  let t = vscode.window.terminals.find(ehJulia);
  if (t) return t;

  const antes = new Set(vscode.window.terminals.map((x) => x.name));
  try {
    await vscode.commands.executeCommand('language-julia.startREPL');
  } catch (e) {
    vscode.window.showErrorMessage(
      'JLX: não consegui iniciar o REPL do Julia. A extensão julialang.language-julia está instalada?'
    );
    return undefined;
  }
  // o REPL sobe de forma assíncrona; esperamos até ~30 s
  for (let i = 0; i < 60; i++) {
    await new Promise((r) => setTimeout(r, 500));
    t = vscode.window.terminals.find((x) => ehJulia(x) || !antes.has(x.name));
    if (t) return t;
  }
  vscode.window.showErrorMessage('JLX: o REPL do Julia não apareceu a tempo.');
  return undefined;
}

async function enviar(chaveDaConfig) {
  const ed = vscode.window.activeTextEditor;
  if (!ed || ed.document.languageId !== 'jlx') {
    vscode.window.showWarningMessage('JLX: abra um arquivo .jlx primeiro.');
    return;
  }
  const cfg = vscode.workspace.getConfiguration('jlx');
  if (cfg.get('salvarAntes', true) && ed.document.isDirty) {
    await ed.document.save();
  }
  const codigo = expandir(cfg.get(chaveDaConfig, ''), ed.document);
  if (!codigo.trim()) {
    vscode.window.showWarningMessage(`JLX: a configuração jlx.${chaveDaConfig} está vazia.`);
    return;
  }
  const term = await replJulia();
  if (!term) return;
  term.show(true);
  term.sendText(codigo);
}

function abrirPdf() {
  const ed = vscode.window.activeTextEditor;
  if (!ed) return;
  const dir = path.dirname(ed.document.uri.fsPath);
  const radical = path
    .basename(ed.document.uri.fsPath, path.extname(ed.document.uri.fsPath))
    .replace(/[\s_-]*modelo$/i, '');
  const candidatos = [
    `${radical}_questoes.pdf`,
    `${radical}_respostas.pdf`,
    `${radical}_gabarito.pdf`,
  ]
    .map((n) => path.join(dir, n))
    .filter((p) => fs.existsSync(p));
  if (candidatos.length === 0) {
    vscode.window.showInformationMessage(
      `JLX: nenhum PDF encontrado para "${radical}". Gere as provas primeiro.`
    );
    return;
  }
  vscode.env.openExternal(vscode.Uri.file(candidatos[0]));
}

function activate(context) {
  context.subscriptions.push(
    vscode.commands.registerCommand('jlx.gerar', () => enviar('comando')),
    vscode.commands.registerCommand('jlx.gerarComRespostas', () => enviar('comandoComRespostas')),
    vscode.commands.registerCommand('jlx.abrirPdf', abrirPdf)
  );
}

module.exports = { activate, deactivate() {} };
