#!/bin/bash
#
# Trabalho 3 - Comando Linux em Shell Script: o utilitário df
#
# Mesma ideia e mesma estrutura da versão em C (c/df.c): mostra o espaço
# total, usado e disponível de cada sistema de arquivos montado (ou daqueles
# onde estão os ARQUIVOS passados), com a saída e as mensagens de erro do df
# do GNU coreutils.
#
# Uso: ./sh/df.sh [OPÇÃO]... [ARQUIVO]...
#
# Opções implementadas (6):
#   -a, --all             inclui pseudo-sistemas de arquivos e duplicados
#   -h, --human-readable  tamanhos legíveis em potências de 1024 (7.8G)
#   -i, --inodes          mostra inodes em vez de blocos
#   -k                    tamanhos em blocos de 1K (o padrão)
#   -m                    tamanhos em blocos de 1M
#   -T, --print-type      mostra o tipo do sistema de arquivos
#
# O shell não faz chamadas de sistema sozinho, então cada uma vira um comando:
#   statvfs()      ->  stat -f -c '%S %b %f %a %c %d'
#   stat()         ->  stat -L -c %d      (número do dispositivo)
#   realpath()     ->  realpath -e
#   getopt_long()  ->  getopt (util-linux, usa a mesma função da glibc, por
#                      isso as mensagens de opção inválida são as mesmas)
#
# Base teórica: Aula 07, slides 24-25 (o comando df e as opções -h, -k, -m);
# Aula 06, slides 20-24 (dispositivos e montagem) e slide 28 (inode);
# Aula 10 (programação em shell).
#
# Status de saída: 0 = ok; 1 = erro.

PROG=$0
status=0

erro() { printf '%s: %s\n' "$PROG" "$1" >&2; }

# ===========================================================================
# Opções
# ===========================================================================

op_todos=0          # -a
op_humano=0         # -h
op_inodes=0         # -i
op_tipo=0           # -T
bloco=1024          # -k: 1024 bytes   -m: 1048576 bytes
listados=0          # vieram ARQUIVOS na linha de comando

# ===========================================================================
# Tabela de saída
#
# Colunas: Filesystem [Type] Tamanho Usado Disponível Uso% Mounted on
# ===========================================================================

celulas=()          # a tabela, linha por linha (linha * ncol + coluna)
largura=()          # largura de cada coluna
a_direita=()        # 1 = número (alinhado à direita)
ncol=0

