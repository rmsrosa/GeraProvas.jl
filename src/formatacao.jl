# =============================================================================
#  formatacao.jl -- números e escape de LaTeX
# =============================================================================

"""
    num(x; dig=2)

Formata um número para exibição em pt-BR: inteiros sem casas decimais, floats
com vírgula decimal e sem zeros inúteis (`2.0` -> `"2"`, `3.5` -> `"3,5"`).

Use `num` em TEXTO. Em modo matemático prefira `t"..."` (ou `num_math`), que
protege a vírgula com `{,}` para o LaTeX não inserir um espaço depois dela.
"""
function num(x; dig::Int = 2)
    if x isa Integer
        return string(x)
    elseif x isa Rational
        return denominator(x) == 1 ? string(numerator(x)) :
               string(numerator(x)) * "/" * string(denominator(x))
    elseif x isa AbstractFloat
        r = round(x; digits = dig)
        if r == round(r)                      # valor inteiro disfarçado de float
            return string(Int(round(r)))
        else
            return replace(string(r), "." => ",")
        end
    else
        return string(x)
    end
end

"""
    num_math(x; dig=2)

Como [`num`](@ref), mas para modo matemático: vírgula decimal protegida
(`3{,}5`) e racionais como `\\frac{3}{4}`.
"""
function num_math(x; dig::Int = 2)
    if x isa Rational && denominator(x) != 1
        n, d = numerator(x), denominator(x)
        return n < 0 ? "-\\frac{$(-n)}{$d}" : "\\frac{$n}{$d}"
    end
    return replace(num(x; dig = dig), "," => "{,}")
end

# Formata uma opção de múltipla escolha: números viram modo matemático;
# strings passam direto (permitindo que o autor escreva LaTeX à vontade).
_fmt_opcao(o) = o isa Number ? "\$" * num_math(o) * "\$" : string(o)

"""
    escape_latex(s)

Escapa os caracteres especiais do LaTeX. Usado nos rótulos do gabarito, onde o
conteúdo é texto puro. Os VALORES do gabarito NÃO são escapados de propósito:
assim você pode registrar respostas já em LaTeX.
"""
function escape_latex(s)
    s = string(s)
    s = replace(s, "\\" => "\ufffe")   # marcador temporário para a barra invertida
    for (a, b) in (
        "&" => "\\&", "%" => "\\%", "\$" => "\\\$", "#" => "\\#",
        "_" => "\\_", "{" => "\\{", "}" => "\\}",
        "~" => "\\textasciitilde{}", "^" => "\\textasciicircum{}",
    )
        s = replace(s, a => b)
    end
    return replace(s, "\ufffe" => "\\textbackslash{}")  # troca o marcador só no fim
end

const _escape_latex = escape_latex   # compatibilidade com o script antigo
