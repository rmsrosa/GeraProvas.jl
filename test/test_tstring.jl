@testset "t\"...\" — sinais e coeficientes" begin
    let a = 2, b = -4
        @test t"<<2 * a>> x + <<a * b>> x^2 - <<b>> y" == "4 x - 8 x^2 + 4 y"
    end
    let a = -2, b = 3
        @test t"<<2 * a>> x + <<a * b>> x^2 - <<b>> y" == "-4 x - 6 x^2 - 3 y"
    end

    # coeficiente 1 desaparece (mas o sinal fica)
    let a = 1, c = -1
        @test t"<<a>> x + <<c>> z" == "x - z"
        @test t"y - <<a>> x^2" == "y - x^2"
        @test t"y - <<c>> x^2" == "y + x^2"
    end

    # coeficiente 0 leva o fator embora
    let a = 0, b = 5
        @test t"<<a>> x + <<b>> y" == "5 y"
        @test t"<<b>> y + <<a>> x" == "5 y"
    end
    let a = 0, b = 0
        @test t"<<a>> x + <<b>> y" == "0"           # expressão inteira nula
        @test t"<<a>> x = <<b>>" == "0 = 0"         # o '=' reinicia a contagem
    end

    # sem fator, o coeficiente não some
    let a = 0
        @test t"<<a>>" == "0"
    end

    # regressão: o "0" de fallback só vale quando NADA foi escrito antes
    let a = 0
        @test t"1 + <<a>> x" == "1"
        @test t"\sin x + <<a>> y" == "\\sin x"
    end

    # regressão: termo que desaparece não deixa espaço pendurado no fim
    let a = 0, b = 5
        @test t"<<b>> y + <<a>> x" == "5 y"
        @test t"<<b>> y - <<a>> x" == "5 y"
    end
end

@testset "t\"...\" — interpolação inline em {…}" begin
    let n = 3, a = 2, m = 2
        @test t"<<n>> x^{<<n-1>>}" == "3 x^{2}"
        @test t"<<n>> x^{<<n-1>>} + <<a>> y^{<<m + 1>>}" == "3 x^{2} + 2 y^{3}"
    end
    # expoente negativo entra cru, sem virar conector
    let k = -2
        @test t"x^{<<k>>}" == "x^{-2}"
    end
    # índice e argumento de macro
    let i = 7
        @test t"a_{<<i>>}" == "a_{7}"
        @test t"\frac{<<i>>}{2}" == "\\frac{7}{2}"
    end
end

@testset "t\"...\" — delimitadores e reset" begin
    let a = -5, b = 1
        @test t"( \lambda + <<a>> x )( x^2 + <<2b>> x - \lambda )" ==
              "( \\lambda - 5 x )( x^2 + 2 x - \\lambda )"
    end
    let a = 3, c = -7
        @test t"<<a>> x = <<c>>" == "3 x = -7"
    end
    # cada ',' e '[' reinicia: o termo seguinte não ganha '+' solto
    let a = 2, b = -3
        @test t"(<<a>>, <<b>>)" == "(2, -3)"
    end
end

@testset "t\"...\" — fator composto" begin
    let a = 3
        @test t"<<a>> x y^m \frac{\mathrm{d} y}{\mathrm{d} x} = 0" ==
              "3 x y^m \\frac{\\mathrm{d} y}{\\mathrm{d} x} = 0"
    end
    # com coeficiente 0, TODO o fator composto desaparece
    let a = 0
        @test t"1 + <<a>> x y^m \frac{\mathrm{d} y}{\mathrm{d} x}" == "1"
    end
end

@testset "t\"...\" — números" begin
    let p = 2.5, q = 3.0
        @test t"<<p>> x + <<q>> y" == "2{,}5 x + 3 y"
    end
    let r = 3//4, s = 4//2
        @test t"<<r>> x" == "\\frac{3}{4} x"
        @test t"<<s>> x" == "2 x"
    end
    # não-números passam direto
    let s = "\\alpha"
        @test t"<<s>> x" == "\\alpha x"
    end
end

@testset "t\"...\" — sem interpolação" begin
    @test t"x^2 + 1" == "x^2 + 1"
end

