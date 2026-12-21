// Tests the real-time mixer with synthetic audio. Run with scripts/test.sh.
#include "CMixer.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { RATE = 48000, BLOCK = 512 };
static int failures = 0;

static void expect(const char *name, double value, double low, double high) {
    int ok = value >= low && value <= high;
    printf("%-4s %-44s %.4f (expected %.4f to %.4f)\n", ok ? "ok" : "FAIL", name, value, low, high);
    if (!ok) failures++;
}

// Plays a 440 Hz sine with the given RMS, and returns the output RMS of the last `measure` seconds.
static double play(VMMixer *m, double rms, double seconds, double measure) {
    static float in[BLOCK * 2], out[BLOCK * 2];
    static double phase = 0;
    AudioBufferList input = {1, {{2, sizeof in, in}}};
    AudioBufferList output = {1, {{2, sizeof out, out}}};
    AudioTimeStamp time = {0};
    long blocks = (long)(seconds * RATE / BLOCK);
    long first = blocks - (long)(measure * RATE / BLOCK);
    double energy = 0;
    long count = 0;
    for (long b = 0; b < blocks; b++) {
        for (int i = 0; i < BLOCK; i++) {
            float x = (float)(rms * sqrt(2.0) * sin(phase));
            phase += 2 * M_PI * 440 / RATE;
            in[2 * i] = in[2 * i + 1] = x;
        }
        vm_ioproc(0, &time, &input, &time, &output, &time, m);
        if (b >= first) {
            for (int i = 0; i < BLOCK * 2; i++) energy += (double)out[i] * out[i];
            count += BLOCK * 2;
        }
    }
    return count ? sqrt(energy / count) : 0;
}

// Plays a stereo sine into outputs with the given channels, and returns each output channel's RMS.
static void route(VMMixer *m, const UInt32 *channels, UInt32 buffers, double *rms) {
    static float in[BLOCK * 2], out[2][BLOCK * 4];
    AudioBufferList *output = calloc(1, sizeof(AudioBufferList) + sizeof(AudioBuffer));
    output->mNumberBuffers = buffers;
    UInt32 total = 0;
    for (UInt32 b = 0; b < buffers; b++) {
        output->mBuffers[b] = (AudioBuffer){channels[b], BLOCK * channels[b] * (UInt32)sizeof(float), out[b]};
        total += channels[b];
    }
    AudioBufferList input = {1, {{2, sizeof in, in}}};
    AudioTimeStamp time = {0};
    double phase = 0;
    for (UInt32 c = 0; c < total; c++) rms[c] = 0;
    for (int block = 0; block < 200; block++) {
        for (int i = 0; i < BLOCK; i++, phase += 2 * M_PI * 440 / RATE) {
            in[i * 2] = in[i * 2 + 1] = (float)(0.1 * sqrt(2.0) * sin(phase));
        }
        vm_ioproc(0, &time, &input, &time, output, &time, m);
        if (block < 100) continue; // once balance has settled
        UInt32 channel = 0;
        for (UInt32 b = 0; b < buffers; b++) {
            for (UInt32 c = 0; c < channels[b]; c++, channel++) {
                for (int i = 0; i < BLOCK; i++) {
                    double x = out[b][i * channels[b] + c];
                    rms[channel] += x * x;
                }
            }
        }
    }
    for (UInt32 c = 0; c < total; c++) rms[c] = sqrt(rms[c] / (100.0 * BLOCK));
    free(output);
}

typedef struct {
    double left, right; // RMS
    int lag;            // samples by which the left ear hears it after the right one
    double jump;        // the largest step between two samples
} Heard;

