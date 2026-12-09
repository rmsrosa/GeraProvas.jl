# =============================================================================
#  render.jl -- avaliação por aluno e montagem dos documentos LaTeX
# =============================================================================

"""
    Aluno(nome, matricula="")

Um aluno da lista. Nome e/ou matrícula vazios geram uma prova "em branco",
com linhas para preencher à mão.
"""
struct Aluno
    nome::String
    matricula::String
end
Aluno(nome::AbstractString) = Aluno(String(nome), "")

anonimo(a::Aluno) = isempty(a.nome) && isempty(a.matricula)

# -----------------------------------------------------------------------------
#  O módulo-sandbox de cada aluno
# -----------------------------------------------------------------------------

# Nomes injetados no namespace de cada aluno (disponíveis no bloco %%VARIAVEIS%%).
const _HELPERS = (:num, :num_math, :alternativas, :alternativas_fixas,
                  :escape_latex, :casas_decimais!, :linha)

"""
    linha(texto, largura="8cm")

Devolve `texto`, ou — se ele estiver vazio — uma linha para preencher à mão.
Evita o `isempty(nome) ? raw"\\underline{...}" : nome` repetido em todo modelo:

    \\noindent Nome: <<linha(nome, "9.2cm")>> \\hfill Matrícula: <<linha(matricula, "3cm")>>
"""
linha(texto, largura::AbstractString = "8cm") =
    isempty(string(texto)) ? "\\underline{\\hspace{$largura}}" : string(texto)

"""
    _novo_modulo(aluno, indice; versao_base, seed, modo_seed, escapar_nomes)

Cria o `Module` isolado do aluno com o contexto e os helpers já injetados, e
semeia o RNG — mas **não executa nada do modelo**. A execução do código fica a
cargo de [`_rodar_variaveis`](@ref), chamado na ordem do documento.
"""
function _novo_modulo(aluno::Aluno, indice::Integer;
                      versao_base::Integer = 1000,
                      seed::Integer = 20250101,
                      modo_seed::Symbol = :por_aluno,
                      escapar_nomes::Bool = true)
    versao = versao_base + indice

    # Semente: `:por_aluno` deriva uma semente estável de (seed, indice), de modo
    # que incluir/remover um aluno no meio da lista NÃO muda as provas dos outros.
    # `:sequencial` reproduz o comportamento do script original (um único stream).
    semente = if modo_seed === :por_aluno
        first(reinterpret(UInt64, SHA.sha256(string(seed, ":", indice))))
    elseif modo_seed === :sequencial
        nothing
    else
        error("modo_seed deve ser :por_aluno ou :sequencial, recebi :$modo_seed")
    end
    semente !== nothing && Random.seed!(semente)
    rng = copy(Random.default_rng())

    m = Module(:Aluno)
    Core.eval(m, :(using Random))
    # `nome`/`matricula` entram JÁ ESCAPADOS para LaTeX: eles vêm de um CSV
    # digitado à mão e um único "&" ou "_" em um nome derrubaria o PDF inteiro.
    # Os originais ficam em `nome_bruto`/`matricula_bruta`.
    esc = escapar_nomes ? escape_latex : string
    Core.eval(m, :(const nome            = $(esc(aluno.nome))))
    Core.eval(m, :(const matricula       = $(esc(aluno.matricula))))
    Core.eval(m, :(const nome_bruto      = $(aluno.nome)))
    Core.eval(m, :(const matricula_bruta = $(aluno.matricula)))
    Core.eval(m, :(const indice    = $(Int(indice))))
    Core.eval(m, :(const versao    = $(Int(versao))))
    Core.eval(m, :(const rng       = $rng))
    Core.eval(m, :(gabarito = Pair{String,Any}[]))    # o autor faz push! aqui
    for h in _HELPERS
        Core.eval(m, :(const $h = $(getfield(GeraProvas, h))))
    end
    Core.eval(m, :(const var"@t_str" = $(var"@t_str")))
    return m
end

