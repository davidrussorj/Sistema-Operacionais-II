#!/bin/bash
#
# Trabalho 3 - testes automáticos
#
# Roda cada caso no df do sistema e na nossa versão e compara as três coisas
# que o enunciado pede iguais: a saída (stdout), as mensagens de erro
# (stderr) e o status de saída.
#
# Uso:
#   ./testes/rodar_testes.sh        testa as duas versões (C e shell)
#   ./testes/rodar_testes.sh c      só a versão em C
#   ./testes/rodar_testes.sh sh     só a versão em shell
#
# Dois cuidados:
#   - as mensagens começam com o nome do programa ("df: ..."); para comparar,
#     o df do sistema é chamado com o MESMO nome que o nosso (exec -a), então
#     os dois escrevem "./c/df: ..." ou "./sh/df.sh: ...";
#   - o espaço usado em "/" muda enquanto o computador trabalha, então um
#     caso que não bate é repetido até 5 vezes antes de contar como falha.

cd "$(dirname "$0")/.." || exit 1

DF_REAL=/usr/bin/df
[ -x "$DF_REAL" ] || DF_REAL=/bin/df
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Cada caso é a linha de argumentos, do jeito que se digitaria no terminal.
CASOS=(
    # as 6 opções, sozinhas e combinadas
    "" "-a" "-h" "-i" "-k" "-m" "-T"
    "-hT" "-iT" "-hi" "-ah" "-aT" "-ai" "-mT" "-a -h -i -T"
    "-hk" "-kh" "-hm" "-mk"                   # a última opção de tamanho vale
    "--all" "--human-readable" "--inodes" "--print-type" "--human" "--in"
    # arquivos e dispositivos
    "/" "." "/proc" "-a /proc" "/dev/null" "/dev/sdd" "testes/arquivo.txt"
    "\"testes/nome com espaço.txt\"" "/ /" "-h / /tmp" "-i /" "-hT ." "-- -h"
    # erros
    "naoexiste" "naoexiste /" "''" "\"a b\"" "a:b"
    "-z" "-hz" "--foo" "--all=x"
)

# Alguns casos também no locale C.
CASOS_LOCALE_C=("-h" "-T" "naoexiste" "-z")

PASSOU=0
FALHOU=0

# compara PROGRAMA ARGUMENTOS...: devolve 0 se tudo bateu
compara() {
    local prog=$1
    shift
    "$prog" "$@" > "$TMP/nosso.out" 2> "$TMP/nosso.err"
    echo "status $?" >> "$TMP/nosso.err"
    (exec -a "$prog" "$DF_REAL" "$@") > "$TMP/real.out" 2> "$TMP/real.err"
    echo "status $?" >> "$TMP/real.err"
    cmp -s "$TMP/real.out" "$TMP/nosso.out" && cmp -s "$TMP/real.err" "$TMP/nosso.err"
}

testar() {
    local prog=$1 caso=$2 locale=$3 args tentativa
    eval "args=($caso)"
    for tentativa in 1 2 3 4 5; do
        if LC_ALL=$locale compara "$prog" "${args[@]}"; then
            PASSOU=$((PASSOU + 1))
            return
        fi
    done
    FALHOU=$((FALHOU + 1))
    echo "FALHOU: $prog $caso ${locale:+(LC_ALL=$locale)}"
    diff <(cat "$TMP/real.out" "$TMP/real.err") <(cat "$TMP/nosso.out" "$TMP/nosso.err") \
        | sed 's/^/    /' | head -8
}

VERSOES=("${1:-c}")
[ $# -eq 0 ] && VERSOES=(c sh)

for v in "${VERSOES[@]}"; do
    case $v in
        c)  prog=./c/df ;;
        sh) prog=./sh/df.sh ;;
        *)  echo "Uso: $0 [c|sh]" >&2; exit 2 ;;
    esac
    if [ ! -x "$prog" ]; then
        echo "$prog não existe; rode 'make' antes" >&2
        exit 1
    fi
    echo "== $prog"
    antes=$FALHOU
    for caso in "${CASOS[@]}"; do
        testar "$prog" "$caso" "${LC_ALL:-}"
    done
    for caso in "${CASOS_LOCALE_C[@]}"; do
        testar "$prog" "$caso" C
    done
    [ "$FALHOU" -eq "$antes" ] && echo "   todos os casos iguais ao df do sistema"
done

echo
echo "Resumo: $PASSOU iguais, $FALHOU diferentes"
[ "$FALHOU" -eq 0 ]
