#!/usr/bin/env bash
# =====================================================================
# Trabalho Final de TESC - Atividade (a): Organização de arquivos
# Integrantes: David Cubric, Eduardo Bensabat, Leonardo de Barros
#
# Uso: bash organizar.sh [diretorio]
#   Move cada arquivo do diretório para uma subpasta de acordo com a
#   extensão. Imagens, áudios, vídeos e compactados são agrupados por
#   categoria; as demais extensões ganham uma pasta com o próprio nome
#   (pdf/, txt/, sh/...). Arquivos sem extensão vão para sem_extensao/.
#
#   Ao final, grava em <diretorio>/.organizacao_tesc a lista das pastas
#   usadas. Esse arquivo é o registro de que a atividade (a) foi feita
#   e é lido pelas atividades (b) e (c).
# =====================================================================

MARCADOR=".organizacao_tesc"

# Recebe a extensão (já em minúsculas) e devolve o nome da pasta destino
pasta_para_extensao() {
    case "$1" in
        jpg|jpeg|png|gif|bmp|svg|webp|tif|tiff|ico) echo "imagens" ;;
        mp3|wav|ogg|flac|aac|m4a)                   echo "audios" ;;
        mp4|mkv|avi|mov|wmv|webm)                   echo "videos" ;;
        zip|tar|gz|tgz|bz2|xz|rar|7z)               echo "compactados" ;;
        "")                                         echo "sem_extensao" ;;
        *)                                          echo "$1" ;;
    esac
}

# --- 1. Lê e valida o diretório -------------------------------------
dir="${1:-}"
if [[ -z "$dir" ]]; then
    read -rp "Diretório a organizar: " dir
fi
dir="${dir/#\~/$HOME}"          # o read não expande "~"; fazemos à mão

if [[ ! -d "$dir" ]]; then
    echo "Erro: '$dir' não é um diretório." >&2
    exit 1
fi
if [[ ! -w "$dir" || ! -x "$dir" ]]; then
    echo "Erro: sem permissão de escrita em '$dir'." >&2
    exit 1
fi
dir="$(realpath "$dir")"

# Impede organizar a pasta dos próprios scripts (eles seriam movidos)
pasta_scripts="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
if [[ "$dir" == "$pasta_scripts" ]]; then
    echo "Erro: não é possível organizar a pasta onde estão os scripts." >&2
    exit 1
fi

# --- 2. Lista os arquivos (só o nível de cima, sem entrar em subpastas)
# -print0 separa os nomes com o caractere nulo, então nomes com espaço
# ou quebra de linha não quebram o laço. mapfile guarda tudo num vetor
# antes de mover, para não alterar o diretório enquanto o find o lê.
mapfile -d '' arquivos < <(find "$dir" -maxdepth 1 -type f ! -name "$MARCADOR" -print0 | sort -z)

if [[ ${#arquivos[@]} -eq 0 ]]; then
    echo "Nenhum arquivo para organizar em '$dir'."
    exit 0
fi

echo "Organizando ${#arquivos[@]} arquivo(s) em $dir"
movidos=0
ignorados=0

# --- 3. Move cada arquivo para a pasta da sua extensão ---------------
for arq in "${arquivos[@]}"; do
    nome="$(basename "$arq")"

    # Extensão = o que vem depois do último ponto. "${nome#.}" tira o
    # ponto inicial de arquivos ocultos: ".bashrc" não tem extensão,
    # mas ".config.json" tem extensão "json".
    if [[ "${nome#.}" == *.* ]]; then
        ext="${nome##*.}"
        ext="${ext,,}"          # minúsculas: FOTO.JPG e foto.jpg juntos
    else
        ext=""
    fi
    pasta="$(pasta_para_extensao "$ext")"

    if ! mkdir -p -- "$dir/$pasta" 2>/dev/null; then
        echo "  [IGNORADO] $nome - não foi possível criar a pasta $pasta/"
        ignorados=$((ignorados + 1))
        continue
    fi
    if [[ -e "$dir/$pasta/$nome" ]]; then
        echo "  [IGNORADO] $nome - já existe um arquivo com esse nome em $pasta/"
        ignorados=$((ignorados + 1))
        continue
    fi
    if mv -- "$arq" "$dir/$pasta/"; then
        echo "  $nome -> $pasta/"
        echo "$pasta" >> "$dir/$MARCADOR"
        movidos=$((movidos + 1))
    else
        ignorados=$((ignorados + 1))
    fi
done

# --- 4. Registro para as atividades (b) e (c) ------------------------
# sort -u remove pastas repetidas (uma linha por arquivo movido)
if [[ -f "$dir/$MARCADOR" ]]; then
    sort -u -o "$dir/$MARCADOR" "$dir/$MARCADOR"
fi

echo
echo "Arquivos movidos: $movidos | Ignorados: $ignorados"
if [[ -f "$dir/$MARCADOR" ]]; then
    echo "Pastas criadas/usadas: $(tr '\n' ' ' < "$dir/$MARCADOR")"
fi
