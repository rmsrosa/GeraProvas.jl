@testset "ler_alunos" begin
    mktempdir() do d
        p = joinpath(d, "alunos.csv")
        write(p, """
        # comentário
        nome; matricula
        Ana Souza; 2023001
        Bruno Lima, 2023002

        Diego Rocha
        """)
        as = ler_alunos(p)
        @test length(as) == 3                            # cabeçalho e comentário fora
        @test as[1] == Aluno("Ana Souza", "2023001")
        @test as[2] == Aluno("Bruno Lima", "2023002")    # vírgula também separa
        @test as[3] == Aluno("Diego Rocha", "")          # matrícula é opcional
    end
    @test_throws ErrorException ler_alunos("nao_existe_xyz.csv")
end

@testset "ler_modelo_texto — blocos" begin
    m = ler_modelo_texto("""
    %%CONFIG%%
    titulo = "T"
    num_extras = 3
    %%FIM%%
    %%PREAMBULO%%
    \\usepackage{amsmath}
    %%FIM%%
    %%VARIAVEIS%%
    a = 1
    %%FIM%%
    corpo aqui
    """)
    @test m.config[:titulo] == "T"
    @test m.config[:num_extras] == 3
    @test occursin("amsmath", m.preambulo)
    @test occursin("a = 1", m.variaveis)
    @test occursin("corpo aqui", m.corpo)
    @test !occursin("amsmath", m.corpo)

    # vários blocos do mesmo tipo são concatenados na ordem
    m2 = ler_modelo_texto("""
    %%VARIAVEIS%%
    a = 1
    %%FIM%%
    Q1
    %%VARIAVEIS%%
    b = 2
    %%FIM%%
    Q2
    """)
    @test occursin("a = 1", m2.variaveis) && occursin("b = 2", m2.variaveis)
    @test findfirst("a = 1", m2.variaveis).start < findfirst("b = 2", m2.variaveis).start
    @test occursin("Q1", m2.corpo) && occursin("Q2", m2.corpo)

    # %%COMANDO%% é descartado; marcadores acentuados valem
    m3 = ler_modelo_texto("""
    %%COMANDO%%
    gera_provas("x.jlx")
    %%PREÂMBULO%%
    \\usepackage{tasks}
    %%FIM%%
    corpo
    """)
    @test !occursin("gera_provas", m3.corpo)
    @test !occursin("gera_provas", m3.preambulo)
    @test occursin("tasks", m3.preambulo)

    # marcador com erro de digitação é erro, não silêncio
    @test_throws ErrorException ler_modelo_texto("%%VARIAVEL%%\na = 1\n%%FIM%%\ncorpo")
    # chave inválida no CONFIG também
    @test_throws ErrorException ler_modelo_texto("%%CONFIG%%\ntitlo = \"x\"\n%%FIM%%\ncorpo")
end

@testset "_radical" begin
    @test GeraProvas._radical("ED_20262_prova2_modelo.tex") == "ED_20262_prova2"
    @test GeraProvas._radical("/a/b/ED_20262_prova2.jlx")    == "ED_20262_prova2"
    @test GeraProvas._radical("prova-modelo.jlx")            == "prova"
    @test GeraProvas._radical("Prova Modelo.jlx")            == "Prova"
end

@testset "_CHAVES_CONFIG == keywords de gera_provas" begin
    # Se uma keyword nova for adicionada a _gera_provas sem entrar na lista, o
    # %%CONFIG%% a rejeitaria; se sair da lista sem sair da função, o %%CONFIG%%
    # aceitaria uma chave que vira MethodError. Este teste trava os dois casos.
    m = only(methods(GeraProvas._gera_provas))
    kws = Base.kwarg_decl(m)
    kws = Tuple(k for k in kws if !endswith(string(k), "..."))
    @test Set(kws) == Set(GeraProvas._CHAVES_CONFIG)

    # e cada chave realmente atravessa o %%CONFIG%% até a função
    mktempdir() do d
        p = joinpath(d, "cfg.jlx")
        write(p, """
        %%CONFIG%%
        titulo = "T"
        num_extras = 2
        compilar = false
        respostas = true
        versao_base = 500
        modo_seed = :sequencial
        escapar_nomes = false
        idioma = ""
        seed = 7
        %%FIM%%
        corpo <<versao>>
        """)
        r = gera_provas(p)
        @test length(r.alunos) == 2
        @test occursin("corpo 501", read(r.saida, String))
        @test !occursin("babel", read(r.saida, String))
        # `respostas = true` vindo do %%CONFIG%% gera também a via do professor
        @test basename(r.saida) == "cfg_questoes.tex"
        @test basename(r.saida_respostas) == "cfg_respostas.tex"
    end
end

@testset "segmentos preservam a ordem do documento" begin
    m = ler_modelo_texto("""
    %%CONFIG%%
    titulo = "T"
    %%FIM%%
    %%VARIAVEIS%%
    a = 1
    %%FIM%%
    Questão 1: <<a>>
    %%VARIAVEIS%%
    a = 2
    %%FIM%%
    Questão 2: <<a>>
    """)
    @test [t for (t, _) in m.segmentos] == [:variaveis, :corpo, :variaveis, :corpo]
    @test m.segmentos[1][2] == "a = 1"
    @test strip(m.segmentos[2][2]) == "Questão 1: <<a>>"
    @test m.segmentos[3][2] == "a = 2"
    @test strip(m.segmentos[4][2]) == "Questão 2: <<a>>"

    # %%CONFIG%%, %%PREAMBULO%% e %%COMANDO%% não entram na execução
    m2 = ler_modelo_texto("""
    %%COMANDO%%
    anotação
    %%PREAMBULO%%
    \\usepackage{amsmath}
    %%FIM%%
    corpo
    """)
    @test [t for (t, _) in m2.segmentos] == [:corpo]
    @test !occursin("amsmath", m2.segmentos[1][2])
    @test !occursin("anotação", m2.segmentos[1][2])

    # modelo só de corpo: um único segmento
    @test [t for (t, _) in ler_modelo_texto("só corpo").segmentos] == [:corpo]
    # modelo sem corpo nenhum: nenhum segmento de corpo
    @test isempty([t for (t, _) in ler_modelo_texto("%%VARIAVEIS%%\na = 1\n%%FIM%%").segmentos
                   if t === :corpo])
end

@testset "o corpo se reconstrói a partir dos segmentos" begin
    # Invariante que sustenta a compatibilidade: cada linha de corpo cai em
    # exatamente um segmento, então juntar os pedaços com "\n" devolve o campo
    # `corpo` inteiro. Um bloco de preâmbulo no meio parte a sequência em dois,
    # e é justamente esse o caso que não pode perder a quebra de linha.
    for texto in (
        "a\nb\nc",
        "%%VARIAVEIS%%\nx = 1\n%%FIM%%\ncorpo",
        "antes\n%%PREAMBULO%%\n\\usepackage{xcolor}\n%%FIM%%\ndepois",
        "um\n%%VARIAVEIS%%\nx = 1\n%%FIM%%\ndois\n%%CONFIG%%\nseed = 1\n%%FIM%%\ntrês",
        "\n\n%%VARIAVEIS%%\nx = 1\n%%FIM%%\n\ncorpo\n",
    )
        m = ler_modelo_texto(texto)
        @test join([c for (t, c) in m.segmentos if t === :corpo], "\n") == m.corpo
        @test join([c for (t, c) in m.segmentos if t === :variaveis], "\n") == m.variaveis
    end
end
