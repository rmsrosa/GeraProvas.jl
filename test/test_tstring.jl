@testset "t\"...\" — sinais e coeficientes" begin
    let a = 2, b = -4
        @test t"$(2 * a) x + $(a * b) x^2 - $b y" == "4 x - 8 x^2 + 4 y"
    end
    let a = -2, b = 3
        @test t"$(2 * a) x + $(a * b) x^2 - $b y" == "-4 x - 6 x^2 - 3 y"
    end

    # coeficiente 1 desaparece (mas o sinal fica)
    let a = 1, c = -1
        @test t"$a x + $c z" == "x - z"
        @test t"y - $a x^2" == "y - x^2"
        @test t"y - $c x^2" == "y + x^2"
    end

    # coeficiente 0 leva o fator embora
    let a = 0, b = 5
        @test t"$a x + $b y" == "5 y"
        @test t"$b y + $a x" == "5 y"
    end
    let a = 0, b = 0
        @test t"$a x + $b y" == "0"           # expressão inteira nula
        @test t"$a x = $b" == "0 = 0"         # o '=' reinicia a contagem
    end

    # sem fator, o coeficiente não some
    let a = 0
        @test t"$a" == "0"
    end

    # regressão: o "0" de fallback só vale quando NADA foi escrito antes
    let a = 0
        @test t"1 + $a x" == "1"
        @test t"\sin x + $a y" == "\\sin x"
    end

    # regressão: termo que desaparece não deixa espaço pendurado no fim
    let a = 0, b = 5
        @test t"$b y + $a x" == "5 y"
        @test t"$b y - $a x" == "5 y"
    end
end

@testset "t\"...\" — interpolação inline em {…}" begin
    let n = 3, a = 2, m = 2
        @test t"$n x^{$(n-1)}" == "3 x^{2}"
        @test t"$n x^{$(n-1)} + $a y^{$(m + 1)}" == "3 x^{2} + 2 y^{3}"
    end
    # expoente negativo entra cru, sem virar conector
    let k = -2
        @test t"x^{$k}" == "x^{-2}"
    end
    # índice e argumento de macro
    let i = 7
        @test t"a_{$i}" == "a_{7}"
        @test t"\frac{$i}{2}" == "\\frac{7}{2}"
    end
end

@testset "t\"...\" — delimitadores e reset" begin
    let a = -5, b = 1
        @test t"( \lambda + $a x )( x^2 + $(2b) x - \lambda )" ==
              "( \\lambda - 5 x )( x^2 + 2 x - \\lambda )"
    end
    let a = 3, c = -7
        @test t"$a x = $c" == "3 x = -7"
    end
    # cada ',' e '[' reinicia: o termo seguinte não ganha '+' solto
    let a = 2, b = -3
        @test t"($a, $b)" == "(2, -3)"
    end
end

@testset "t\"...\" — fator composto" begin
    let a = 3
        @test t"$a x y^m \frac{\mathrm{d} y}{\mathrm{d} x} = 0" ==
              "3 x y^m \\frac{\\mathrm{d} y}{\\mathrm{d} x} = 0"
    end
    # com coeficiente 0, TODO o fator composto desaparece
    let a = 0
        @test t"1 + $a x y^m \frac{\mathrm{d} y}{\mathrm{d} x}" == "1"
    end
end

@testset "t\"...\" — números" begin
    let p = 2.5, q = 3.0
        @test t"$p x + $q y" == "2{,}5 x + 3 y"
    end
    let r = 3//4, s = 4//2
        @test t"$r x" == "\\frac{3}{4} x"
        @test t"$s x" == "2 x"
    end
    # não-números passam direto
    let s = "\\alpha"
        @test t"$s x" == "\\alpha x"
    end
end

@testset "t\"...\" — sem interpolação e dólar literal" begin
    @test t"x^2 + 1" == "x^2 + 1"
    @test t"\$" == "\\\$"
end

@testset "_extract_factor" begin
    @test GeraProvas._extract_factor(" x )( y + ") == (" x", " )( y + ")
    @test GeraProvas._extract_factor(" x^{")        == (" x^", "{")
    @test GeraProvas._extract_factor(" x + 1")      == (" x", " + 1")
    @test GeraProvas._extract_factor(" = 0")        == ("", " = 0")
    @test GeraProvas._extract_factor(" x y^m \\frac{\\mathrm{d} y}{\\mathrm{d} x} = 0") ==
          (" x y^m \\frac{\\mathrm{d} y}{\\mathrm{d} x}", " = 0")
end

@testset "_split_conector" begin
    @test GeraProvas._split_conector(" x + ")  == (" x ", '+')
    @test GeraProvas._split_conector(" x - ")  == (" x ", '-')
    @test GeraProvas._split_conector(" x = ")  == (" x = ", '+')
    @test GeraProvas._split_conector("")       == ("", '+')
end

@testset "_parse_t" begin
    segs = GeraProvas._parse_t("a \$x b \$(y + 1) c")
    @test [s[1] for s in segs] == [:lit, :interp, :lit, :interp, :lit]
    @test [s[2] for s in segs] == ["a ", "x", " b ", "y + 1", " c"]
    # sempre começa e termina em :lit, mesmo com interpolação nas bordas
    segs2 = GeraProvas._parse_t("\$a")
    @test [s[1] for s in segs2] == [:lit, :interp, :lit]
    @test_throws ErrorException GeraProvas._parse_t("\$(a + 1")
end
