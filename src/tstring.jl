# =============================================================================
#  tstring.jl -- o macro `t"..."`
#
#  Monta expressões LaTeX em que os COEFICIENTES são aleatórios, resolvendo
#  automaticamente os problemas clássicos:
#
#    * sinal duplo:        "+ -3 x"      ->  "- 3 x"
#    * coeficiente 1:      "1 x^2"       ->  "x^2"
#    * coeficiente 0:      "+ 0 x^2"     ->  (termo desaparece, junto com o x^2)
#    * tudo zero:          ""            ->  "0"
#    * decimais em pt-BR:  "2.5"         ->  "2{,}5"
#
#  Interpolações dentro de chaves `{...}` (expoentes, índices, argumentos de
#  macros) são tratadas como `:inline`: o valor entra cru, sem a lógica de
#  termo -- não some quando é zero. Mas um sinal escrito antes dele se combina
#  com o sinal do valor, e o coeficiente 1 some se houver um fator depois:
#
#      b = -1
#      t"e^{-<<b>> t}"  ->  "e^{t}"      (e não "e^{--1 t}")
#      t"x^{<<b>>}"     ->  "x^{-1}"     (sem fator, o valor fica inteiro)
#
#      a, b = 2, -4
#      t"<<2a>> x + <<a*b>> x^2 - <<b>> y"   ->  "4 x - 8 x^2 + 4 y"
#      t"<<a>> x^{<<a+1>>}"                  ->  "2 x^{3}"
#
#  A interpolação é `<<...>>`, a mesma do corpo do `.jlx`. Tudo o mais é LaTeX
#  cru, então o template mistura texto e matemática à vontade:
#
#      t"Seja $y' = \lambda y + <<b>> y^2$, com $a = <<a>>$."
#
#  Duas consequências de `t"..."` ser um literal não-padrão (ou seja, já raw):
#
#    * barras invertidas são literais: escreva `\lambda`, nunca `\\lambda`
#      (duas barras são a quebra de linha do LaTeX) e nunca `raw"..."`;
#    * `$` passa direto e abre/fecha modo matemático; para um cifrão impresso,
#      `\$`, como em LaTeX. A única sequência escapada é `\"`.
# =============================================================================

# '{' e '}' saíram: chaves agora são grupo "inline", não soma.
# Depois destes caracteres a soma recomeça: o próximo termo não leva conector.
# O '$' entra porque abre e fecha modo matemático.
const _RESET = Set{Char}(['=', '(', '[', ',', ':', ';', '\$'])

# Operadores de multiplicacao escritos a mao. Depois de um deles a interpolacao
# e o operando direito do produto, nao o coeficiente do que vem depois.
const _MULT = (raw"\times", raw"\cdot", raw"\cdotp", raw"\ast", raw"\bullet",
               "*", "\u00b7", "\u00d7")
const _MULT_CHAR = Set{Char}(['*', '\u00b7', '\u00d7'])

"""
    _pos_produto(antes) -> Bool

Diz se `antes` termina num operador de multiplicacao explicito.
"""
_pos_produto(antes::AbstractString) =
    any(op -> endswith(rstrip(antes), op), _MULT)

_brace_delta(s) = count(==('{'), s) - count(==('}'), s)

# -----------------------------------------------------------------------------
#  Formatação de números crus para LaTeX
# -----------------------------------------------------------------------------

"""
    _latexnum(x) -> String

Número pronto para modo matemático. Inteiros saem como estão; racionais viram
`\\frac`; floats usam vírgula decimal protegida (`2{,}5`) e perdem zeros
inúteis (`2.0` -> `2`).
"""
function _latexnum(x)
    if x isa Integer
        return string(x)
    elseif x isa Rational
        d = denominator(x)
        return d == 1 ? string(numerator(x)) : "\\frac{$(numerator(x))}{$d}"
    elseif x isa AbstractFloat
        isfinite(x) || return string(x)
        r = round(x; digits = _DIG_LATEX[])
        isinteger(r) && return string(Integer(round(r)))
        s = string(r)
        occursin('e', s) && return replace(s, "." => "{,}")   # notação científica: não mexe
        s = rstrip(rstrip(s, '0'), '.')
        return replace(s, "." => "{,}")
    else
        return string(x)
    end
