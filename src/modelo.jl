# =============================================================================
#  modelo.jl -- leitura da lista de alunos e do arquivo de modelo (.jlx / .tex)
# =============================================================================

"""
    ler_alunos(caminho) -> Vector{Aluno}

Lê a lista de alunos. Um aluno por linha, no formato `Nome; Matricula`
(`,` também serve como separador). A matrícula é opcional. Linhas em branco e
começadas por `#` são ignoradas, e um cabeçalho `nome;matricula` é descartado.
"""
function ler_alunos(caminho::AbstractString)
    isfile(caminho) || error("Lista de alunos não encontrada: $(abspath(caminho))")
    alunos = Aluno[]
    primeira = true
    for linha in eachline(caminho)
        s = strip(linha)
        (isempty(s) || startswith(s, "#")) && continue
        partes = split(s, (',', ';'); limit = 2)
        nome = String(strip(partes[1]))
        if primeira
            primeira = false
            lowercase(nome) in ("nome", "aluno", "aluno(a)", "name") && continue  # cabeçalho
        end
        matricula = length(partes) == 2 ? String(strip(partes[2])) : ""
        push!(alunos, Aluno(nome, matricula))
    end
    return alunos
end

const _parse_alunos = ler_alunos   # compatibilidade com o script antigo

# -----------------------------------------------------------------------------
#  Marcadores do modelo
# -----------------------------------------------------------------------------

# Os marcadores são comentários LaTeX válidos, então o arquivo continua
# "parecendo" LaTeX para qualquer ferramenta.
const _MARCADORES = Dict(
    "PREAMBULO"    => :preambulo,
    "PREAMBLE"     => :preambulo,
    "VARIAVEIS"    => :variaveis,
    "JULIA"        => :variaveis,
    "CONFIG"       => :config,
    "CONFIGURACAO" => :config,
    "COMANDO"      => :ignorar,
    "COMANDOS"     => :ignorar,
    "NOTAS"        => :ignorar,
    "IGNORAR"      => :ignorar,
    "FIM"          => :corpo,
    "END"          => :corpo,
)

# "VARIÁVEIS" -> "VARIAVEIS", para aceitar os marcadores acentuados
const _ACENTOS = Dict{Char,Char}(
    'á'=>'a','à'=>'a','ã'=>'a','â'=>'a','ä'=>'a','é'=>'e','ê'=>'e','è'=>'e',
    'í'=>'i','ì'=>'i','ó'=>'o','ô'=>'o','õ'=>'o','ò'=>'o','ú'=>'u','ù'=>'u',
    'ü'=>'u','ç'=>'c','Á'=>'A','À'=>'A','Ã'=>'A','Â'=>'A','É'=>'E','Ê'=>'E',
    'Í'=>'I','Ó'=>'O','Ô'=>'O','Õ'=>'O','Ú'=>'U','Ç'=>'C')

_sem_acento(s::AbstractString) = map(c -> get(_ACENTOS, c, c), s)

"""
    ModeloProva

Resultado de [`ler_modelo`](@ref): o preâmbulo extra, o código Julia dos blocos
`%%VARIAVEIS%%`, o corpo da prova e a configuração do bloco `%%CONFIG%%`.
"""
struct ModeloProva
    caminho::String
    preambulo::String
    variaveis::String
    corpo::String
    config::Dict{Symbol,Any}
    # O modelo é executado NA ORDEM DO DOCUMENTO, e `segmentos` é essa ordem:
    # uma sequência de `(:variaveis, código)` e `(:corpo, texto)` como aparecem
    # no arquivo. É o que permite reusar um nome de variável entre questões —
    # cada `<<...>>` enxerga o valor vigente naquele ponto. Os campos
    # `variaveis` e `corpo` seguem sendo as concatenações de tudo, úteis para
    # inspeção (e para a checagem de corpo vazio).
    segmentos::Vector{Tuple{Symbol,String}}
end

"""
    ler_modelo(caminho) -> ModeloProva
    ler_modelo_texto(texto; caminho="(texto)") -> ModeloProva

Separa o modelo em blocos delimitados por marcadores que são comentários LaTeX:

    %%CONFIG%%      ...parâmetros de geração...     %%FIM%%
    %%PREAMBULO%%   ...pacotes extras...            %%FIM%%
    %%VARIAVEIS%%   ...código Julia por aluno...    %%FIM%%
    %%COMANDO%%     ...anotações, descartadas...    %%FIM%%
    (todo o resto é o corpo da prova, repetido para cada aluno)

Pode haver vários blocos de cada tipo. O modelo é executado NA ORDEM DO
DOCUMENTO — ver o campo `segmentos` —, de modo que cada bloco `%%VARIAVEIS%%`
vale para o trecho de corpo que vem depois dele. Um marcador desconhecido é um
erro (pega erro de digitação).
"""
ler_modelo(caminho::AbstractString) =
    ler_modelo_texto(read(caminho, String); caminho = String(caminho))

