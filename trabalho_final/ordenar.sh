#!/usr/bin/env bash
# =====================================================================
# Trabalho Final de TESC - Atividade (c): Ordenação por tamanho
# Integrantes: David Cubric, Eduardo Bensabat, Leonardo de Barros
#
# Uso: bash ordenar.sh [diretorio]
#   Lista os arquivos das pastas criadas pela atividade (a), do maior
#   para o menor. Só funciona se a atividade (a) tiver sido realizada
#   no diretório (existência do arquivo .organizacao_tesc).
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
dir="$(realpath "$dir")"

# Monta o vetor com as pastas criadas pela atividade (a)
pastas=()
while IFS= read -r pasta; do
    [[ -d "$dir/$pasta" ]] && pastas+=("$dir/$pasta")
done < "$dir/$MARCADOR"

if [[ ${#pastas[@]} -eq 0 ]]; then
    echo "Nenhuma pasta da atividade (a) foi encontrada."
    exit 0
fi

printf '%12s  %8s  %s\n' "BYTES" "TAMANHO" "ARQUIVO"
printf '%12s  %8s  %s\n' "------------" "--------" "-------"

# find  : imprime "tamanho<TAB>caminho" de cada arquivo, terminado por \0
# sort  : -z registros separados por \0; -t TAB separa os campos;
#         -k1,1nr ordena pelo 1º campo, numérico (n) e decrescente (r)
# while : lê cada registro e formata a saída; numfmt converte os bytes
#         para unidade legível (K, M, G)
find "${pastas[@]}" -type f -printf '%s\t%p\0' |
    sort -z -t $'\t' -k1,1nr -k2,2 |
    while IFS=$'\t' read -r -d '' bytes caminho; do
        legivel=$(numfmt --to=iec-i --suffix=B "$bytes")
        printf '%12d  %8s  %s\n' "$bytes" "$legivel" "${caminho#"$dir"/}"
    done