@testset "t\"...\" — texto e matemática na mesma string" begin
    # o '$' passa direto e abre/fecha modo matemático
    let b = -3, a = 2
        @test t"Seja $y' = \lambda y + <<b>> y^2$." ==
              "Seja \$y' = \\lambda y - 3 y^2\$."
        @test t"com $a = <<a>>$ e $b = <<b>>$" == "com \$a = 2\$ e \$b = -3\$"
    end

    # o '$' reinicia a contagem: o termo depois dele não ganha conector solto
    let a = 3, b = 5
        @test t"$<<a>> x$ e $<<b>> y$" == "\$3 x\$ e \$5 y\$"
    end

    # cifrão impresso é \$, como em LaTeX
    let p = 12
        @test t"R\$~<<p>>" == "R\\\$~12"
    end

    # t"..." é raw: uma barra só, e \\ continua sendo a quebra de linha do LaTeX
    @test t"\lambda" == "\\lambda"
    @test t"a \\ b" == "a \\\\ b"
    @test t"\frac{1}{2}" == "\\frac{1}{2}"

    # aspas são a única coisa escapada
    @test t"diz \"oi\"" == "diz \"oi\""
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
    segs = GeraProvas._parse_t("a <<x>> b <<y + 1>> c")
    @test [s[1] for s in segs] == [:lit, :interp, :lit, :interp, :lit]
    @test [s[2] for s in segs] == ["a ", "x", " b ", "y + 1", " c"]
    # sempre começa e termina em :lit, mesmo com interpolação nas bordas
    segs2 = GeraProvas._parse_t("<<a>>")
    @test [s[1] for s in segs2] == [:lit, :interp, :lit]
    # o '$' é texto comum para o parser
    @test GeraProvas._parse_t("\$x\$") == [(:lit, "\$x\$")]
    # espaços em volta da expressão são aparados
    @test GeraProvas._parse_t("<<  a + 1  >>")[2] == (:interp, "a + 1")
    @test_throws ErrorException GeraProvas._parse_t("<<a + 1")
end

@testset "_fim_interp — onde a interpolação termina" begin
    # parênteses, colchetes e chaves protegem um '>>' interno
    @test GeraProvas._parse_t("<<f(a, b)>>")[2]   == (:interp, "f(a, b)")
    @test GeraProvas._parse_t("<<v[2]>>")[2]      == (:interp, "v[2]")
    @test GeraProvas._parse_t("<<(a >> b)>>")[2]  == (:interp, "(a >> b)")
    # '>>' dentro de string também não fecha
    @test GeraProvas._parse_t("<<\"x>>y\">>")[2]  == (:interp, "\"x>>y\"")
    # um '>' sozinho não fecha
    @test GeraProvas._parse_t("<<a > b>>")[2]     == (:interp, "a > b")
end

@testset "t\"...\" — prosa não vira soma" begin
    # Uma interpolação só é TERMO onde um termo pode começar: no início, depois
    # de '+'/'-', ou depois de um caractere que reinicia a conta. Depois de uma
    # palavra ela é apenas um valor.
    let n = 5
        @test t"Temos <<n>> provas" == "Temos 5 provas"
        @test t"R\$~<<n>>" == "R\\\$~5"
        @test t"versão <<n>>, turma A" == "versão 5, turma A"
    end
    # e, sendo só valor, um zero NÃO desaparece
    let n = 0
        @test t"Temos <<n>> provas" == "Temos 0 provas"
        @test t"<<n>> x" == "0"          # aqui é termo: some, como sempre foi
    end
    # já depois de conector ou de reinício, continua sendo termo
    let a = -3
        @test t"y + <<a>> x" == "y - 3 x"
        @test t"f(x) = <<a>> x" == "f(x) = -3 x"
        @test t"($<<a>>$)" == "(\$-3\$)"
    end
    # decimais e racionais também se formatam em prosa
    let p = 2.5, r = 3//4
        @test t"custa <<p>> reais" == "custa 2{,}5 reais"
        @test t"vale <<r>> do total" == "vale \\frac{3}{4} do total"
    end
end

@testset "_pos_termo" begin
    @test GeraProvas._pos_termo("", true)          # início do template
    @test !GeraProvas._pos_termo("", false)
    @test GeraProvas._pos_termo("x + ", false)     # depois de conector
    @test GeraProvas._pos_termo("x - ", false)
    @test GeraProvas._pos_termo("f(x) = ", false)  # depois de reinício
    @test GeraProvas._pos_termo("Seja \$", false)  # '$' abre matemática
    @test GeraProvas._pos_termo("(", false)
    @test !GeraProvas._pos_termo("Temos ", false)  # depois de palavra: só valor
    @test !GeraProvas._pos_termo("R\\\$~", false)
end

