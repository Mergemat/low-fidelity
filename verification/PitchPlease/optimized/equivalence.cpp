// Compare both MUD exports in the same process with matching floating point flags.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <limits>
#include <random>

#define mud stock
#include "stock/generated/kernel.hpp"
#undef mud
#undef MUD_OBSERVATIONS
#include "optimized/generated/kernel.hpp"

int main() {
    stock::Kernel original;
    mud::Kernel optimized;
    std::mt19937 rng(71232);
    using Block = std::array<float, 1024>;
    size_t frames = 0;
#ifdef CHECK_NATIVE_ROUNDING
    float peak = 0;
#endif
    for (int rate : {8000, 16000, 22050, 44100, 48000, 88200, 96000, 192000}) {
        for (bool stereo : {false, true}) {
            original.prepare(rate);
            optimized.prepare(rate);
            double phase = 0;
            float p[] = {100,0,0,0,0,50,0,440,0,0,4095,4095,4095,4095,4095,4095,0,0,0,0,0,1,0,0};
            for (int i = 0; i < 1200; ++i) {
                const int lengths[] = {1, 17, 32, 63, 64, 127, 256, 1024};
                int n = lengths[rng() % 8];
                // Exercise both chromatic paths before randomizing the scale,
                // tolerance and MIDI controls that disable automatic locking.
                if (i == 60) p[1] = 20;
                if (i == 620) {
                    original.reset();
                    optimized.reset();
                }
                if (i % 41 == 0 && i >= 100) {
                    for (int k : {0,5,6,16,17}) p[k] = rng() % 101;
                    p[1] = rng() % 181;
                    p[2] = rng() % 12;
                    p[3] = rng() % 4;
                    p[4] = rng() % 4;
                    p[7] = 415 + rng() % 52;
                    p[9] = rng() % 2 ? 1 + p[2] + p[3]*12 : 0;
                    for (int k = 10; k < 16; ++k) p[k] = rng() % 4096;
                    p[18] = int(rng() % 25) - 12;
                    p[19] = int(rng() % 9) - 4;
                    p[20] = rng() % 2;
                    p[21] = rng() % 5 != 0;
                    p[22] = rng() % 41;
                    p[23] = rng() % 161;
                }
                if (i % 31 == 0) {
                    int key = 45 + (i/62)%36;
                    float velocity = (i/31)%2 ? 0.f : .9f;
                    original.setMidi(key, velocity);
                    optimized.setMidi(key, velocity);
                }
                Block left{}, right{}, tapL{}, tapR{}, otherL{}, otherR{};
                for (int j = 0; j < n; ++j) {
                    phase += 6.283185307179586 * (217 + 131*std::sin(frames*4.0/rate)) / rate;
                    float x = .3*std::sin(phase) + .1*std::sin(phase*2) + .05*std::sin(phase*5);
                    float side = float(int(rng()%2001)-1000)*.00001f;
                    left[j] = x + side;
                    right[j] = .7f*x - side;
                    if (i%97 < 4) left[j] = right[j] = 0;
                    ++frames;
                }
                Block testL = left, testR = right;
                int tap = i % 7 - 1;
                original.process(left.data(), stereo ? right.data() : nullptr, n, p, tapL.data(), tapR.data(), tap);
                optimized.process(testL.data(), stereo ? testR.data() : nullptr, n, p, otherL.data(), otherR.data(), tap);
                auto same = [n](const Block& a, const Block& b) {
                    return std::memcmp(a.data(), b.data(), n*sizeof(float)) == 0;
                };
                bool match = same(tapL, otherL) && same(tapR, otherR);
#ifdef CHECK_NATIVE_ROUNDING
                // Only the final PCM may round differently at native optimization.
                // The separate strict FP build still checks every bit of PCM.
                for (int j = 0; j < n; ++j) {
                    float l = std::abs(left[j] - testL[j]);
                    float r = std::abs(right[j] - testR[j]);
                    match &= l <= std::numeric_limits<float>::epsilon()
                          && r <= std::numeric_limits<float>::epsilon();
                    peak = std::max({peak, l, r});
                }
#else
                match &= same(left, testL) && same(right, testR);
#endif
                for (int m = 0; m < MUD_OBSERVATIONS; ++m)
                    match &= original.observation(m) == optimized.observation(m);
                if (!match || original.faults || optimized.faults) {
                    std::fprintf(stderr, "Mismatch or fault at %d Hz, stereo=%d, block=%d, tap=%d\n",
                                 rate, int(stereo), i, tap);
                    return 1;
                }
            }
        }
    }
#ifdef CHECK_NATIVE_ROUNDING
    std::printf("%zu frames, max PCM delta %.9g, identical taps, matching meters, zero faults\n", frames, peak);
#else
    std::printf("%zu frames, bit-identical audio and taps, matching meters, zero faults\n", frames);
#endif
}