end

# casas decimais usadas por _latexnum (ajustável via `casas_decimais!`)
const _DIG_LATEX = Ref(6)

"""
    casas_decimais!(n)

Define quantas casas decimais `t"..."` usa ao arredondar floats (padrão: 6).
"""
casas_decimais!(n::Integer) = (_DIG_LATEX[] = Int(n); n)

"""
    _sign_mag(v, sgn, tem_fator) -> (Char, String)

Combina o conector escrito no modelo (`sgn`, '+' ou '-') com o sinal do valor
`v` e devolve o sinal efetivo e o módulo já formatado. Com `tem_fator` e
`abs(v) == 1`, o módulo sai vazio (para escrever `x^2` em vez de `1 x^2`).
"""
function _sign_mag(v, sgn::Char, tem_fator::Bool)
    if v isa Real
        s = (v < 0) ⊻ (sgn == '-') ? '-' : '+'
        a = abs(v)
        mag = (tem_fator && a == 1) ? "" : _latexnum(a)
        return s, mag
    else
        return sgn, string(v)
    end
end

# -----------------------------------------------------------------------------
#  Parsing do template
# -----------------------------------------------------------------------------

# Acha o fecha-delimitador que casa com o abre em `i` (ignorando o que estiver
# dentro de "strings"). Devolve o índice ou `nothing` se não casar.
function _match_delim(s::AbstractString, i::Integer, abre::Char, fecha::Char)
    d = 0
    k = i
    emstr = false
    while k <= lastindex(s)
        c = s[k]
        if emstr
            c == '\\' && k < lastindex(s) && (k = nextind(s, k); k = nextind(s, k); continue)
            c == '"' && (emstr = false)
        elseif c == '"'
            emstr = true
        elseif c == abre
            d += 1
        elseif c == fecha
            d -= 1
            d == 0 && return k
        end
        k = nextind(s, k)
    end
    return nothing
end

"""
    _parse_t(template) -> Vector{Tuple{Symbol,String}}

Quebra o template em segmentos alternados `(:lit, texto)` / `(:interp, código)`,
sempre começando e terminando em `:lit` (eventualmente vazio). Reconhece
`\$nome`, `\$(expressão)` e trata `\\\$` como dólar literal do LaTeX.
"""
# Acha o ">>" que fecha a interpolacao aberta em `i`, ignorando o que estiver
# dentro de "strings", (), [] ou {}. Assim `<<f(a, b)>>` e `<<v[2]>>` funcionam;
# um `>>` de deslocamento no topo precisa de parenteses: `<<(a >> b)>>`.
function _fim_interp(s::AbstractString, i::Integer)
    d = 0
    emstr = false
    k = i
    n = lastindex(s)
    while k <= n
        c = s[k]
        if emstr
            if c == '\\' && k < n
                k = nextind(s, nextind(s, k)); continue
            end
            c == '"' && (emstr = false)
        elseif c == '"'
            emstr = true
        elseif c in ('(', '[', '{')
            d += 1
        elseif c in (')', ']', '}')
            d -= 1
        elseif d == 0 && c == '>' && k < n && s[nextind(s, k)] == '>'
            return k
        end
        k = nextind(s, k)
    end
    return nothing
end

"""
    _parse_t(template) -> Vector{Tuple{Symbol,String}}

Quebra o template em segmentos alternados `(:lit, texto)` / `(:interp, código)`,
sempre começando e terminando em `:lit` (eventualmente vazio).

A interpolação é `<<expressão>>`, a mesma do corpo do `.jlx`. Todo o resto é
texto LaTeX cru — inclusive `\$`, que abre e fecha modo matemático, e as barras
invertidas, já que `t"..."` é um literal não-padrão e portanto já é raw: escreva
`\\lambda` com uma barra só.
"""
function _parse_t(template::AbstractString)
    segs = Tuple{Symbol,String}[]
    buf  = IOBuffer()
    i, n = firstindex(template), lastindex(template)
    while i <= n
        c = template[i]
        j = i < n ? nextind(template, i) : nothing
        if c == '<' && j !== nothing && template[j] == '<'
            k = _fim_interp(template, nextind(template, j))
            k === nothing && error(
                "t\"...\": interpolação <<...>> não fechada: $(template[i:end])")
            push!(segs, (:lit, String(take!(buf))))
            push!(segs, (:interp, String(strip(template[nextind(template, j):prevind(template, k)]))))
            i = nextind(template, nextind(template, k)); continue
        end
        print(buf, c)
        i = nextind(template, i)
    end
    push!(segs, (:lit, String(take!(buf))))
    return segs
