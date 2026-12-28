/* tests/test_goldenband.c -- stdlib/goldenband/{servo,quad_dyn,tree_dyn,policy,quad_gait}.prn. The dynamics are checked against things that do not
 * depend on how they are computed: momentum and energy in free flight, power in = energy gained with motors on, a rotor's
 * share of the energy, weight on the ground, friction's limit. The servo law is checked against the shape of its curve. */
#include "parena_runtime.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "test_goldenband_gen.c"

static int g_fail, g_n;
#undef OK
#define OK(c, ...) do { g_n++; if (!(c)) { g_fail++; printf("FAIL %s:%d ", __FILE__, __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

static float M[704], S[128], W[1088];
static Bytes B(float *f, int n) { Bytes b; b.data = (void *)f; b.len = n * 4; return b; }
#define BM B(M, 704)
#define BS B(S, 128)
#define BW B(W, 1088)

static unsigned g_r = 77u;
static double rnd(void) { g_r ^= g_r << 13; g_r ^= g_r >> 17; g_r ^= g_r << 5; return (g_r % 20001u) / 10000.0 - 1.0; }

/* a made-up robot of a plausible size, lopsided on purpose so nothing cancels by symmetry */
static void model(double rotor) {
    memset(M, 0, sizeof M);
    float trunk[10] = {30.f, .02f, -.01f, .03f, .3f, 1.1f, 1.2f, .01f, -.02f, .015f};
    memcpy(M, trunk, sizeof trunk);
    for (int leg = 0; leg < 4; leg++) {
        float sx = leg < 2 ? 1.f : -1.f, sy = leg % 2 ? -1.f : 1.f;
        float o[3][3] = {{.33f * sx, .07f * sy, .01f}, {0.f, .12f * sy, 0.f}, {0.f, 0.f, -.35f}};
        float mass[3] = {2.5f, 4.5f, .6f}, com[3][3] = {{-.01f * sx, -.01f * sy, 0.f}, {-.006f, -.03f * sy, -.06f}, {.012f, 0.f, -.15f}};
        float in[3][6] = {{.0033f, .0049f, .0037f, .0001f, 0.f, 0.f}, {.062f, .061f, .0082f, .0009f, -.0036f, .0083f}, {.0114f, .0115f, .0004f, 0.f, .0006f, 0.f}};
        for (int k = 0; k < 3; k++) {
            float *g = M + 16 + 32 * (leg * 3 + k);
            memcpy(g, o[k], 12); g[3] = k ? 1.f : 0.f; g[4] = mass[k]; memcpy(g + 5, com[k], 12); memcpy(g + 8, in[k], 24);
            g[14] = -50.f; g[15] = 50.f; g[16] = (float)rotor; g[18] = 160.f; g[19] = 200.f; g[20] = 12.f; g[21] = 23.f;
            g[24] = .01f;
        }
        float *f = M + 400 + 8 * leg; f[2] = -.35f; f[3] = .03f;
    }
    M[432] = 9.81f; M[433] = 60000.f; M[434] = 400.f; M[435] = 30000.f; M[436] = 300.f; M[437] = .7f; M[438] = 2000.f; M[439] = 20.f; M[441] = 800.f; M[442] = .3f;
}

static void rest(double z) {
    memset(S, 0, sizeof S);
    S[2] = (float)z; S[6] = 1.f;
    for (int leg = 0; leg < 4; leg++) { S[104 + 4 * leg + 2] = 1.f; S[104 + 4 * leg + 3] = -1e6f; }
    S[122] = 1.f; S[123] = -1e6f;
}
static void ground(double d) { for (int leg = 0; leg < 4; leg++) S[104 + 4 * leg + 3] = (float)d; S[123] = (float)d; }

static double rotor_energy(void) { double e = 0; for (int j = 0; j < 12; j++) e += .5 * M[16 + 32 * j + 16] * S[25 + j] * S[25 + j]; return e; }
static double energy(void) { gbq_frames_(BM, BS, BW); return gbq_energy(BM, BS, BW) + rotor_energy(); }

