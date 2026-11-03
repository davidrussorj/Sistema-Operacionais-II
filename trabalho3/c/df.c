/*
 * Trabalho 3 - Comando Linux em C: o utilitário df
 *
 * Mostra o espaço total, usado e disponível de cada sistema de arquivos
 * montado (ou daqueles onde estão os ARQUIVOS passados), com a mesma saída
 * e as mesmas mensagens de erro do df do GNU coreutils.
 *
 * Uso: df [OPÇÃO]... [ARQUIVO]...
 *
 * Opções implementadas (6):
 *   -a, --all             inclui pseudo-sistemas de arquivos e duplicados
 *   -h, --human-readable  tamanhos legíveis em potências de 1024 (7.8G)
 *   -i, --inodes          mostra inodes em vez de blocos
 *   -k                    tamanhos em blocos de 1K (o padrão)
 *   -m                    tamanhos em blocos de 1M
 *   -T, --print-type      mostra o tipo do sistema de arquivos
 *
 * Base teórica: Aula 07, slides 24-25 (o comando df e as opções -h, -k, -m);
 * Aula 06, slides 20-24 (dispositivos em /dev e montagem) e slide 28 (inode).
 *
 * Passos: (1) lê a tabela de montagens do kernel (/proc/self/mountinfo);
 * (2) escolhe as linhas; (3) pergunta o espaço de cada uma com statvfs();
 * (4) formata os números e imprime a tabela alinhada.
 *
 * Status de saída: 0 = ok; 1 = erro (opção inválida, arquivo inexistente).
 */
#define _GNU_SOURCE
#include <errno.h>
#include <error.h>
#include <getopt.h>
#include <locale.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/sysmacros.h>

typedef unsigned long long ull;
typedef long long ll;

static const char *prog;        /* argv[0], usado nas mensagens */
static int status = 0;

/* ------------------------------------------------------------------------
 * Opções
 * ---------------------------------------------------------------------- */

static bool op_todos;           /* -a */
static bool op_humano;          /* -h */
static bool op_inodes;          /* -i */
static bool op_tipo;            /* -T */
static ull bloco = 1024;        /* -k: 1024 bytes   -m: 1048576 bytes */
static bool listados;           /* vieram ARQUIVOS na linha de comando */

/* ------------------------------------------------------------------------
 * Tabela de saída
 *
 * Colunas: Filesystem [Type] Tamanho Usado Disponível Uso% Mounted on
 * ---------------------------------------------------------------------- */

#define MAX_COL 7

static char *(*tabela)[MAX_COL];    /* tabela[linha][coluna] */
static int nlin, ncol;
static int largura[MAX_COL];        /* largura de cada coluna */
static bool a_direita[MAX_COL];     /* números alinhados à direita */

static void *xrealloc(void *p, size_t n)
{
    p = realloc(p, n);
    if (!p)
        error(1, 0, "memory exhausted");
    return p;
}

/* Conta caracteres (não bytes): "ç" tem 2 bytes em UTF-8 mas ocupa 1 coluna. */
static int caracteres(const char *s)
{
    int n = 0;
    for (; *s; s++)
        n += ((unsigned char)*s & 0xC0) != 0x80;
    return n;
}

/* Acrescenta uma linha (ncol textos) e alarga as colunas se precisar. */
static void adicionar_linha(const char *textos[])
{
    tabela = xrealloc(tabela, (nlin + 1) * sizeof *tabela);
    for (int c = 0; c < ncol; c++) {
        char *s = strdup(textos[c]);
        for (char *p = s; *p; p++)
            if ((unsigned char)*p < 0x20 || *p == 0x7f)
                *p = '?';               /* \n, \t... bagunçariam a tabela */
        tabela[nlin][c] = s;
        if (caracteres(s) > largura[c])
            largura[c] = caracteres(s);
    }
    nlin++;
}

