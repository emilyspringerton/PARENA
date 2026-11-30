/* test_media_synth.c -- C-target verification for stdlib/media/synth.prn, PARENA's synthesis primitives (built on
 * stdlib/mixforge/mixer.prn + sampler.prn), against libm references. The same file runs on wasm and native in Hamr World's bard
 * songs (tests/shankpit_survival_bard_test.mjs measures the notes in the audio). */
#include "parena_runtime.h"
#include <math.h>
#include <stdio.h>

#include "test_media_synth_gen.c"

static int g_pass = 0, g_fail = 0;
#define CHECK(cond, ...) do { if (cond) { g_pass++; printf("PASS: "); } else { g_fail++; printf("FAIL: "); } \
                              printf(__VA_ARGS__); printf("\n"); } while (0)

int main(void) {
    double e = 0.0;
    for (int i = -2000; i <= 2000; i++) { double p = i / 997.0, d = fabs(syn_sine(p) - sin(2.0 * M_PI * p)); if (d > e) e = d; }
    CHECK(e < 0.0012, "syn-sine within 0.0012 of sin(2 pi p) over [-2, 2] turns (%.5f)", e);
    CHECK(fabs(syn_midi_hz(69) - 440.0) < 1e-9 && fabs(syn_midi_hz(62) - 293.6647679) < 1e-6 && fabs(syn_midi_hz(72) - 523.2511306) < 1e-6,
          "syn-midi-hz: A4 440, D4 293.66, C5 523.25 (exact 12-TET via sampler note-rate)");
    e = 0.0;
    for (int c = -100; c <= 100; c++) { double d = fabs(1200.0 * log2(syn_cents(c)) - c); if (d > e) e = d; }
    CHECK(e < 0.001, "syn-cents within 0.001 cent over +-100 (%.6f)", e);
    double p = 0.0; for (int i = 0; i < 22050; i++) p = syn_phase_next(p, 440.0, 22050.0);
    CHECK(fabs(p) < 1e-6 || fabs(p - 1.0) < 1e-6, "syn-phase-next: 440 Hz for one second at 22050 comes back to phase 0 (%.8f)", p);
    CHECK(syn_saw(0.0) == -1.0 && syn_saw(0.75) == 0.5 && syn_tri(0.5) == -1.0 && syn_tri(0.0) == 1.0 &&
          syn_pulse(0.2, 0.25) == 1.0 && syn_pulse(0.3, 0.25) == -1.0, "saw, triangle and a 25%% pulse have their shapes");
    CHECK(fabs(syn_pm(0.1, 0.0, 3.0) - syn_sine(0.1)) < 1e-12 && fabs(syn_pm(0.1, 1.0, 0.25) - syn_sine(0.35)) < 1e-12,
          "syn-pm: no modulation is the carrier; the modulator pushes the phase by index");
    e = 0.0;
    for (int i = 0; i <= 800; i++) { double t = i / 100.0, d = fabs(syn_decay(t, 1.0) - exp(-t)); if (d > e) e = d; }
    CHECK(e < 0.04 && syn_decay(9.0, 1.0) == 0.0 && syn_decay(0.0, 0.5) == 1.0, "syn-decay tracks e^-t within 0.04 (%.4f), 0 from 8 tau", e);
    CHECK(syn_glide(100.0, 200.0, 0.04, 0.08) == 150.0 && syn_glide(100.0, 200.0, 1.0, 0.08) == 200.0 && syn_glide(100.0, 200.0, 0.0, 0.0) == 200.0,
          "syn-glide: halfway at half the glide, there after, a jump with no glide");
    /* a one-pole at 1 kHz: -3 dB at the cutoff (measured by running a sine through it) */
    double a = syn_onepole_alpha(1000.0, 22050.0), y = 0.0, pk = 0.0; p = 0.0;
    for (int i = 0; i < 22050; i++) { y = syn_onepole_next(y, syn_sine(p), a); p = syn_phase_next(p, 1000.0, 22050.0); if (i > 11025 && fabs(y) > pk) pk = fabs(y); }
    CHECK(pk > 0.6 && pk < 0.8, "syn-onepole at 1 kHz passes a 1 kHz sine at about -3 dB (gain %.3f)", pk);
    /* the SVF band-pass at 730 Hz rings at 730 and rejects 3 kHz */
    double gain[2]; double fs[2] = {730.0, 3000.0};
    for (int k = 0; k < 2; k++) {
        double low = 0, band = 0, f = syn_svf_f(730.0, 22050.0); p = 0.0; pk = 0.0;
        for (int i = 0; i < 22050; i++) { double x = syn_sine(p); low = syn_svf_low_next(low, band, f); band = syn_svf_band_next(x, low, band, f, 0.12);
            p = syn_phase_next(p, fs[k], 22050.0); if (i > 11025 && fabs(band) > pk) pk = fabs(band); }
        gain[k] = pk;
    }
    CHECK(gain[0] > 4.0 * gain[1], "syn-svf band-pass at 730 Hz: %.2f at 730 Hz vs %.2f at 3 kHz", gain[0], gain[1]);
    CHECK(syn_comb_store_next(1.0, 0.0, 0.3) == 0.7 && syn_comb_write(0.5, 1.0, 0.8) == 1.3 && syn_allpass_write(1.0, 0.5, 0.5) == 1.25 &&
          syn_allpass_out(0.5, 1.0) == -0.5, "comb and allpass blocks");
    CHECK(syn_crush(0.1234, 4.0) == 0.0 && syn_crush(0.6, 4.0) == 0.5 && syn_crush(0.1234, 0.0) == 0.1234, "syn-crush quantizes (4 steps), 0 = off");
    CHECK(syn_ring(0.5, 1.0, 0.4) == 0.7 && syn_ring(0.5, -1.0, 0.0) == 0.5, "syn-ring mixes x*carrier under x");
    CHECK(syn_drive(0.3, 0.0) == 0.3 && syn_drive(5.0, 2.0) == 1.0 && syn_drive(0.1, 1.0) > 0.19, "syn-drive: clean at 0, soft-clipped (mixer.prn) when hot");
    CHECK(syn_tremolo_gain(1.0, 0.3) == 0.7 && syn_tremolo_gain(-1.0, 0.3) == 1.0, "syn-tremolo-gain dips by depth at the LFO's top");
    int s = 1; double lo = 1, hi = -1, sum = 0;
    for (int i = 0; i < 100000; i++) { s = syn_noise_next(s); double v = syn_noise_unit((double)syn_noise_bits(s)); if (v < lo) lo = v; if (v > hi) hi = v; sum += v; }
    CHECK(lo >= -1.0 && hi < 1.0 && lo < -0.99 && hi > 0.99 && fabs(sum / 100000.0) < 0.01, "syn-noise covers -1..1, mean %.4f", sum / 100000.0);
    printf("\n%d passed, %d failed\n", g_pass, g_fail);
    return g_fail == 0 ? 0 : 1;
}
