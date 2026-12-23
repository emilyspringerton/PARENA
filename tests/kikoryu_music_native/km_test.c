/* km_test.c -- the soundtrack built alone (scripts/build_kikoryu_music_native.sh): what BIG_O leans on.
 *   km_test hash <track> <seconds>   a hash of the samples, to compare with survival.wasm's (km_wasm.mjs)
 *   km_test                          the checks */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
extern uint8_t km_mem[];
int km_render(int), km_addr(void), km_rate(void), km_max(void), km_now(void), km_fading(void), km_chase(void), km_section(void), km_step(void);
void km_track(int), km_volume(int), km_soon(int), km_restart(int), km_near(int);

static double peak, rms, jump; static float last_l; static long frames;
static void render(double seconds) {     /* the way a host does it, in blocks */
    long n = (long)(seconds * km_rate()); double sum = 0; long total = n;
    peak = jump = 0;
    while (n > 0) {
        int got = km_render(n > 1024 ? 1024 : (int)n);
        const float *b = (const float *)(km_mem + km_addr());
        for (int i = 0; i < got; i++) {
            double l = b[i * 2], r = b[i * 2 + 1], a = fabs(l) > fabs(r) ? fabs(l) : fabs(r);
            if (a > peak) peak = a;
            if (fabs(l - last_l) > jump) jump = fabs(l - last_l);
            last_l = (float)l; sum += l * l + r * r;
        }
        n -= got; frames += got;
    }
    rms = sqrt(sum / (2.0 * total));
}
static int bad;
#define CHECK(c, ...) do { int k_ = (c); printf("%s: ", k_ ? "PASS" : "FAIL"); printf(__VA_ARGS__); puts(""); bad += !k_; } while (0)
/* seconds until cond, rendering 20 ms at a time; -1 after `limit` */
#define UNTIL(cond, limit) ({ double t_ = 0; while (!(cond) && t_ < (limit)) { render(0.02); t_ += 0.02; } (cond) ? t_ : -1.0; })

int main(int argc, char **argv) {
    if (argc > 3 && !strcmp(argv[1], "hash")) {
        uint32_t h = 2166136261u; long n = (long)(atof(argv[3]) * km_rate());
        km_track(atoi(argv[2]));
        while (n > 0) {
            int got = km_render(n > 4096 ? 4096 : (int)n);
            const uint8_t *b = km_mem + km_addr();
            for (int i = 0; i < got * 8; i++) h = (h ^ b[i]) * 16777619u;
            n -= got;
        }
        printf("%u\n", h);
        return 0;
    }
    render(1.0);
    CHECK(peak == 0.0 && km_now() == 0, "silent until a host asks for a track");
    km_restart(2); render(3.0);
    CHECK(km_now() == 2 && peak > 0.05 && peak <= 1.0, "Meadow plays (peak %.2f)", peak);
    render(12.0); double meadow = rms;
    /* patient, as in Hamr World: the change waits for the 8-bar phrase (16 s) */
    km_restart(2); render(3.0); km_track(6);
    double t = UNTIL(km_fading(), 30.0);
    CHECK(t > 12.0, "without km_soon the change waits for the phrase's end (%.1f s on)", t);
    /* in a hurry: a bar of Meadow is 2 s */
    km_restart(2); km_soon(1); render(5.0); km_track(6);
    t = UNTIL(km_fading(), 30.0);
    CHECK(t >= 0.0 && t <= 2.05, "with km_soon it comes at the next bar (%.2f s on)", t);
    render(0.5);
    CHECK(rms > 0.01 && jump < 0.6, "both play through the crossfade (rms %.3f, biggest step between samples %.2f)", rms, jump);
    t = UNTIL(km_now() == 6, 5.0);
    CHECK(t >= 0.0, "and then it is Zombie Night");
    render(8.0); double calm = rms;
    CHECK(km_chase() == 0 && calm > 0.003, "with nothing near: the quiet of it (rms %.3f)", calm);
    km_near(1); render(3.0);
    CHECK(km_chase() == 100, "something near: the chase stem is in within two bars");
    render(8.0); double chase = rms;
    CHECK(chase > calm * 1.5, "and louder than the quiet (rms %.3f)", chase);
    km_near(0); render(12.0);
    CHECK(km_chase() == 100, "it holds a while after the last one");
    render(8.0);
    CHECK(km_chase() == 0, "then goes");
    /* a new run */
    km_restart(2); render(0.05);
    CHECK(km_fading(), "a restart begins at once");
    render(2.5);
    CHECK(km_now() == 2 && km_step() < 16, "on Meadow's first bars (sixteenth %d)", km_step());
    render(12.4);
    CHECK(fabs(rms / meadow - 1.0) < 0.35, "the same Meadow as the first time (rms %.3f, was %.3f)", rms, meadow);
    km_volume(0); render(0.5); render(0.5);
    CHECK(peak == 0.0, "volume 0 is silence");
    km_volume(70); km_track(6); km_near(1); render(6.0);
    clock_t c = clock(); render(30.0); double cost = (double)(clock() - c) / CLOCKS_PER_SEC;
    CHECK(cost < 6.0, "30 s of Zombie Night with the chase cost %.2f s of a core (%.1f%%)", cost, cost / 0.3);
    printf("\n%s\n", bad ? "FAILED" : "all passed");
    return bad != 0;
}