/* Cabeçalho e larguras mínimas (as mesmas do df original). */
static void cabecalho(void)
{
    const char *t[MAX_COL];
    int c = 0;

    t[c] = "Filesystem", largura[c] = 14, a_direita[c++] = false;
    if (op_tipo)
        t[c] = "Type", largura[c] = 4, a_direita[c++] = false;
    if (op_inodes) {
        t[c] = "Inodes", largura[c] = 5, a_direita[c++] = true;
        t[c] = "IUsed", largura[c] = 5, a_direita[c++] = true;
        t[c] = "IFree", largura[c] = 5, a_direita[c++] = true;
        t[c] = "IUse%", largura[c] = 4, a_direita[c++] = true;
    } else {
        t[c] = op_humano ? "Size" : bloco == 1024 ? "1K-blocks" : "1M-blocks";
        largura[c] = 5, a_direita[c++] = true;
        t[c] = "Used", largura[c] = 5, a_direita[c++] = true;
        t[c] = op_humano ? "Avail" : "Available", largura[c] = 5, a_direita[c++] = true;
        t[c] = "Use%", largura[c] = 4, a_direita[c++] = true;
    }
    t[c] = "Mounted on", largura[c] = 0, a_direita[c++] = false;
    ncol = c;
    adicionar_linha(t);
}

/* Texto à esquerda é completado com espaços (menos na última coluna);
 * números recebem os espaços na frente. */
static void imprimir_tabela(void)
{
    for (int l = 0; l < nlin; l++) {
        for (int c = 0; c < ncol; c++) {
            const char *s = tabela[l][c];
            int espacos = largura[c] - caracteres(s);
            if (c)
                putchar(' ');
            if (a_direita[c])
                printf("%*s%s", espacos, "", s);
            else if (c == ncol - 1)
                fputs(s, stdout);
            else
                printf("%s%*s", s, espacos, "");
        }
        putchar('\n');
    }
}

/* Nome de arquivo nas mensagens de erro, como o df faz: entre aspas
 * simples só se tiver algo especial para o shell (espaço, ':', '$'...).
 * Ex.: naoexiste -> naoexiste      a b -> 'a b' */
static const char *aspas(const char *s)
{
    static char buf[8192];
    bool precisa = *s == '\0' || *s == '#' || *s == '~';
    for (const char *p = s; *p; p++)
        if (!((unsigned char)*p >= 0x80 || (*p >= '0' && *p <= '9') || (*p >= 'A' && *p <= 'Z')
              || (*p >= 'a' && *p <= 'z') || strchr("%+,-./]_@#~", *p)))
            precisa = true;
    if (!precisa)
        return s;

    char *o = buf;
    *o++ = '\'';
    for (; *s && o < buf + sizeof buf - 6; s++) {
        if (*s == '\'')
            o = stpcpy(o, "'\\''");     /* aspa dentro: fecha, \' e reabre */
        else
            *o++ = *s;
    }
    strcpy(o, "'");
    return buf;
}

/* ------------------------------------------------------------------------
 * Formatação dos números
 * ---------------------------------------------------------------------- */

/*
 * -h: escreve BYTES escolhendo a unidade (K, M, G...) sozinho.
 * Sempre arredonda PARA CIMA: o df prefere exagerar o uso a prometer
 * espaço que não existe. Abaixo de 10 mostra uma casa decimal (7.8G).
 */
static void escala_auto(ull bytes, char *out)
{
    static const char letras[] = " KMGTPEZY";
    int e = 0;
    ull div = 1;
    while (bytes / div >= 1024 && e < 8) {
        div *= 1024;
        e++;
    }

    ull inteiro = bytes / div, resto = bytes % div;
    if (e > 0 && inteiro < 10) {
        ull decimos = 10 * inteiro + (10 * resto + div - 1) / div;     /* teto de 10x */
        if (decimos >= 100)
            out += sprintf(out, "10");
        else
            out += sprintf(out, "%llu.%llu", decimos / 10, decimos % 10);
    } else {
        ull q = inteiro + (resto != 0);
        if (e > 0 && q == 1024 && e < 8) {          /* 1023.5K vira 1.0M */
            e++;
            out += sprintf(out, "1.0");
        } else {
            out += sprintf(out, "%llu", q);
        }
    }
    if (e)
        *out++ = letras[e];
    *out = '\0';
}