end

"""
    _split_conector(s) -> (prefixo, sinal)

Separa um `+` ou `-` final de `s` (o conector que pertence ao PRÓXIMO termo).
Sem conector explícito, o sinal é '+'.
"""
function _split_conector(s::AbstractString)
    p = rstrip(s)
    if !isempty(p) && (last(p) in ('+', '-'))
        return String(chop(p)), last(p)
    end
    return String(s), '+'
end

# caracteres que encerram o "fator" que acompanha um coeficiente
const _FATOR_STOP = Set{Char}(['+', '-', '=', '(', ')', '[', ']', ',', ';', ':',
                               '$', '&', '<', '>', '|', '/', '*', '!', '?', '"',
                               '\n', '\r'])

"""
    _extract_factor(s) -> (fator, resto)

Separa o monômio que vem imediatamente depois de um coeficiente, para que ele
possa desaparecer junto quando o coeficiente for zero e para que o `1` possa
ser omitido. Aceita letras, dígitos, `^`, `_`, `'`, macros `\\nome` e grupos
`{...}` balanceados; para em qualquer conector, delimitador ou chave solta.

    _extract_factor(" x )( y + ")  ->  (" x", " )( y + ")
    _extract_factor(" x^{")        ->  (" x^", "{")
"""
function _extract_factor(s::AbstractString)
    i = firstindex(s)
    n = lastindex(s)
    fim = 0                      # último índice incluído no fator (0 = nada)
    while i <= n
        c = s[i]
        if c in _FATOR_STOP
            break
        elseif c in _MULT_CHAR
            break                            # operador, nao fator: `2 * x`
        elseif isspace(c)
            i = nextind(s, i)
        elseif c == '{'
            k = _match_delim(s, i, '{', '}')
            k === nothing && break           # chave solta: pertence ao resto
            fim = k
            i = nextind(s, k)
        elseif c == '}'
            break
        elseif c == '\\'
            j = i < n ? nextind(s, i) : nothing
            (j === nothing || !isletter(s[j])) && break   # \\ , \$ , \% ...
            # Le o nome inteiro antes de decidir: `\times` e `\cdot` sao
            # operadores e pertencem ao texto, nao ao fator. Engoli-los faria o
            # `<<...>>` seguinte perder de vista o produto que o precede.
            f = i; p = j
            while p <= n && isletter(s[p])
                f = p
                p = p <= n ? nextind(s, p) : p
            end
            String(s[i:f]) in _MULT && break
            fim = f
            i = p
        else
            fim = i
            i = nextind(s, i)
        end
    end
    fim == 0 && return ("", String(s))
    return (String(s[firstindex(s):fim]), String(s[nextind(s, fim):end]))
end

# -----------------------------------------------------------------------------
#  Agrupamento em itens, marcando interpolações dentro de {…} como :inline
# -----------------------------------------------------------------------------
"""
    _pos_termo(antes, eh_primeiro) -> Bool

Diz se uma interpolação está onde um termo de soma pode começar: no início do
template, logo depois de um conector `+`/`-`, ou logo depois de um caractere
que reinicia a conta (`=`, `(`, `,`, `\$`, ...).

É o que separa matemática de prosa sem adivinhação. Em `t"y - <<a>> x^2"` o
`<<a>>` vem depois de um `-`, então é um termo e o sinal se resolve. Em
`t"Temos <<n>> provas"` ele vem depois de uma palavra, então é só um valor —
sem conector inventado e sem sumir quando for zero.
"""
function _pos_termo(antes::AbstractString, eh_primeiro::Bool)
    p = rstrip(antes)
    isempty(p) && return eh_primeiro
    c = last(p)
    return c in ('+', '-') || c in _RESET
