# Makefile do Trabalho 3 - df em C e em Shell Script
#
#   make         compila a versão em C (c/df) e prepara a versão em shell
#                (sh/df.sh: permissão de execução + verificação de sintaxe)
#   make test    faz o mesmo e roda a bateria de testes, que compara as duas
#                versões com o df do sistema
#   make clean   apaga o binário

CC = gcc
CFLAGS = -Wall -Wextra -O2

FONTES = $(wildcard c/*.c)
CABECALHOS = $(wildcard c/*.h)
BINARIO = c/df
SCRIPT = sh/df.sh
TESTADOR = testes/rodar_testes.sh

all: $(BINARIO) script

# Os .c são compilados juntos num único binário. Qualquer .h alterado
# também força recompilar.
$(BINARIO): $(FONTES) $(CABECALHOS)
	$(CC) $(CFLAGS) -o $@ $(FONTES)

# chmod +x  permite rodar como ./sh/df.sh
# bash -n   só verifica a sintaxe, sem executar
# shellcheck (opcional) faz a análise estática, se estiver instalado
script:
	chmod +x $(SCRIPT) $(TESTADOR)
	@bash -n $(SCRIPT) && bash -n $(TESTADOR)
	@if command -v shellcheck > /dev/null; then shellcheck $(SCRIPT) $(TESTADOR); fi
	@echo "$(SCRIPT) pronto (sintaxe verificada)"

# Para testar só uma das versões:  ./testes/rodar_testes.sh c   (ou sh)
test: all
	./$(TESTADOR)

clean:
	rm -f $(BINARIO)

.PHONY: all script test clean