@testset "t\"...\" — conector pendurado quando o termo some" begin
    # Se o termo que ABRE a soma desaparece (coeficiente zero), o conector que
    # vem no texto seguinte fica sem operando à esquerda: `0x + 1` é `1`.
    let n = 0
        @test t"<<n>> x + 1" == "1"
        @test t"<<n>> x - 1" == "-1"
        @test t"<<n>> x + y^{2}" == "y^{2}"
    end
    # com coeficiente não nulo nada muda
    let n = 3
        @test t"<<n>> x + 1" == "3 x + 1"
        @test t"<<n>> x - 1" == "3 x - 1"
    end
    # e quando o termo seguinte é inline (dentro de chaves)
    let n = 0, k = 2
        @test t"<<n>> x + y^{<<k>>}" == "y^{2}"
    end
    let n = 5, k = 2
        @test t"<<n>> x + y^{<<k>>}" == "5 x + y^{2}"
    end

    # o "0" de fallback continua aparecendo quando a soma é MESMO vazia...
    let a = 0, b = 7
        @test t"<<a>> x = <<b>>" == "0 = 7"
        @test t"<<a>> x" == "0"
        @test t"<<a>> x + <<a>> y" == "0"
    end
    # ...e não aparece quando o que sobrou do texto já é o conteúdo da soma
    let a = 0, b = 7
        @test t"<<a>> x + 1 = <<b>>" == "1 = 7"
    end

    # Caso vizinho, por outro caminho: aqui o conector não chega a virar texto
    # literal, porque é consumido como o sinal pendente do termo seguinte. O
    # resultado tem de ser o mesmo.
    let a = 0, b = 5
        @test t"<<a>> x + <<b>> y" == "5 y"
        @test t"<<a>> x - <<b>> y" == "-5 y"
    end

    # prosa não é tocada: ali a interpolação nem é termo
    let n = 0
        @test t"Temos <<n>> provas" == "Temos 0 provas"
        @test t"Temos <<n>> provas + extras" == "Temos 0 provas + extras"
    end
    # travessão não é conector
    let n = 0
        @test t"<<n>> x -- fim" == "-- fim"
    end
    # dentro de $...$ também vale
    let a = 0, b = 3
        @test t"$<<a>> x + 1$ e $<<b>> y$" == "\$1\$ e \$3 y\$"
    end
end

@testset "t\"...\" — sinal escrito antes de uma interpolação inline" begin
    # Dentro de chaves a interpolação entra crua, mas um '+'/'-' escrito logo
    # antes dela no template tem de se combinar com o sinal do valor: senão
    # e^{-<<b>>  t} com b = -1 sai como e^{--1 t}.
    let b = -1
        @test t"e^{-<<b>> t}" == "e^{t}"
    end
    let b = 1
        @test t"e^{-<<b>> t}" == "e^{-t}"
    end
    let b = -2
        @test t"e^{-<<b>> t}" == "e^{2 t}"
    end
    let b = 2
        @test t"e^{-<<b>> t}" == "e^{-2 t}"
    end

    # o caso relatado, inteiro
    let b = -1, a = -6
        @test t"y(t) = C_1 e^{-<<b>> t} + <<a>> t^2" == "y(t) = C_1 e^{t} - 6 t^2"
    end
    let b = 3, a = 2
        @test t"y(t) = C_1 e^{-<<b>> t} + <<a>> t^2" == "y(t) = C_1 e^{-3 t} + 2 t^2"
    end

    # sem sinal antes, nada muda: o valor entra cru, zero não some, 1 não é omitido
    let k = -2
        @test t"x^{<<k>>}" == "x^{-2}"
    end
    let k = 0
        @test t"x^{<<k>>}" == "x^{0}"
    end
    let k = 1
        @test t"x^{<<k>>}" == "x^{1}"
    end

    # no MEIO de uma expressão o '+' resultante é essencial e precisa aparecer
    let n = -5
        @test t"x^{a-<<n>>}" == "x^{a+5}"
    end
    let n = 5
        @test t"x^{a-<<n>>}" == "x^{a-5}"
    end
    # logo depois de '{' ele seria redundante
    let n = -5
        @test t"x^{-<<n>>}" == "x^{5}"
    end

    # também vale para índices e argumentos de macro
    let i = -3
        @test t"a_{-<<i>>}" == "a_{3}"
        @test t"\frac{-<<i>>}{2}" == "\\frac{3}{2}"
    end

    # valor não numérico: o sinal do template é preservado
    let s = "\\alpha"
        @test t"e^{-<<s>>}" == "e^{-\\alpha}"
        @test t"e^{<<s>>}" == "e^{\\alpha}"
    end
end

