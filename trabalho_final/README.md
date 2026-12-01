# Trabalho Final de TESC

**Integrantes:** David Cubric, Eduardo Bensabat, Leonardo de Barros

## Como executar

```bash
bash trabalho.sh          # menu principal, atividades (a) a (e), SEM sudo
sudo bash recursos.sh     # só a (e), com sudo, para medir o disco de todos os usuários
```

Não rode o menu com `sudo`. No Ubuntu o `sudo` troca o `HOME` para `/root`, então `~/teste_tesc` vira `/root/teste_tesc`. Além disso, o root ignora permissões de arquivo: o `secreto.txt` seria copiado no backup e o teste de permissão da (d) não apareceria.

O menu aceita uma ou mais atividades de uma vez (`a b c`, `a,b,c` ou `abc`), `t` para todas e `q` para sair.
As escolhas são executadas em ordem alfabética, então (a) sempre roda antes de (b) e (c).

Cada script também roda sozinho, por argumentos ou perguntando os dados:

| Arquivo | Atividade | Uso direto |
|---|---|---|
| `trabalho.sh` | Menu principal | `bash trabalho.sh` |
| `organizar.sh` | (a) Organização por extensão | `bash organizar.sh DIR` |
| `contar.sh` | (b) Contagem por pasta | `bash contar.sh DIR` |
| `ordenar.sh` | (c) Tamanhos em ordem decrescente | `bash ordenar.sh DIR` |
| `backup.sh` | (d) Cópia de segurança e relatório | `bash backup.sh ORIGEM DESTINO RELATORIO` |
| `recursos.sh` | (e) Recursos por usuário e log | `sudo bash recursos.sh` |
| `criar_teste.sh` | Cria arquivos de exemplo para a demonstração | `bash criar_teste.sh ~/teste_tesc` |

## Roteiro de demonstração

```bash
bash criar_teste.sh ~/teste_tesc     # cria arquivos de vários tipos
bash trabalho.sh
#  -> "b": recusa, porque (a) ainda não foi feita
#  -> "a b c" com ~/teste_tesc
#  -> "d" com origem ~/teste_tesc, destino ~/backup_tesc, relatório rel.txt
#     NÃO copiados, cada um com o motivo:
#       secreto.txt        sem permissão de leitura
#       pasta_fechada/     sem permissão para ler a pasta
#       link_quebrado      link quebrado
#       atalho_subpasta    link para pasta (não é seguido)
#     atalho_interno -> subpasta/interno.txt é copiado (o conteúdo)
#  -> "d" de novo: os arquivos iguais aparecem como já existentes no backup
#  -> "e": sem sudo, o log vai para ~/tesc_recursos.log
sudo bash recursos.sh                # (e) completa
cat /var/log/tesc_recursos.log
```

Para apagar o ambiente de teste depois: `chmod -R u+rwx ~/teste_tesc && rm -rf ~/teste_tesc ~/backup_tesc`.

## Como cada atividade funciona

### (a) Organização: `organizar.sh`
- `find DIR -maxdepth 1 -type f -print0` lista só os arquivos do nível de cima. `-print0` separa os nomes com `\0`, então nomes com espaço funcionam.
- A extensão sai de `${nome##*.}` (o que vem depois do último ponto) e `${ext,,}` passa para minúsculas.
- O `case` em `pasta_para_extensao` agrupa as imagens (`jpg`, `png`...) em `imagens/`, e o mesmo vale para áudios, vídeos e compactados. As outras extensões viram uma pasta com o próprio nome (`pdf/`, `txt/`). Arquivos sem extensão vão para `sem_extensao/`.
- `mkdir -p` cria a pasta se não existir e `mv` move o arquivo. Se já houver um arquivo com o mesmo nome no destino, o arquivo é ignorado para não sobrescrever.
- O script grava as pastas usadas em `DIR/.organizacao_tesc`. É assim que (b) e (c) sabem que (a) foi feita, mesmo em outra execução.

### (b) Contagem: `contar.sh`
- Se `.organizacao_tesc` não existir, o script avisa que (a) não foi feita e para.
- Para cada pasta do arquivo, `find PASTA -type f -printf '.' | wc -c` conta os arquivos, imprimindo um ponto por arquivo e contando os pontos.

