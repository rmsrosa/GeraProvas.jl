using Random

@testset "alternativas" begin
    mc = alternativas(10, 11, 9, 21; rng = MersenneTwister(1))
    @test occursin("\\begin{enumerate}[label=(\\alph*)", mc.latex)
    @test count("\\item", mc.latex) == 4
    @test mc.letra in ("a", "b", "c", "d")
    @test mc.indice == findfirst(==(mc.letra), ["a", "b", "c", "d"])
    # a correta está de fato na posição anunciada
    itens = [strip(l) for l in split(mc.latex, "\n") if startswith(strip(l), "\\item")]
    @test itens[mc.indice] == "\\item \$10\$"

    # duplicatas são removidas
    mc2 = alternativas(5, 5, 6; rng = MersenneTwister(1))
    @test count("\\item", mc2.latex) == 2

    # sem embaralhar, a correta é sempre a (a)
    mc3 = alternativas(1, 2, 3; embaralhar = false)
    @test mc3.letra == "a"
    @test mc3.indice == 1

    # uma coluna é a lista vertical de sempre
    @test occursin("\\begin{enumerate}", alternativas(1, 2; colunas = 1).latex)
    @test !occursin("multicols", alternativas(1, 2; colunas = 1).latex)
    @test !occursin("tabular", alternativas(1, 2; colunas = 1).latex)
    # multicols agora só sob pedido explícito
    @test occursin("\\begin{multicols}{2}",
                   alternativas(1, 2; colunas = 2, ordenacao = :vertical).latex)
    @test !occursin("multicols", alternativas(1, 2; colunas = 2).latex)

    # reprodutibilidade: mesmo rng, mesmo resultado
    @test alternativas(1, 2, 3, 4; rng = MersenneTwister(42)).latex ==
          alternativas(1, 2, 3, 4; rng = MersenneTwister(42)).latex

    # strings passam direto (LaTeX livre); números viram modo matemático
    mcs = alternativas("\$x^2\$", "\$x^3\$"; embaralhar = false)
    @test occursin("\\item \$x^2\$", mcs.latex)
    @test occursin("\\item \$10\$", alternativas(10, 11; embaralhar = false).latex)
    @test occursin("\\item \$3{,}5\$", alternativas(3.5, 11; embaralhar = false).latex)

    @test_throws ErrorException alternativas(1:30...)
end

@testset "alternativas_fixas" begin
    opc = ["nenhuma", "uma", "duas"]
    f = alternativas_fixas(opc, "duas")
    @test f.letra == "c"
    @test f.indice == 3
    # a ordem é sempre a mesma
    @test alternativas_fixas(opc, "uma").latex == alternativas_fixas(opc, "duas").latex
    @test_throws ErrorException alternativas_fixas(opc, "três")
end

@testset "alternativas — grade com ordenacao = :horizontal" begin
    # (a) (b) (c) na primeira linha, (d) (e) (f) na segunda
    g = alternativas_fixas([5, 6, 7, 8, 9, 10], 7; colunas = 3).latex
    corpo = split(g, r"\\begin\{tabular\}\{[^\n]*\n")[end]
    linhas = [strip(l) for l in split(replace(corpo, r"\\end\{tabular\}.*"s => ""), "\\tabularnewline[3pt]")]
    @test strip(linhas[1]) ==
          "\\raggedright (a) \$5\$ & \\raggedright (b) \$6\$ & \\raggedright (c) \$7\$"
    @test strip(linhas[2]) ==
          "\\raggedright (d) \$8\$ & \\raggedright (e) \$9\$ & \\raggedright (f) \$10\$"

    # a última linha fica incompleta em vez de reequilibrar as colunas
    g5 = alternativas_fixas([1, 2, 3, 4, 5], 3; colunas = 3).latex
    @test occursin("(a) \$1\$ & \\raggedright (b) \$2\$ & \\raggedright (c) \$3\$", g5)
    @test occursin("(d) \$4\$ & \\raggedright (e) \$5\$", g5)
    @test !occursin("(f)", g5)

    # as colunas somam \linewidth, com 1em de respiro entre vizinhas
    @test occursin("\\dimexpr(\\linewidth-2em)/3\\relax", g)
    @test count("p{", g) == 3
    @test count("@{\\hspace{1em}}", g) == 2
    @test occursin("\\dimexpr(\\linewidth-1em)/2\\relax",
                   alternativas_fixas([1, 2], 1; colunas = 2).latex)

    # abre parágrafo próprio: sem o \par a grade entra no meio do texto da
    # questão e transborda a margem direita
    @test startswith(g, "\\par\\smallskip\\noindent\\begin{tabular}")
    @test occursin("\\end{tabular}\\par\\smallskip", g)

    # a letra do gabarito continua acompanhando a posição na grade
    @test alternativas_fixas([5, 6, 7, 8, 9, 10], 9; colunas = 3).letra == "e"
    @test alternativas_fixas([5, 6, 7, 8, 9, 10], 9; colunas = 3).indice == 5
    # e o embaralhamento não muda de regra por causa da disposição
    let mc = alternativas(10, 20, 30; embaralhar = false, colunas = 3)
        @test mc.letra == "a"
        @test occursin("(a) \$10\$ & \\raggedright (b) \$20\$ & \\raggedright (c) \$30\$", mc.latex)
    end

    # disposição inválida é erro, não silêncio
    @test_throws ErrorException alternativas_fixas([1, 2], 1; colunas = 2, ordenacao = :diagonal)
    @test_throws ErrorException alternativas_fixas([1, 2], 1; colunas = 0)
end

@testset "alternativas — alinhamento à esquerda" begin
    # Coluna estreita e justificada estica os espaços e a linha fica com cara
    # de centrada. As duas ordenações saem alinhadas à esquerda.
    g = alternativas_fixas([1, 2, 3, 4], 1; colunas = 2).latex
    @test count("\\raggedright", g) == 4           # uma por célula
    # o fim de linha do tabular tem que ser \tabularnewline: o \raggedright
    # redefine o \\ e a linha quebraria
    @test occursin("\\tabularnewline[3pt]", g)
    @test !occursin("\\\\[3pt]", g)

    c = alternativas_fixas([1, 2, 3, 4], 1; colunas = 2, ordenacao = :vertical).latex
    @test occursin("\\begin{multicols}{2}\n\\raggedright", c)
    # e uma alternativa de várias linhas não é partida na virada de coluna
    @test occursin("\\interlinepenalty=10000", c)
end
