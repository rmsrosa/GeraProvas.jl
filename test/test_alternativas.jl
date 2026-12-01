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

    # multicols só aparece com colunas > 1
    @test !occursin("multicols", alternativas(1, 2; colunas = 1).latex)
    @test occursin("\\begin{multicols}{2}", alternativas(1, 2; colunas = 2).latex)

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
