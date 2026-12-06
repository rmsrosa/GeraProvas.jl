# =============================================================================
#  test_readme.jl -- o README não pode mentir
#
#  Vários blocos ```julia do README trazem o resultado esperado num comentário:
#
#      a, b = 2, -4
#      t"<<2a>> x + <<a*b>> x^2 - <<b>> y"     # "4 x - 8 x^2 + 4 y"
#
#  Este arquivo extrai esses blocos, executa e confere. Sem isso o README
#  envelhece em silêncio a cada mudança no `t"..."`.
#
#  Blocos SEM resultado esperado são ignorados de propósito: são os de
#  instalação e de uso, que chamam `Pkg.add`, `cp`, `cd` e `gera_provas`, e
#  rodá-los aqui seria no mínimo lento e no máximo destrutivo.
# =============================================================================

const _README = joinpath(@__DIR__, "..", "README.md")

# Nomes que denunciam um bloco com efeito colateral. Um bloco que tenha
# resultado esperado E caia nesta lista é erro, não motivo para pular: significa
# que alguém documentou um resultado num bloco que este arquivo não pode rodar.
const _PERIGOSOS = ("Pkg", "gera_provas", "cp(", "cd(", "rm(", "mkpath",
                    "write(", "open(", "run(", "download", "include(")

"Devolve o conteúdo de cada bloco ```julia do texto."
function _blocos_julia(texto::AbstractString)
    blocos = String[]
    dentro = false
    atual = String[]
    for linha in split(texto, "\n")
        s = strip(linha)
        if !dentro && startswith(s, "```julia")
            dentro = true; atual = String[]
        elseif dentro && startswith(s, "```")
            dentro = false; push!(blocos, join(atual, "\n"))
        elseif dentro
            push!(atual, String(linha))
        end
    end
    return blocos
end

"""
    _pares(bloco) -> Vector{Tuple{String,Union{String,Nothing}}}

Lê um bloco linha a linha e devolve `(código, esperado)` na ordem. O esperado
vem de um comentário `# "..."`, na mesma linha do código ou na linha seguinte —
as duas formas aparecem no README. `nothing` é código de apoio (atribuições).
"""
function _pares(bloco::AbstractString)
    pares = Tuple{String,Union{String,Nothing}}[]
    for linha in split(bloco, "\n")
        s = strip(linha)
        isempty(s) && continue
        m = match(r"^#\s*\"([^\"]*)\"", s)
        if m !== nothing                      # comentário solto: vale para a linha acima
            isempty(pares) && continue
            codigo, _ = pares[end]
            pares[end] = (codigo, String(m.captures[1]))
            continue
        end
        startswith(s, "#") && continue        # comentário comum
        m = match(r"^(.*?)#\s*\"([^\"]*)\"", s)
        if m !== nothing                      # código e esperado na mesma linha
            push!(pares, (String(strip(m.captures[1])), String(m.captures[2])))
        else
            push!(pares, (String(s), nothing))
        end
    end
    return pares
end

# Um módulo só para o README, com os nomes exportados do pacote injetados.
# Os blocos rodam em ORDEM e compartilham o módulo, porque é assim que o
# README se lê: o bloco que mostra texto com matemática reaproveita o `a` e o
# `b` definidos no bloco anterior.
function _modulo_readme()
    m = Module(:LeiaMe)
    for n in names(GeraProvas)
        n === :GeraProvas && continue
        Core.eval(m, :(const $n = $(getfield(GeraProvas, n))))
    end
    return m
end

@testset "os exemplos do README conferem" begin
    @test isfile(_README)
    texto = read(_README, String)
    blocos = _blocos_julia(texto)
    @test !isempty(blocos)

    m = _modulo_readme()
    conferidos = 0
    for bloco in blocos
        pares = _pares(bloco)
        any(p -> p[2] !== nothing, pares) || continue   # bloco sem resultado: pula

        # rede de segurança: um bloco com resultado esperado tem de ser inócuo
        for perigoso in _PERIGOSOS
            @test !occursin(perigoso, bloco)
        end

        for (codigo, esperado) in pares
            ex = Meta.parse(codigo)
            # só atribuição ou t"...": nada de chamada de função solta
            @test ex isa Expr && (ex.head === :(=) ||
                (ex.head === :macrocall && ex.args[1] === Symbol("@t_str")))
            obtido = Core.eval(m, ex)
            if esperado !== nothing
                @test obtido == esperado
                conferidos += 1
            end
        end
    end

    # Piso, não número exato: acrescentar exemplos ao README não quebra o teste,
    # mas perder os que existem, sim. Se você adicionar exemplos e quiser travar
    # o novo patamar, suba este número.
    @test conferidos >= 14
    @info "README: $conferidos resultado(s) conferido(s)"
end
