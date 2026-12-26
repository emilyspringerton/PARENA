/* tests/test_h2_client.c -- net/h2_client.prn.
 *   test_h2_client                      in process, no socket: frames are fed by hand, whole, byte by byte, broken
 *                                       and mutated; what lands on the page and what is queued to send is checked
 *   test_h2_client HOST PORT PATH WANT  over TLS against tests/h2/h2_server.py (run_h2_client_test.sh). WANT:
 *                                       ok BYTES STATUS | fail RC CODE */
#include "parena_runtime.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "test_h2_client_gen.c"

static int failures = 0;
#define CHECK(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); failures++; } else { printf("PASS: %s\n", msg); } } while (0)

static Arena A;
static unsigned seed = 12345;
static int rnd(int n) { seed = seed * 1103515245u + 12345u; return (int)((seed >> 8) % (unsigned)n); }
static unsigned char F[400000]; /* the server's side of the wire */
static int fn;

static void frame(int type, int flags, unsigned sid, const void *p, int n) {
    unsigned char h[9] = {(unsigned char)(n >> 16), (unsigned char)(n >> 8), (unsigned char)n, (unsigned char)type,
                          (unsigned char)flags, (unsigned char)(sid >> 24), (unsigned char)(sid >> 16),
                          (unsigned char)(sid >> 8), (unsigned char)sid};
    memcpy(F + fn, h, 9);
    if (n) memcpy(F + fn + 9, p, (size_t)n);
    fn += 9 + n;
}
static void u32(unsigned char *p, unsigned v) { p[0] = (unsigned char)(v >> 24); p[1] = (unsigned char)(v >> 16); p[2] = (unsigned char)(v >> 8); p[3] = (unsigned char)v; }

/* a fresh connection whose opening flight has been "sent", with the server's SETTINGS as its first frame */
static void start(void) {
    stream_reset();
    if (h2_start_((char *)"example.com", (char *)"/x", (char *)"UA/1", (char *)"*/*", &A) != 0) { printf("FAIL: start\n"); failures++; }
    h2c_set_(3, 0);
    fn = 0;
}
static void hello(void) { start(); frame(4, 0, 0, "", 0); }

/* feed F in pieces of `step`, driving after each; answers are dropped as if sent */
static int run(int step) {
    for (int o = 0; o < fn; o += step) {
        int n = fn - o < step ? fn - o : step;
        Bytes b = {F, fn};
        if (h2_feed_(b, o, n) != n) return -99;
        while (h2_drive_() > 0 && h2_status() == 0) h2c_set_(3, 0);
        if (h2_status() != 0) break;
    }
    return h2_status();
}
static int page_is(const char *want) { return stream_len() == (int)strlen(want) && memcmp(stream_buf(), want, strlen(want)) == 0; }

/* the last frame queued is GOAWAY with this code */
static int said_goaway(unsigned code) {
    Bytes o = h2c_out();
    int n = h2_out_len();
    return n >= 17 && o.data[n - 17 + 3] == 7 && (((unsigned)o.data[n - 4] << 24) | ((unsigned)o.data[n - 3] << 16) | ((unsigned)o.data[n - 2] << 8) | o.data[n - 1]) == code;
}
static void broke(const char *msg, int st, int code) {
    int r = run(1 << 20);
    int ok = r == st && h2_error_code() == code && (st != -5 || said_goaway((unsigned)code));
    if (!ok) printf("  got status %d code %d\n", r, h2_error_code());
    CHECK(ok, msg);
}

#define H200 "\x88"                                   /* :status 200 */
#define HEAD "HTTP/1.1 200 H2\r\n"
static const char CT[] = "\x88\x0f\x10\x09text/html"; /* + content-type, literal on static name 31 */

static void good_response(void) {
    frame(1, 4, 1, CT, sizeof CT - 1);
    frame(0, 0, 1, "<p>one", 6);
    frame(0, 1, 1, " two", 4);
}
#define GOOD HEAD "content-type: text/html\r\n\r\n<p>one two"

