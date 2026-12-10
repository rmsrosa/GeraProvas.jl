@testset "_conta_questoes" begin
    @test GeraProvas._conta_questoes("") == 0
    @test GeraProvas._conta_questoes("\\questao a \\questao b") == 2
    @test GeraProvas._conta_questoes("\\questao\n\\questao\n\\questao") == 3
    # não confunde com um comando de nome parecido
    @test GeraProvas._conta_questoes("\\questaozinha") == 0
    @test GeraProvas._conta_questoes("\\questaoX \\questao") == 1
    # uma chave logo depois ainda é o comando
    @test GeraProvas._conta_questoes("\\questao{} x") == 1
end

@testset "_def_tabela_pontuacao" begin
    t3 = GeraProvas._def_tabela_pontuacao(3)
    @test occursin("{|c|c|c|c|c|}", t3)            # rótulo + 3 questões + total
    @test occursin("Questão & Q1 & Q2 & Q3 & Total", t3)
    @test count("\\hspace{#1}", t3) == 12          # 3 linhas × (3 + 1) células
    @test occursin("[1][1.5cm]", t3)               # largura padrão, sobrescritível
    @test occursin("\\vspace{1cm}", t3)

    t1 = GeraProvas._def_tabela_pontuacao(1)
    @test occursin("{|c|c|c|}", t1)
    @test occursin("Questão & Q1 & Total", t1)

    # largura configurável
    @test occursin("[1][2cm]", GeraProvas._def_tabela_pontuacao(2; largura = "2cm"))

    # sem questão nenhuma o comando existe, mas não produz nada
    t0 = GeraProvas._def_tabela_pontuacao(0)
    @test occursin("\\providecommand{\\tabeladepontuacao}", t0)
    @test !occursin("tabular", t0)
end

@testset "comandos do pacote no preâmbulo" begin
    p = GeraProvas._preambulo("", "brazil"; n_questoes = 2)
    # os três vêm com \providecommand: o modelo pode definir os seus
    for cmd in ("\\providecommand{\\questao}", "\\providecommand{\\resposta}",
                "\\providecommand{\\tabeladepontuacao}")
        @test occursin(cmd, p)
    end
    @test occursin("\\@ifundefined{c@numquestao}", p)   # contador só se faltar
    @test occursin("\\usepackage{xcolor}", p)           # o \resposta padrão usa cor

    # vêm DEPOIS do preâmbulo do modelo, senão o \providecommand não veria o
    # que o modelo definiu
    p2 = GeraProvas._preambulo("\\usepackage{tasks}", "brazil"; n_questoes = 1)
    @test findfirst("usepackage{tasks}", p2).start <
          findfirst("providecommand{\\questao}", p2).start

    # respostas = false desliga depois de garantir que \resposta existe
    p3 = GeraProvas._preambulo("", "brazil"; respostas = false, n_questoes = 1)
    @test findfirst("providecommand{\\resposta}", p3).start <
          findfirst("renewcommand{\\resposta}[1]{}", p3).start
end

@testset "modelo sem definir nada usa os comandos do pacote" begin
    mktempdir() do d
        p = joinpath(d, "m.jlx")
        write(p, """
        %%VARIAVEIS%%
        a = 7
        %%FIM%%
        \\tabeladepontuacao
        \\questao Quanto é \$<<a>>\$?
        \\resposta{\$<<a>>\$}
        \\questao E de novo?
        \\resposta{\$<<a>>\$}
        """)
        r = gera_provas(p; num_extras = 1, compilar = false)
        tex = read(r.saida, String)
        # duas questões contadas => duas colunas Q mais o total
        @test occursin("Questão & Q1 & Q2 & Total", tex)
        @test occursin("{|c|c|c|c|}", tex)
        @test occursin("\\providecommand{\\questao}", tex)
        @test occursin("\\providecommand{\\resposta}", tex)

        # na via do professor o \resposta também está definido: antes disto o
        # documento quebrava com "Undefined control sequence"
        rp = gera_provas(p; num_extras = 1, respostas = true, compilar = false)
        @test occursin("\\providecommand{\\resposta}", read(rp.saida_respostas, String))
        @test !occursin("\\renewcommand{\\resposta}[1]{}", read(rp.saida_respostas, String))
    end
end