/* Texto de um valor medido em unidades de DE bytes; PARA = unidade de saída. */
static void texto_valor(ll valor, ull de, ull para, char *out)
{
    if (valor < 0) {                /* ex.: inodes "usados" negativos no 9p do WSL */
        *out++ = '-';
        valor = -valor;
    }
    ull bytes = (ull)valor * de;
    if (op_humano)
        escala_auto(bytes, out);
    else
        sprintf(out, "%llu", (bytes + para - 1) / para);    /* teto da divisão */
}

/* Use%: usado / (usado + disponível), arredondado para cima.
 * A reserva do root fica fora da conta, então 100% = "não cabe mais nada". */
static void texto_percentual(ll usado, ll disp, char *out)
{
    ll num = usado * 100, den = usado + disp;
    if (den == 0) {
        strcpy(out, "-");
        return;
    }
    if (den < 0) {
        num = -num;
        den = -den;
    }
    ll pct = num / den + (num > 0 && num % den != 0);
    if (pct < 0)
        strcpy(out, "-");
    else
        sprintf(out, "%lld%%", pct);
}

/* ------------------------------------------------------------------------
 * Tabela de montagens (/proc/self/mountinfo)
 *
 * Exemplo de linha (campos separados por espaço):
 *   80 65 8:48 / / rw,relatime - ext4 /dev/sdd rw,discard
 *   id pai maj:min raiz ponto opções - tipo origem opções
 * Espaços dentro dos nomes vêm como "\040" (octal); "C:\" vem "C:\134".
 * ---------------------------------------------------------------------- */

struct montagem {
    char *disp, *ponto, *raiz, *tipo;
    dev_t dev;
    bool ficticio, descartada;
};
static struct montagem *mont;
static int nmont;

/* Pseudo-FS (sem espaço em disco, só informação do kernel): só aparecem
 * com -a ou quando pedidos (df /proc). */
static bool eh_ficticio(const char *tipo)
{
    static const char *const l[] = { "autofs", "proc", "subfs", "debugfs", "devpts",
        "fusectl", "fuse.portal", "mqueue", "rpc_pipefs", "sysfs", "devfs", "kernfs",
        "ignore", "devtmpfs", "squashfs", NULL };
    for (int i = 0; l[i]; i++)
        if (strcmp(tipo, l[i]) == 0)
            return true;
    return false;
}

static char *desfazer_octal(char *s)
{
    char *o = s;
    for (char *p = s; *p; p++) {
        if (p[0] == '\\' && p[1] >= '0' && p[1] <= '3' && p[2] >= '0' && p[2] <= '7'
            && p[3] >= '0' && p[3] <= '7') {
            *o++ = (p[1] - '0') * 64 + (p[2] - '0') * 8 + (p[3] - '0');
            p += 3;
        } else {
            *o++ = *p;
        }
    }
    *o = '\0';
    return strdup(s);
}

static void ler_montagens(void)
{
    FILE *f = fopen("/proc/self/mountinfo", "r");
    if (!f)
        error(1, errno, "cannot read table of mounted file systems");

    char *linha = NULL;
    size_t cap = 0;
    while (getline(&linha, &cap, f) != -1) {
        char *c[64];
        int n = 0;
        for (char *t = strtok(linha, " \n"); t && n < 64; t = strtok(NULL, " \n"))
            c[n++] = t;

        int traco = 6;                  /* campos opcionais terminam no "-" */
        while (traco < n && strcmp(c[traco], "-") != 0)
            traco++;
        unsigned maj, min;
        if (traco + 2 >= n || sscanf(c[2], "%u:%u", &maj, &min) != 2)
            continue;

        mont = xrealloc(mont, (nmont + 1) * sizeof *mont);
        struct montagem *m = &mont[nmont++];
        m->raiz = desfazer_octal(c[3]);
        m->ponto = desfazer_octal(c[4]);
        m->tipo = desfazer_octal(c[traco + 1]);
        m->disp = desfazer_octal(c[traco + 2]);
        m->dev = makedev(maj, min);
        m->ficticio = eh_ficticio(m->tipo);
        m->descartada = false;
    }
    free(linha);
    fclose(f);
}