// Plays a tone at `hz`, or noise if 0, on both channels, and measures the last half second at each ear.
static Heard hear(VMMixer *m, double hz, double seconds) {
    enum { KEPT = RATE / 2 };
    static float in[BLOCK * 2], out[BLOCK * 2], kept[2][KEPT];
    AudioBufferList input = {1, {{2, sizeof in, in}}};
    AudioBufferList output = {1, {{2, sizeof out, out}}};
    AudioTimeStamp time = {0};
    Heard heard = {0};
    int blocks = (int)(seconds * RATE / BLOCK), total = blocks * BLOCK, n = 0;
    double phase = 0;
    float last = 0;
    srand(1);
    for (int b = 0; b < blocks; b++) {
        for (int i = 0; i < BLOCK; i++, phase += 2 * M_PI * hz / RATE) {
            float x = hz > 0 ? (float)(0.1 * sqrt(2.0) * sin(phase)) : 0.2f * ((float)rand() / (float)RAND_MAX - 0.5f);
            in[i * 2] = in[i * 2 + 1] = x;
        }
        vm_ioproc(0, &time, &input, &time, &output, &time, m);
        for (int i = 0; i < BLOCK; i++, n++) {
            heard.jump = fmax(heard.jump, fabsf(out[i * 2] - last));
            last = out[i * 2];
            int k = n - (total - KEPT);
            if (k >= 0) for (int c = 0; c < 2; c++) kept[c][k] = out[i * 2 + c];
        }
    }
    double best = -1;
    for (int lag = -40; lag <= 40; lag++) {
        double sum = 0;
        for (int i = 40; i < KEPT - 40; i++) sum += (double)kept[1][i] * kept[0][i + lag];
        if (sum > best) { best = sum; heard.lag = lag; }
    }
    for (int i = 0; i < KEPT; i++) {
        heard.left += (double)kept[0][i] * kept[0][i];
        heard.right += (double)kept[1][i] * kept[1][i];
    }
    heard.left = sqrt(heard.left / KEPT);
    heard.right = sqrt(heard.right / KEPT);
    return heard;
}

static void test_position(void) {
    VMMixer *m = vm_create(1);
    vm_set_position(m, 1, 0.5f, 0, RATE);
    Heard h = hear(m, 4000, 1);
    expect("on the right: the right ear hears more treble", h.right / h.left, 3, 30);
    h = hear(m, 0, 1);
    expect("on the right: the left ear hears it later", h.lag, 25, 36);
    vm_set_position(m, 1, -0.5f, 0, RATE);
    h = hear(m, 4000, 1);
    expect("moved to the left: the left ear hears more", h.left / h.right, 3, 30);

    vm_set_position(m, 1, 0, 0.3f, RATE);
    h = hear(m, 100, 1);
    expect("in front: bass keeps its level", h.left, 0.095, 0.105);
    expect("in front: the same in both ears", h.left / h.right, 0.999, 1.001);
    Heard front = hear(m, 8000, 1);
    vm_set_position(m, 1, 0, -0.3f, RATE);
    Heard back = hear(m, 8000, 1);
    expect("behind: treble is duller than in front", back.left / front.left, 0.3, 0.8);
    vm_set_position(m, 1, 0, 1, RATE);
    h = hear(m, 100, 1);
    expect("far away: quieter", h.left, 0.036, 0.040);

    vm_set_position(m, 0, 0, 1, RATE);
    hear(m, 440, 1);
    expect("back to normal: passes audio unchanged", play(m, 0.1, 1, 0.5), 0.0999, 0.1001);
    vm_set_position(m, 1, 1, 0, RATE);
    h = hear(m, 440, 1); // a 440 Hz sine moves at most 0.0081 per sample by itself
    expect("placing it doesn't click", h.jump, 0, 0.012);
    vm_destroy(m);

    double rms[4];
    m = vm_create(1);
    vm_set_position(m, 1, 1, 0, RATE);
    route(m, (UInt32[]){1}, 1, rms);
    expect("a mono output ignores the position", rms[0], 0.099, 0.101);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_position(m, 1, 1, 0, 192000);
    h = hear(m, 0, 1);
    expect("192 kHz: the delay fits", h.left > 0 && h.left < 1, 1, 1);
    vm_destroy(m);
}

