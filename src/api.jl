# =============================================================================
#  api.jl -- a função principal
# =============================================================================

# Um comentário LaTeX acaba na quebra de linha: uma resposta multilinha no
# gabarito vazaria para o corpo da prova.
_uma_linha(s::AbstractString) = replace(s, r"\s*\R\s*" => " ")

# "ED_20262_prova2_modelo.jlx" -> "ED_20262_prova2"
function _radical(modelo_path::AbstractString)
    stem = first(splitext(basename(modelo_path)))
    return String(replace(stem, r"[\s_-]*modelo$"i => ""))
end

"""
    _resolver_lista(p, base) -> String

Um caminho relativo em `alunos` pode ter vindo do `%%CONFIG%%`, que mora junto
do modelo, ou de uma keyword digitada no REPL, que é relativa ao diretório
atual. Procura nos dois lugares, nessa ordem, antes de desistir.
"""
function _resolver_lista(p::AbstractString, base::AbstractString)
    (isabspath(p) || isfile(p)) && return String(p)
    alt = joinpath(base, p)
    isfile(alt) && return String(alt)
    throw(ErroModelo("lista de alunos não encontrada: procurei em " *
                     "$(abspath(p)) e em $(abspath(alt))."))
end

_como_alunos(v::AbstractVector{Aluno}, base) = collect(v)
_como_alunos(p::AbstractString, base) = ler_alunos(_resolver_lista(p, base))
_como_alunos(v::AbstractVector, base) = Aluno[_um_aluno(x) for x in v]
_um_aluno(a::Aluno) = a
_um_aluno(s::AbstractString) = Aluno(s)
_um_aluno(t::Tuple) = Aluno(String(t[1]), length(t) > 1 ? String(t[2]) : "")
_um_aluno(p::Pair) = Aluno(String(p.first), String(p.second))
_um_aluno(x) = error("Não sei transformar $(repr(x)) em um Aluno.")

"""
    gera_provas(modelo_path; kwargs...)

Gera, a partir de um modelo `.jlx` (ou `.tex`), um `.tex` com uma prova
PERSONALIZADA por aluno — uma por página — mais o arquivo de gabarito, e
opcionalmente compila os dois.

Todos os parâmetros podem vir do bloco `%%CONFIG%%` do próprio modelo; as
keywords passadas aqui têm prioridade sobre ele.

# Parâmetros

- `alunos`      : caminho de um arquivo (`"alunos.csv"`), ou um vetor de nomes,
                  de tuplas `("Nome", "Matrícula")` ou de `Aluno`. Um caminho
                  relativo é procurado no diretório atual e, se não estiver lá,
                  ao lado do modelo — então `alunos = "alunos.csv"` no
                  `%%CONFIG%%` funciona de onde quer que você chame.
- `num_extras`  : quantas provas em branco (sem nome/matrícula) acrescentar ao
                  fim da lista.
- `titulo`      : título usado no gabarito.
- `respostas`   : por padrão `:auto` — se o modelo tiver algum
                  `\\resposta{...}` preenchido, saem as DUAS vias: a do aluno,
                  com as resoluções apagadas, e a do professor, com elas. Sem
                  nenhuma resolução, ou com `false`, sai só a via do aluno;
                  `true` força a via do professor mesmo sem resolução. As duas
                  vias têm o corpo idêntico: muda só o preâmbulo.
- `saida`, `saida_respostas`, `saida_gabarito`, `dir_saida` : nomes/pasta dos
                  arquivos gerados. Por padrão, na pasta do modelo,
                  `<radical>_questoes.tex`, `<radical>_respostas.tex` e
                  `<radical>_gabarito.tex`, onde `<radical>` é o nome do modelo
                  sem a extensão e sem o sufixo `modelo`.
- `idioma`      : idioma do babel. Se o seu TeX Live não tiver o pacote de
                  português, use `"portuges"` ou `""` para desativar o babel.
- `seed`        : muda TODO o conjunto de provas de forma reprodutível.
- `modo_seed`   : `:por_aluno` (padrão) deriva uma semente de `(seed, índice)`,
                  então inserir ou remover um aluno NÃO altera as provas dos
                  demais. `:sequencial` reproduz o script antigo (um só stream).
- `versao_base` : o número de versão do aluno `i` é `versao_base + i` (padrão 1000).
- `escapar_nomes`: por padrão `nome` e `matricula` chegam ao modelo já escapados
                  para LaTeX (um `&` ou `_` em um nome não derruba mais o PDF).
                  Use `false` para recebê-los crus; de todo modo eles estão em
                  `nome_bruto` e `matricula_bruta`.
- `largura_pontuacao`: largura das células da `\\tabeladepontuacao` (padrão
                  `"1.5cm"`). No modelo, `\\tabeladepontuacao[2cm]` também serve.
- `compilar`    : `false` apenas escreve os `.tex`.

# Retorno

Uma `NamedTuple` com
`(; saida, saida_respostas, saida_gabarito, pdf, pdf_respostas, pdf_gabarito, alunos, gabaritos)`.
`saida_respostas` e `pdf_respostas` são `nothing` quando a via do professor não
foi gerada.

# Exemplos

```julia
using GeraProvas

# com tudo configurado no proprio modelo (bloco %%CONFIG%%). O modelo tem
# \resposta{...} preenchido, entao saem as duas vias:
gera_provas("ED_20262_prova2.jlx")          # -> ED_20262_prova2_questoes.tex
                                            #    ED_20262_prova2_respostas.tex

# so a via do aluno
gera_provas("ED_20262_prova2.jlx"; respostas = false)
                                            # -> ED_20262_prova2_questoes.tex

# ou explicitamente
gera_provas("ED_20262_prova2.jlx";
            alunos = "alunos.csv", num_extras = 10,
            titulo = "Prova no. 2 ED")
```
"""
function gera_provas(modelo_path::AbstractString; kwargs...)
    modelo = ler_modelo(modelo_path)
    cfg = merge(modelo.config, Dict{Symbol,Any}(kwargs))   # keywords ganham do %%CONFIG%%
    return _gera_provas(modelo; cfg...)
