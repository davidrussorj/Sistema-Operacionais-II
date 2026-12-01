#!/usr/bin/env bash
# =====================================================================
# Trabalho Final de TESC - Script auxiliar para a apresentação
# Integrantes: David Cubric, Eduardo Bensabat, Leonardo de Barros
#
# Uso: bash criar_teste.sh [diretorio]     (padrão: ~/teste_tesc)
#   Cria um diretório com arquivos de vários tipos e tamanhos para
#   demonstrar as atividades (a), (b), (c) e (d). Inclui nomes com
#   espaço, extensões em maiúsculas, arquivo sem extensão, arquivo
#   oculto e um arquivo sem permissão de leitura (para mostrar o
#   motivo de não cópia no relatório do backup).
# =====================================================================

dir="${1:-$HOME/teste_tesc}"

if [[ -e "$dir" ]]; then
    echo "Erro: '$dir' já existe. Apague-o ou informe outro nome." >&2
    exit 1
fi
mkdir -p "$dir"

# head -c N /dev/urandom gera um arquivo com exatamente N bytes
head -c 250000  /dev/urandom > "$dir/relatorio anual.pdf"
head -c 80000   /dev/urandom > "$dir/apostila.PDF"
head -c 1200000 /dev/urandom > "$dir/foto praia.jpg"
head -c 640000  /dev/urandom > "$dir/logo.png"
head -c 30000   /dev/urandom > "$dir/icone.GIF"
head -c 3000000 /dev/urandom > "$dir/musica.mp3"
head -c 500000  /dev/urandom > "$dir/fotos.zip"
echo "lista de compras" > "$dir/notas.txt"
echo "anotações da aula" > "$dir/aula 01.txt"
echo "echo ola"          > "$dir/script.sh"
echo "sem extensão"      > "$dir/LEIAME"
echo "arquivo oculto"    > "$dir/.oculto"

mkdir -p "$dir/subpasta"
echo "arquivo dentro de subpasta" > "$dir/subpasta/interno.txt"

echo "conteúdo secreto" > "$dir/secreto.txt"
chmod 000 "$dir/secreto.txt"      # ninguém (exceto root) consegue ler

# Pasta sem permissão: o backup não consegue ver o que há dentro
mkdir -p "$dir/pasta_fechada"
echo "invisível" > "$dir/pasta_fechada/escondido.txt"
chmod 000 "$dir/pasta_fechada"

# Links simbólicos. Apontam para a subpasta porque a atividade (a) não
# mexe nela; um link para um arquivo do nível de cima quebraria
# quando a (a) movesse esse arquivo.
ln -s subpasta/interno.txt "$dir/atalho_interno"   # válido
ln -s nao_existe.txt       "$dir/link_quebrado"    # aponta para o nada
ln -s subpasta             "$dir/atalho_subpasta"  # link para pasta

echo "Ambiente de teste criado em $dir:"
ls -la "$dir"
echo
echo "Para apagar depois: chmod -R u+rwx '$dir' && rm -rf '$dir'"
