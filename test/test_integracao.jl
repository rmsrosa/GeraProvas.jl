const MODELO_TESTE = """
%%CONFIG%%
titulo     = "Prova de Teste"
num_extras = 3
compilar   = false
%%FIM%%
%%PREAMBULO%%
\\newcommand{\\resposta}[1]{RESP: #1}
%%FIM%%
%%VARIAVEIS%%
a = rand(2:9)
b = rand(2:9)
mc = alternativas(a + b, a + b + 1, a * b)
push!(gabarito, "Q1" => a + b)
push!(gabarito, "Q2" => mc.letra)
%%FIM%%
Nome: <<nome>> / Matrícula: <<matricula>> / Versão: <<versao>>
Quanto é \$<<a>> + <<b>>\$?
<<mc.latex>>
\\resposta{\$<<a + b>>\$}
"""

escreve_modelo(d, nome = "p.jlx") = (p = joinpath(d, nome); write(p, MODELO_TESTE); p)

@testset "gera_provas — ponta a ponta" begin
    mktempdir() do d
        r = gera_provas(escreve_modelo(d))
        @test isfile(r.saida) && isfile(r.saida_gabarito)
        @test basename(r.saida) == "p_questoes.tex"
        @test basename(r.saida_gabarito) == "p_gabarito.tex"
        @test r.pdf === nothing            # compilar = false no %%CONFIG%%
        @test length(r.alunos) == 3

        tex = read(r.saida, String)
        @test count("\\newpage", tex) == 2          # 3 provas => 2 quebras
        @test occursin("\\begin{document}", tex) && occursin("\\end{document}", tex)
        @test occursin("Versão: 1001", tex) && occursin("Versão: 1003", tex)
        @test occursin("\\resposta{", tex)
        @test occursin("\\newcommand{\\resposta}", tex)          # preâmbulo do modelo entrou

        gabtex = read(r.saida_gabarito, String)
        @test occursin("Gabarito --- Prova de Teste", gabtex)
        @test occursin("Versão 1001", gabtex)
        @test all(k -> occursin(k, gabtex), ("\\textbf{Q1:}", "\\textbf{Q2:}"))
    end
end

@testset "keywords têm prioridade sobre %%CONFIG%%" begin
    mktempdir() do d
        r = gera_provas(escreve_modelo(d); num_extras = 5, titulo = "Outro")
        @test length(r.alunos) == 5
        @test occursin("Gabarito --- Outro", read(r.saida_gabarito, String))
    end
end

@testset "respostas: as duas vias quando o modelo tem resolução" begin
    mktempdir() do d
        p = escreve_modelo(d)          # o MODELO_TESTE tem \resposta{...} preenchido
        auto = gera_provas(p)          # padrão :auto

        # as duas vias saem, em arquivos diferentes: uma não apaga a outra
        @test basename(auto.saida) == "p_questoes.tex"
        @test basename(auto.saida_respostas) == "p_respostas.tex"
        @test isfile(auto.saida) && isfile(auto.saida_respostas)

        # a via do aluno apaga as resoluções; a do professor as mantém
        @test occursin("renewcommand{\\resposta}[1]{}", read(auto.saida, String))
        @test !occursin("renewcommand{\\resposta}[1]{}", read(auto.saida_respostas, String))

        # o corpo é idêntico: muda só o preâmbulo, então as duas não divergem
        corpo(f) = split(read(f, String), "\\begin{document}")[2]
        @test corpo(auto.saida_respostas) == corpo(auto.saida)

        # respostas = false gera só a via do aluno
        sem = gera_provas(p; respostas = false, saida = "so_q.tex")
        @test sem.saida_respostas === nothing
        @test sem.pdf_respostas === nothing
        @test !isfile(joinpath(d, "so_q_respostas.tex"))

        # respostas = true força a via do professor
        @test gera_provas(p; respostas = true).saida_respostas !== nothing

        # o gabarito não depende disso
        @test read(auto.saida_gabarito, String) == read(sem.saida_gabarito, String)

        # `saida` nomeia a via do aluno; `saida_respostas`, a do professor
        r = gera_provas(p; saida = "x.tex", saida_respostas = "y.tex")
        @test basename(r.saida) == "x.tex"
        @test basename(r.saida_respostas) == "y.tex"

        # valor inválido é erro, não silêncio
        @test_throws GeraProvas.ErroModelo gera_provas(p; respostas = :talvez)
    end
