# Relatório - Trabalho 3: o utilitário `df`

**Disciplina:** Sistemas Operacionais 2 / Tópicos Especiais em Sistemas Computacionais I - UFRJ
**Grupo:** David Cubric, Leonardo de Barros, Eduardo Bensabat
**Comando escolhido:** `df` (*disk free*)
**Implementações:** C (`c/df.c`) e Shell Script (`sh/df.sh`)

## 1. O que o `df` faz

O `df` informa o espaço total, usado e disponível de cada sistema de
arquivos montado na máquina. Sem argumentos ele lista todos; com
`ARQUIVO`s, mostra só os sistemas de arquivos onde esses arquivos estão.

Sintaxe:

```
df [OPÇÃO]... [ARQUIVO]...
```

Exemplo (saída padrão, em blocos de 1 KiB):

```
$ df
Filesystem              1K-blocks      Used     Available Use% Mounted on
none                      8087640         4       8087636   1% /mnt/wsl
drivers                 999162876 328765508     670397368  33% /usr/lib/wsl/drivers
/dev/sdd               1055762868  50879096     951180300   6% /
rootfs                    8082628      2664       8079964   1% /init
C:\                     999162876 328765508     670397368  33% /mnt/c
...
```

Colunas:

| Coluna | Significado |
|---|---|
| `Filesystem` | dispositivo ou origem do sistema de arquivos (`/dev/sdd`, `tmpfs`, `C:\`) |
| `1K-blocks` | tamanho total, em blocos de 1024 bytes |
| `Used` | espaço ocupado |
| `Available` | espaço que um usuário comum ainda pode usar |
| `Use%` | `Used / (Used + Available)`, arredondado para cima |
| `Mounted on` | diretório onde o sistema de arquivos está montado |

`Used + Available` costuma ser menor que o total porque sistemas como o
ext4 reservam uma parte do disco (uns 5%) para o root. Esse espaço está
livre, mas não disponível para os outros usuários; por isso o `Use%` é
calculado sobre `Used + Available`, e 100% quer dizer "não cabe mais nada".

## 2. Opções implementadas

As duas versões aceitam as mesmas 6 opções (o enunciado pede pelo menos 5).
Três delas (`-h`, `-k` e `-m`) são as que a Aula 07 apresenta no slide 24.

| Opção | Forma longa | O que faz |
|---|---|---|
| `-a` | `--all` | inclui pseudo-sistemas de arquivos (`/proc`, `/sys`) e duplicados |
| `-h` | `--human-readable` | tamanhos legíveis em potências de 1024 (`7.8G`) |
| `-i` | `--inodes` | mostra inodes em vez de blocos |
| `-k` | | tamanhos em blocos de 1K (o padrão) |
| `-m` | | tamanhos em blocos de 1M |
| `-T` | `--print-type` | acrescenta a coluna `Type` |

### `-h`: tamanhos legíveis

```
$ df -h /
Filesystem      Size  Used Avail Use% Mounted on
/dev/sdd       1007G   49G  908G   6% /
```

Cada valor ganha a unidade mais adequada: K (1024 bytes), M (1024²),
G (1024³), T... Abaixo de 10, o valor tem uma casa decimal (`7.8G`), e o
arredondamento é sempre para cima, para nunca prometer espaço que não existe.
Os títulos das colunas mudam para `Size` e `Avail`.

### `-k` e `-m`: blocos de 1K e de 1M

```
$ df -k /
Filesystem      1K-blocks     Used Available Use% Mounted on
/dev/sdd       1055762868 50879096 951180300   6% /

$ df -m /
Filesystem     1M-blocks  Used Available Use% Mounted on
/dev/sdd         1031019 49687    928888   6% /
```

`-k` é o padrão: blocos de 1024 bytes. `-m` usa blocos de 1024² bytes.
Entre `-h`, `-k` e `-m` vale a última que aparece na linha de comando:
`df -hk` mostra blocos de 1K.

### `-i`: inodes

```
$ df -i /
Filesystem       Inodes   IUsed    IFree IUse% Mounted on
/dev/sdd       67108864 1022481 66086383    2% /

$ df -hi /
Filesystem     Inodes IUsed IFree IUse% Mounted on
/dev/sdd          64M  999K   64M    2% /
```

Cada arquivo ocupa um inode (Aula 06, slide 28), e o número de inodes é
fixado quando o sistema de arquivos é criado. Um disco pode "encher" por
falta de inodes (muitos arquivos pequenos) mesmo com espaço sobrando, e é
isso que `df -i` deixa ver. Combinado com `-h`, as contagens também ficam
legíveis (`64M` = 64 × 1024² inodes).

### `-T`: tipo do sistema de arquivos

```
$ df -hT
Filesystem          Type         Size  Used Avail Use% Mounted on
none                overlay      7.8G     0  7.8G   0% /usr/lib/modules/6.6.87.2-microsoft-standard-WSL2
none                tmpfs        7.8G  4.0K  7.8G   1% /mnt/wsl
drivers             9p           953G  314G  640G  33% /usr/lib/wsl/drivers
/dev/sdd            ext4        1007G   49G  908G   6% /
...
```

A coluna `Type` mostra o tipo de cada um: `ext4` (o disco do Linux),
`tmpfs` (em memória), `9p` (pastas do Windows no WSL), `overlay`...

### `-a`: todos

```
$ df -a
Filesystem              1K-blocks      Used     Available Use% Mounted on
...
/dev/sdd               1055762868  50879120     951180276   6% /mnt/wslg/distro
none                      8082628         0       8082628   0% /dev
sysfs                           0         0             0    - /sys
proc                            0         0             0    - /proc
...
```

Sem `-a` ficam escondidos:

- os **pseudo-sistemas de arquivos**, que não guardam arquivos em disco e só
  expõem informação do kernel (`/proc`, `/sys`, `/dev`...), e os que têm 0
  blocos. Eles aparecem com `Use%` igual a `-`, porque não há espaço para
  calcular;
- as **montagens repetidas** do mesmo dispositivo: no WSL, `/dev/sdd` está
  montado em `/` e em `/mnt/wslg/distro`, e sem `-a` só aparece uma vez.

### `df ARQUIVO`

```
$ df testes/arquivo.txt /dev/sdd
Filesystem      1K-blocks     Used Available Use% Mounted on
/dev/sdd       1055762868 50879096 951180300   6% /
/dev/sdd       1055762868 50879096 951180300   6% /

$ df naoexiste
df: naoexiste: No such file or directory

$ df -z
df: invalid option -- 'z'
Try 'df --help' for more information.
```

Para um arquivo comum, o `df` mostra o sistema de arquivos que o contém.
Para um dispositivo de bloco (`/dev/sdd`, Aula 06, slides 20-22), mostra
onde aquele dispositivo está montado. As mensagens de erro e o status de
saída (1) são os mesmos do original.

## 3. Como foi implementado

As duas versões seguem os mesmos passos:

1. **Opções:** `getopt_long()` em C, e o comando `getopt` (que usa a mesma
   função da glibc) no shell. Por isso as mensagens de opção inválida são
   iguais às do original.
2. **Tabela de montagens:** leitura de `/proc/self/mountinfo`, onde o kernel
   lista cada montagem com o dispositivo, o ponto de montagem e o tipo
   (Aula 06, slide 24: *mounting*).
3. **Escolha das linhas:** sem argumentos, todas as montagens, menos os
   pseudo-sistemas de arquivos e as duplicatas (a não ser com `-a`); com
   `ARQUIVO`s, a montagem de cada um, achada com `realpath()` e `stat()`.
4. **Espaço:** a chamada de sistema `statvfs()` (no shell, `stat -f`) dá o
   tamanho do bloco, o total de blocos, os livres, os disponíveis e os
   inodes.
5. **Saída:** os números são convertidos para a unidade pedida (sempre
   arredondando para cima) e a tabela é impressa com as colunas alinhadas.
   Texto fica à esquerda e números à direita.

| Etapa | C | Shell |
|---|---|---|
| ler opções | `getopt_long()` | `getopt` |
| espaço do FS | `statvfs()` | `stat -f -c '%S %b %f %a %c %d'` |
| dispositivo de um arquivo | `stat()` (`st_dev`) | `stat -L -c %d` |
| caminho real | `realpath()` | `realpath -e` |
| tabela de montagens | `fopen` + `getline` | `while read` |

## 4. Testes

O script `testes/rodar_testes.sh` (`make test`) roda 51 casos no `df` do
sistema e nas nossas duas versões e compara a saída, as mensagens de erro e
o status de saída. Os casos cobrem as 6 opções sozinhas e combinadas, as
formas longas, arquivos, dispositivos e erros. Resultado no Ubuntu 24.04
(coreutils 9.4): **102 comparações iguais, 0 diferentes** (51 casos × 2
versões).