end

# Compatibilidade com a assinatura do script original.
function gera_provas(; modelo_path::AbstractString, kwargs...)
    return gera_provas(modelo_path; kwargs...)
end

function _gera_provas(modelo::ModeloProva;
    alunos = nothing,
    alunos_path::AbstractString = "",            # compat
    num_extras::Integer = 0,
    titulo::AbstractString = "",     # vazio: deduz do \title do modelo
    respostas::Union{Bool,Symbol} = :auto,
    dir_saida::AbstractString = dirname(abspath(modelo.caminho)),
    saida::AbstractString = _radical(modelo.caminho) * "_questoes.tex",
    saida_respostas::AbstractString = _radical(modelo.caminho) * "_respostas.tex",
    saida_gabarito::AbstractString = _radical(modelo.caminho) * "_gabarito.tex",
    idioma::AbstractString = "brazil",
    seed::Integer = 20250101,
    modo_seed::Symbol = :por_aluno,
    versao_base::Integer = 1000,
    escapar_nomes::Bool = true,
    largura_pontuacao::AbstractString = "1.5cm",
    compilar::Bool = true,
)
    respostas isa Bool || respostas === :auto || throw(ErroModelo(
        "`respostas` deve ser `true`, `false` ou `:auto`, recebi :$respostas."))

    # ---- lista de alunos -----------------------------------------------------
    lista = Aluno[]
    fonte = alunos === nothing ? (isempty(alunos_path) ? nothing : alunos_path) : alunos
    fonte !== nothing &&
        append!(lista, _como_alunos(fonte, dirname(abspath(modelo.caminho))))
    num_extras > 0 && append!(lista, fill(Aluno("", ""), num_extras))
    isempty(lista) && throw(ErroModelo(
        "nenhum aluno para gerar. Informe `alunos` (arquivo ou vetor) e/ou `num_extras`."))

    isempty(strip(modelo.corpo)) && throw(ErroModelo(
        "o corpo do modelo $(modelo.caminho) está vazio — falta um %%FIM%% " *
        "fechando algum bloco?"))

    # ---- uma prova por aluno -------------------------------------------------
    corpos = String[]
    gabaritos = Tuple{Aluno,Int,Vector{Pair{String,Any}}}[]

    modo_seed === :sequencial && Random.seed!(seed)

    for (i, aluno) in enumerate(lista)
        m = _novo_modulo(aluno, i;
                         versao_base = versao_base, seed = seed,
                         modo_seed = modo_seed, escapar_nomes = escapar_nomes)
        ctx = anonimo(aluno) ? "prova extra #$i" : "prova de $(aluno.nome)"
        # Na ordem do documento: cada bloco %%VARIAVEIS%% roda logo antes do
        # trecho de corpo que vem depois dele. `gabarito`, `versao` e os helpers
        # são injetados uma vez só e valem para todos os segmentos.
        corpo_i = _render_segmentos(m, modelo.segmentos, ctx)
        gab = Core.eval(m, :gabarito)::Vector{Pair{String,Any}}
        ver = Core.eval(m, :versao)::Int
        push!(gabaritos, (aluno, ver, gab))

        # Comentário invisível no PDF, útil para o professor conferir a fonte.
        coment = _uma_linha("% GABARITO: versão $ver " * aluno.nome *
                 (isempty(aluno.matricula) ? "" : " ($(aluno.matricula))") * " -> " *
                 (isempty(gab) ? "(sem respostas)" :
                  join(["$k: $v" for (k, v) in gab], " | ")))
        # Dados do aluno para o \maketitle e para o cabeçalho das páginas.
        esc = escapar_nomes ? escape_latex : string
        dados = "\\setaluno{$(esc(aluno.nome))}{$(esc(aluno.matricula))}{$ver}"
        # O \gpfimprova marca a última página desta prova, para a paginação
        # "k/N" saber onde ela termina.
        push!(corpos, coment * "\n" * dados * "\n" * corpo_i * "\n\\gpfimprova")
    end

    # ---- escrita -------------------------------------------------------------
    mkpath(dir_saida)
    caminho(nome) = isabspath(nome) ? nome : joinpath(dir_saida, nome)
    out_provas    = caminho(saida)
    out_respostas = caminho(saida_respostas)
    out_gabarito  = caminho(saida_gabarito)

    # Passada inicial: quantas questões o corpo tem. A tabela de pontuação
    # costuma ficar na CAPA, antes da primeira questão, então o número precisa
    # ser conhecido antes de montar o preâmbulo.
    # A identificação da prova no gabarito é a mesma do cabeçalho das páginas:
    # subtítulo curto, título curto e a data, tirados do \subtitle, do \title e
    # do \date do modelo. Eles valem onde quer que apareçam antes do
    # \maketitle, e não só num bloco %%PREAMBULO%%, entao procuramos tambem no
    # corpo -- no corpo JA RENDERIZADO, para um \title com <<...>> dentro nao
    # chegar cru ao gabarito. Um `titulo` explicito (keyword ou %%CONFIG%%) e
    # texto comum e entra escapado, no lugar dos dois primeiros; o que vem do
    # modelo e LaTeX e entra como esta, que e como o cabecalho o imprime.
    fontes_ident = (modelo.preambulo, first(corpos))
    titulo_gab = if !isempty(strip(titulo))
        escape_latex(String(titulo))
    else
        sub = _subtitulo_do_modelo(fontes_ident...)
        tit = _titulo_do_modelo(fontes_ident...)
        juntos = isempty(sub) ? tit : isempty(tit) ? sub : "$sub - $tit"
        isempty(juntos) ? "Prova" : juntos
    end
    data_gab = _data_do_modelo(fontes_ident...)

    contagens = unique(_conta_questoes.(corpos))
    n_questoes = isempty(contagens) ? 0 : maximum(contagens)
    length(contagens) > 1 && @warn(
        "As provas não têm todas o mesmo número de \\questao $(sort(contagens)); " *
        "a tabela de pontuação vai usar $n_questoes colunas em todas.")

    # A via do aluno e a do professor so diferem no preambulo: uma apaga o
    # \resposta e a outra o mantem. O corpo e o mesmo, entao as duas nao tem
    # como divergir.
    corpo_doc = "\\begin{document}\n" * join(corpos, "\n\\newpage\n") *
                "\n\\end{document}\n"
    documento(com_respostas) =
        _preambulo(modelo.preambulo, idioma; respostas = com_respostas,
                   n_questoes = n_questoes,
                   largura_pontuacao = largura_pontuacao) * corpo_doc

    # `:auto` olha o corpo ja renderizado: so vale gerar a via do professor se
    # houver alguma resolucao para mostrar nela.
    tem_resolucao = any(_tem_resposta, corpos)
    fazer_respostas = respostas === :auto ? tem_resolucao : respostas::Bool

    write(out_provas, documento(false))
    fazer_respostas && write(out_respostas, documento(true))
    write(out_gabarito, _doc_gabarito(gabaritos, titulo_gab, data_gab, idioma))

    n = length(lista)
    nomeados = count(a -> !anonimo(a), lista)
    println("✓ $n prova(s) ($nomeados com nome, $(n - nomeados) em branco) em: $out_provas")
    fazer_respostas && println("✓ Via com as resoluções em: $out_respostas")
    println("✓ Gabarito em: $out_gabarito")
    if !fazer_respostas
        println(tem_resolucao ?
            "  (só a via do aluno: respostas = false)" :
            "  (só a via do aluno; o modelo não tem \\resposta{...} preenchido)")
    end

    pdf = pdf_resp = pdf_gab = nothing
    if compilar
        if compilar_tex(out_provas)
            pdf = first(splitext(out_provas)) * ".pdf"
            println("✓ PDF gerado: $pdf")
        end
        if fazer_respostas && compilar_tex(out_respostas)
            pdf_resp = first(splitext(out_respostas)) * ".pdf"
            println("✓ PDF com as resoluções gerado: $pdf_resp")
        end
        if compilar_tex(out_gabarito)
            pdf_gab = first(splitext(out_gabarito)) * ".pdf"
            println("✓ PDF do gabarito gerado: $pdf_gab")
        end
    end

    return (saida = out_provas,
            saida_respostas = fazer_respostas ? out_respostas : nothing,
            saida_gabarito = out_gabarito,
            pdf = pdf, pdf_respostas = pdf_resp, pdf_gabarito = pdf_gab,
            alunos = lista, gabaritos = gabaritos)
end