end

@testset "respostas: sem resolução preenchida, só a via do aluno" begin
    mktempdir() do d
        p = joinpath(d, "v.jlx")
        write(p, """
              %%CONFIG%%
              num_extras = 1
              compilar = false
              %%FIM%%
              \\questao Quanto é 2?
              \\resposta{}
              """)
        # \resposta{} vazio não conta: não há via do professor que valha a pena
        r = gera_provas(p)
        @test r.saida_respostas === nothing
        @test !isfile(joinpath(d, "v_respostas.tex"))

        # mas o pedido explícito continua valendo
        @test gera_provas(p; respostas = true).saida_respostas !== nothing
    end
end

@testset "reprodutibilidade e independência entre alunos" begin
    mktempdir() do d
        p = escreve_modelo(d)
        g(; kw...) = [g for (_, _, g) in gera_provas(p; compilar = false, kw...).gabaritos]

        # mesma seed => mesmas provas
        @test g(num_extras = 4) == g(num_extras = 4)
        # seed diferente => provas diferentes
        @test g(num_extras = 4) != g(num_extras = 4, seed = 999)

        # :por_aluno — acrescentar alunos no fim não muda os anteriores
        @test g(num_extras = 4) == g(num_extras = 8)[1:4]

        # :por_aluno — inserir um aluno no MEIO não muda os de índice anterior
        as4 = [Aluno("A"), Aluno("B"), Aluno("C"), Aluno("D")]
        as5 = [Aluno("A"), Aluno("B"), Aluno("X"), Aluno("C"), Aluno("D")]
        @test g(alunos = as4)[1:2] == g(alunos = as5)[1:2]

        # :sequencial reproduz o comportamento antigo (um stream só) e também é
        # reprodutível, mas aí tudo depende da posição na lista
        @test g(num_extras = 4, modo_seed = :sequencial) ==
              g(num_extras = 4, modo_seed = :sequencial)
        @test g(num_extras = 4, modo_seed = :sequencial) != g(num_extras = 4)
    end
end

@testset "alunos: arquivo, vetor de nomes, tuplas, Aluno" begin
    mktempdir() do d
        p = escreve_modelo(d)
        # num_extras = 0 anula os 3 extras que vêm do %%CONFIG%% do modelo
        gp(; kw...) = gera_provas(p; num_extras = 0, kw...)
        lista = joinpath(d, "alunos.csv")
        write(lista, "Ana; 1\nBruno; 2\n")

        @test [a.nome for a in gp(alunos = lista).alunos] == ["Ana", "Bruno"]
        @test [a.nome for a in gp(alunos = ["X", "Y"]).alunos] == ["X", "Y"]
        @test gp(alunos = [("X", "9")]).alunos == [Aluno("X", "9")]
        @test gp(alunos = [Aluno("X", "9")]).alunos == [Aluno("X", "9")]
        # arquivo + extras: os extras vão para o fim
        as = gera_provas(p; alunos = lista, num_extras = 2).alunos
        @test length(as) == 4 && as[3] == Aluno("", "")

        # compat: a assinatura antiga ainda funciona
        @test gera_provas(modelo_path = p, alunos_path = lista, num_extras = 0).alunos ==
              [Aluno("Ana", "1"), Aluno("Bruno", "2")]
    end
end

@testset "erros do modelo apontam o aluno" begin
    mktempdir() do d
        p = joinpath(d, "ruim.jlx")
        write(p, "%%VARIAVEIS%%\nx = 1\n%%FIM%%\n<<y + 1>>\n")
        err = try gera_provas(p; num_extras = 1); nothing catch e; e end
        @test err isa GeraProvas.ErroModelo
        @test occursin("<<y + 1>>", err.msg)

        p2 = joinpath(d, "ruim2.jlx")
        write(p2, "%%VARIAVEIS%%\nerror(\"boom\")\n%%FIM%%\ncorpo\n")
        err2 = try gera_provas(p2; alunos = ["Zé"]); nothing catch e; e end
        @test err2 isa GeraProvas.ErroModelo
        @test occursin("Zé", err2.msg) && occursin("%%VARIAVEIS%%", err2.msg)

        # sem alunos nem extras
        p3 = escreve_modelo(d, "vazio.jlx")
        @test_throws GeraProvas.ErroModelo gera_provas(p3; num_extras = 0)

        # corpo vazio (esqueceu o %%FIM%%)
        p4 = joinpath(d, "semfim.jlx")
        write(p4, "%%VARIAVEIS%%\na = 1\n")
        @test_throws GeraProvas.ErroModelo gera_provas(p4; num_extras = 1)
    end
