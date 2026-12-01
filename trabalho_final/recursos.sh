#!/usr/bin/env bash
# =====================================================================
# Trabalho Final de TESC - Atividade (e): Consumo de recursos por usuário
# Integrantes: David Cubric, Eduardo Bensabat, Leonardo de Barros
#
# Uso: bash recursos.sh [raiz]        (recomendado: sudo bash recursos.sh)
#   Para cada usuário cadastrado (getent passwd) mostra:
#   - grupo principal e todos os grupos a que pertence (id);
#   - uso de disco: soma do espaço dos arquivos que pertencem ao usuário
#     dentro de <raiz> (padrão: /), sem entrar em outros sistemas de
#     arquivos (-xdev), então /proc, /sys e /mnt/* não são contados;
#   - memória RAM em uso: soma do RSS dos processos do usuário (ps);
#   - quantidade de processos em execução (ps).
#   O resultado aparece na tela e é acrescentado ao log conhecido
#   /var/log/tesc_recursos.log. Sem permissão para gravar lá (usuário
#   comum), o log vai para ~/tesc_recursos.log.
# =====================================================================

LOG="/var/log/tesc_recursos.log"
RAIZ="${1:-/}"

if ! touch "$LOG" 2>/dev/null; then
    echo "Aviso: sem permissão para gravar em $LOG (execute com sudo)."
    LOG="$HOME/tesc_recursos.log"
    echo "       O log será gravado em $LOG"
fi

# Converte KiB para unidade legível (ex.: 2048 -> 2.0MiB)
legivel() { numfmt --from-unit=1024 --to=iec-i --suffix=B "$1"; }

# Vetores associativos indexados pelo UID do usuário
declare -A disco ram procs

# --- 1. Disco: uma única passada do find por todo o sistema ----------
# %U = UID do dono, %k = espaço ocupado em KiB. O awk soma por UID.
# Erros de "permissão negada" vão para /dev/null (sem sudo, as pastas
# que o usuário não pode ler ficam de fora da conta).
echo "Calculando uso de disco em $RAIZ (pode levar alguns segundos)..."
while read -r uid kb; do
    disco[$uid]=$kb
done < <(find "$RAIZ" -xdev -printf '%U %k\n' 2>/dev/null |
         awk '{ soma[$1] += $2 } END { for (u in soma) print u, soma[u] }')

# --- 2. Memória e processos: uma linha por processo (UID e RSS em KiB)
while read -r uid rss; do
    ram[$uid]=$(( ${ram[$uid]:-0} + rss ))
    procs[$uid]=$(( ${procs[$uid]:-0} + 1 ))
done < <(ps -e -o uid=,rss=)

mem_total=$(awk '/^MemTotal:/ { print $2 }' /proc/meminfo)   # em KiB

# --- 3. Monta a tabela, mostrando na tela e gravando no log (tee -a) -
formato='%-18s %6s  %-16s %11s %11s %6s %6s  %s\n'
{
    echo "=================================================================================================="
    echo "CONSUMO DE RECURSOS POR USUARIO - $(date '+%d/%m/%Y %H:%M:%S') - host: $(hostname)"
    echo "Executado por: $(whoami) | Disco medido em: $RAIZ"
    [[ $EUID -ne 0 ]] && echo "Obs.: executado sem root - o uso de disco considera apenas as pastas legíveis por $(whoami)."
    echo "--------------------------------------------------------------------------------------------------"
    printf "$formato" "USUARIO" "UID" "GRUPO" "DISCO" "RAM" "%RAM" "PROCS" "GRUPOS"
    echo "--------------------------------------------------------------------------------------------------"

    # getent passwd lista todos os usuários (campos separados por ":")
    # nome:senha:UID:GID:descrição:home:shell  -> ordenado pelo UID
    while IFS=: read -r nome _ uid gid _ _ _; do
        grupo="$(id -gn "$nome" 2>/dev/null)"
        grupos="$(id -Gn "$nome" 2>/dev/null | tr ' ' ',')"
        kb_ram=${ram[$uid]:-0}
        pct_ram=$(awk -v r="$kb_ram" -v t="$mem_total" 'BEGIN { printf "%.1f", 100 * r / t }')

        printf "$formato" "$nome" "$uid" "${grupo:-$gid}" \
            "$(legivel "${disco[$uid]:-0}")" "$(legivel "$kb_ram")" \
            "$pct_ram" "${procs[$uid]:-0}" "$grupos"
    done < <(getent passwd | sort -t: -k3,3n)
    echo
} | tee -a "$LOG"

echo "Informações registradas em: $LOG"