### (c) Ordenação: `ordenar.sh`
- `find ... -printf '%s\t%p\0'` imprime o tamanho em bytes e o caminho de cada arquivo.
- `sort -z -t $'\t' -k1,1nr` ordena pelo 1º campo, numérico (`n`) e decrescente (`r`).
- `numfmt --to=iec-i` converte bytes para KiB, MiB ou GiB.

### (d) Backup: `backup.sh`
- Copia recursivamente, mantendo as subpastas: `find ORIGEM \( -type f -o -type l \)`, e para cada item `mkdir -p` no destino e `cp -p` (preserva permissões e datas).
- Se o destino estiver dentro da origem, `-path DESTINO -prune` impede o backup de copiar a si mesmo.
- **Subpasta sem permissão:** para listar uma pasta o `find` precisa da permissão `r`, e para entrar nela precisa da `x`. Sem elas, ninguém (exceto o root) sabe o que há dentro. Por isso `-type d ! \( -readable -executable \) -prune -print0` faz o `find` devolver a própria pasta sem tentar entrar, e ela vai para o relatório como NÃO copiada.
- **Links simbólicos:** o backup copia o conteúdo apontado (padrão do `cp`), para que o backup tenha os dados e não só um atalho. O `stat` sem `-L` mostra o dono e a data do próprio link, que é o item que está na origem e funciona até para link quebrado. Link para pasta não é seguido, para evitar laços (um link que aponta para a pasta-mãe faria o backup copiar sem fim).
- O relatório traz, para cada item:
  - **Data/hora de criação:** `stat -c %W` (birth time). Se o sistema de arquivos não guardar essa data, o script usa a da última modificação (`%Y`) e marca com `*`.
  - **Dono:** `stat -c %U`.
  - **Copiado:** SIM ou NÃO, com o motivo. Os motivos possíveis são:
    - link quebrado (`-L` verdadeiro e `-e` falso) ou link para pasta (`-L` e `-d`);
    - subpasta sem permissão (o `find` devolveu uma pasta, então `-d` é verdadeiro);
    - sem permissão de leitura (teste `-r`);
    - o backup já tem versão igual ou mais nova (teste `-nt`, "newer than"; funciona porque `cp -p` mantém a data de modificação);
    - a mensagem de erro do próprio `cp`, capturada com `2>&1`.
- O caminho do relatório é validado antes das cópias: a pasta existe e tem permissão de escrita, o nome não é uma pasta e, se o arquivo já existe, pode ser sobrescrito. Assim um caminho inválido dá erro na hora, e não só depois de copiar tudo.
- O relatório é montado num arquivo temporário (`mktemp`, apagado com `trap ... EXIT`) e gravado no nome informado no final.
- **Por que comparar por data:** o backup é incremental, ou seja, só copia o que mudou na origem depois da última cópia (parecido com o `rsync -u`), e o `cp -p` preserva a data para isso funcionar. A consequência é que, se o arquivo do backup for mais novo que o da origem, ele não é sobrescrito, mesmo com conteúdo diferente. Comparar o conteúdo com `cmp -s` seria mais seguro, mas leria os dois arquivos inteiros a cada execução.

### (e) Recursos: `recursos.sh`
- Rodar com `sudo bash recursos.sh` para medir o disco de todos os usuários e gravar o log em `/var/log`.
- **Usuários:** `getent passwd`, cujos campos são `nome:senha:UID:GID:descrição:home:shell`.
- **Grupos:** `id -gn` dá o grupo principal e `id -Gn` todos os grupos.
- **Disco:** `find / -xdev -printf '%U %k\n'` dá o UID do dono e os KiB ocupados de cada arquivo, e o `awk` soma por UID. É uma passada só por todo o disco. `-xdev` não entra em outros sistemas de arquivos (`/proc`, `/sys`, pendrives). Sem `sudo`, as pastas sem permissão ficam de fora.
- **RAM e processos:** `ps -e -o uid=,rss=` gera uma linha por processo. A RAM é a soma do RSS (memória física em uso) e o número de processos é a quantidade de linhas.
- **Log:** `tee -a` mostra na tela e acrescenta em `/var/log/tesc_recursos.log`. Sem permissão de escrita lá, o log vai para `~/tesc_recursos.log`.

## Páginas de manual úteis

`man find`, `man stat`, `man cp`, `man ps`, `man getent`, `man id`, `man sort`, `man numfmt`, `man bash` (seções *Parameter Expansion* e *Conditional Expressions*).