"""
    _rodar_variaveis(m, codigo, ctx)

Avalia um bloco `%%VARIAVEIS%%` no módulo do aluno. `ctx` descreve de quem é a
prova, para a mensagem de erro.
"""
function _rodar_variaveis(m::Module, codigo::AbstractString, ctx::AbstractString)
    isempty(strip(codigo)) && return nothing
    try
        Core.eval(m, Meta.parseall("begin\n" * codigo * "\nend"))
    catch e
        throw(ErroModelo("erro no bloco %%VARIAVEIS%% ($ctx): " *
                         sprint(showerror, e)))
    end
    return nothing
end

"""
    _preparar_modulo(aluno, indice, vars_code; kwargs...)

Cria o módulo do aluno e executa `vars_code` de uma vez só. Mantida para quem
chama direto; a geração das provas usa [`_novo_modulo`](@ref) mais
[`_render_segmentos`](@ref), que respeitam a ordem do documento.
"""
function _preparar_modulo(aluno::Aluno, indice::Integer, vars_code::AbstractString;
                          kwargs...)
    m = _novo_modulo(aluno, indice; kwargs...)
    quem = anonimo(aluno) ? "prova extra #$indice" : "prova de $(aluno.nome)"
    _rodar_variaveis(m, vars_code, quem)
    return m
end

"""
    _render_segmentos(m, segmentos, ctx) -> String

Percorre os segmentos **na ordem do documento**: cada `(:variaveis, código)` é
executado no módulo, cada `(:corpo, texto)` tem os seus `<<...>>` substituídos
logo em seguida. É isso que faz um `<<a>>` enxergar o valor de `a` vigente
naquele ponto, e não o do último bloco do arquivo.

Os pedaços de corpo são juntados de volta com `"\\n"`, que é como eles foram
partidos — ver o comentário em `ler_modelo_texto`.

!!! note "Sorteios dentro de `<<...>>`"
    Como o corpo agora é avaliado intercalado com o código, um `rand` chamado
    dentro de um `<<...>>` consome o RNG em outro momento do que antes. Deixe
    os sorteios nos blocos `%%VARIAVEIS%%` e mantenha os `<<...>>` puros. O
    modo `:por_aluno` continua garantindo que um aluno não afete o outro.
"""
function _render_segmentos(m::Module, segmentos, ctx::AbstractString)
    partes = String[]
    for (tipo, texto) in segmentos
        if tipo === :variaveis
            _rodar_variaveis(m, texto, ctx)
        else
            push!(partes, _substituir(texto, m, ctx))
        end
    end
    return join(partes, "\n")
end

# -----------------------------------------------------------------------------
#  Substituição de <<expr>> no corpo
# -----------------------------------------------------------------------------

"Avalia o código de uma interpolação no módulo do aluno."
function _valor(m::Module, codigo::AbstractString, ctx::AbstractString)
    try
        return Core.eval(m, Meta.parse(String(codigo)))
    catch e
        throw(ErroModelo("erro ao avaliar «<<$(strip(codigo))>>» na $ctx: " *
                         sprint(showerror, e)))
    end
end

"Substituição crua: o valor entra como texto, sem aritmética nenhuma."
function _substituir_texto(trecho::AbstractString, m::Module, ctx::AbstractString)
    return replace(trecho, r"<<(.*?)>>"s => function (t)
        string(_valor(m, strip(chop(t; head = 2, tail = 2)), ctx))
    end)
end

"""
    _substituir(corpo, m, ctx)

Substitui as interpolações `<<expr>>` do corpo pelo valor avaliado no módulo
do aluno.

Dentro de **matemática** vale a mesma aritmética do `t"..."`: sinal duplo some,
coeficiente 1 some, coeficiente 0 leva o seu fator embora. Em **texto corrido**
o valor entra cru, que é o que se quer num nome ou num número de versão — e
também garante que nenhum modelo antigo mude de comportamento fora da
matemática.
"""
function _substituir(corpo::AbstractString, m::Module, ctx::AbstractString)
    out = IOBuffer()
    for (tipo, trecho) in _fatiar_matematica(corpo)
        if tipo === :math && occursin("<<", trecho)
            itens = _itens_com_valores(trecho, codigo -> _valor(m, codigo, ctx))
            # Em matemática de uma linha dá para normalizar o espaçamento, como
            # num t"...". Já num \[...\] de várias linhas a indentação é do
            # autor e colapsá-la destruiria o alinhamento do ambiente.
            print(out, _assemble_t(itens; colapsar = !occursin('\n', trecho)))
        elseif tipo === :math
            print(out, trecho)                  # matemática sem interpolação: intocada
        else
            print(out, _substituir_texto(trecho, m, ctx))
        end
    end
    return String(take!(out))