/* whole-body momentum from the links' records: linear, and angular about the world's origin */
static void momentum(double *p) {
    gbq_frames_(BM, BS, BW);
    gbq_energy(BM, BS, BW);
    memset(p, 0, 6 * sizeof *p);
    for (int l = 0; l < 13; l++) {
        const float *r = W + 64 * l, *I = r + 24, *o = r + 12, *v = r + 15;
        double f[3] = {I[0] * v[0] - (I[2] * o[2] - I[3] * o[1]), I[0] * v[1] - (I[3] * o[0] - I[1] * o[2]), I[0] * v[2] - (I[1] * o[1] - I[2] * o[0])};
        double n[3] = {I[4] * o[0] + I[7] * o[1] + I[8] * o[2] + (I[2] * v[2] - I[3] * v[1]),
                       I[7] * o[0] + I[5] * o[1] + I[9] * o[2] + (I[3] * v[0] - I[1] * v[2]),
                       I[8] * o[0] + I[9] * o[1] + I[6] * o[2] + (I[1] * v[1] - I[2] * v[0])};
        p[0] += f[0]; p[1] += f[1]; p[2] += f[2];
        p[3] += n[0] + S[1] * f[2] - S[2] * f[1]; p[4] += n[1] + S[2] * f[0] - S[0] * f[2]; p[5] += n[2] + S[0] * f[1] - S[1] * f[0];
    }
}

static void tumble(void) {
    for (int i = 0; i < 3; i++) { S[7 + i] = (float)(2 * rnd()); S[10 + i] = (float)(3 * rnd()); S[3 + i] = (float)(.5 * rnd()); }
    double n = sqrt(S[3] * S[3] + S[4] * S[4] + S[5] * S[5] + 1); for (int i = 3; i < 6; i++) S[i] /= (float)n; S[6] = (float)(1 / n);
    for (int j = 0; j < 12; j++) { S[13 + j] = (float)rnd(); S[25 + j] = (float)(5 * rnd()); }
}