end

"""
    _absorve_sinal(antes) -> (literal, sinal, mostrar_mais)

Separa um `+`/`-` escrito logo antes de uma interpolação **inline** (dentro de
chaves). Sem isso, `e^{-<<b>>  t}` com `b = -1` imprimiria o sinal do template
e o do valor lado a lado: `e^{--1 t}`.

`mostrar_mais` diz se o `+` resultante precisa aparecer. Depois de `{` ou de um
caractere de reinício ele é redundante — em `e^{-<<b>>}` com `b` negativo o que
se quer é `e^{1}`, não `e^{+1}` —, mas no meio de uma expressão ele é essencial:
`x^{a-<<n>>}` com `n = -5` é `x^{a+5}`.
"""
function _absorve_sinal(antes::AbstractString)
    p = rstrip(antes)
    (isempty(p) || !(last(p) in ('+', '-'))) && return (String(antes), '+', false)
    sinal = last(p)
    resto = String(chop(p))
    p2 = rstrip(resto)
    mostrar = !(isempty(p2) || last(p2) in _RESET || last(p2) == '{')
    return (resto, sinal, mostrar)
end

function _build_items(template::AbstractString)
    segs = _parse_t(template)
    idxs = [k for k in eachindex(segs) if segs[k][1] === :interp]
    depth = Dict{Int,Int}(); d = 0
    for k in eachindex(segs)
        segs[k][1] === :lit ? (d += _brace_delta(segs[k][2])) : (depth[k] = d)
    end
    items = Any[]
    isempty(idxs) && return push!(items, (:fix, segs[1][2]))   # template sem interpolação

    nint = length(idxs)
    antes = segs[1][2]          # o literal que precede a interpolação da vez
    for (ord, k) in enumerate(idxs)
        # Dentro de chaves é sempre valor cru (expoente, índice, argumento de
        # macro); fora delas, só é termo quem está em posição de termo.
        inline = depth[k] > 0 || !_pos_termo(antes, ord == 1)
        if inline
            texto, sinal, mostrar = _absorve_sinal(antes)
            push!(items, (:fix, texto))
            # o fator que vem depois serve só para saber se o coeficiente 1 é
            # redundante: `e^{<<b>> t}` com b = 1 é `e^{t}`, mas `x^{<<b>>}`,
            # que não tem fator nenhum, continua sendo `x^{1}`.
            # Depois de um `\times` ou `\cdot` escrito à mão, porém, o valor é
            # o operando direito do produto: o 1 não é redundante e omiti-lo
            # deixaria o operador órfão (`3 \times <<1>>^2` daria `3 \times ^2`).
            fator, resto = _pos_produto(texto) ? ("", segs[k+1][2]) :
                                                 _extract_factor(segs[k+1][2])
            push!(items, (:inline, segs[k][2], sinal, mostrar, fator))
            antes = resto
        else
            prefixo, sinal = _split_conector(antes)
            push!(items, (:fix, prefixo))
            fator, resto = _extract_factor(segs[k+1][2])
            push!(items, (:term, sinal, segs[k][2], fator))
            antes = resto
        end
        ord == nint && push!(items, (:tailfix, antes))
    end
    return items
end

# -----------------------------------------------------------------------------
#  Montagem em runtime
# -----------------------------------------------------------------------------
"""
    _apara_cauda!(out::IOBuffer)

Remove os espacos e tabulacoes ja escritos no fim de `out`, preservando
mudancas de linha e a indentacao que vem depois delas.
"""
function _apara_cauda!(out::IOBuffer)
    pronto = String(take!(out))
    aparado = rstrip(pronto, [' ', '\t'])
    # Depois de `=`, `<` ou outro reset o espaco ainda separa do que vem a
    # seguir (em `<<0>> x = <<0>>` o segundo zero nao pode encostar no `=`).
    if !isempty(aparado) && last(aparado) in _RESET
        print(out, pronto)
    else
        print(out, aparado)
    end
    return out
end