static void in_process(void) {
    /* the opening flight */
    stream_reset();
    CHECK(h2_start_((char *)"example.com", (char *)"/x", (char *)"UA/1", (char *)"*/*", &A) == 0, "start");
    { Bytes o = h2c_out(); int n = h2_out_len();
      CHECK(n > 67 && memcmp(o.data, "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n", 24) == 0, "the preface comes first");
      CHECK(h2_frame_type(o, 24) == 4 && h2_settings_value(o, 24, 0) == 0 && h2_settings_value(o, 24, 1) == h2_window(),
            "then SETTINGS: no push, our window");
      CHECK(h2_frame_type(o, 45) == 8 && h2_get31(o, 54) == h2_window() - 65535, "the connection window is raised to match");
      CHECK(h2_frame_type(o, 58) == 1 && h2_frame_flags(o, 58) == 5 && h2_frame_stream(o, 58) == 1 && h2_frame_end(o, 58) >= n,
            "one HEADERS on stream 1, END_HEADERS | END_STREAM");
      Bytes dyn = bytes_alloc_impl(&A, 12 + 4096), out = bytes_alloc_impl(&A, 1024);
      hpack_dyn_init_(dyn, 4096);
      int d = hpack_decode_block(o, 67, n, dyn, out);
      const char *want = ":method: GET\n:scheme: https\n:authority: example.com\n:path: /x\nuser-agent: UA/1\naccept: */*\n";
      CHECK(d == (int)strlen(want) && memcmp(out.data, want, (size_t)d) == 0, "the request's fields"); }
    { static char longp[9000]; memset(longp, 'a', sizeof longp - 1); longp[0] = '/';
      CHECK(h2_start_((char *)"h", longp, (char *)"u", (char *)"a", &A) == -6 && h2_status() == -6, "a request that does not fit is refused"); }

    /* a response, however it is cut up */
    for (int step = 1; step <= 64; step = step * 2 + 1) {
        hello(); good_response();
        int r = run(step);
        char m[80]; snprintf(m, sizeof m, "response in pieces of %d", step);
        CHECK(r == 1 && h2_http_status() == 200 && h2_body_len() == 10 && page_is(GOOD) && said_goaway(0), m);
    }
    hello(); frame(1, 4, 1, CT, sizeof CT - 1); run(1000);
    CHECK(h2_status() == 0 && page_is(HEAD "content-type: text/html\r\n\r\n"), "the head is on the page before any body");
    { Bytes b = {F, fn}; fn = 0; frame(0, 0, 1, "abc", 3); b.len = fn; h2_feed_(b, 0, fn); h2_drive_();
      CHECK(h2_status() == 0 && page_is(HEAD "content-type: text/html\r\n\r\nabc"), "and each DATA frame as it lands"); }
    hello(); frame(1, 5, 1, "\x89", 1);
    CHECK(run(100) == 1 && h2_http_status() == 204 && page_is("HTTP/1.1 204 H2\r\n\r\n"), "a head that ends the stream");
    hello(); frame(1, 4, 1, "\x48\x03" "103", 5); frame(1, 4, 1, "\x48\x03" "100", 5); good_response();
    CHECK(run(7) == 1 && page_is(GOOD), "interim 1xx heads are dropped");
    hello(); frame(1, 4, 1, CT, sizeof CT - 1); frame(0, 0, 1, "<p>one two", 10); frame(1, 5, 1, "\x00\x01x\x01y", 5);
    CHECK(run(3) == 1 && page_is(GOOD), "trailers end the stream and stay off the page");
    hello(); frame(1, 0, 1, CT, 1); frame(9, 0, 1, CT + 1, 4); frame(9, 0, 1, "", 0); frame(9, 4, 1, CT + 5, sizeof CT - 6); frame(0, 1, 1, "<p>one two", 10);
    CHECK(run(5) == 1 && page_is(GOOD), "a head split over CONTINUATION frames");
    hello(); frame(1, 4 | 8 | 32, 1, "\x03" "\x80\x00\x00\x00\x10" "\x88" "\0\0\0", 10); frame(0, 8, 1, "\x05" "hi" "\0\0\0\0\0", 8); frame(0, 9, 1, "\x00", 1);
    CHECK(run(4) == 1 && page_is(HEAD "\r\nhi") && h2_body_len() == 2, "padding and priority are cut off");
    hello(); frame(2, 0, 3, "\0\0\0\0\1", 5); frame(0x0b, 0xff, 9, "zz", 2); frame(0xfa, 0, 0, "", 0); frame(8, 0, 0, "\0\0\1\0", 4);
    frame(8, 0, 1, "\0\0\1\0", 4); frame(4, 1, 0, "", 0); good_response();
    CHECK(run(11) == 1 && page_is(GOOD), "PRIORITY, unknown frames, WINDOW_UPDATE and SETTINGS ACK change nothing");
    hello(); { unsigned char g[8]; u32(g, 0x7fffffff); u32(g + 4, 0); frame(7, 0, 0, g, 8); u32(g, 1); frame(7, 0, 0, g, 8); } good_response();
    CHECK(run(13) == 1 && page_is(GOOD), "a polite GOAWAY lets the response finish");
    hello(); frame(1, 4, 1, "\x88\x40\x01x\x01y", 6); frame(0, 0, 1, "\0\1\0", 3); frame(0, 1, 1, "", 0);
    CHECK(run(2) == 1 && stream_len() == 25 + 3 && memcmp(stream_buf() + 25, "\0\1\0", 3) == 0, "a body with zero bytes");

    /* answers */
    hello(); run(100);
    { Bytes o = h2c_out(); start(); frame(4, 0, 0, "\0\3\0\0\0\x64", 6); Bytes b = {F, fn}; h2_feed_(b, 0, fn); h2_drive_();
      CHECK(h2_out_len() == 9 && h2_frame_type(o, 0) == 4 && h2_frame_flags(o, 0) == 1, "SETTINGS is acknowledged");
      h2c_set_(3, 0); fn = 0; frame(6, 0, 0, "12345678", 8); b.len = fn; h2_feed_(b, 0, fn); h2_drive_();
      CHECK(h2_out_len() == 17 && h2_frame_type(o, 0) == 6 && h2_frame_flags(o, 0) == 1 && memcmp(o.data + 9, "12345678", 8) == 0, "PING is echoed");
      h2c_set_(3, 0); fn = 0; frame(6, 1, 0, "12345678", 8); b.len = fn; h2_feed_(b, 0, fn); h2_drive_();
      CHECK(h2_out_len() == 0, "a PING ACK is not"); }
    { hello(); run(100); fn = 0; /* 3000 PINGs: the answers do not fit `out` at once, and none may be lost */
      for (int i = 0; i < 3000; i++) { unsigned char q[8] = {0}; u32(q, (unsigned)i); frame(6, 0, 0, q, 8); }
      Bytes b = {F, fn}; int seen = 0, bad = 0;
      h2_feed_(b, 0, fn);
      while (h2_drive_() > 0) {
          Bytes o = h2c_out();
          if (h2_out_len() > 7168 + 17) bad = 1;
          for (int p = 0; p < h2_out_len(); p += 17) if (h2_get31(o, p + 9) != seen++) bad = 1;
          h2c_set_(3, 0);
      }
      CHECK(seen == 3000 && !bad && h2_status() == 0, "3000 PINGs, 3000 answers in order, `out` never overrun"); }
    { static unsigned char d[16384]; int updates = 0, bad = 0; long total = 0;
      hello(); frame(1, 4, 1, H200, 1); run(1000);
      for (int i = 0; i < 200; i++) {
          fn = 0; frame(0, 0, 1, d, 16384); total += 16384;
          Bytes b = {F, fn}; h2_feed_(b, 0, fn); h2c_set_(3, 0); h2_drive_();
          Bytes o = h2c_out();
          if (h2_out_len() == 26) { updates++; if (h2_frame_type(o, 0) != 8 || h2_frame_stream(o, 0) != 0 || h2_frame_stream(o, 13) != 1 ||
                                                   h2_get31(o, 9) != h2_window() / 2 || h2_get31(o, 22) != h2_window() / 2) bad = 1; }
          else if (h2_out_len() != 0) bad = 1;
      }
      CHECK(h2_status() == 0 && updates == (int)(total / (h2_window() / 2)) && !bad && h2_body_len() == total, "credit is given back for exactly what arrived"); }

    /* a server that breaks the rules: every case ends the connection, says why, and leaves the page alone */
    start(); frame(1, 4, 1, H200, 1); broke("no SETTINGS first", -5, 1);
    start(); frame(4, 1, 0, "", 0); broke("an ACK is not the server's SETTINGS", -5, 1);
    hello(); frame(4, 0, 0, "12345", 5); broke("SETTINGS of a wrong length", -5, 6);
    hello(); frame(4, 1, 0, "123456", 6); broke("a SETTINGS ACK with a payload", -5, 6);
    hello(); frame(4, 0, 1, "", 0); broke("SETTINGS on a stream", -5, 1);
    hello(); frame(6, 0, 0, "1234567", 7); broke("PING of a wrong length", -5, 6);
    hello(); frame(6, 0, 1, "12345678", 8); broke("PING on a stream", -5, 1);
    hello(); frame(7, 0, 0, "1234567", 7); broke("GOAWAY too short", -5, 6);
    hello(); frame(8, 0, 0, "123", 3); broke("WINDOW_UPDATE too short", -5, 6);
    hello(); frame(3, 0, 1, "123", 3); broke("RST_STREAM too short", -5, 6);
    hello(); frame(3, 0, 0, "1234", 4); broke("RST_STREAM on stream 0", -5, 1);
    hello(); frame(5, 4, 1, "\0\0\0\2\x82", 5); broke("PUSH_PROMISE, which we turned off", -5, 1);
    hello(); frame(0, 0, 1, "x", 1); broke("DATA before the head", -5, 1);
    hello(); frame(0, 0, 0, "x", 1); broke("DATA on stream 0", -5, 1);
    hello(); frame(0, 0, 3, "x", 1); broke("DATA on a stream we never opened", -5, 1);
    hello(); frame(1, 4, 0, H200, 1); broke("HEADERS on stream 0", -5, 1);
    hello(); frame(1, 4, 2, H200, 1); broke("HEADERS on a stream we never opened", -5, 1);
    hello(); frame(1, 0, 1, H200, 1); frame(6, 0, 0, "12345678", 8); broke("a frame inside a header block", -5, 1);
    hello(); frame(1, 0, 1, H200, 1); frame(9, 4, 3, "", 0); broke("CONTINUATION on another stream", -5, 1);
    hello(); frame(9, 4, 1, H200, 1); broke("CONTINUATION of nothing", -5, 1);
    hello(); frame(1, 12, 1, "\x09\x88", 2); broke("padding longer than the frame", -5, 1);
    hello(); frame(1, 12, 1, "", 0); broke("a padded frame without its pad length", -5, 1);
    hello(); frame(1, 36, 1, "\0\0", 2); broke("a priority field cut short", -5, 1);
    hello(); frame(1, 4, 1, "\xff\xff\xff\xff\xff\xff\xff", 7); broke("a header block that does not decode", -5, 9);
    hello(); frame(1, 4, 1, "", 0); broke("an empty head", -5, 1);
    hello(); frame(1, 4, 1, "\x82", 1); broke("a head without :status", -5, 1);
    hello(); frame(1, 4, 1, "\x00\x01x\x01y\x88", 6); broke(":status behind another field", -5, 1);
    hello(); frame(1, 4, 1, "\x48\x03" "2x0", 5); broke("a :status that is no number", -5, 1);
    hello(); frame(1, 4, 1, "\x48\x04" "2000", 6); broke("a :status of four digits", -5, 1);
    hello(); frame(1, 4, 1, "\x48\x03" "101", 5); broke("101 does not exist here", -5, 1);
    hello(); frame(1, 5, 1, "\x48\x03" "103", 5); broke("an interim head that ends the stream", -5, 1);
    hello(); frame(1, 4, 1, "\x88\x88", 2); broke("a second pseudo-header", -5, 1);
    hello(); frame(1, 4, 1, "\x88\x00\x01x\x0a" "a\r\nset: b", 15); broke("a header value that would forge a line", -5, 9);
    hello(); good_response(); fn -= 13; frame(1, 4, 1, H200, 1); broke("trailers that do not end the stream", -5, 1);
    hello(); F[fn] = 0; F[fn + 1] = 0x40; F[fn + 2] = 1; memset(F + fn + 3, 0, 6); fn += 9; broke("a frame of 16385 bytes, refused by its header", -5, 6);
    hello(); frame(1, 0, 1, H200, 1); for (int i = 0; i < 40; i++) frame(9, 0, 1, "", 0); broke("CONTINUATION without end", -5, 11);
    { static unsigned char d[16384]; hello(); frame(1, 0, 1, d, 16384); frame(9, 0, 1, d, 16384); frame(9, 0, 1, d, 1); }
    { int r = -99; for (int o = 0; o < fn; o += 16384) { int n = fn - o < 16384 ? fn - o : 16384; Bytes b = {F, fn}; h2_feed_(b, o, n); h2_drive_(); r = h2_status(); }
      CHECK(r == -5 && h2_error_code() == 11 && stream_len() == 0, "a header block over 32 KiB"); }
    { static unsigned char d[16384]; hello(); frame(1, 4, 1, H200, 1); run(1000); /* our credit withheld: 1 MiB is all it may send */
      h2c_set_(9, h2_window() - 100); fn = 0; frame(0, 0, 1, d, 101); broke("more DATA than the window", -5, 3); }

    /* the server says no */
    hello(); { unsigned char g[8]; u32(g, 0); u32(g + 4, 2); frame(7, 0, 0, g, 8); } broke("GOAWAY that leaves our stream out", -7, 2);
    hello(); frame(3, 0, 1, "\0\0\0\x0d", 4); broke("RST_STREAM HTTP_1_1_REQUIRED", -7, 13);
    hello(); good_response(); fn -= 13; frame(3, 0, 1, "\xff\0\0\2", 4); broke("RST_STREAM in the middle, a code with the top bit set", -7, 0x7f000002);
    CHECK(h2_pump_(-1) == -7 && h2_pump_(-1) == -7, "a finished connection keeps its answer");
    start(); CHECK(h2_status() == 0 && h2_error_code() == 0 && h2_http_status() == 0 && h2_body_len() == 0, "and a new start forgets it");

    /* the page buffer fills up */
    { static unsigned char d[16384]; hello(); frame(1, 4, 1, H200, 1); run(1000); int r = 0, i;
      for (i = 0; i < 1100 && r == 0; i++) { fn = 0; frame(0, 0, 1, d, 16384); Bytes b = {F, fn}; h2_feed_(b, 0, fn); h2c_set_(3, 0); h2_drive_(); r = h2_status(); }
      CHECK(r == -6 && i > 1000 && said_goaway(8), "a page over the buffer stops with CANCEL"); }

    /* mutations of a busy, valid conversation: no crash, no sanitizer report, and the state stays in range */
    { static unsigned char base[4096]; int bn, done = 0, broken = 0, open = 0;
      hello(); frame(1, 0, 1, CT, 3); frame(9, 4, 1, CT + 3, sizeof CT - 4); frame(0, 8, 1, "\x02" "hey\0\0", 6); frame(6, 0, 0, "12345678", 8);
      frame(4, 0, 0, "\0\4\0\1\0\0", 6); frame(0, 0, 1, "more of it", 10); frame(1, 5, 1, "\x40\x01x\x01y\xbe", 6);
      bn = fn; memcpy(base, F, (size_t)bn);
      for (int it = 0; it < 200000; it++) {
          start(); memcpy(F, base, (size_t)bn); fn = bn;
          int hits = 1 + (rnd(4));
          for (int k = 0; k < hits; k++) F[(rnd(bn))] = (unsigned char)((rnd(256)));
          if ((rnd(4)) == 0) fn = (rnd(bn)) + 1;
          int r = run(1 + (rnd(bn)));
          if (r == 1) done++; else if (r == 0) open++; else broken++;
          if (r != 1 && r != 0 && r != -5 && r != -7) { printf("  status %d at %d\n", r, it); failures++; break; }
          if (h2_out_len() > 8192 || stream_len() > 4096) { printf("  out of range at %d\n", it); failures++; break; }
      }
      printf("  200000 mutations: %d complete, %d refused, %d still open\n", done, broken, open);
      CHECK(done > 1000 && broken > 1000 && open > 1000, "mutations reach every outcome"); }
}

