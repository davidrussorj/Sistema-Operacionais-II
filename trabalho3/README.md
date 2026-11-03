# Trabalho 3 - Comando Linux em C e em Shell Script: `df`

Trabalho da disciplina Tópicos Especiais em Sistemas Computacionais I / SO 2.

Enunciado: **"Trabalho 3 – Comando Linux em C ou em Shell Script"**
(`enunciado.pdf`, nesta pasta): desenvolver um utilitário do Linux com pelo
menos 5 parâmetros, com comportamento, saídas e mensagens de erro idênticos
aos do comando original. O grupo ficou com o **`df`** e fez as duas versões:

| Versão | Arquivo | Como roda |
|---|---|---|
| C | `c/df.c` | `./c/df [OPÇÃO]... [ARQUIVO]...` |
| Shell Script (bash) | `sh/df.sh` | `./sh/df.sh [OPÇÃO]... [ARQUIVO]...` |

As duas aceitam as mesmas **6 opções** (uma a mais que as 5 pedidas, para o
bônus):

| Opção | Forma longa | O que faz |
|---|---|---|
| `-a` | `--all` | inclui pseudo-sistemas de arquivos (`/proc`, `/sys`) e duplicados |
| `-h` | `--human-readable` | tamanhos legíveis em potências de 1024 (`7.8G`) |
| `-i` | `--inodes` | mostra inodes em vez de blocos |
| `-k` | | tamanhos em blocos de 1K (o padrão) |
| `-m` | | tamanhos em blocos de 1M |
| `-T` | `--print-type` | acrescenta a coluna do tipo (ext4, tmpfs...) |

O uso de cada uma, com exemplos, está no relatório (`relatorio.md`).

## Base teórica (Aulas 07 e 06)

- **Aula 07 - Comandos Básicos UNIX/Linux, Parte 2, slides 24-25**: o
  comando `df` "é utilizado para obter informações do espaço disponível em
  cada partição dos discos da máquina", com as opções `-h` ("mostra os
  valores em Kb, Mb ou Gb, de acordo com o valor"), `-k` (em Kb) e `-m` (em
  Mb), que estão entre as 6 implementadas. O slide 25 mostra as duas saídas
  que reproduzimos: a padrão (`Filesystem 1024-blocks Used Available Use%
  Mounted on`) e a do `df -h` (`Size Used Avail`).
- **Aula 06 - Manipulação de Arquivos, slides 20-24**: cada dispositivo
  aparece em `/dev` como um arquivo especial (de bloco ou de caractere), e
  *montar* um sistema de arquivos é anexá-lo num diretório, o *mount point*.
  As colunas `Filesystem` (o dispositivo) e `Mounted on` (o ponto de
  montagem) vêm daí, e é por isso que `df /dev/sdd` mostra o disco montado
  em `/`, e não o `/dev`.
- **Aula 06, slide 28 (inode)**: cada arquivo tem o seu inode, e um sistema
  de arquivos tem um número limitado deles. É o que `df -i` mostra.

Relação com o código: a tabela de montagens vem de `/proc/self/mountinfo`
(`ler_montagens`), o espaço de cada uma vem da chamada de sistema
`statvfs()` (`linha`), e `df ARQUIVO` usa `stat()` e `realpath()` para
descobrir em qual montagem o arquivo está (`processar_arquivo`).

## Início rápido

```sh
cd trabalho3
make
./c/df
./c/df -h
./c/df -i /
./c/df -m /
./c/df -hT
./c/df -a -T /proc
./c/df testes/arquivo.txt /dev/null
./c/df naoexiste
./sh/df.sh -h
./sh/df.sh -hT
./sh/df.sh testes/arquivo.txt /dev/null
make test
```

## Como compilar

```sh
make          # compila c/df e prepara sh/df.sh (chmod +x e verificação de sintaxe)
make test     # roda a bateria de testes (compara com o df do sistema)
make clean    # apaga o binário
```

A versão em C compila com `-Wall -Wextra` sem nenhum warning.

## Arquivos de teste

| Arquivo | Para quê |
|---|---|
| `testes/arquivo.txt` | `df ARQUIVO`: mostra o sistema de arquivos onde o arquivo está |
| `testes/nome com espaço.txt` | nome com espaço, para conferir as aspas nas mensagens |
| `testes/rodar_testes.sh` | a bateria de testes automáticos (`make test`) |