function _assemble_t(items; colapsar::Bool = true)
    out = IOBuffer(); first = true; emitted = false; had_term = false
    for (k, it) in enumerate(items)
        tag = it[1]
        proximo = k < length(items) ? items[k+1][1] : nothing
        if tag === :inline
            # valor cru, sem a lógica de termo (nada de sumir quando for zero,
            # nada de omitir o coeficiente 1) -- mas o sinal escrito antes dele
            # no template, se houver, se combina com o sinal do valor
            _, v, sinal, mostrar, fator = it
            prefixo = if v isa Real
                s, mag = _sign_mag(v, sinal, !isempty(fator))
                v = mag
                s == '-' ? "-" : (mostrar ? "+" : "")
            else
                v = string(v)
                sinal == '-' ? "-" : (mostrar ? "+" : "")
            end
            # com o coeficiente omitido, o espaço antes do fator sobraria
            print(out, prefixo, v, isempty(v) ? lstrip(fator) : fator)
        elseif tag === :term
            _, sgn, v, factor = it
            had_term = true
            if v isa Real && v == 0
                # O termo sumiu e o espaco que o conector deixou atras dele nao
                # separa mais nada: em `$1 + <<0>> x$` a sobra ficaria encostada
                # no delimitador, dando `$1 $`. Mudanca de linha e indentacao
                # sao do autor e ficam.
                _apara_cauda!(out)
                continue
            end
            s, mag = _sign_mag(v, sgn, !isempty(factor))
            # com o coeficiente omitido (|v| == 1), o espaço que abre o fator
            # sobraria depois do sinal: " - " + "" + " y" daria " -  y"
            fat = isempty(mag) ? lstrip(factor) : factor
            first ? print(out, s == '-' ? "-" : "", mag, fat) :
                    print(out, " ", s, " ", mag, fat)
            first = false; emitted = true
        else
            text = it[2]
            # O termo que abria esta soma sumiu (coeficiente zero) e deixou sem
            # operando à esquerda o conector que vem no texto literal seguinte:
            # `0x + 1` é `1`, e `0x - 1` é `-1`, não ` + 1` e ` - 1`.
            if first && had_term && !emitted && !isempty(strip(text))
                sem_mais = replace(text, r"^[ \t]*\+[ \t]*" => "")
                text = sem_mais == text ? replace(text, r"^[ \t]*-[ \t]*" => "-") : sem_mais
                # o que sobrou já é o conteúdo desta soma, então ela não é nula
                # e o "0" de fallback não deve entrar na frente dele
                s2 = strip(text)
                isempty(s2) || s2[firstindex(s2)] in _RESET || (emitted = true)
            end
            p = rstrip(text)
            # conector so-de-espaco antes de qualquer termo emitido: nao polui o inicio
            (first && isempty(strip(text))) && continue
            # Sobra de conector: "x + " vira "x " quando o "+" passa para o
            # termo. Se o proximo item e um termo, ele imprime o proprio " + ",
            # e essa sobra viraria espaco duplo. Antes de um :inline o espaco e
            # do autor e fica, assim como uma mudanca de linha.
            (isempty(strip(text)) && proximo === :term &&
             !occursin('\n', text)) && continue
            reset = !isempty(p) && (last(p) in _RESET)
            if reset
                (first && had_term && !emitted) && print(out, "0")
                first = true; emitted = false; had_term = false
            end
            print(out, text)
            if !isempty(p) && !reset && (tag !== :midfix || !isempty(strip(text)))
                first = false
            end
        end
    end
    (first && had_term && !emitted) && print(out, "0")
    # No corpo da prova o texto ao redor é do autor, com a indentação que ele
    # escolheu: colapsar espaços ali destruiria o alinhamento dos ambientes.
    # Dentro de um t"..." o template inteiro é expressão, e aí vale colapsar.
    pronto = String(take!(out))
    return colapsar ? _colapsa_espacos(pronto) : pronto
end

# Espacos horizontais repetidos sao irrelevantes em LaTeX, mas poluem o .tex
# gerado (e os diffs). O espaco final tambem sobra quando um termo com
# coeficiente zero desaparece e leva o conector embora. Quebras de linha ficam.
_colapsa_espacos(s::AbstractString) =
    rstrip(replace(s, r"[ \t]{2,}" => " "), (' ', '\t'))

