# As regras do t"..." valendo nos <<...>> do corpo, dentro da matemática.

@testset "_fatiar_matematica" begin
    f = GeraProvas._fatiar_matematica
    @test f("a \$x\$ b") == [(:texto, "a "), (:math, "\$x\$"), (:texto, " b")]
    @test f("\\[ y \\]") == [(:math, "\\[ y \\]")]
    @test f("\\( y \\)") == [(:math, "\\( y \\)")]
    @test f("a \$\$y\$\$ b") == [(:texto, "a "), (:math, "\$\$y\$\$"), (:texto, " b")]
    # cifrão escapado não abre matemática
    @test f("R\\\$~9") == [(:texto, "R\\\$~9")]
    # texto puro
    @test f("nada aqui") == [(:texto, "nada aqui")]
    # cifrão sem par fica como texto, em vez de engolir o resto
    @test f("sobrou \$ aqui") == [(:texto, "sobrou \$ aqui")]
end

@testset "no corpo, a matemática segue as regras do t\"...\"" begin
    mktempdir() do d
        function corpo(linha; vars = "a = -1\nb = 2\nc = 0\nd = 1")
            p = joinpath(d, "m.jlx")
            write(p, "%%VARIAVEIS%%\n$vars\n%%FIM%%\nX $linha X\n")
            tex = read(gera_provas(p; num_extras = 1, compilar = false).saida, String)
            m = match(r"^X (.*) X$"m, tex)
            return m === nothing ? "" : m.captures[1]
        end

        # o caso do relato: sinal duplo e coeficiente 1
        @test corpo("\$- <<a>> t\$") == "\$t\$"
        @test corpo("\$<<b>> x + <<a>> y\$") == "\$2 x - y\$"
        @test corpo("\$<<d>> x^2\$") == "\$x^2\$"
        # produto explícito: o operando direito não se omite nem vira
        # coeficiente do que vem depois
        @test corpo("\$<<b>> \\times <<d>>^2\$") == "\$2 \\times 1^2\$"
        @test corpo("\$<<b>> \\cdot <<d>> x\$") == "\$2 \\cdot 1 x\$"
        @test corpo("\$e^{-<<a>> t}\$") == "\$e^{t}\$"
        # coeficiente zero leva o fator embora
        @test corpo("\$1 + <<c>> x\$") == "\$1\$"
        # também em \[ ... \]
        @test corpo("\\[ <<b>> x + <<a>> y \\]") == "\\[ 2 x - y \\]"

        # FORA da matemática nada muda: o valor entra cru
        @test corpo("versão <<b>>") == "versão 2"
        @test corpo("são <<c>> provas") == "são 0 provas"     # o zero não some
        @test corpo("R\\\$~<<b>>") == "R\\\$~2"               # cifrão escapado é texto
    end
end

@testset "o corpo e o t\"...\" dão o mesmo resultado" begin
    mktempdir() do d
        p = joinpath(d, "m.jlx")
        write(p, """
        %%VARIAVEIS%%
        a, b, c, dd = -1, 2, 0, 1
        viaT1 = t"<<b>> x + <<a>> y"
        viaT2 = t"- <<a>> t"
        viaT3 = t"1 + <<c>> x"
        viaT4 = t"<<dd>> x^2"
        %%FIM%%
        A \$<<b>> x + <<a>> y\$ | \$<<viaT1>>\$ A
        B \$- <<a>> t\$ | \$<<viaT2>>\$ B
        C \$1 + <<c>> x\$ | \$<<viaT3>>\$ C
        D \$<<dd>> x^2\$ | \$<<viaT4>>\$ D
        """)
        tex = read(gera_provas(p; num_extras = 1, compilar = false).saida, String)
        for rot in ("A", "B", "C", "D")
            m = match(Regex("^$rot (.*) \\| (.*) $rot\$", "m"), tex)
            @test m !== nothing
            # o lado do corpo e o lado do t"..." têm de bater
            @test strip(m.captures[1]) == strip(m.captures[2])
        end
    end
end