function ler_modelo_texto(texto::AbstractString; caminho::AbstractString = "(texto)")
    texto = replace(texto, "\r\n" => "\n", "\r" => "\n")
    estado = :corpo
    blocos = Dict(:preambulo => String[], :variaveis => String[],
                  :config => String[], :corpo => String[], :ignorar => String[])

    # Segmentos na ordem do documento. Só `:variaveis` e `:corpo` entram aqui;
    # preâmbulo, config e blocos ignorados não fazem parte da execução.
    segmentos = Tuple{Symbol,String}[]
    atual = String[]
    atual_tipo = :corpo
    # Um bloco de preâmbulo/config no meio parte uma sequência de corpo em dois
    # segmentos. Como cada linha cai em exatamente um segmento e a ordem é
    # preservada, juntar os pedaços de corpo de volta com "\n" reproduz o campo
    # `corpo` inteiro — é o que mantém a saída idêntica à de antes.
    fecha_segmento() = begin
        isempty(atual) || push!(segmentos, (atual_tipo, join(atual, "\n")))
        empty!(atual)
    end

    for (nlinha, linha) in enumerate(split(texto, "\n"; keepempty = true))
        s = strip(linha)
        if startswith(s, "%%") && endswith(s, "%%") && length(s) > 4
            chave = _sem_acento(uppercase(strip(replace(s, " " => ""), '%')))
            novo = get(_MARCADORES, chave, nothing)
            novo === nothing && error(
                "$(caminho):$(nlinha): marcador desconhecido «$s». " *
                "Válidos: " * join(sort(collect(keys(_MARCADORES))), ", ") * ".")
            # trocar entre :variaveis e :corpo fecha o segmento corrente
            if novo != estado && (estado in (:variaveis, :corpo))
                fecha_segmento()
            end
            estado = novo
            novo in (:variaveis, :corpo) && (atual_tipo = novo)
            continue
        end
        push!(blocos[estado], linha)
        estado in (:variaveis, :corpo) && push!(atual, String(linha))
    end
    fecha_segmento()

    config = _parse_config(join(blocos[:config], "\n"), caminho)
    return ModeloProva(String(caminho),
                       join(blocos[:preambulo], "\n"),
                       join(blocos[:variaveis], "\n"),
                       join(blocos[:corpo], "\n"),
                       config,
                       segmentos)
end

const _parse_modelo = ler_modelo_texto

# -----------------------------------------------------------------------------
#  Bloco %%CONFIG%%
# -----------------------------------------------------------------------------

# Chaves aceitas no %%CONFIG%% (as mesmas keywords de `gera_provas`).
# Mantida em sincronia com as keywords de `_gera_provas` (há um teste para isso).
const _CHAVES_CONFIG = (:alunos, :alunos_path, :num_extras, :titulo, :dir_saida,
                        :saida, :saida_respostas, :saida_gabarito, :idioma, :seed, :modo_seed,
                        :versao_base, :respostas, :escapar_nomes, :largura_pontuacao,
                        :compilar)

"""
    _parse_config(codigo, caminho) -> Dict{Symbol,Any}

Avalia o bloco `%%CONFIG%%` (atribuições Julia simples) em um módulo isolado e
devolve os pares chave/valor.
"""
function _parse_config(codigo::AbstractString, caminho::AbstractString = "(texto)")
    cfg = Dict{Symbol,Any}()
    isempty(strip(codigo)) && return cfg
    ex = Meta.parseall(codigo; filename = string(caminho))
    m = Module(:ConfigProva)
    Core.eval(m, :(using Random))
    for sub in ex.args
        sub isa LineNumberNode && continue
        try
            Core.eval(m, sub)
        catch e
            error("Erro no bloco %%CONFIG%% de $caminho ao avaliar «$sub»: $e")
        end
        if sub isa Expr && sub.head === :(=) && sub.args[1] isa Symbol
            k = sub.args[1]
            k in _CHAVES_CONFIG || error(
                "Bloco %%CONFIG%% de $caminho: chave desconhecida «$k». " *
                "Válidas: " * join(_CHAVES_CONFIG, ", ") * ".")
            cfg[k] = Core.eval(m, k)
        end
    end
    return cfg
end