/*
 * Sem -a, cada dispositivo aparece uma vez só (o mesmo FS pode estar montado
 * em vários lugares, como /dev/sdd em "/" e em "/mnt/wslg/distro").
 * Entre duas montagens do mesmo st_dev, a nova toma o lugar da antiga se:
 *   - tem '/' no nome e a antiga não (dispositivo de verdade vs. "tmpfs");
 *   - o ponto de montagem é mais curto (e não é um subdiretório via bind);
 *   - foi montada POR CIMA do mesmo diretório (a antiga ficou escondida).
 */
static void remover_duplicatas(void)
{
    bool *medida = calloc(nmont, sizeof(bool));
    for (int i = 0; i < nmont; i++) {
        struct montagem *m = &mont[i];
        struct stat st;
        if (m->ficticio || stat(m->ponto, &st) != 0)
            continue;
        m->dev = st.st_dev;
        medida[i] = true;

        for (int j = 0; j < i; j++) {
            struct montagem *a = &mont[j];
            if (!medida[j] || a->descartada || a->dev != m->dev)
                continue;
            bool nova_vence = (strchr(m->disp, '/') && !strchr(a->disp, '/'))
                || (strlen(a->ponto) > strlen(m->ponto) && !(strlen(a->raiz) < strlen(m->raiz)))
                || (strcmp(a->disp, m->disp) != 0 && strcmp(a->ponto, m->ponto) == 0);
            if (nova_vence)
                *a = *m;                /* a vencedora fica na posição da antiga */
            m->descartada = true;
            break;
        }
    }
    free(medida);
}

/* ------------------------------------------------------------------------
 * Uma linha da tabela
 * ---------------------------------------------------------------------- */

static bool algum;              /* alguma linha foi para a tabela? */

/*
 * statvfs() diz, para qualquer arquivo, o espaço do FS onde ele está:
 *   f_frsize tamanho do bloco   f_blocks total   f_bfree livres (inclui a
 *   reserva do root)   f_bavail disponíveis p/ usuário comum
 *   f_files total de inodes     f_ffree inodes livres
 */
static void linha(const struct montagem *m, const char *onde, bool todos)
{
    if (m->ficticio && !op_todos && !listados)
        return;

    struct statvfs v;
    bool desconhecido = false;
    if (statvfs(onde, &v) != 0) {
        /* montagem inacessível: com -a vira linha de "-", sem -a some */
        if (todos && (errno == EACCES || errno == ENOENT)) {
            if (!op_todos)
                return;
            desconhecido = true;
        } else {
            error(0, errno, "%s", aspas(onde));
            status = 1;
            return;
        }
    }
    if (!desconhecido && v.f_blocks == 0 && !op_todos && !listados)
        return;                         /* FS vazio (cgroup2, binfmt_misc...) */
    algum = true;

    ll total, usado, disp;
    ull de, para;
    if (op_inodes) {
        total = v.f_files, usado = (ll)(v.f_files - v.f_ffree), disp = v.f_ffree;
        de = 1, para = 1;
    } else {
        total = v.f_blocks, usado = (ll)(v.f_blocks - v.f_bfree), disp = (ll)v.f_bavail;
        de = v.f_frsize ? v.f_frsize : v.f_bsize, para = bloco;
    }

    char b_total[32], b_usado[32], b_disp[32], b_pct[32];
    texto_valor(total, de, para, b_total);
    texto_valor(usado, de, para, b_usado);
    texto_valor(disp, de, para, b_disp);
    texto_percentual(usado, disp, b_pct);

    const char *t[MAX_COL];
    int c = 0;
    t[c++] = m->disp;
    if (op_tipo)
        t[c++] = desconhecido ? "-" : m->tipo;
    t[c++] = desconhecido ? "-" : b_total;
    t[c++] = desconhecido ? "-" : b_usado;
    t[c++] = desconhecido ? "-" : b_disp;
    t[c++] = desconhecido ? "-" : b_pct;
    t[c++] = m->ponto;
    adicionar_linha(t);
}

/* ------------------------------------------------------------------------
 * df ARQUIVO: em qual montagem ele está?
 * ---------------------------------------------------------------------- */