/* ---- any tree (tree_dyn.prn) ---- */
static float TM[1344], TS[208], TW[3088];
#define TBM B(TM, 1344)
#define TBS B(TS, 208)
#define TBW B(TW, 3088)
static int trec(int l) { return l ? 1024 + 64 * l : 0; }
/* the four-legged robot of model() and its state, told as a tree */
static void as_tree(void) {
    memset(TM, 0, sizeof TM); memset(TS, 0, sizeof TS); memcpy(TM, M, 40); memcpy(TM + 432, M + 432, (704 - 432) * 4); TM[10] = 12;
    for (int j = 0; j < 12; j++) { memcpy(TM + 704 + 32 * j, M + 16 + 32 * j, 128); TM[704 + 32 * j + 28] = (float)(j % 3 ? j : 0); }
    for (int k = 0; k < 4; k++) { memcpy(TM + 400 + 8 * k, M + 400 + 8 * k, 16); TM[404 + 8 * k] = (float)(3 * k + 3); }
    memcpy(TS, S, 13 * 4); memcpy(TS + 61, S + 61, (128 - 61) * 4);
    for (int j = 0; j < 12; j++) { TS[128 + j] = S[13 + j]; TS[148 + j] = S[25 + j]; TS[188 + j] = S[49 + j]; }
}
/* a made-up tree: n joints about any axis, on anything before them */
static void any_tree(int n, double rotor) {
    memset(TM, 0, sizeof TM); memset(TS, 0, sizeof TS); model(0); memcpy(TM, M, 40); memcpy(TM + 432, M + 432, 44); TM[10] = (float)n; TM[440] = 0;
    for (int j = 0; j < n; j++) {
        float *g = TM + 704 + 32 * j; memcpy(g, M + 16 + 32 * (j % 12), 128); g[3] = (float)((j * 5 + 2) % 3); g[16] = (float)rotor; g[28] = (float)(int)((rnd() * .5 + .5) * j);
        for (int i = 0; i < 3; i++) g[i] = (float)(.25 * rnd());
    }
    for (int k = 0; k < 4; k++) { TM[404 + 8 * k] = (float)(n - k); TS[104 + 4 * k + 2] = 1.f; TS[104 + 4 * k + 3] = -1e6f; }
    TS[6] = 1.f; TS[2] = 1.f; TS[122] = 1.f; TS[123] = -1e6f;
    for (int i = 0; i < 3; i++) { TS[7 + i] = (float)(2 * rnd()); TS[10 + i] = (float)(2 * rnd()); }
    for (int j = 0; j < n; j++) { TS[128 + j] = (float)rnd(); TS[148 + j] = (float)(3 * rnd()); }
}
static double tenergy(int n) { gbt_frames_(TBM, TBS, TBW); double e = gbt_energy(TBM, TBS, TBW); for (int j = 0; j < n; j++) e += .5 * TM[704 + 32 * j + 16] * TS[148 + j] * TS[148 + j]; return e; }
static void tmomentum(int n, double *p) {
    gbt_frames_(TBM, TBS, TBW); gbt_energy(TBM, TBS, TBW); memset(p, 0, 6 * sizeof *p);
    for (int l = 0; l <= n; l++) {
        const float *r = TW + trec(l), *I = r + 24, *o = r + 12, *v = r + 15;
        double f[3] = {I[0] * v[0] - (I[2] * o[2] - I[3] * o[1]), I[0] * v[1] - (I[3] * o[0] - I[1] * o[2]), I[0] * v[2] - (I[1] * o[1] - I[2] * o[0])};
        double q[3] = {I[4] * o[0] + I[7] * o[1] + I[8] * o[2] + (I[2] * v[2] - I[3] * v[1]), I[7] * o[0] + I[5] * o[1] + I[9] * o[2] + (I[3] * v[0] - I[1] * v[2]), I[8] * o[0] + I[9] * o[1] + I[6] * o[2] + (I[1] * v[1] - I[2] * v[0])};
        for (int i = 0; i < 3; i++) p[i] += f[i];
        p[3] += q[0] + TS[1] * f[2] - TS[2] * f[1]; p[4] += q[1] + TS[2] * f[0] - TS[0] * f[2]; p[5] += q[2] + TS[0] * f[1] - TS[1] * f[0];
    }
}
static void trees(void) {
    OK(gbt_model_floats() == 1344 && gbt_state_floats() == 208 && gbt_work_floats() == 3088, "buffer sizes");
    /* the dog both ways: legs taken out whole, and joint by joint. In the air, and on the ground with its motors on */
    for (int t = 0; t < 8; t++) {
        g_r = 900u + 77u * (unsigned)t; model(t & 1 ? .08 : 0); rest(t & 2 ? .55 : 3); ground(0); tumble(); double most = 0;
        for (int j = 0; j < 12; j++) { M[16 + 32 * j + 25] = 60.f; M[16 + 32 * j + 26] = 3.f; S[49 + j] = (float)rnd(); M[16 + 32 * j + 14] = -.9f; M[16 + 32 * j + 15] = .8f; } S[62] = 40; S[65] = 6;
        M[440] = 1; M[448] = 0; M[451] = -.1f; M[452] = .1f;
        as_tree(); gbq_step_(BM, BS, BW, .002, 60); gbt_step_(TBM, TBS, TBW, .002, 60);
        for (int i = 0; i < 13; i++) most = fmax(most, fabs(S[i] - TS[i]));
        for (int j = 0; j < 12; j++) most = fmax(most, fmax(fabs(S[13 + j] - TS[128 + j]), .1 * fabs(S[25 + j] - TS[148 + j])));
        for (int k = 0; k < 4; k++) most = fmax(most, 1e-3 * fabs(S[76 + 8 * k] - TS[76 + 8 * k]));
        OK(most < 2e-3, "the dog told as a tree, trial %d: %.6f apart after 60 steps", t, most);
    }
    /* any tree: momentum and energy in free flight, power in = energy gained */
    for (int t = 0; t < 10; t++) {
        int n = 2 + 2 * t; double drift[2], p0[6], p1[6], size;
        for (int half = 0; half < 2; half++) {
            g_r = 31u + 17u * (unsigned)t; any_tree(n, t & 1 ? .05 : .004); TM[432] = 0; size = 0; tmomentum(n, p0); double e0 = tenergy(n); int k = half ? 1600 : 800;
            gbt_step_(TBM, TBS, TBW, .1 / k, k); tmomentum(n, p1); drift[half] = fabs(tenergy(n) - e0) / e0;
            for (int i = 0; i < 6; i++) size += fabs(p0[i]);
            for (int i = 0; i < 6; i++) OK(fabs(p1[i] - p0[i]) < .01 * size, "%d joints, momentum %d: %.4f -> %.4f", n, i, p0[i], p1[i]);
        }
        OK(drift[0] < .05 && drift[1] < .62 * drift[0] + 2e-3, "%d joints: drift %.5f, half the step %.5f", n, drift[0], drift[1]);
        g_r = 31u + 17u * (unsigned)t; any_tree(n, .05); TM[432] = 0; for (int j = 0; j < n; j++) { TM[704 + 32 * j + 25] = 25.f; TS[188 + j] = (float)rnd(); } double work = 0, e0 = tenergy(n);
        for (int i = 0; i < 2000; i++) { float before[20]; memcpy(before, TS + 148, sizeof before); gbt_step_(TBM, TBS, TBW, .00005, 1); for (int j = 0; j < n; j++) work += .00005 * TS[168 + j] * .5 * (before[j] + TS[148 + j]); }
        double e1 = tenergy(n); OK(fabs(e1 - e0 - work) < .03 * (fabs(work) + e0), "%d joints, power balance: energy %.3f, work %.3f", n, e1 - e0, work);
    }
}

