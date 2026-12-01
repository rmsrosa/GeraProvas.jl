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
    _preparar_modulo(aluno, indice, vars_code; versao_base, seed, modo_seed)

Cria um `Module` isolado para o aluno, injeta o contexto (`nome`, `matricula`,
`indice`, `versao`, `rng`, `gabarito`) e os helpers do pacote, semeia o RNG e
executa o código do bloco `%%VARIAVEIS%%`.
"""
function _preparar_modulo(aluno::Aluno, indice::Integer, vars_code::AbstractString;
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

    if !isempty(strip(vars_code))
        try
            Core.eval(m, Meta.parseall("begin\n" * vars_code * "\nend"))
        catch e
            quem = anonimo(aluno) ? "prova extra #$indice" : "prova de $(aluno.nome)"
            throw(ErroModelo("erro no bloco %%VARIAVEIS%% ($quem): " *
                             sprint(showerror, e)))
        end
    end
    return m
end

# -----------------------------------------------------------------------------
#  Substituição de <<expr>> no corpo
# -----------------------------------------------------------------------------

"""
    _substituir(corpo, m, ctx)

Substitui todas as ocorrências de `<<expr>>` pelo resultado de avaliar `expr`
no módulo do aluno. A expressão pode ocupar mais de uma linha.
"""
function _substituir(corpo::AbstractString, m::Module, ctx::AbstractString)
    return replace(corpo, r"<<(.*?)>>"s => function (trecho)
        expr = strip(chop(trecho; head = 2, tail = 2))   # remove << e >>
        try
            return string(Core.eval(m, Meta.parse(String(expr))))
        catch e
            throw(ErroModelo("erro ao avaliar «<<$expr>>» na $ctx: " *
                             sprint(showerror, e)))
        end
    end)
end

# -----------------------------------------------------------------------------
#  Preâmbulo
# -----------------------------------------------------------------------------

function _preambulo(user_preamble::AbstractString, idioma::AbstractString;
                    respostas::Bool = true)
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
        raw"\usepackage{geometry}",
        raw"\geometry{margin=2.5cm}",
        raw"\pagestyle{empty}",
    ])
    doc = join(linhas, "\n") * "\n"
    if !isempty(strip(user_preamble))
        doc *= "% ==== preâmbulo vindo do modelo ====\n" * user_preamble * "\n"
    end
    if !respostas
        # Apaga as resoluções sem precisar editar o modelo. `providecommand`
        # garante que funcione mesmo se o modelo não definir \resposta.
        doc *= "% ==== respostas desligadas (respostas=false) ====\n" *
               raw"\providecommand{\resposta}[1]{}" * "\n" *
               raw"\renewcommand{\resposta}[1]{}" * "\n"
    end
    return doc
end

# -----------------------------------------------------------------------------
#  Gabarito
# -----------------------------------------------------------------------------

function _doc_gabarito(gabaritos, titulo, idioma)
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
            join(["$(escape_latex(k)) = $(string(v))" for (k, v) in gab], ";\\quad ")

        push!(itens, "\\item[Versão $(ver) $(escape_latex(nome_mat_disp))] $resp")
    end

    corpo = "\\section*{Gabarito --- $(escape_latex(titulo))}\n" *
            "\\begin{description}[style=nextline]\n" *
            join(itens, "\n") * "\n\\end{description}\n"
    return _preambulo("", idioma) * "\\begin{document}\n" * corpo * "\\end{document}\n"
end
