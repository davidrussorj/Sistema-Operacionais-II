#!/usr/bin/env bash
# =====================================================================
# Trabalho Final de TESC - Programa principal (menu)
# Integrantes: David Cubric, Eduardo Bensabat, Leonardo de Barros
#
# Uso: bash trabalho.sh
#   Pergunta ao usuário qual(is) atividade(s) executar e chama o script
#   de cada uma. Todos os scripts devem estar na mesma pasta deste.
#   Rode SEM sudo: com sudo o "~" vira /root e o root lê qualquer
#   arquivo, o que muda o resultado de (a)-(d). Para a atividade (e)
#   medir o disco de todos os usuários, rode à parte:
#   sudo bash recursos.sh
# =====================================================================

PASTA="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
MARCADOR=".organizacao_tesc"
dir_organizado=""     # diretório organizado na atividade (a) nesta sessão

mostrar_menu() {
    cat <<'EOF'

==================== TRABALHO FINAL DE TESC ====================
  a) Organizar arquivos de um diretório por extensão
  b) Contar arquivos em cada pasta criada         (requer a)
  c) Listar arquivos por tamanho, decrescente     (requer a)
  d) Cópia de segurança com relatório
  e) Consumo de recursos por usuário (com log)
  t) Todas as atividades
  q) Sair
================================================================
EOF
}

# Para (b) e (c): usa o diretório organizado nesta sessão. Se a (a)
# não rodou nesta sessão, pergunta o diretório e confere se ela já foi
# feita nele antes (arquivo marcador).
obter_dir_organizado() {
    [[ -n "$dir_organizado" ]] && return 0
    local d
    read -rp "Diretório que foi organizado na atividade (a): " d
    d="${d/#\~/$HOME}"
    if [[ -n "$d" && -f "$d/$MARCADOR" ]]; then
        dir_organizado="$(realpath "$d")"
        return 0
    fi
    echo "A atividade (a) não foi realizada nesse diretório. Execute a atividade (a) primeiro."
    return 1
}

executar() {
    case "$1" in
        a)
            local d
            read -rp "Diretório a organizar: " d
            d="${d/#\~/$HOME}"
            if [[ -z "$d" ]]; then
                echo "Nenhum diretório informado."
                return
            fi
            # Esquece a pasta organizada antes: se esta (a) falhar, (b) e
            # (c) não podem continuar usando a pasta de uma (a) anterior
            dir_organizado=""
            if bash "$PASTA/organizar.sh" "$d" && [[ -f "$d/$MARCADOR" ]]; then
                dir_organizado="$(realpath "$d")"
            fi
            ;;
        b) obter_dir_organizado && bash "$PASTA/contar.sh" "$dir_organizado" ;;
        c) obter_dir_organizado && bash "$PASTA/ordenar.sh" "$dir_organizado" ;;
        d) bash "$PASTA/backup.sh" ;;
        e) bash "$PASTA/recursos.sh" ;;
    esac
}

titulo() {
    case "$1" in
        a) echo "(a) Organização de arquivos" ;;
        b) echo "(b) Contagem de arquivos" ;;
        c) echo "(c) Ordenação por tamanho" ;;
        d) echo "(d) Cópia de segurança" ;;
        e) echo "(e) Consumo de recursos por usuário" ;;
    esac
}

while true; do
    mostrar_menu
    read -rp "Escolha uma ou mais atividades (ex.: a b c): " escolha || exit 0
    escolha="${escolha,,}"                 # aceita maiúsculas

    # Aceita "a b c", "a,b,c" ou "abc": pega letra por letra
    opcoes=$(grep -o '[[:alnum:]]' <<< "$escolha" | sort -u)

    if [[ -z "$opcoes" ]]; then
        echo "Nenhuma opção informada."
        continue
    fi

    invalidas=$(grep -v '^[a-eqt]$' <<< "$opcoes" | tr '\n' ' ')
    if [[ -n "$invalidas" ]]; then
        echo "Opção(ões) inválida(s): $invalidas"
        continue
    fi

    # O "q" é conferido antes de trocar "t" por a..e, senão "tq" perderia o q
    sair=0
    grep -qx 'q' <<< "$opcoes" && sair=1
    grep -qx 't' <<< "$opcoes" && opcoes=$'a\nb\nc\nd\ne'

    # sort -u já deixou em ordem alfabética, então (a) sempre roda antes
    # de (b) e (c) quando escolhidas juntas
    for op in $(grep -v 'q' <<< "$opcoes"); do
        echo
        echo ">>> $(titulo "$op")"
        executar "$op"
    done

    if [[ $sair -eq 1 ]]; then
        echo "Saindo."
        exit 0
    fi
    read -rp $'\nPressione Enter para voltar ao menu...' _ || exit 0
done
