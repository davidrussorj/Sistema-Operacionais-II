#!/usr/bin/env bash
# =====================================================================
# Trabalho Final de TESC - Atividade (d): Cópia de segurança
# Integrantes: David Cubric, Eduardo Bensabat, Leonardo de Barros
#
# Uso: bash backup.sh [origem] [destino] [relatorio]
#   Copia todos os arquivos de <origem> (inclusive das subpastas) para
#   <destino>, mantendo a estrutura de pastas. Gera um relatório com:
#   arquivo, data/hora de criação, dono, se foi copiado e, se não foi,
#   o motivo.
#
#   Links simbólicos: o backup copia o CONTEÚDO apontado pelo link
#   (comportamento padrão do cp), para que o backup tenha os dados e não
#   só um atalho. Dono e data no relatório são os do próprio link.
#
#   Um item NÃO é copiado quando:
#   - o usuário não tem permissão de leitura nele;
#   - é uma subpasta sem permissão de leitura/acesso: ninguém (exceto o
#     root) sabe o que há dentro, então a própria pasta entra no
#     relatório;
#   - é um link quebrado, ou um link para pasta (não é seguido, para
#     evitar laços como um link que aponta para a pasta-mãe);
#   - o backup já tem uma versão igual ou mais nova (cópia incremental);
#   - o cp falha (disco cheio, sem permissão no destino...). Neste caso
#     o relatório traz a mensagem de erro do próprio cp.
# =====================================================================

erro() { echo "Erro: $*" >&2; exit 1; }

# --- 1. Lê os parâmetros (argumentos ou perguntas ao usuário) --------
origem="${1:-}"
destino="${2:-}"
relatorio="${3:-}"
[[ -z "$origem"    ]] && read -rp "Diretório de origem: " origem
[[ -z "$destino"   ]] && read -rp "Diretório de backup (destino): " destino
[[ -z "$relatorio" ]] && read -rp "Nome do arquivo de relatório: " relatorio
origem="${origem/#\~/$HOME}"
destino="${destino/#\~/$HOME}"
relatorio="${relatorio/#\~/$HOME}"

# --- 2. Validações ---------------------------------------------------
[[ -n "$origem" && -n "$destino" && -n "$relatorio" ]] || erro "todos os campos são obrigatórios."
[[ -d "$origem" ]]                || erro "'$origem' não é um diretório."
[[ -r "$origem" && -x "$origem" ]] || erro "sem permissão de leitura em '$origem'."
mkdir -p -- "$destino" 2>/dev/null || erro "não foi possível criar '$destino'."
[[ -w "$destino" ]]               || erro "sem permissão de escrita em '$destino'."

# O relatório também é validado aqui, antes das cópias, para não
# descobrir só no final que não dá para gravá-lo. Para "rel.txt" (sem
# barra) o dirname devolve ".", que é a pasta atual.
pasta_relatorio="$(dirname -- "$relatorio")"
[[ -d "$pasta_relatorio" ]] || erro "a pasta do relatório '$pasta_relatorio' não existe."
[[ -w "$pasta_relatorio" && -x "$pasta_relatorio" ]] || erro "sem permissão de escrita em '$pasta_relatorio'."
[[ ! -d "$relatorio" ]]     || erro "'$relatorio' é uma pasta; informe um nome de arquivo."
[[ ! -e "$relatorio" || -w "$relatorio" ]] || erro "sem permissão para sobrescrever '$relatorio'."

origem="$(realpath "$origem")"
destino="$(realpath "$destino")"
[[ "$origem" != "$destino" ]] || erro "origem e destino são o mesmo diretório."

# O relatório é montado num arquivo temporário e só no final vai para
# o nome escolhido. trap apaga o temporário mesmo se o script for
# interrompido (Ctrl+C).
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

# Data/hora no formato dd/mm/aaaa hh:mm:ss a partir de segundos (epoch)
formatar_data() { date -d "@$1" '+%d/%m/%Y %H:%M:%S'; }

linha() { printf '%s\n' "------------------------------------------------------------------------------------------------"; }
formato='%-40s  %-20s  %-12s  %-7s  %s\n'

{
    echo "RELATORIO DE COPIA DE SEGURANCA"
    echo "Gerado em    : $(date '+%d/%m/%Y %H:%M:%S')"
    echo "Executado por: $(whoami)"
    echo "Origem       : $origem"
    echo "Destino      : $destino"
    linha
    printf "$formato" "ARQUIVO" "CRIACAO" "PROPRIETARIO" "COPIADO" "MOTIVO"
    linha
} > "$tmp"

