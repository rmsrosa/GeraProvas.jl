# =============================================================================
#  compilar.jl -- chamada opcional ao LaTeX
# =============================================================================

"""
    compilar_tex(texpath; limpar=true) -> Bool

Compila `texpath` com `latexmk` (preferido) ou `pdflatex` (duas passadas).
Devolve `true` se o PDF foi gerado. Sem compilador instalado, apenas avisa.
"""
function compilar_tex(texpath::AbstractString; limpar::Bool = true)
    dir  = dirname(abspath(texpath))
    file = basename(texpath)
    try
        if Sys.which("latexmk") !== nothing
            run(Cmd(`latexmk -pdf -interaction=nonstopmode -halt-on-error $file`, dir = dir))
            limpar && run(Cmd(`latexmk -c $file`, dir = dir))
        elseif Sys.which("pdflatex") !== nothing
            for _ in 1:2   # duas passadas para acertar referências/versões
                run(Cmd(`pdflatex -interaction=nonstopmode -halt-on-error $file`, dir = dir))
            end
        else
            @warn "Nenhum compilador LaTeX (latexmk/pdflatex) encontrado. " *
                  "O arquivo .tex foi gerado; compile-o manualmente."
            return false
        end
        return true
    catch e
        @warn "Falha ao compilar $file. Confira o .log correspondente em $dir. Erro: $e"
        return false
    end
end

const _compilar = compilar_tex