# -----------------------------------------------------------------------------
#  Separar texto de matemática no corpo da prova
# -----------------------------------------------------------------------------

"""
    _fatiar_matematica(s) -> Vector{Tuple{Symbol,String}}

Quebra um trecho de LaTeX em pedaços `:texto` e `:math`, onde `:math` inclui os
próprios delimitadores. Reconhece modo matemático em cifrão (simples e duplo),
em `\\[...\\]` e em `\\(...\\)`; uma barra invertida protege o caractere
seguinte, então o cifrão escapado de um "R\\\$" não abre matemática.

Serve para aplicar a aritmética do `t"..."` só onde ela faz sentido. Em texto
corrido uma interpolação continua entrando crua, que é o que se quer num nome
de aluno ou num número de versão.
"""
function _fatiar_matematica(s::AbstractString)
    fatias = Tuple{Symbol,String}[]
    buf = IOBuffer()
    i, n = firstindex(s), lastindex(s)
    fecha_texto() = (t = String(take!(buf)); isempty(t) || push!(fatias, (:texto, t)))

    while i <= n
        c = s[i]
        j = i < n ? nextind(s, i) : nothing

        if c == '\\' && j !== nothing
            d = s[j]
            if d == '[' || d == '('
                fim = d == '[' ? "\\]" : "\\)"
                k = findnext(fim, s, j)
                if k !== nothing
                    fecha_texto()
                    push!(fatias, (:math, String(s[i:last(k)])))
                    i = nextind(s, last(k)); continue
                end
            end
            print(buf, c, d)              # a barra protege o próximo caractere
            i = nextind(s, j); continue
        end

        if c == '$'
            duplo = j !== nothing && s[j] == '$'
            delim = duplo ? "\$\$" : "\$"
            inicio = duplo ? (j < n ? nextind(s, j) : nothing) : j
            k = inicio === nothing ? nothing : findnext(delim, s, inicio)
            if k !== nothing
                fecha_texto()
                push!(fatias, (:math, String(s[i:last(k)])))
                i = last(k) < n ? nextind(s, last(k)) : nextind(s, last(k)); continue
            end
        end

        print(buf, c)
        i = nextind(s, i)
    end
    fecha_texto()
    return fatias
end

"""
    _itens_com_valores(template, avaliar) -> itens

Monta os itens do `t"..."` para um template conhecido só em tempo de execução
(o corpo da prova), trocando o código-fonte de cada interpolação pelo valor que
`avaliar` devolve. É o que faz o corpo e o `t"..."` seguirem a mesma regra.
"""
function _itens_com_valores(template::AbstractString, avaliar)
    itens = Any[]
    for it in _build_items(template)
        tag = it[1]
        if tag === :term
            _, sinal, codigo, fator = it
            push!(itens, (:term, sinal, avaliar(codigo), fator))
        elseif tag === :inline
            _, codigo, sinal, mostrar, fator = it
            push!(itens, (:inline, avaliar(codigo), sinal, mostrar, fator))
        else
            push!(itens, it)
        end
    end
    return itens
end

# -----------------------------------------------------------------------------
#  O macro
# -----------------------------------------------------------------------------
"""
    t"..."

String de template para expressões LaTeX com coeficientes variáveis. Veja o
cabeçalho de `src/tstring.jl` para a lista de ajustes automáticos.
"""
macro t_str(template::String)
    elems = Any[]
    for it in _build_items(template)
        tag = it[1]
        if tag === :term
            _, sgn, exprstr, factor = it
            push!(elems, Expr(:tuple, QuoteNode(:term), sgn, esc(Meta.parse(exprstr)), factor))
        elseif tag === :inline
            _, exprstr, sinal, mostrar, fator = it
            push!(elems, Expr(:tuple, QuoteNode(:inline), esc(Meta.parse(exprstr)),
                              sinal, mostrar, fator))
        else
            push!(elems, Expr(:tuple, QuoteNode(tag), it[2]))
        end
    end
    return Expr(:call, _assemble_t, Expr(:tuple, elems...))
end