@testset "o modelo pode sobrescrever os comandos" begin
    mktempdir() do d
        p = joinpath(d, "m.jlx")
        write(p, """
        %%PREAMBULO%%
        \\newcounter{numquestao}
        \\newcommand{\\questao}{MINHA QUESTAO}
        %%FIM%%
        \\questao x
        """)
        tex = read(gera_provas(p; num_extras = 1, compilar = false).saida, String)
        @test occursin("\\newcommand{\\questao}{MINHA QUESTAO}", tex)
        # o do pacote continua presente, mas como providecommand não tem efeito
        @test occursin("\\providecommand{\\questao}", tex)
        @test findfirst("newcommand{\\questao}", tex).start <
              findfirst("providecommand{\\questao}", tex).start
    end
end

@testset "largura_pontuacao chega do %%CONFIG%% e da keyword" begin
    mktempdir() do d
        p = joinpath(d, "m.jlx")
        write(p, """
        %%CONFIG%%
        largura_pontuacao = "2.5cm"
        compilar = false
        %%FIM%%
        \\questao x
        """)
        @test occursin("[1][2.5cm]", read(gera_provas(p; num_extras = 1).saida, String))
        @test occursin("[1][3cm]",
                       read(gera_provas(p; num_extras = 1,
                                        largura_pontuacao = "3cm").saida, String))
    end
end

@testset "_subtitulo_do_modelo e _data_do_modelo" begin
    sub = GeraProvas._subtitulo_do_modelo
    dat = GeraProvas._data_do_modelo
    @test sub("\\subtitle[MAE127]{MAE 127 - 2026/2}") == "MAE127"
    @test sub("\\subtitle{MAE 127}") == "MAE 127"
    @test sub("\\title[P2]{Segunda}") == ""        # \title não é \subtitle
    @test dat("\\date{29/set/2026}") == "29/set/2026"
    # sem \date o modelo vale \today, que é o que o cabeçalho da prova imprime
    @test dat("\\title{X}") == "\\today"
    @test dat("\\date{\\today}") == "\\today"
end

@testset "_titulo_do_modelo" begin
    f = GeraProvas._titulo_do_modelo
    @test f("\\title[P2]{Segunda Prova}") == "P2"          # o curto tem prioridade
    @test f("\\title{Segunda Prova}") == "Segunda Prova"   # sem curto, o longo
    @test f("\\title  [ P2 ]{x}") == "P2"                  # tolera espaços
    @test f("") == ""
    @test f("\\author{Fulano}") == ""
    # chaves aninhadas no título longo
    @test f("\\title{Prova \\textbf{de} ED}") == "Prova \\textbf{de} ED"
end

@testset "abertura programática" begin
    mktempdir() do d
        p = joinpath(d, "m.jlx")
        write(p, """
        %%PREAMBULO%%
        \\title[P2]{Segunda Prova de ED}
        \\subtitle[MAE127]{MAE 127 - 2026/2}
        \\author{Prof. Fulano}
        \\date{29/set/2026}
        \\note{Boa sorte!}
        %%FIM%%
        \\maketitle
        \\questao x
        """)
        r = gera_provas(p; alunos = [Aluno("Ana", "123")], compilar = false)
        tex = read(r.saida, String)

        # os dados do aluno chegam ao LaTeX por \setaluno, um por prova
        @test occursin("\\setaluno{Ana}{123}{1001}", tex)
        @test count("\\setaluno{", split(tex, "\\begin{document}")[2]) == 1

        # \title redefinido para aceitar [curto]; \subtitle criado; \note criado
        @test occursin("\\renewcommand{\\title}[2][]", tex)
        @test occursin("\\newcommand{\\subtitle}[2][]", tex)
        @test occursin("\\newcommand{\\note}[1]", tex)
        # \author e \date NÃO são redefinidos: o \maketitle lê \@author e \@date
        @test !occursin("\\renewcommand{\\author}", tex)
        @test !occursin("\\renewcommand{\\date}", tex)
        @test occursin("\\@author", tex) && occursin("\\@date", tex)

        # o bloco vem ANTES do preâmbulo do modelo, senão \title[...] quebraria
        @test findfirst("renewcommand{\\title}", tex).start <
              findfirst("\\title[P2]", tex).start

        # cabeçalho automático: a capa sem, as demais com
        @test occursin("\\thispagestyle{gpcapa}", tex)   # capa: sem cabeçalho, com rodapé
        @test occursin("\\fancyhead[L]", tex) && occursin("\\fancyhead[R]", tex)
        @test occursin("\\usepackage{fancyhdr}", tex)

        # o título do gabarito traz a mesma identificação do cabeçalho da
        # prova: subtítulo curto, título curto e a data
        gabtex = read(r.saida_gabarito, String)
        @test occursin("Gabarito --- MAE127 - P2", gabtex)
        @test occursin("\\noindent 29/set/2026", gabtex)
    end
