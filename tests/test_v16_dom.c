/* tests/test_v16_dom.c -- stdlib/v16/dom.prn end to end: HTML in, its scripts run, what they logged and the document
 * they left behind out. Every tests/v16dom/NAME.html is read twice: in one piece, and trickling in a few bytes at a time
 * (a page arrives in pieces); both must give tests/v16dom/NAME.out. The expected output was made with jsdom
 * (tests/v16dom/jsdom.js), so "right" means what another DOM says.
 *
 *   test_v16_dom DIR          run the corpus
 *   test_v16_dom -f FILE [N]  print what one page does (N: bytes per piece, 0 all at once)
 */
#include "parena_runtime.h"
#include <dirent.h>

static char g_notes[8192];
static void test_page_note(const char *what, const char *s, int n) {
    size_t k = strlen(g_notes);
    snprintf(g_notes + k, sizeof g_notes - k, "[page] %s %s %d\n", what, s, n);
}

#include "test_v16_dom_gen.c"

static char *slurp(const char *path) {
    FILE *f = fopen(path, "rb");
    long n;
    char *b;
    if (!f) return NULL;
    fseek(f, 0, SEEK_END); n = ftell(f); fseek(f, 0, SEEK_SET);
    b = (char *)malloc((size_t)n + 1);
    if (fread(b, 1, (size_t)n, f) != (size_t)n) n = 0;
    b[n] = '\0';
    fclose(f);
    return b;
}

#define PAGE_CAP (4 << 20)
static char g_page[PAGE_CAP];
static int g_len, g_pos;
static Js *J;
static Arena A;

/* put text in place of g_page[from, to) */
static void splice(int from, int to, const char *t) {
    int n = (int)strlen(t);
    if (g_len + n > PAGE_CAP - 1) { fprintf(stderr, "page too large\n"); exit(2); }
    memmove(g_page + from + n, g_page + to, (size_t)(g_len - to) + 1);
    memcpy(g_page + from, t, (size_t)n);
    g_len += n - (to - from);
}

static void sync_page(void) {
    const char *w = dom_written_();
    if (dom_dirty_()) {
        const char *h = dom_html_(J, 0, &A);
        splice(0, g_pos, h);
        g_pos = (int)strlen(h);
    }
    if (*w) splice(g_pos, g_pos, w);
}

/* kept function 4: page life; its answer (an address) or "" */
static const char *life(int what, int node, int have, const char *text) {
    const char *r = "";
    if (!js_begin_call_(J, 4)) return r;
    push_num_(J, what);
    push_num_(J, node);
    if (have == 0) push_(J, 1, 0.0);
    else if (have == 1) push_str_(J, substring((char *)text, 0, (int)strlen(text), &A)); /* strings live in the arena */
    else push_undef_(J);
    if (js_call_(J, 3, &A) && top_tag(J) == 4) r = str_val(J, top_val(J));
    return r;
}

static void feed(const char *dir, int final) {
    for (;;) {
        int s;
        const char *url;
        g_pos = dom_feed_(g_page, g_pos, g_len, final, &A);
        js_tidy_(J, &A);
        s = dom_ready_script();
        if (s < 0) return;
        url = life(0, s, 0, NULL);
        if (*url) {
            char path[600];
            char *t;
            snprintf(path, sizeof path, "%s/%s", dir, strrchr(url, '/') + 1);
            t = slurp(path);
            life(0, s, t ? 1 : 2, t);
            free(t);
        }
        sync_page();
    }
}

static char g_out[1 << 20];
static int g_bytes;
static void run_page(const char *dir, const char *src, int piece, int gc) {
    static Js boot;
    int i = 0, n = (int)strlen(src), k;
    size_t u = 0;
    arena_init(&A);
    boot = js_new(20000000, 64 << 20, 128 << 20, &A);
    js_keep_put(0, &boot, sizeof boot, &A);
    J = (Js *)*js_keep_slot(0);
    dom_new_(&A);
    js_boot_(J, &A);
    js_prelude_(J, &A);
    if (gc) { js_collects_(J, &A); J->gcon = gc; }
    g_page[0] = '\0'; g_len = g_pos = 0; g_notes[0] = '\0';
    while (i < n) {
        k = piece > 0 && i + piece < n ? piece : n - i;
        memcpy(g_page + g_len, src + i, (size_t)k);
        g_len += k; g_page[g_len] = '\0';
        i += k;
        feed(dir, i >= n);
    }
    dom_finish_(g_len);
    life(1, -1, 0, NULL);
    sync_page();
    life(2, -1, 0, NULL);
    for (k = 0; k < 400 && J->wake >= 0; k++) {
        double w = J->wake - js_now_ms();
        if (w > 0) { struct timespec ts; ts.tv_sec = 0; ts.tv_nsec = (long)((w < 50 ? w : 50) * 1e6); nanosleep(&ts, NULL); }
        if (J->wake <= js_now_ms() && js_begin_call_(J, 2)) js_call_(J, 0, &A);
        js_tidy_(J, &A);
    }
    sync_page();
    u = (size_t)snprintf(g_out, sizeof g_out, "%s%s", J->obuf, g_notes);
    snprintf(g_out + u, sizeof g_out - u, "----\n%s\n", dom_html_(J, 0, &A));
    g_bytes = js_arena_bytes(&A);
    arena_free_all(&A);
}

int main(int argc, char **argv) {
    const char *dir = argc > 1 ? argv[1] : "tests/v16dom";
    DIR *d;
    struct dirent *e;
    int total = 0, failed = 0;
    if (argc > 2 && strcmp(argv[1], "-f") == 0) {
        char *s = slurp(argv[2]), base[512], *q;
        if (!s) return 2;
        snprintf(base, sizeof base, "%s", argv[2]);
        q = strrchr(base, '/');
        if (q) *q = '\0'; else strcpy(base, ".");
        run_page(base, s, argc > 3 ? atoi(argv[3]) : 0, argc > 4 ? atoi(argv[4]) : 0);
        fputs(g_out, stdout);
        if (argc > 4) fprintf(stderr, "%d collections, arena %d KB, %d objects, %d strings, %d nodes\n", J->gcn, g_bytes / 1024, vec_len(&J->objs), vec_len(&J->strs), vec_len(&dm()->dkind));
        free(s);
        return 0;
    }
    d = opendir(dir);
    if (!d) { fprintf(stderr, "cannot open %s\n", dir); return 2; }
    while ((e = readdir(d)) != NULL) {
        size_t n = strlen(e->d_name);
        char p[600];
        char *src, *want;
        int how; /* at once, in pieces, in pieces and collecting garbage at every chance */
        if (n < 6 || strcmp(e->d_name + n - 5, ".html") != 0) continue;
        snprintf(p, sizeof p, "%s/%s", dir, e->d_name);
        src = slurp(p);
        strcpy(p + strlen(p) - 5, ".out");
        want = slurp(p);
        total++;
        for (how = 0; how < 3; how++) {
            run_page(dir, src, how ? 11 : 0, how == 2 ? 2 : 0);
            if (!want || strcmp(g_out, want) != 0) {
                printf("FAIL: %s (%s)\n--- got ---\n%s", e->d_name, how == 2 ? "collecting garbage" : how ? "in pieces" : "at once", g_out);
                failed++;
                break;
            }
        }
        if (how == 3) printf("PASS: %s\n", e->d_name);
        free(src); free(want);
    }
    closedir(d);
    if (failed || total < 5) { printf("%d of %d pages FAILED\n", failed, total); return 1; }
    printf("ALL %d pages PASS\n", total);
    return 0;
}