# Acrescenta uma linha e alarga as colunas se precisar. Caracteres de
# controle (\n, \t...) viram '?' para não bagunçar a tabela.
adicionar_linha() {
    local c t
    for (( c = 0; c < ncol; c++ )); do
        t=${1//[$'\001'-$'\037'$'\177']/?}
        shift
        celulas+=("$t")
        (( ${#t} > largura[c] )) && largura[c]=${#t}
    done
}

# Cabeçalho e larguras mínimas (as mesmas do df original).
cabecalho() {
    local t=(Filesystem)
    largura=(14) a_direita=(0)
    if (( op_tipo )); then
        t+=(Type); largura+=(4); a_direita+=(0)
    fi
    if (( op_inodes )); then
        t+=(Inodes IUsed IFree IUse%)
    elif (( op_humano )); then
        t+=(Size Used Avail Use%)
    elif (( bloco == 1024 )); then
        t+=(1K-blocks Used Available Use%)
    else
        t+=(1M-blocks Used Available Use%)
    fi
    largura+=(5 5 5 4 0) a_direita+=(1 1 1 1 0)
    t+=("Mounted on")
    ncol=${#t[@]}
    adicionar_linha "${t[@]}"
}

# Texto à esquerda é completado com espaços (menos na última coluna);
# números recebem os espaços na frente.
imprimir_tabela() {
    local saida="" l c t pad nlin=$(( ${#celulas[@]} / ncol ))
    for (( l = 0; l < nlin; l++ )); do
        for (( c = 0; c < ncol; c++ )); do
            t=${celulas[l * ncol + c]}
            printf -v pad '%*s' $(( largura[c] - ${#t} )) ''
            (( c )) && saida+=" "
            if (( a_direita[c] )); then
                saida+="$pad$t"
            elif (( c == ncol - 1 )); then
                saida+=$t
            else
                saida+="$t$pad"
            fi
        done
        saida+=$'\n'
    done
    printf '%s' "$saida"
}

# Nome de arquivo nas mensagens de erro, como o df faz: entre aspas simples
# só se tiver algo especial para o shell (espaço, ':', '$'...).
# Ex.: naoexiste -> naoexiste      a b -> 'a b'
aspas() {
    local s=$1 i c cod precisa=0
    [[ -z $s || $s == [#~]* ]] && precisa=1
    for (( i = 0; i < ${#s}; i++ )); do
        c=${s:i:1}
        case $c in
            [A-Za-z0-9%+,./_@#~-]|"]") ;;
            *)  printf -v cod '%d' "'$c"        # "ç" e outros não-ASCII são seguros
                (( cod >= 128 )) || precisa=1 ;;
        esac
    done
    if (( precisa )); then
        R="'${s//\'/\'\\\'\'}'"     # aspa dentro: fecha, \' e reabre
    else
        R=$s
    fi
}

# ===========================================================================
# Formatação dos números (resultado na variável R)
# ===========================================================================

# -h: escreve BYTES escolhendo a unidade (K, M, G...) sozinho.
# Sempre arredonda PARA CIMA; abaixo de 10 mostra uma casa decimal (7.8G).
escala_auto() {
    local bytes=$1 e=0 div=1 letras=" KMGTPEZY"
    while (( bytes / div >= 1024 && e < 8 )); do
        div=$(( div * 1024 ))
        e=$(( e + 1 ))
    done

    local inteiro=$(( bytes / div )) resto=$(( bytes % div ))
    if (( e > 0 && inteiro < 10 )); then
        local decimos=$(( 10 * inteiro + (10 * resto + div - 1) / div ))   # teto de 10x
        if (( decimos >= 100 )); then
            R=10
        else
            R="$(( decimos / 10 )).$(( decimos % 10 ))"
        fi
    else
        local q=$(( inteiro + (resto != 0) ))
        if (( e > 0 && q == 1024 && e < 8 )); then      # 1023.5K vira 1.0M
            e=$(( e + 1 ))
            R=1.0
        else
            R=$q
        fi
    fi
    (( e )) && R+=${letras:e:1}
}

# Texto de um valor medido em unidades de DE bytes; PARA = unidade de saída.
texto_valor() {     # texto_valor VALOR DE PARA
    local v=$1 de=$2 para=$3 sinal=""
    if (( v < 0 )); then            # ex.: inodes "usados" negativos no 9p do WSL
        sinal=-
        v=$(( -v ))
    fi
    local bytes=$(( v * de ))
    if (( op_humano )); then
        escala_auto "$bytes"
    else
        R=$(( bytes / para + (bytes % para != 0) ))     # teto da divisão
    fi
    R=$sinal$R
}

# Use%: usado / (usado + disponível), arredondado para cima.
# A reserva do root fica fora da conta, então 100% = "não cabe mais nada".
percentual() {      # percentual USADO DISPONÍVEL
    local num=$(( $1 * 100 )) den=$(( $1 + $2 ))
    if (( den == 0 )); then
        R=-
        return
    fi
    if (( den < 0 )); then
        num=$(( -num ))
        den=$(( -den ))
    fi
    local pct=$(( num / den + (num > 0 && num % den != 0) ))
    if (( pct < 0 )); then R=-; else R="$pct%"; fi
}

# ===========================================================================
# Tabela de montagens (/proc/self/mountinfo)
#
#   80 65 8:48 / / rw,relatime - ext4 /dev/sdd rw,discard
#   id pai maj:min raiz ponto opções - tipo origem opções
# Espaços nos nomes vêm como "\040" (octal); "C:\" vem como "C:\134".
# ===========================================================================

M_DISP=() M_PONTO=() M_RAIZ=() M_TIPO=() M_DEV=() M_FICT=() M_DESC=()

desfazer_octal() {  # "\040" -> " "  (o %b do printf entende "\0040")
    R=$1
    [[ $R == *\\* ]] && printf -v R '%b' "${R//\\/\\0}"
}

# Pseudo-FS (sem espaço em disco, só informação do kernel): só aparecem
# com -a ou quando pedidos (df /proc).
eh_ficticio() {
    case $1 in
        autofs|proc|subfs|debugfs|devpts|fusectl|fuse.portal|mqueue|rpc_pipefs|sysfs|\
devfs|kernfs|ignore|devtmpfs|squashfs) return 0 ;;
    esac
    return 1
}

ler_montagens() {
    local linha c traco n maj min
    if [ ! -r /proc/self/mountinfo ]; then
        erro "cannot read table of mounted file systems: No such file or directory"
        exit 1
    fi
    while IFS= read -r linha; do
        read -r -a c <<< "$linha"
        traco=6                             # campos opcionais terminam no "-"
        while (( traco < ${#c[@]} )) && [[ ${c[traco]} != - ]]; do
            traco=$(( traco + 1 ))
        done
        (( traco + 2 < ${#c[@]} )) || continue
        [[ ${c[2]} =~ ^([0-9]+):([0-9]+)$ ]] || continue
        maj=${BASH_REMATCH[1]} min=${BASH_REMATCH[2]}

        n=${#M_DISP[@]}
        desfazer_octal "${c[3]}"; M_RAIZ[n]=$R
        desfazer_octal "${c[4]}"; M_PONTO[n]=$R
        desfazer_octal "${c[traco + 1]}"; M_TIPO[n]=$R
        desfazer_octal "${c[traco + 2]}"; M_DISP[n]=$R
        # mesmo número que o stat() devolve em st_dev (makedev da glibc)
        M_DEV[n]=$(( ((maj & 0xfffff000) << 32) | ((maj & 0xfff) << 8)
                     | ((min & 0xffffff00) << 12) | (min & 0xff) ))
        M_FICT[n]=0 M_DESC[n]=0
        eh_ficticio "${M_TIPO[n]}" && M_FICT[n]=1
    done < /proc/self/mountinfo
}

# Sem -a, cada dispositivo aparece uma vez só (/dev/sdd está em "/" e em
# "/mnt/wslg/distro"). Entre duas montagens do mesmo dispositivo, a nova toma
# o lugar da antiga se: tem '/' no nome e a antiga não; ou o ponto de
# montagem é mais curto (e não é subdiretório via bind); ou foi montada por
# cima do mesmo diretório.
remover_duplicatas() {
    local i j d medida=() nova_vence
    for (( i = 0; i < ${#M_DISP[@]}; i++ )); do
        (( M_FICT[i] )) && continue
        d=$(stat -L -c %d -- "${M_PONTO[i]}" 2> /dev/null) || continue
        M_DEV[i]=$d
        medida[i]=1
        for (( j = 0; j < i; j++ )); do
            [[ ${medida[j]:-0} == 1 && ${M_DESC[j]} == 0 && ${M_DEV[j]} == "$d" ]] || continue
            nova_vence=0
            if [[ ${M_DISP[i]} == */* && ${M_DISP[j]} != */* ]]; then
                nova_vence=1
            elif (( ${#M_PONTO[j]} > ${#M_PONTO[i]} && !(${#M_RAIZ[j]} < ${#M_RAIZ[i]}) )); then
                nova_vence=1
            elif [[ ${M_DISP[j]} != "${M_DISP[i]}" && ${M_PONTO[j]} == "${M_PONTO[i]}" ]]; then
                nova_vence=1
            fi
            if (( nova_vence )); then       # a vencedora fica na posição da antiga
                M_DISP[j]=${M_DISP[i]} M_PONTO[j]=${M_PONTO[i]}
                M_RAIZ[j]=${M_RAIZ[i]} M_TIPO[j]=${M_TIPO[i]}
            fi
            M_DESC[i]=1
            break
        done
    done
}

# ===========================================================================
# Uma linha da tabela
# ===========================================================================

algum=0             # alguma linha foi para a tabela?

# stat -f é o statvfs(): %S tamanho do bloco, %b total de blocos, %f livres
# (inclui a reserva do root), %a disponíveis para usuário comum, %c total de
# inodes, %d inodes livres.
linha() {           # linha ÍNDICE_DA_MONTAGEM ONDE TODOS
    local m=$1 onde=$2 todos=$3
    (( M_FICT[m] && !op_todos && !listados )) && return

    local saida unid bs blocos livres disp inodes ilivres desconhecido=0
    [[ $onde == - ]] && onde=./-            # para o stat, "-" sozinho é a entrada padrão
    if saida=$(LC_ALL=C stat -f -c '%S %s %b %f %a %c %d' -- "$onde" 2>&1); then
        read -r unid bs blocos livres disp inodes ilivres <<< "$saida"
        (( unid == 0 )) && unid=$bs
    else
        local msg=${saida##*: }
        # montagem inacessível: com -a vira linha de "-", sem -a some
        if (( todos )) && [[ $msg == "Permission denied" || $msg == "No such file or directory" ]]; then
            (( op_todos )) || return
            desconhecido=1
        else
            aspas "$2"
            erro "$R: $msg"
            status=1
            return
        fi
    fi
    (( !desconhecido && blocos == 0 && !op_todos && !listados )) && return   # FS vazio
    algum=1

    local total usado livre de para
    if (( op_inodes )); then
        total=$inodes usado=$(( inodes - ilivres )) livre=$ilivres de=1 para=1
    else
        total=$blocos usado=$(( blocos - livres )) livre=$disp de=$unid para=$bloco
    fi

    local t=("${M_DISP[m]}")
    if (( desconhecido )); then
        (( op_tipo )) && t+=(-)
        t+=(- - - -)
    else
        (( op_tipo )) && t+=("${M_TIPO[m]}")
        texto_valor "$total" "$de" "$para"; t+=("$R")
        texto_valor "$usado" "$de" "$para"; t+=("$R")
        texto_valor "$livre" "$de" "$para"; t+=("$R")
        percentual "$usado" "$livre"; t+=("$R")
    fi
    t+=("${M_PONTO[m]}")
    adicionar_linha "${t[@]}"
}

# ===========================================================================
# df ARQUIVO: em qual montagem ele está?
# ===========================================================================

processar_arquivo() {   # processar_arquivo ARQUIVO DEV_DO_ARQUIVO
    local arq=$1 dev=$2 melhor=-1 i real d p len melhor_len=0 n=${#M_DISP[@]}

    # "df /dev/sdd" (dispositivo de bloco): a montagem DELE, com o ponto mais curto
    if [[ -b $arq || -c $arq ]]; then
        real=$(realpath -e -- "$arq" 2> /dev/null)
        for (( i = 0; i < n; i++ )); do
            [[ ${M_DISP[i]} == /* ]] || continue
            d=$(realpath -e -- "${M_DISP[i]}" 2> /dev/null) || continue
            if [[ $d == "$real" ]] && (( melhor < 0 || ${#M_PONTO[i]} < ${#M_PONTO[melhor]} )); then
                melhor=$i
            fi
        done
        if (( melhor >= 0 )); then
            linha "$melhor" "${M_PONTO[melhor]}" 0
            return
        fi
    fi

    # arquivo comum: o ponto de montagem mais longo que é prefixo do caminho
    # real (sem links), conferindo que o dispositivo bate
    [[ $arq == - ]] && real=$(realpath -e -- ./-) || real=$(realpath -e -- "$arq" 2> /dev/null)
    for (( i = 0; i < n; i++ )); do
        [ -n "$real" ] || break
        p=${M_PONTO[i]}
        len=${#p}
        (( melhor >= 0 && !M_FICT[melhor] && M_FICT[i] )) && continue  # pseudo-FS não toma o lugar
        if (( len >= melhor_len && len <= ${#real} )) \
           && { (( len == 1 )) || [[ $real == "$p" || $real == "$p"/* ]]; }; then
            melhor=$i
            melhor_len=$len
        fi
    done
    if (( melhor >= 0 )) && [[ $(stat -L -c %d -- "${M_PONTO[melhor]}" 2> /dev/null) != "$dev" ]]; then
        melhor=-1
    fi
    # senão, procura pelo número do dispositivo
    for (( i = 0; melhor < 0 && i < n; i++ )); do
        if [[ ${M_DEV[i]} == "$dev" && $(stat -L -c %d -- "${M_PONTO[i]}" 2> /dev/null) == "$dev" ]]; then
            melhor=$i
        fi
    done

    (( melhor >= 0 )) && linha "$melhor" "$arq" 0
}

# ===========================================================================
# Programa principal
# ===========================================================================

# 1. Opções. O getopt reorganiza tudo em "-opção ... -- arquivos" e já
#    imprime "invalid option -- 'z'" etc. com o nome do programa (-n).
ARGS=$(getopt -n "$PROG" -o 'ahikmT' -l 'all,human-readable,inodes,print-type' -- "$@") || {
    printf "Try '%s --help' for more information.\n" "$PROG" >&2
    exit 1
}
eval set -- "$ARGS"

while true; do
    case $1 in
        -a|--all) op_todos=1 ;;
        -h|--human-readable) op_humano=1 ;;
        -i|--inodes) op_inodes=1 ;;
        -k) op_humano=0 bloco=1024 ;;       # a última opção de tamanho é a que vale
        -m) op_humano=0 bloco=1048576 ;;
        -T|--print-type) op_tipo=1 ;;
        --) shift; break ;;
    esac
    shift
done

# 2. stat de cada ARQUIVO; quem não existe é reportado e pulado.
arquivos=("$@")
devs=()
for (( i = 0; i < ${#arquivos[@]}; i++ )); do
    caminho=${arquivos[i]}
    [[ $caminho == - ]] && caminho=./-
    if saida=$(LC_ALL=C stat -L -c %d -- "$caminho" 2>&1); then
        devs[i]=$saida
    else
        aspas "${arquivos[i]}"
        erro "$R: ${saida##*: }"
        status=1
        devs[i]=""
    fi
done

ler_montagens
cabecalho

# 3. Linhas: dos ARQUIVOS pedidos, ou de todas as montagens.
if (( ${#arquivos[@]} > 0 )); then
    listados=1
    for (( i = 0; i < ${#arquivos[@]}; i++ )); do
        [ -n "${devs[i]}" ] && processar_arquivo "${arquivos[i]}" "${devs[i]}"
    done
else
    (( op_todos )) || remover_duplicatas
    for (( i = 0; i < ${#M_DISP[@]}; i++ )); do
        (( M_DESC[i] )) || linha "$i" "${M_PONTO[i]}" 1
    done
fi

# 4. Imprime (se nenhum arquivo deu certo, não imprime nem o cabeçalho).
(( algum )) && imprimir_tabela
exit "$status"
