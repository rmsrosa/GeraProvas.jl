# =============================================================================
#  test_compilacao.jl -- o .tex gerado tem de VIRAR PDF
#
#  O resto da suíte confere o texto do `.tex`. Isto aqui compila de verdade e
#  olha o PDF: é o que pega um `\providecommand` no lugar errado, uma chave
#  desbalanceada ou um pacote faltando no preâmbulo.
#
#  Sem `latexmk` no PATH os testes se ignoram, para quem não tem TeX instalado
#  não ficar com a suíte vermelha. O CI instala um TeX mínimo num job à parte.
# =============================================================================

const _TEM_LATEX = Sys.which("latexmk") !== nothing || Sys.which("pdflatex") !== nothing
const _TEM_PDFTOTEXT = Sys.which("pdftotext") !== nothing

"Texto de uma página do PDF, ou `nothing` se não houver pdftotext."
function _texto_pagina(pdf, n)
    _TEM_PDFTOTEXT || return nothing
    return read(`pdftotext -f $n -l $n $pdf -`, String)
end

_paginas(pdf) = parse(Int, match(r"Pages:\s*(\d+)", read(`pdfinfo $pdf`, String)).captures[1])

if !_TEM_LATEX
    @info "test_compilacao: sem latexmk/pdflatex no PATH, pulando a compilação"
else
    @testset "o modelo de exemplo compila" begin
        mktempdir() do d
            cp(joinpath(@__DIR__, "..", "exemplos", "prova_exemplo.jlx"),
               joinpath(d, "p.jlx"))
            r = gera_provas(joinpath(d, "p.jlx");
                            alunos = [Aluno("Ana Souza", "2023001"), Aluno("")],
                            num_extras = 0, compilar = true)
            @test r.pdf !== nothing && isfile(r.pdf)
            @test r.pdf_gabarito !== nothing && isfile(r.pdf_gabarito)
        end
    end

    @testset "a prova de ED compila e pagina por prova" begin
        mktempdir() do d
            cp(joinpath(@__DIR__, "..", "exemplos", "ED_20262_prova2.jlx"),
               joinpath(d, "ed.jlx"))
            r = gera_provas(joinpath(d, "ed.jlx");
                            alunos = [Aluno("Ana", "1"), Aluno("Bruno", "2")],
                            num_extras = 0, compilar = true)
            @test r.pdf !== nothing && isfile(r.pdf)

            n = _paginas(r.pdf)
            @test n % 2 == 0              # duas provas de mesmo tamanho
            por_prova = n ÷ 2

            if _TEM_PDFTOTEXT
                # capa: paginação no rodapé, sem cabeçalho
                p1 = _texto_pagina(r.pdf, 1)
                @test occursin("1/$por_prova", p1)
                @test occursin("Segunda Prova de Equações Diferenciais", p1)
                @test !occursin("MAE127 Equações Diferenciais - Prova", p1)  # cabeçalho só da 2ª em diante

                # segunda página: cabeçalho e paginação
                p2 = _texto_pagina(r.pdf, 2)
                @test occursin("MAE127 Equações Diferenciais - Prova no. 2 ED", p2)
                @test occursin("Versão: 1001", p2)
                @test occursin("2/$por_prova", p2)

                # a prova seguinte recomeça em 1
                @test occursin("1/$por_prova", _texto_pagina(r.pdf, por_prova + 1))
            end
        end
    end

    @testset "sem \\author o subtítulo não fica com hífen solto" begin
        mktempdir() do d
            p = joinpath(d, "m.jlx")
            write(p, """
            %%PREAMBULO%%
            \\title{Prova}
            \\subtitle{Turma A}
            %%FIM%%
            \\maketitle
            \\questao x
            """)
            r = gera_provas(p; num_extras = 1, compilar = true)
            @test r.pdf !== nothing && isfile(r.pdf)
            if _TEM_PDFTOTEXT
                linhas = [strip(l) for l in split(_texto_pagina(r.pdf, 1), "\n") if !isempty(strip(l))]
                sub = linhas[findfirst(l -> occursin("Turma A", l), linhas)]
                @test sub == "Turma A"            # e não "Turma A -"
                @test !endswith(sub, "-")
            end
        end
    end

    @testset "respostas = true compila mesmo sem o modelo definir \\resposta" begin
        mktempdir() do d
            p = joinpath(d, "m.jlx")
            write(p, "%%VARIAVEIS%%\na = 7\n%%FIM%%\n\\questao Quanto é \$<<a>>\$?\n\\resposta{\$<<a>>\$}\n")
            for respostas in (false, true)
                r = gera_provas(p; num_extras = 1, respostas = respostas,
                                saida = "s$(respostas).tex", compilar = true)
                @test r.pdf !== nothing && isfile(r.pdf)
            end
        end
    end
end

if _TEM_LATEX && _TEM_PDFTOTEXT
    @testset "cada prova recomeça na questão 1" begin
        mktempdir() do d
            p = joinpath(d, "m.jlx")
            # o \arabic sai como texto puro, então o pdftotext consegue ler;
            # o número do \questao sai em modo matemático e não sai confiável
            write(p, """
            %%VARIAVEIS%%
            x = 1
            %%FIM%%
            \\questao [n=\\arabic{numquestao}] primeira
            \\questao [n=\\arabic{numquestao}] segunda
            """)
            r = gera_provas(p; alunos = [Aluno("Ana"), Aluno("Bruno")], compilar = true)
            @test r.pdf !== nothing
            for pagina in 1:_paginas(r.pdf)
                txt = _texto_pagina(r.pdf, pagina)
                @test occursin("[n=1]", txt)      # toda prova tem uma questão 1
                @test occursin("[n=2]", txt)
                @test !occursin("[n=3]", txt)     # e nenhuma continua a anterior
            end
        end
    end
end
