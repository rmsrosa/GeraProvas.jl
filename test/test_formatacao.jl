@testset "num / num_math" begin
    @test num(3) == "3"
    @test num(-3) == "-3"
    @test num(2.0) == "2"
    @test num(3.5) == "3,5"
    @test num(3.456) == "3,46"
    @test num(3.456; dig = 3) == "3,456"
    @test num("x") == "x"
    @test num_math(3.5) == "3{,}5"
    @test num_math(2.0) == "2"
end

@testset "escape_latex" begin
    @test escape_latex("Érica & Sá") == "Érica \\& Sá"
    @test escape_latex("a_b") == "a\\_b"
    @test escape_latex("100%") == "100\\%"
    @test escape_latex("R\$") == "R\\\$"
    @test escape_latex("{x}") == "\\{x\\}"
    @test escape_latex("a#b") == "a\\#b"
    @test escape_latex("x~y") == "x\\textasciitilde{}y"
    @test escape_latex("x^y") == "x\\textasciicircum{}y"
    # a barra invertida vira comando, não some
    @test escape_latex("a\\b") == "a\\textbackslash{}b"
end

@testset "num / num_math com racionais" begin
    @test num(3//4) == "3/4"
    @test num(-3//4) == "-3/4"
    @test num(4//2) == "2"             # racional inteiro não vira fração
    @test num_math(3//4) == "\\frac{3}{4}"
    @test num_math(-3//4) == "-\\frac{3}{4}"
    @test num_math(4//2) == "2"
end