# --- 3. Copia arquivo por arquivo ------------------------------------
total=0
copiados=0
sem_data_criacao=0

# O find (no fim do laço) devolve três tipos de item:
#   - arquivos comuns e links simbólicos (-type f -o -type l);
#   - subpastas "fechadas" (sem permissão r ou x): -readable/-executable
#     testam a permissão do usuário atual e -prune impede o find de
#     tentar entrar nelas (o que daria "Permission denied" na tela).
# Se o destino estiver dentro da origem, o primeiro -prune faz o find
# pular essa pasta (senão o backup copiaria a si mesmo).
# sort -z deixa o relatório em ordem alfabética.
while IFS= read -r -d '' arq; do
    total=$((total + 1))
    rel="${arq#"$origem"/}"        # caminho relativo à origem
    alvo="$destino/$rel"

    # Nome que aparece no relatório: pasta termina com "/" e link
    # mostra para onde aponta, como no ls -l
    nome_rel="$rel"
    if [[ -L "$arq" ]]; then
        nome_rel="$rel -> $(readlink -- "$arq")"
    elif [[ -d "$arq" ]]; then
        nome_rel="$rel/"
    fi

    # stat %W = data de criação (birth) em segundos; vale 0 ou "-" quando
    # o sistema de arquivos não guarda essa informação. Nesse caso usamos
    # a data da última modificação (%Y) e marcamos com "*".
    nasc="$(stat -c '%W' -- "$arq")"
    if [[ "$nasc" =~ ^[0-9]+$ && "$nasc" -gt 0 ]]; then
        criacao="$(formatar_data "$nasc")"
    else
        criacao="$(formatar_data "$(stat -c '%Y' -- "$arq")")*"
        sem_data_criacao=1
    fi
    dono="$(stat -c '%U' -- "$arq")"

    # A ordem dos testes importa: -d e -e seguem o link, então os casos
    # de link (-L) são separados primeiro.
    motivo=""
    if [[ -L "$arq" && ! -e "$arq" ]]; then
        motivo="link quebrado (o destino do link não existe)"
    elif [[ -L "$arq" && -d "$arq" ]]; then
        motivo="link para pasta (não é seguido)"
    elif [[ -d "$arq" ]]; then
        motivo="sem permissão para ler a pasta"
    elif [[ ! -r "$arq" ]]; then
        motivo="sem permissão de leitura"
    elif [[ -e "$alvo" && ! "$arq" -nt "$alvo" ]]; then
        # -nt = "newer than". cp -p mantém a data de modificação, então
        # um arquivo que não mudou desde o último backup não é recopiado.
        motivo="backup já possui versão igual ou mais recente"
    else
        mkdir -p -- "$(dirname -- "$alvo")" 2>/dev/null
        # cp -p preserva permissões e datas. 2>&1 captura a mensagem de
        # erro; ${msg##*: } fica só com o final ("Permission denied"...)
        if ! msg="$(cp -p -- "$arq" "$alvo" 2>&1)"; then
            motivo="${msg##*: }"
            motivo="${motivo:-falha na cópia}"
        fi
    fi

    if [[ -z "$motivo" ]]; then
        copiados=$((copiados + 1))
        printf "$formato" "$nome_rel" "$criacao" "$dono" "SIM" "-" >> "$tmp"
    else
        printf "$formato" "$nome_rel" "$criacao" "$dono" "NAO" "$motivo" >> "$tmp"
    fi
done < <(find "$origem" \
             -path "$destino" -prune -o \
             -type d ! \( -readable -executable \) -prune -print0 -o \
             \( -type f -o -type l \) -print0 | sort -z)

# --- 4. Resumo e gravação do relatório -------------------------------
{
    linha
    echo "Total de itens: $total | Copiados: $copiados | Nao copiados: $((total - copiados))"
    if [[ $sem_data_criacao -eq 1 ]]; then
        echo "* O sistema de arquivos não informa a data de criação; foi usada a data da última modificação."
    fi
} >> "$tmp"

if ! cat "$tmp" > "$relatorio"; then
    erro "não foi possível gravar o relatório em '$relatorio'."
fi

cat "$relatorio"
echo
echo "Relatório salvo em: $(realpath "$relatorio")"