static void processar_arquivo(const char *arq, const struct stat *st)
{
    struct montagem *melhor = NULL;
    bool dispositivo = S_ISBLK(st->st_mode) || S_ISCHR(st->st_mode);

    /* "df /dev/sdd" (Aula 06: dispositivo de bloco): a montagem DELE,
     * com o ponto de montagem mais curto */
    if (dispositivo) {
        char *real = realpath(arq, NULL);
        for (int i = 0; real && i < nmont; i++) {
            char *d = realpath(mont[i].disp, NULL);
            if (d && strcmp(d, real) == 0
                && (!melhor || strlen(mont[i].ponto) < strlen(melhor->ponto)))
                melhor = &mont[i];
            free(d);
        }
        free(real);
        if (melhor) {
            linha(melhor, melhor->ponto, false);
            return;
        }
    }

    /* arquivo comum: o ponto de montagem mais longo que é prefixo do caminho
     * real (sem links), conferindo que o st_dev bate */
    char *real = realpath(arq, NULL);
    size_t melhor_len = 0, len_real = real ? strlen(real) : 0;
    for (int i = 0; real && i < nmont; i++) {
        struct montagem *m = &mont[i];
        size_t len = strlen(m->ponto);
        if (melhor && !melhor->ficticio && m->ficticio)
            continue;                   /* pseudo-FS não toma o lugar de um FS real */
        if (len >= melhor_len && len <= len_real
            && (len == 1 || (strncmp(m->ponto, real, len) == 0
                             && (real[len] == '/' || real[len] == '\0')))) {
            melhor = m;
            melhor_len = len;
        }
    }
    free(real);

    struct stat sm;
    if (melhor && (stat(melhor->ponto, &sm) != 0 || sm.st_dev != st->st_dev))
        melhor = NULL;
    /* senão, procura pelo número do dispositivo */
    for (int i = 0; !melhor && i < nmont; i++)
        if (mont[i].dev == st->st_dev && stat(mont[i].ponto, &sm) == 0
            && sm.st_dev == st->st_dev)
            melhor = &mont[i];

    if (melhor)
        linha(melhor, arq, false);
}

/* ------------------------------------------------------------------------
 * main
 * ---------------------------------------------------------------------- */

int main(int argc, char **argv)
{
    static const struct option longas[] = {
        { "all", no_argument, NULL, 'a' },
        { "human-readable", no_argument, NULL, 'h' },
        { "inodes", no_argument, NULL, 'i' },
        { "print-type", no_argument, NULL, 'T' },
        { NULL, 0, NULL, 0 }
    };

    prog = argv[0];
    setlocale(LC_ALL, "");

    /* 1. Opções. O getopt_long já imprime "invalid option -- 'z'" etc.,
     *    com o mesmo texto do df original (que usa a mesma função). */
    int c;
    while ((c = getopt_long(argc, argv, "ahikmT", longas, NULL)) != -1) {
        switch (c) {
        case 'a': op_todos = true; break;
        case 'h': op_humano = true; break;
        case 'i': op_inodes = true; break;
        case 'k': op_humano = false, bloco = 1024; break;      /* a última opção de */
        case 'm': op_humano = false, bloco = 1048576; break;   /* tamanho é a que vale */
        case 'T': op_tipo = true; break;
        default:
            fprintf(stderr, "Try '%s --help' for more information.\n", prog);
            return 1;
        }
    }

    /* 2. stat() de cada ARQUIVO; quem não existe é reportado e pulado. */
    struct stat *st = calloc(argc + 1, sizeof *st);
    for (int i = optind; i < argc; i++)
        if (stat(argv[i], &st[i]) != 0) {
            error(0, errno, "%s", aspas(argv[i]));
            status = 1;
            argv[i] = NULL;
        }

    ler_montagens();
    cabecalho();

    /* 3. Linhas: dos ARQUIVOS pedidos, ou de todas as montagens. */
    if (optind < argc) {
        listados = true;
        for (int i = optind; i < argc; i++)
            if (argv[i])
                processar_arquivo(argv[i], &st[i]);
    } else {
        if (!op_todos)
            remover_duplicatas();
        for (int i = 0; i < nmont; i++)
            if (!mont[i].descartada)
                linha(&mont[i], mont[i].ponto, true);
    }

    /* 4. Imprime (se nenhum arquivo deu certo, não imprime nem o cabeçalho). */
    if (algum)
        imprimir_tabela();
    return status;
}