static int over_tls(int argc, char **argv) {
    stream_tls_offer_h2_(1);
    int fd = stream_connect_tls(argv[1], atoi(argv[2]));
    stream_tls_offer_h2_(0);
    if (fd < 0) { printf("FAIL: connect: %s\n", stream_tls_error()); return 1; }
    if (strcmp(stream_tls_alpn(), "h2") != 0) { printf("FAIL: alpn '%s'\n", stream_tls_alpn()); return 1; }
    int r = h2_start_((char *)"localhost", argv[3], (char *)"UA/1", (char *)"*/*", &A), idle = 0, partial = 0;
    while (r >= 0 && r != 2) {
        r = h2_pump_(fd);
        if (r == 1) { idle = 0; if (h2_body_len() > 0) partial++; }
        if (r == 0) { usleep(1000); if (++idle > 8000) { printf("FAIL: stalled at %d bytes\n", h2_body_len()); return 1; } }
    }
    h2_flush_(fd);
    stream_close(fd);
    int bad = 0;
    if (strcmp(argv[4], "ok") == 0 && argc >= 7) {
        int want = atoi(argv[5]), hl = stream_len() - want;
        bad = r != 2 || h2_body_len() != want || h2_http_status() != atoi(argv[6]) || hl < 19 || memcmp(stream_buf() + hl - 4, "\r\n\r\n", 4) != 0;
        for (int i = 0; !bad && i < want; i++) if ((unsigned char)stream_buf()[hl + i] != (unsigned char)(i * 31 + i / 251)) bad = 1; /* h2_server.py pattern() */
        if (!bad && strcmp(argv[3], "/slow") == 0 && partial < 3) bad = 1; /* it must have been readable before the end */
    } else if (argc >= 7) bad = r != atoi(argv[5]) || h2_error_code() != atoi(argv[6]);
    printf("%s: %s -> %d, status %d, body %d, code %d\n", bad ? "FAIL" : "PASS", argv[3], r, h2_http_status(), h2_body_len(), h2_error_code());
    return bad;
}

int main(int argc, char **argv) {
    arena_init(&A);
    int rc;
    if (argc >= 5) rc = over_tls(argc, argv);
    else {
        in_process();
        printf("%s: %d failure(s)\n", failures ? "FAIL" : "OK", failures);
        rc = failures ? 1 : 0;
    }
    arena_free_all(&A);
    return rc;
}