end

@testset "título do gabarito: config vence a dedução" begin
    mktempdir() do d
        p = joinpath(d, "m.jlx")
        write(p, "%%PREAMBULO%%\n\\title[Curto]{Longo}\n%%FIM%%\ncorpo\n")
        # sem titulo no CONFIG nem na keyword: deduz do \title[...]
        @test occursin("Gabarito --- Curto",
                       read(gera_provas(p; num_extras = 1, compilar = false).saida_gabarito, String))
        # keyword explícita vence
        @test occursin("Gabarito --- Outro",
                       read(gera_provas(p; num_extras = 1, compilar = false,
                                        titulo = "Outro").saida_gabarito, String))
        # sem \title nenhum, cai no padrão
        p2 = joinpath(d, "n.jlx"); write(p2, "corpo\n")
        @test occursin("Gabarito --- Prova",
                       read(gera_provas(p2; num_extras = 1, compilar = false).saida_gabarito, String))
    end
end

@testset "modelo antigo, sem \\maketitle, segue funcionando" begin
    mktempdir() do d
        p = joinpath(d, "m.jlx")
        write(p, "%%VARIAVEIS%%\nx = 1\n%%FIM%%\nNome: <<nome>>\ncorpo <<x>>\n")
        tex = read(gera_provas(p; alunos = [Aluno("Ana")], compilar = false).saida, String)
        @test occursin("Nome: Ana", tex)
        # sem \maketitle, \pagestyle continua empty: nada de cabeçalho surpresa
        @test occursin("\\pagestyle{empty}", tex)
        @test !occursin("\\pagestyle{fancy}\n", tex)
    end
end

@testset "subtítulo sem hífen solto quando falta o autor" begin
    # No article, \@author e \@title NÃO são vazios por padrão: valem uma
    # mensagem de erro. Com \providecommand eles continuariam assim, a
    # comparação com vazio falharia e o subtítulo sairia com um "-" no fim.
    p = GeraProvas._preambulo("", "brazil")
    @test occursin("\\gdef\\@author{}", p)
    @test occursin("\\gdef\\@title{}", p)
    @test !occursin("\\providecommand{\\@author}", p)
    @test !occursin("\\providecommand{\\@title}", p)
    # a data continua valendo \today quando o modelo não a informa
    @test occursin("\\providecommand{\\@date}{\\today}", p)
end

@testset "espaço antes do recado" begin
    @test occursin("\\bigskip\\noindent \\gpnote", GeraProvas._preambulo("", "brazil"))
end

@testset "paginação por prova" begin
    p = GeraProvas._preambulo("", "brazil")
    @test occursin("\\usepackage{refcount}", p)      # aritmética com \pageref
    @test occursin("\\newcounter{gpprova}", p)
    @test occursin("\\fancypagestyle{gpcapa}", p)
    @test occursin("\\fancyfoot[C]{\\gppaginacao}", p)   # capa: centrado embaixo
    @test occursin("\\gppaginacao}", p)
    # a paginação fica numa LINHA PRÓPRIA acima do cabeçalho, na margem,
    # e não grudada no texto do cabeçalho
    @test occursin("\\fancyhead[R]{\\gppaginacao\\\\", p)
    @test !occursin("Versão: \\gpversao\\fi\\ - \\gppaginacao", p)
    @test occursin("\\setlength{\\headheight}{28pt}", p)   # duas linhas cabem
    # a contagem é POR PROVA: o contador avança e a primeira página é marcada
    @test occursin("\\stepcounter{gpprova}", p)
    @test occursin("\\label{gpini\\arabic{gpprova}}", p)

    mktempdir() do d
        q = joinpath(d, "m.jlx")
        write(q, "%%PREAMBULO%%\n\\title{T}\n%%FIM%%\n\\maketitle\ncorpo\n")
        corpo = split(read(gera_provas(q; num_extras = 3, compilar = false).saida, String),
                      "\\begin{document}")[2]
        # uma marca de fim por prova, para o N de "k/N" sair da diferença
        @test count("\\gpfimprova", corpo) == 3
        @test count("\\maketitle", corpo) == 3
    end
end