end

# -----------------------------------------------------------------------------
#  Preâmbulo
# -----------------------------------------------------------------------------

function _preambulo(user_preamble::AbstractString, idioma::AbstractString;
                    respostas::Bool = true,
                    n_questoes::Integer = 0,
                    largura_pontuacao::AbstractString = "1.5cm")
    linhas = String[
        raw"\documentclass[11pt,a4paper]{article}",
        raw"\usepackage[T1]{fontenc}",
        raw"\usepackage[utf8]{inputenc}",
    ]
    if !isempty(strip(idioma))
        push!(linhas, "\\usepackage[$idioma]{babel}")
    end
    append!(linhas, String[
        raw"\usepackage{amsmath,amssymb}",
        raw"\usepackage[shortlabels]{enumitem}",
        raw"\usepackage{multicol}",
        raw"\usepackage{xcolor}",          # usado pelo \resposta padrão
        raw"\usepackage{fancyhdr}",        # usado pelo cabeçalho automático
        raw"\usepackage{refcount}",        # paginação por prova, via \label
        raw"\usepackage{geometry}",
        raw"\geometry{margin=2.5cm}",
        raw"\pagestyle{empty}",
    ])
    doc = join(linhas, "\n") * "\n"
    # Antes do preâmbulo do modelo, para que ele possa chamar \title[...]{...}
    # e, se quiser, redefinir o \maketitle depois.
    doc *= _comandos_antes()
    if !isempty(strip(user_preamble))
        doc *= "% ==== preâmbulo vindo do modelo ====\n" * user_preamble * "\n"
    end
    # Depois do preâmbulo do modelo, e com \providecommand: quem já definiu o
    # seu \questao ou \resposta continua mandando.
    doc *= _comandos_latex(n_questoes; largura_pontuacao = largura_pontuacao)
    if !respostas
        # Apaga as resoluções sem precisar editar o modelo. O \renewcommand é
        # seguro porque o bloco acima garante que \resposta existe.
        doc *= "% ==== respostas desligadas (respostas=false) ====\n" *
               raw"\renewcommand{\resposta}[1]{}" * "\n"
    end
    return doc
end

# -----------------------------------------------------------------------------
#  Gabarito
# -----------------------------------------------------------------------------

function _doc_gabarito(gabaritos, titulo, data, idioma)
    itens = String[]
    for (aluno, ver, gab) in gabaritos
        nome, mat = aluno.nome, aluno.matricula
        nome_mat_disp = (isempty(nome) && isempty(mat)) ? "" :
            isempty(nome) ? "($mat)" :
            isempty(mat)  ? "($nome)" :
                            "($nome, $mat)"
        # O rótulo (k) é texto puro e é escapado; o VALOR (v) é tratado como
        # LaTeX cru, para poder registrar respostas como "$2\exp(8)$".
        resp = isempty(gab) ?
            "(sem respostas registradas)" :
            join(["\\textbf{$(escape_latex(k)):} $(string(v))" for (k, v) in gab],
                 ";\\quad ")

        push!(itens, "\\item[Versão $(ver) $(escape_latex(nome_mat_disp))] $resp")
    end

    # `titulo` e `data` chegam prontos em LaTeX: a identificação da prova vem do
    # \title/\subtitle/\date do modelo, que são LaTeX, e o cabeçalho da prova
    # os imprime assim. A data fica em linha própria, e não num \hfill ao lado
    # do título: a identificação costuma encher a linha, e aí o \hfill joga a
    # data para a linha seguinte, à esquerda, com cara de sobra.
    corpo = "\\section*{Gabarito --- $titulo}\n" *
            (isempty(data) ? "" : "\\noindent $data\\par\\medskip\n") *
            "\\begin{description}[style=nextline]\n" *
            join(itens, "\n") * "\n\\end{description}\n"
    return _preambulo("", idioma) * "\\begin{document}\n" * corpo * "\\end{document}\n"
end