end

@testset "nomes com caracteres especiais do LaTeX" begin
    mktempdir() do d
        p = joinpath(d, "n.jlx")
        write(p, "%%VARIAVEIS%%\nx = 1\n%%FIM%%\nNome: <<nome>> / Cru: <<nome_bruto>>\n")

        r = gera_provas(p; alunos = [Aluno("Érica Gonçalves & Sá", "a_1")], compilar = false)
        tex = read(r.saida, String)
        @test occursin("Nome: Érica Gonçalves \\& Sá", tex)   # escapado: não quebra o PDF
        @test occursin("Cru: Érica Gonçalves & Sá", tex)      # o original continua acessível
        # o gabarito escapa o rótulo do aluno (lido aqui, antes das outras chamadas
        # sobrescreverem o arquivo)
        @test occursin("Érica Gonçalves \\& Sá", read(r.saida_gabarito, String))

        # escapar_nomes = false devolve o comportamento antigo
        r2 = gera_provas(p; alunos = [Aluno("A & B")], saida = "cru.tex", compilar = false)
        r3 = gera_provas(p; alunos = [Aluno("A & B")], saida = "cru2.tex",
                         escapar_nomes = false, compilar = false)
        @test occursin("Nome: A \\& B", read(r2.saida, String))
        @test occursin("Nome: A & B", read(r3.saida, String))
    end
end

@testset "linha()" begin
    @test linha("Ana") == "Ana"
    @test linha("") == "\\underline{\\hspace{8cm}}"
    @test linha("", "3cm") == "\\underline{\\hspace{3cm}}"
    mktempdir() do d
        p = joinpath(d, "l.jlx")
        write(p, "%%VARIAVEIS%%\nx = 1\n%%FIM%%\nNome: <<linha(nome, \"9cm\")>>\n")
        tex = read(gera_provas(p; alunos = [Aluno("Ana"), Aluno("")], compilar = false).saida, String)
        @test occursin("Nome: Ana", tex)
        @test occursin("Nome: \\underline{\\hspace{9cm}}", tex)
    end
end

@testset "comentário % GABARITO não vaza para o corpo" begin
    mktempdir() do d
        p = joinpath(d, "c.jlx")
        write(p, "%%VARIAVEIS%%\npush!(gabarito, \"Q1\" => \"linha1\\nlinha2\")\n%%FIM%%\ncorpo\n")
        tex = read(gera_provas(p; num_extras = 1, compilar = false).saida, String)
        # a resposta multilinha foi achatada: o comentário ocupa UMA linha
        @test occursin("% GABARITO: versão 1001  -> Q1: linha1 linha2", tex)
        @test !occursin("\nlinha2", tex)
    end
end

@testset "lista de alunos relativa ao modelo" begin
    mktempdir() do d
        sub = joinpath(d, "provas"); mkpath(sub)
        p = joinpath(sub, "p.jlx")
        write(p, """
        %%CONFIG%%
        alunos = "alunos.csv"
        num_extras = 0
        compilar = false
        %%FIM%%
        <<nome>>
        """)
        write(joinpath(sub, "alunos.csv"), "Ana; 1\nBruno; 2\n")

        # chamando de OUTRO diretório: o alunos.csv mora ao lado do modelo
        outro = joinpath(d, "longe"); mkpath(outro)
        cd(outro) do
            r = gera_provas(p)
            @test [a.nome for a in r.alunos] == ["Ana", "Bruno"]
        end

        # e de dentro da própria pasta também, claro
        cd(sub) do
            @test length(gera_provas("p.jlx").alunos) == 2
        end

        # o diretório atual tem prioridade quando o arquivo existe nos dois
        write(joinpath(outro, "alunos.csv"), "Zé; 9\n")
        cd(outro) do
            @test [a.nome for a in gera_provas(p).alunos] == ["Zé"]
        end

        # e some de verdade: o erro nomeia os dois lugares
        rm(joinpath(sub, "alunos.csv")); rm(joinpath(outro, "alunos.csv"))
        err = cd(outro) do
            try gera_provas(p); nothing catch e; e end
        end
        @test err isa GeraProvas.ErroModelo
        @test occursin("procurei em", err.msg)
        @test occursin(sub, err.msg)
    end