int main(void) {
    trees();
    OK(gbq_model_floats() == 704 && gbq_state_floats() == 128 && gbq_work_floats() == 1088, "buffer sizes");

    /* the servo's curve: 164 N m up to 12.6 rad/s, nothing at 23, 200 when braking */
    OK(gb_servo_cap(164, 200, 12.6, 23, 5, 1) == 164 && gb_servo_cap(164, 200, 12.6, 23, -5, 1) == 200, "driving and braking");
    OK(fabs(gb_servo_cap(164, 200, 12.6, 23, 17.8, 1) - 82) < 1e-9 && gb_servo_cap(164, 200, 12.6, 23, 24, 1) == 0, "past the knee");
    OK(gb_servo_drive(50, 164, 160, 2, .002) < 50 && gb_servo_drive(500, 164, 160, 2, .002) == 164 && gb_servo_implicit_inertia(500, 164, 160, 5, .002) == 0, "clipped");

    /* free flight, no gravity: nothing outside pushes, so momentum and energy stay. Halving the step halves the drift. */
    for (int rotor = 0; rotor < 2; rotor++)
        for (int t = 0; t < 6; t++) {
            double drift[2];
            for (int half = 0; half < 2; half++) {
                model(rotor ? .08 : 0.0); M[432] = 0; rest(1);
                g_r = 77u + 131u * (unsigned)t; tumble();
                double p0[6], p1[6], e0, e1, size = 0;
                momentum(p0); e0 = energy();
                int n = half ? 400 : 200;
                gbq_step_(BM, BS, BW, .2 / n, n);
                momentum(p1); e1 = energy();
                for (int i = 0; i < 6; i++) size += fabs(p0[i]);
                for (int i = 0; i < 6; i++) OK(fabs(p1[i] - p0[i]) < .02 * size, "momentum %d of trial %d: %.4f -> %.4f", i, t, p0[i], p1[i]);
                drift[half] = fabs(e1 - e0) / e0;
            }
            OK(drift[0] < .06, "energy kept: %.4f", drift[0]);
            OK(drift[1] < .62 * drift[0] + 1e-3, "drift falls with the step: %.5f %.5f", drift[0], drift[1]);
        }

    /* falling: the middle of the mass falls at g whatever the legs do */
    model(.08); rest(5); tumble();
    double a[6], b[6];
    momentum(a); gbq_step_(BM, BS, BW, .001, 100); momentum(b);
    double mass = 30 + 4 * (2.5 + 4.5 + .6);
    OK(fabs((b[2] - a[2]) / mass + .981) < .002 && fabs(b[0] - a[0]) < .3, "falls at g: %.4f", (b[2] - a[2]) / mass);

    /* motors on, no gravity: energy gained = work done (joint speed x torque), rotors included */
    model(.08); M[432] = 0; rest(1); tumble();
    for (int j = 0; j < 12; j++) { M[16 + 32 * j + 25] = 40.f; S[49 + j] = (float)rnd(); }
    double work = 0, e0 = energy();
    for (int i = 0; i < 4000; i++) {
        float before[12]; memcpy(before, S + 25, sizeof before);
        gbq_step_(BM, BS, BW, .0001, 1);
        for (int j = 0; j < 12; j++) work += .0001 * S[37 + j] * .5 * (before[j] + S[25 + j]);
    }
    double e1 = energy();
    OK(fabs(e1 - e0 - work) < .02 * (fabs(work) + e0), "power balance: energy %.2f, work %.2f", e1 - e0, work);

    /* standing: servos hold it, the ground carries its weight, and it stays where it is */
    model(.08); rest(.62); ground(0);
    for (int j = 0; j < 12; j++) { float home = j % 3 == 1 ? .8f : j % 3 == 2 ? -1.5f : 0.f; S[13 + j] = S[49 + j] = home; M[16 + 32 * j + 25] = 300.f; M[16 + 32 * j + 26] = 8.f; }
    gbq_step_(BM, BS, BW, .002, 7000);
    float at[3]; memcpy(at, S, 12);
    gbq_step_(BM, BS, BW, .002, 2500);
    double load = S[76] + S[84] + S[92] + S[100];
    OK(fabs(load - mass * 9.81) < 8, "the ground carries it: %.1f N of %.1f", load, mass * 9.81);
    OK(fabs(S[0] - at[0]) + fabs(S[1] - at[1]) < .002 && S[2] > .4, "it does not creep: %.5f %.5f, height %.3f", S[0] - at[0], S[1] - at[1], S[2]);
    /* pushed sideways with less than friction it holds; with more it slides */
    float feet[4]; for (int leg = 0; leg < 4; leg++) feet[leg] = S[73 + 8 * leg];
    S[62] = (float)(.08 * mass * 9.81); gbq_step_(BM, BS, BW, .002, 250);
    for (int leg = 0; leg < 4; leg++) OK(S[73 + 8 * leg] == feet[leg], "foot %d holds: %.3f", leg, S[73 + 8 * leg]);
    M[437] = .05f; gbq_step_(BM, BS, BW, .002, 250); M[437] = .7f;
    OK(S[73] > feet[0] + .05, "slides when it is slippery: %.3f from %.3f", S[73], feet[0]);

    /* the same start gives the same bytes */
    float s2[128];
    for (int k = 0; k < 2; k++) { model(.08); rest(.7); ground(0); g_r = 5; tumble(); gbq_step_(BM, BS, BW, .002, 400); if (!k) memcpy(s2, S, sizeof S); }
    OK(!memcmp(s2, S, sizeof S), "repeatable");
    for (int i = 0; i < 128; i++) OK(isfinite(S[i]), "state %d", i);
    /* a network by hand: 2 eyes, 3, 2, 1 */
    {
        float p[] = { 1, 2, -1, 0, .5f, .5f, 0, 1, 0,   1, 0, 1, 0, 2, 0, .25f, 0,   3, -1, .5f };
        float x[8] = { .5f, -.25f };
        OK(gbp_net_floats(2, 3, 2, 1) == 20, "20 floats");
        int at = gbp_run_(B(p, 20), B(x, 8), 2, 3, 2, 1);
        double a[3] = { 0, .5 / 1.5, .125 / 1.125 }, b0 = a[0] + a[2] + .25, b1 = 2 * a[1];
        b0 = b0 / (1 + b0); b1 = b1 / (1 + b1);
        OK(at == 7 && fabs(x[7] - (3 * b0 - b1 + .5)) < 1e-6, "by hand: %.6f", x[7]);
        OK(gbp_run_(B(p, 19), B(x, 8), 2, 3, 2, 1) == -1 && gbp_run_(B(p, 20), B(x, 7), 2, 3, 2, 1) == -1, "a buffer too small is refused");
        for (double v = -9; v < 9; v += .37) OK(fabs(gbp_squash(v)) < 1 && gbp_squash(v) < gbp_squash(v + .1) && gbp_squash(-v) == -gbp_squash(v), "the squash");
    }
    /* gaits: up through all four and down again, later on the way down; nothing it is asked for is more than friction gives */
    {
        int g = 0, seen = 0; double up[4] = { 0 }, down[4] = { 0 };
        for (double v = 0; v < 6; v += .01) { int n = gbg_gait(g, v, 0); OK(n - g <= 1 && n >= g, "one at a time"); if (n != g) up[n] = v; g = n; seen |= 1 << g; }
        OK(seen == 15 && g == 3, "all four gaits");
        for (double v = 6; v >= 0; v -= .01) { int n = gbg_gait(g, v, 0); if (n != g) down[g] = v; g = n; }
        OK(g == 0 && down[1] < up[1] && down[2] < up[2] && down[3] < up[3], "and back, a little later");
        OK(gbg_gait(0, 0, 1.0) == 1 && gbg_gait(0, 0, .1) == 0, "turning on the spot is walked");
        for (double v = 0; v <= 6; v += .25) OK(v * gbg_turn_most(v) <= 3.61 && gbg_turn_most(v) == gbg_turn_most(-v), "a corner at %.2f m/s", v);
        for (int k = 1; k < 4; k++) OK(fabs(gbg_hz(k, gbg_clip_speed(k)) - gbg_clip_hz(k)) < 1e-9 && gbg_hz(k, 9) <= 1.2 * gbg_clip_hz(k) + 1e-9, "a clip at its own speed runs at its own rate");
        for (double v = 0; v <= 6; v += 1) for (double d = gbg_leap_least(v); d <= gbg_leap_most(v); d += .3) {
            double was = 0; int fwd = 1; for (double p = 0; p <= 1.0001; p += .02) { double at = gbg_leap_along(p, d, v); fwd &= at >= was - 1e-3; was = at; }
            OK(fwd && fabs(gbg_leap_along(1, d, v) - d) < 1e-9 && gbg_leap_along(0, d, v) == 0, "a leap of %.1f m at %.0f m/s goes forward and gets there", d, v);
            OK(gbg_leap_over(.17, d) < -.05 && gbg_leap_over(.55, d) > .11 && gbg_leap_over(.9, d) == 0, "down, up and down");
        }
        OK(gbg_eyes() == 64 && gbg_down(.2, .5) && gbg_down(1, .1) && !gbg_down(.9, .5) && gbg_upright(.95, .5) && !gbg_upright(.95, .3), "fallen and upright");
        for (int i = 0; i < 64; i++) OK(gbg_eye_scale(i) > 0, "eye %d", i);
    }
    /* two legs: the same, and what a curve asks of them */
    {
        int g = 0, seen = 0; double up[4] = { 0 }, down[4] = { 0 };
        for (double v = 0; v < 7; v += .01) { int n = gbb_gait(g, v, 0, 0); OK(n - g <= 1 && n >= g, "one at a time"); if (n != g) up[n] = v; g = n; seen |= 1 << g; }
        OK(seen == 15 && g == 3, "stand, walk, run, sprint");
        for (double v = 7; v >= 0; v -= .01) { int n = gbb_gait(g, v, 0, 0); if (n != g) down[g] = v; g = n; }
        OK(g == 0 && down[1] < up[1] && down[2] < up[2] && down[3] < up[3], "and back, a little later");
        OK(gbb_gait(1, .8, 0, 1) == 4 && gbb_gait(4, 0, 0, 1) == 0 && gbb_gait(4, .8, 0, 0) != 4 && gbb_gait(2, 3, 0, 1) != 4 && gbb_gait(0, 0, 1, 0) == 1, "low, it sneaks; told to run, it runs");
        for (double v = .2; v < 7; v += .1) { int k = gbb_gait(gbb_gait(gbb_gait(0, v, 0, 0), v, 0, 0), v, 0, 0); OK(gbb_hz(k, v + .1, 0) > gbb_hz(k, v, 0) && gbb_hz(k, v, 1) >= gbb_hz(k, v, 0) && gbb_hz(k, v, -1) == gbb_hz(k, v, 1), "quicker is quicker at %.1f", v); OK(gbb_duty(k, v) >= .28 && gbb_duty(k, v) <= .72, "its feet are down %.2f of the time at %.1f", gbb_duty(k, v), v); }
        for (double v = 0; v <= 7; v += .25) { double w = gbb_turn_most(v), b = gbb_bank(v, w); OK(v * w <= 8.01 && w <= 3.5, "a corner at %.2f", v); OK(fabs(b / sqrt(1 - b * b) - v * w / 9.81) < 2e-3 && gbb_bank(v, -w) == -b, "leaning, it stands on its feet: %.2f at %.1f m/s", b, v); }
        for (double w = -3; w <= 3; w += .5) for (double d = .3; d < .72; d += .1) {
            double hz = 2.5, h = d / 2, first = gbb_toe_in(w, hz, d, -h), last = gbb_toe_in(w, hz, d, h), whole = w * d / hz; if (whole > .84) whole = .84; if (whole < -.84) whole = -.84;
            OK(fabs(first - last - whole) < 1e-9 && gbb_toe_in(w, hz, d, 0) == 0, "a foot that stands still under a body that turns: %.3f of %.3f", first - last, whole);
            OK(fabs(gbb_toe_in(w, hz, d, h + 1e-9) - last) < 1e-6 && fabs(gbb_toe_in(w, hz, d, .5) - gbb_toe_in(w, hz, d, -.5)) < 1e-9 && fabs(gbb_toe_in(w, hz, d, .5)) < 1e-9, "and goes back for the next without a jerk");
        }
        OK(gbb_rise_tuck(0) == 1 && gbb_rise_tuck(gbb_rise_ticks() - 1) == 0, "up: legs under it first, then stand"); for (int t = 0; t < gbb_rise_ticks(); t++) OK(gbb_rise_tuck(t + 1) <= gbb_rise_tuck(t), "%d", t);
        OK(gbb_eyes() == 80 && gbb_answers() == 14 && gbb_down(.2, .5) && gbb_down(1, .1) && !gbb_down(.9, .5) && gbb_upright(.95, .5) && !gbb_upright(.95, .2) && !gbb_upright(.5, .5), "fallen and upright");
        OK(fabs(gbb_land_in(4.905, 0) - 1) < 1e-9 && fabs(gbb_land_in(0, 4.905) - 1) < 1e-3 && gbb_tucked(.5) == 1 && gbb_tucked(.1) == 0 && gbb_stretched(0) == 0 && gbb_stretched(.2) == 1, "in the air");
        for (int i = 0; i < 80; i++) OK(gbb_eye_scale(i) > 0, "eye %d", i);
    }
    printf("test_goldenband: %d checks, %d failures\n", g_n, g_fail);
    return g_fail != 0;
}
