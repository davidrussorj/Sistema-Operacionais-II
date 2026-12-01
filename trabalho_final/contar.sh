#!/usr/bin/env bash
# =====================================================================
# Trabalho Final de TESC - Atividade (b): Contagem de arquivos
# Integrantes: David Cubric, Eduardo Bensabat, Leonardo de Barros
#
# Uso: bash contar.sh [diretorio]
#   Mostra quantos arquivos existem em cada pasta criada pela atividade
#   (a) no diretório informado. Só funciona se a atividade (a) tiver
#   sido realizada nele (existência do arquivo .organizacao_tesc).
# =====================================================================

MARCADOR=".organizacao_tesc"

dir="${1:-}"
if [[ -z "$dir" ]]; then
    read -rp "Diretório organizado na atividade (a): " dir
fi
dir="${dir/#\~/$HOME}"

if [[ ! -f "$dir/$MARCADOR" ]]; then
    echo "A atividade (a) ainda não foi realizada em '$dir'. Execute-a primeiro." >&2
    exit 2
fi

total=0
printf '%-20s %10s\n' "PASTA" "ARQUIVOS"
printf '%-20s %10s\n' "--------------------" "----------"

# O marcador tem uma pasta por linha
while IFS= read -r pasta; do
    [[ -d "$dir/$pasta" ]] || continue      # pasta apagada depois da (a)

    # -printf '.' escreve um ponto por arquivo e wc -c conta os pontos.
    # Assim nomes com quebra de linha não atrapalham (wc -l contaria errado).
    qtd=$(find "$dir/$pasta" -type f -printf '.' | wc -c)

    printf '%-20s %10d\n' "$pasta/" "$qtd"
    total=$((total + qtd))
done < "$dir/$MARCADOR"

printf '%-20s %10s\n' "--------------------" "----------"
printf '%-20s %10d\n' "TOTAL" "$total"