int main(void) {
    test_position();
    VMMixer *m = vm_create(1);
    expect("disabled: passes audio unchanged", play(m, 0.1, 1, 0.5), 0.0999, 0.1001);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_leveler(m, 1, RATE);
    expect("target level stays at the target", play(m, 0.1, 10, 1), 0.095, 0.105);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_leveler(m, 1, RATE);
    expect("quiet audio is raised by at most 9 dB", play(m, 0.01, 20, 1), 0.026, 0.0285);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_leveler(m, 1, RATE);
    expect("loud audio is lowered by at most 12 dB", play(m, 0.5, 5, 1), 0.12, 0.13);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_leveler(m, 1, RATE);
    play(m, 0.05, 15, 1);
    play(m, 0.4, 0.02, 0.02); // sudden loud sound after quiet audio
    expect("a sudden loud sound is caught within 150 ms", play(m, 0.4, 0.15, 0.03), 0.09, 0.2);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_leveler(m, 1, RATE);
    double before = play(m, 0.05, 15, 1);
    expect("silence stays silent", play(m, 0, 10, 1), 0, 0.00001);
    expect("the level is the same after silence", play(m, 0.05, 0.3, 0.1), before * 0.9, before * 1.1);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_leveler(m, 1, RATE);
    play(m, 0.01, 20, 1);
    vm_set_leveler(m, 0, RATE);
    expect("turning it off returns to unity gain", play(m, 0.1, 1, 0.2), 0.0995, 0.1005);
    vm_destroy(m);

    double rms[6];
    m = vm_create(1);
    vm_set_balance(m, -1);
    route(m, (UInt32[]){2}, 1, rms);
    expect("stereo, balance left: left plays", rms[0], 0.099, 0.101);
    expect("stereo, balance left: right is silent", rms[1], 0, 0.001);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_balance(m, 1);
    route(m, (UInt32[]){1}, 1, rms);
    expect("mono, balance right: the level doesn't change", rms[0], 0.099, 0.101);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_balance(m, -1);
    vm_set_first_output_channels(m, 2);
    route(m, (UInt32[]){2, 2}, 2, rms);
    expect("two outputs: first left plays", rms[0], 0.099, 0.101);
    expect("two outputs: first right is silent", rms[1], 0, 0.001);
    expect("two outputs: second left plays", rms[2], 0.099, 0.101);
    expect("two outputs: second right is silent", rms[3], 0, 0.001);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_balance(m, 1);
    vm_set_first_output_channels(m, 1);
    route(m, (UInt32[]){1, 2}, 2, rms);
    expect("mono then stereo: mono keeps its level", rms[0], 0.099, 0.101);
    expect("mono then stereo: left is silent", rms[1], 0, 0.001);
    expect("mono then stereo: right plays", rms[2], 0.099, 0.101);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_first_output_channels(m, 2);
    vm_set_output_gains(m, 1, 0.25f);
    route(m, (UInt32[]){2, 2}, 2, rms);
    expect("output gains: the first is unchanged", rms[0], 0.099, 0.101);
    expect("output gains: the second follows its gain", rms[2], 0.0245, 0.0255);
    vm_set_output_gains(m, 0.5f, 0);
    route(m, (UInt32[]){2, 2}, 2, rms);
    expect("output gains: the first can change too", rms[0], 0.049, 0.051);
    expect("output gains: the second can be silenced", rms[2], 0, 0.001);
    vm_destroy(m);

    m = vm_create(1);
    vm_set_first_output_channels(m, 4);
    route(m, (UInt32[]){4, 2}, 2, rms);
    expect("four channels: extra channels stay silent", rms[2] + rms[3], 0, 0.001);
    expect("second output after four channels plays", rms[4], 0.099, 0.101);
    vm_destroy(m);

    printf(failures ? "%d FAILED\n" : "All passed\n", failures);
    return failures != 0;
}