end

@testset "execução na ordem do documento" begin
    mktempdir() do d
        # o mesmo nome reusado em duas questões: cada <<a>> vê o valor vigente
        p = joinpath(d, "reuso.jlx")
        write(p, """
        %%VARIAVEIS%%
        a = 1
        %%FIM%%
        Questão 1: <<a>>
        %%VARIAVEIS%%
        a = 2
        %%FIM%%
        Questão 2: <<a>>
        """)
        tex = read(gera_provas(p; num_extras = 1, compilar = false).saida, String)
        @test occursin("Questão 1: 1", tex)
        @test occursin("Questão 2: 2", tex)
        @test !occursin("Questão 1: 2", tex)

        # referência para frente passa a falhar — é o comportamento desejado
        pf = joinpath(d, "frente.jlx")
        write(pf, """
        Questão 1: <<b>>
        %%VARIAVEIS%%
        b = 7
        %%FIM%%
        """)
        err = try gera_provas(pf; num_extras = 1, compilar = false); nothing catch e; e end
        @test err isa GeraProvas.ErroModelo
        @test occursin("<<b>>", err.msg)
        @test occursin("b", err.msg)

        # um bloco pode usar o que o anterior definiu
        pc = joinpath(d, "acumula.jlx")
        write(pc, """
        %%VARIAVEIS%%
        x = 10
        %%FIM%%
        A: <<x>>
        %%VARIAVEIS%%
        y = x + 5
        %%FIM%%
        B: <<y>>
        """)
        tex2 = read(gera_provas(pc; num_extras = 1, compilar = false).saida, String)
        @test occursin("A: 10", tex2)
        @test occursin("B: 15", tex2)
    end
end

@testset "gabarito acumula blocos distintos" begin
    mktempdir() do d
        p = joinpath(d, "gab.jlx")
        write(p, """
        %%VARIAVEIS%%
        push!(gabarito, "Q1" => "primeira")
        %%FIM%%
        Q1 aqui
        %%VARIAVEIS%%
        push!(gabarito, "Q2" => "segunda")
        %%FIM%%
        Q2 aqui
        """)
        r = gera_provas(p; num_extras = 1, compilar = false)
        (_, _, gab) = r.gabaritos[1]
        @test gab == Pair{String,Any}["Q1" => "primeira", "Q2" => "segunda"]
        # e o gabarito sai no .tex com as duas entradas
        gabtex = read(r.saida_gabarito, String)
        # o rótulo da questão sai em negrito, inclusive os dois pontos
        @test occursin("\\textbf{Q1:} primeira", gabtex)
        @test occursin("\\textbf{Q2:} segunda", gabtex)
    end
end

@testset "bloco único continua equivalente" begin
    mktempdir() do d
        # mesmo conteúdo, um com tudo num bloco só e outro partido em dois:
        # com as definições ACIMA dos usos, o resultado tem de ser o mesmo
        junto = joinpath(d, "junto.jlx")
        write(junto, """
        %%VARIAVEIS%%
        a = 3
        b = 4
        %%FIM%%
        A: <<a>>
        B: <<b>>
        """)
        partido = joinpath(d, "partido.jlx")
        write(partido, """
        %%VARIAVEIS%%
        a = 3
        %%FIM%%
        A: <<a>>
        %%VARIAVEIS%%
        b = 4
        %%FIM%%
        B: <<b>>
        """)
        corpo(f) = split(read(f, String), "\\begin{document}")[2]
        @test corpo(gera_provas(junto; num_extras = 1, compilar = false).saida) ==
              corpo(gera_provas(partido; num_extras = 1, compilar = false).saida)
    end
end