## Como rodar cada opção

Os exemplos usam `./c/df`; com `./sh/df.sh` a saída é a mesma.

- `./c/df`: todos os sistemas de arquivos, em blocos de 1K.
- `./c/df -h`: tamanhos legíveis (`7.8G`, `49G`, `172K`).
- `./c/df -k` / `./c/df -m`: blocos de 1K (o padrão) / de 1M.
- `./c/df -i`: inodes em vez de blocos.
- `./c/df -T`: acrescenta a coluna do tipo.
- `./c/df -a`: inclui os pseudo-sistemas de arquivos e as montagens repetidas.
- `./c/df ARQUIVO...`: só os sistemas de arquivos onde estão os arquivos.

As opções podem ser combinadas (`-hT`, `-ai`...). Entre `-h`, `-k` e `-m`,
vale a última: `-hk` mostra blocos de 1K, como no original.

**Racional:**

- **De onde vêm os números.** O kernel guarda a lista do que está montado
  em `/proc/self/mountinfo`, uma linha por montagem (dispositivo, ponto de
  montagem, tipo). Para cada uma, `statvfs()` informa o tamanho do bloco,
  o total de blocos, os livres (`f_bfree`) e os disponíveis (`f_bavail`).
  "Livre" e "disponível" são diferentes porque o ext4 reserva uns 5% para o
  root: esse espaço está livre mas não pode ser usado por um usuário comum.
  Por isso `Used + Available` é menor que o total, e `Use%` é calculado como
  `usado / (usado + disponível)`: 100% quer dizer "você não consegue mais
  gravar".
- **Arredondamento para cima.** Em `-h`, `-k` e `-m` o valor é arredondado
  para cima, como no original: é melhor exagerar o uso do que prometer
  espaço que não existe. Abaixo de 10, o `-h` mostra uma casa decimal.
- **Duplicatas e pseudo-FS (o que o `-a` mostra).** Sem `-a`, o `df` esconde
  as montagens repetidas do mesmo dispositivo (no WSL, `/dev/sdd` aparece em
  `/` e em `/mnt/wslg/distro`) e os pseudo-sistemas de arquivos, que não
  guardam nada em disco (`proc`, `sysfs`, `devtmpfs`...) ou têm 0 blocos.
- **`df ARQUIVO`.** O programa procura o ponto de montagem mais longo que é
  prefixo do caminho real do arquivo (sem links simbólicos, via
  `realpath`) e confere com `stat()` que o número do dispositivo bate. Se
  o arquivo é um dispositivo de bloco (`/dev/sdd`), mostra onde aquele
  dispositivo está montado.
- **Mensagens de erro iguais.** As duas versões usam o mesmo `getopt_long`
  da glibc que o original (em C, direto; no shell, pelo comando `getopt`),
  então as mensagens de opção inválida saem com o mesmo texto. A de arquivo
  inexistente usa o nome do programa (`argv[0]` / `$0`) e põe o nome do
  arquivo entre aspas quando ele tem espaço ou outro caractere especial.
- **Shell vs. C.** O shell não faz chamadas de sistema sozinho, então cada
  uma vira um comando: `statvfs()` → `stat -f`, `stat()` → `stat -L -c %d`,
  `realpath()` → `realpath -e`. O script segue o `df.c` função por função.

## Testes

```sh
make test                      # as duas versões
./testes/rodar_testes.sh c     # só a versão em C
./testes/rodar_testes.sh sh    # só a versão em shell
```

O testador roda 51 casos (as 6 opções sozinhas e combinadas, formas longas,
arquivos, dispositivos e erros; alguns também com `LC_ALL=C`) no `df` do
sistema e na nossa versão, e compara saída, mensagens de erro e status de
saída. Para as mensagens baterem, o `df` do sistema é chamado com o mesmo
nome do nosso (`exec -a`). Como o espaço usado de um disco em uso muda o
tempo todo, um caso que não bate é repetido até 5 vezes antes de contar
como falha. Resultado no WSL (Ubuntu 24.04, coreutils 9.4): **102 iguais,
0 diferentes** (51 casos × 2 versões).

As outras opções do `df` original (`--help`, `-B`, `-t`, `--total`...) não
foram implementadas: com elas as nossas versões respondem
`invalid option` / `unrecognized option`.