@testset "t\"...\" — coeficiente 1 redundante na interpolação inline" begin
    # Com um fator depois, o 1 não precisa aparecer: e^{1 t} é e^{t}. É a mesma
    # regra que já valia para os termos fora das chaves.
    let b = 1
        @test t"e^{<<b>> t}" == "e^{t}"
        @test t"e^{-<<b>> t}" == "e^{-t}"
    end
    let b = -1
        @test t"e^{<<b>> t}" == "e^{-t}"
        @test t"e^{-<<b>> t}" == "e^{t}"
    end
    # sem fator depois, o 1 fica: expoente e índice continuam explícitos
    let k = 1
        @test t"x^{<<k>>}" == "x^{1}"
        @test t"a_{<<k>>}" == "a_{1}"
        @test t"\frac{<<k>>}{2}" == "\\frac{1}{2}"
    end
    let k = -1
        @test t"x^{<<k>>}" == "x^{-1}"
        @test t"x^{-<<k>>}" == "x^{1}"
    end
    # coeficiente diferente de 1 não é tocado
    let b = 3
        @test t"e^{<<b>> t}" == "e^{3 t}"
        @test t"e^{-<<b>> t}" == "e^{-3 t}"
    end
    # o zero NÃO some no inline, com ou sem fator: ali o valor entra cru
    let b = 0
        @test t"e^{<<b>> t}" == "e^{0 t}"
        @test t"x^{<<b>>}" == "x^{0}"
    end
    # fator composto também conta
    let b = -1
        @test t"e^{-<<b>> x y}" == "e^{x y}"
        @test t"e^{-<<b>> \tau}" == "e^{\\tau}"
    end
    # e no meio de uma expressão, onde o '+' é necessário
    let n = -1
        @test t"x^{a-<<n>> t}" == "x^{a+t}"
    end
    let n = 1
        @test t"x^{a-<<n>> t}" == "x^{a-t}"
    end
end

@testset "t\"...\" — produto explícito não engole o coeficiente 1" begin
    # Depois de um `\times`, `\cdot` ou `*` escrito à mão, a interpolação é o
    # operando direito do produto, não o coeficiente do que vem depois: omitir
    # o 1 ali deixaria o operador órfão.
    let a = 1
        @test t"2 \times <<a>>^2"  == "2 \\times 1^2"
        @test t"2 \cdot <<a>>^2"   == "2 \\cdot 1^2"
        @test t"2 * <<a>>^2"       == "2 * 1^2"
        @test t"2 \times <<a>> x"  == "2 \\times 1 x"
        @test t"2 \times <<a>>"    == "2 \\times 1"
    end
    # o caso que apareceu na prática: `\times <<tf>>^2` com tf = 1 saía
    # como `\times ^2`, sem o operando
    let tf = 1, c = 2, k = 3, m = 4, n = 5, x_tf = 6
        @test t"x(<<tf>>) = (<<c>> + <<k>> \times <<tf>>^2 - <<m>> \times <<tf>>)^{<<n>>} = <<x_tf>>" ==
              "x(1) = (2 + 3 \\times 1^2 - 4 \\times 1)^{5} = 6"
    end
    # o sinal ainda se combina, e o zero continua aparecendo (é valor, não termo)
    let b = -1, z = 0
        @test t"2 \times <<b>>^2" == "2 \\times -1^2"
        @test t"2 \cdot <<z>> x"  == "2 \\cdot 0 x"
    end
    # e o coeficiente 1 continua se omitindo onde ele é mesmo redundante
    let a = 1
        @test t"e^{-<<a>> t}"     == "e^{-t}"
        @test t"x^{<<a>>}"        == "x^{1}"
        @test t"<<a>> x + 2"      == "x + 2"
    end
end

@testset "_extract_factor — operador não é fator" begin
    # `\times` e companhia pertencem ao texto: engolidos como fator, a
    # interpolação seguinte perderia de vista o produto que a precede
    @test GeraProvas._extract_factor(" \\times 2")  == ("", " \\times 2")
    @test GeraProvas._extract_factor(" \\cdot 2")   == ("", " \\cdot 2")
    @test GeraProvas._extract_factor(" * 2")        == ("", " * 2")
    @test GeraProvas._extract_factor(" x \\times 2") == (" x", " \\times 2")
    # `\tau` começa igual a `\times` mas é fator, não operador
    @test GeraProvas._extract_factor(" \\tau")      == (" \\tau", "")
    @test GeraProvas._extract_factor(" \\times")    == ("", " \\times")
end

@testset "_pos_produto" begin
    @test GeraProvas._pos_produto(" 2 \\times ")
    @test GeraProvas._pos_produto(" 2 \\cdot ")
    @test GeraProvas._pos_produto(" 2 * ")
    @test !GeraProvas._pos_produto(" 2 + ")
    @test !GeraProvas._pos_produto(" e^{-")
    @test !GeraProvas._pos_produto(" \\tau ")
    @test !GeraProvas._pos_produto("")
end