@testset "a numeração das questões recomeça a cada prova" begin
    # O reset mora no \setaluno, que o gerador emite antes do corpo de cada
    # prova. Assim vale mesmo para modelo que não usa \maketitle, e o modelo
    # não precisa lembrar de um \setcounter.
    p = GeraProvas._preambulo("", "brazil")
    @test occursin("\\setcounter{numquestao}{0}", p)
    i = findfirst("\\newcommand{\\setaluno}", p)
    @test i !== nothing
    @test findfirst("\\setcounter{numquestao}{0}", p).start > i.start

    mktempdir() do d
        q = joinpath(d, "m.jlx")
        write(q, "%%VARIAVEIS%%\nx = 1\n%%FIM%%\n\\questao a\n\\questao b\n")
        corpo = split(read(gera_provas(q; num_extras = 2, compilar = false).saida, String),
                      "\\begin{document}")[2]
        # um \setaluno por prova, cada um zerando a contagem
        @test count("\\setaluno{", corpo) == 2
    end
end

@testset "identificação da prova no gabarito" begin
    mktempdir() do d
        cabeca(txt; kw...) = begin
            p = joinpath(d, "g$(hash(txt)).jlx")
            write(p, txt)
            g = read(gera_provas(p; num_extras = 1, compilar = false, kw...).saida_gabarito,
                     String)
            m = match(r"\\section\*\{Gabarito --- (.*?)\}\n(?:\\noindent (.*?)\\par)?", g)
            (m.captures[1], m.captures[2])
        end

        # subtítulo e título, na ordem do cabeçalho da prova, e a data
        @test cabeca("%%PREAMBULO%%\n\\title[T]{Longo}\n\\subtitle[S]{Sub longo}\n" *
                     "\\date{1/jan/2027}\n%%FIM%%\ncorpo\n") == ("S - T", "1/jan/2027")
        # só um dos dois: sem hífen solto
        @test cabeca("%%PREAMBULO%%\n\\title[T]{Longo}\n%%FIM%%\ncorpo\n")[1] == "T"
        @test cabeca("%%PREAMBULO%%\n\\subtitle[S]{Sub}\n%%FIM%%\ncorpo\n")[1] == "S"
        # sem nada, o padrão
        @test cabeca("corpo\n")[1] == "Prova"
        # sem \date, \today -- o mesmo padrão do cabeçalho da prova
        @test cabeca("%%PREAMBULO%%\n\\title[T]{L}\n%%FIM%%\ncorpo\n")[2] == "\\today"
        # sem curto, o longo
        @test cabeca("%%PREAMBULO%%\n\\title{Longo}\n\\subtitle{Sub}\n%%FIM%%\ncorpo\n")[1] ==
              "Sub - Longo"

        # `titulo` explícito vence a dedução, mas a data continua
        @test cabeca("%%PREAMBULO%%\n\\title[T]{L}\n\\subtitle[S]{X}\n\\date{2/fev}\n" *
                     "%%FIM%%\ncorpo\n"; titulo = "Outro") == ("Outro", "2/fev")
        # e, sendo texto comum, entra escapado
        @test cabeca("corpo\n"; titulo = "Cálculo I & II")[1] == "Cálculo I \\& II"

        # o que vem do modelo é LaTeX e entra como está, como no cabeçalho
        @test cabeca("%%PREAMBULO%%\n\\title[\\textbf{P2}]{L}\n%%FIM%%\ncorpo\n")[1] ==
              "\\textbf{P2}"

        # Estes comandos valem onde quer que apareçam antes do \maketitle, e
        # não só num bloco %%PREAMBULO%%: escrevê-los no corpo é comum, e o
        # cabeçalho da prova os lê de lá do mesmo jeito.
        @test cabeca("\\title[T]{Longo}\n\\subtitle[S]{Sub}\n\\date{3/mar/2028}\n\n" *
                     "\\maketitle\ncorpo\n") == ("S - T", "3/mar/2028")
        # com os dois, o preâmbulo manda
        @test cabeca("%%PREAMBULO%%\n\\title[Pre]{L}\n%%FIM%%\n" *
                     "\\title[Corpo]{L}\ncorpo\n")[1] == "Pre"
        # e o que vem do corpo chega renderizado: <<...>> não vaza para o gabarito
        @test cabeca("%%VARIAVEIS%%\nn = 7\n%%FIM%%\n" *
                     "\\title[Prova <<n>>]{L}\ncorpo\n")[1] == "Prova 7"
    end
end
