// In-process stereo VST3 timing. Input and output are mono native float32.
// Run a separate process per plugin so duplicate product IDs cannot collide.
#include <juce_audio_processors_headless/juce_audio_processors_headless.h>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <fstream>
#include <iostream>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <numeric>
#include <pthread.h>
#include <time.h>
#include <vector>

using namespace juce;
using Clock = std::chrono::steady_clock;
constexpr int rate = 48000, block = 64, warmup = 2400, padding = 4096;

static void configure(AudioPluginInstance& plugin, bool antares, int ms, const String& mode) {
    auto set = [&](String name, float norm, String text) {
        for (auto* p : plugin.getParameters()) {
            if (p->getName(64) != name) continue;
            p->setValueNotifyingHost(norm);
            if (p->getText(p->getValue(), 64) != text)
                throw std::runtime_error(("Unexpected " + name + " value").toStdString());
            return;
        }
        throw std::runtime_error(("Missing " + name).toStdString());
    };
    if (antares) {
        const bool classic = mode == "classic-low";
        const bool live = mode == "modern-live";
        set("Algorithm", classic ? 1.f : 0.f, classic ? "Classic" : "Modern");
        set("Latency Mode", live ? 1.f : .5f, live ? "Live" : "Low Latency");
        set("Vocal Range", .25f, "Alto/Tenor");
        set("Scale", 0, "Chromatic");
        // AutoTune Advanced 1.0.0.725 uses an inverted nonlinear control.
        set("Retune Speed", ms == 0 ? 1.f : .685552f, String(ms));
    } else {
        if (mode != "modern-live") throw std::runtime_error("Expected AutoTune Advanced");
        set("glide", ms / 180.f, String(ms) + ".0000000");
        set("scale", 0, "Chromatic");
        set("range", 0, "Auto");
    }
}

int main(int argc, char** argv) try {
    const bool paced = argc > 5 && String(argv[argc - 1]) == "--paced";
    if (paced) --argc;
    String mode = "modern-live";
    if (argc > 5 && String(argv[argc - 1]).startsWith("--mode="))
        mode = String(argv[--argc]).substring(7);
    if (mode != "modern-live" && mode != "modern-low" && mode != "classic-low")
        throw std::runtime_error("Unsupported AutoTune mode");
    if ((argc != 5 && argc != 6) || (String(argv[2]) != "0" && String(argv[2]) != "20"))
        throw std::runtime_error("Usage: pitch-bench ABSOLUTE.vst3 0|20 input.f32 output.f32 [timing.f64] [--mode=modern-live|modern-low|classic-low] [--paced]");
    const bool profile = argc == 6;
    ScopedJuceInitialiser_GUI init;
    VST3PluginFormatHeadless host;
    OwnedArray<PluginDescription> found;
    host.findAllTypesForFile(found, argv[1]);
    if (found.size() != 1) throw std::runtime_error("Expected one plugin");
    String err;
    auto plugin = host.createInstanceFromDescription(*found[0], rate, block, err);
    if (!plugin) throw std::runtime_error(err.toStdString());
    plugin->setPlayConfigDetails(2, 2, rate, block);
    configure(*plugin, found[0]->name == "AutoTune Advanced", String(argv[2]).getIntValue(), mode);
    plugin->prepareToPlay(rate, block);
    if (plugin->getTotalNumInputChannels() != 2 || plugin->getTotalNumOutputChannels() != 2)
        throw std::runtime_error("Expected stereo");
    std::ifstream src(argv[3], std::ios::binary | std::ios::ate);
    auto size = src.tellg();
    if (size < ((warmup + 1) * block + padding) * 4 || size % (block * 4) != 0)
        throw std::runtime_error("Invalid input length");
    std::vector<float> data(size / 4);
    src.seekg(0);
    if (!src.read(reinterpret_cast<char*>(data.data()), size))
        throw std::runtime_error("Input read failed");
    std::vector<double> times;
    times.reserve(data.size() / block);
    std::vector<double> cpuTimes;
    if (profile) cpuTimes.reserve(data.size() / block);
    AudioBuffer<float> buf(2, block);
    MidiBuffer midi;
    ScopedNoDenormals guard;
    // Optional macOS timing probe. Give only this test thread a periodic
    // reservation during the measured interval. No audio device is opened.
    mach_timebase_info_data_t scale{};
    mach_timebase_info(&scale);
    const double ticksPerUs = 1000. * scale.denom / scale.numer;
    const auto period = uint32_t(std::llround(ticksPerUs * 1e6 * block / rate));
    const auto thread = pthread_mach_thread_np(pthread_self());
    uint64_t scheduled = 0, worstFinish = 0;
    size_t late = 0;
    for (size_t i = 0; i < data.size(); i += block) {
        const bool timed = i >= warmup * block && i < data.size() - padding;
        if (paced && i == warmup * block) {
            thread_time_constraint_policy_data_t policy{period, period / 5, period, true};
            if (thread_policy_set(thread, THREAD_TIME_CONSTRAINT_POLICY,
                                  reinterpret_cast<thread_policy_t>(&policy),
                                  THREAD_TIME_CONSTRAINT_POLICY_COUNT) != KERN_SUCCESS)
                throw std::runtime_error("Real-time scheduling unavailable");
            scheduled = mach_absolute_time() + period;
        }
        if (paced && i == data.size() - padding)
            thread_policy_set(thread, THREAD_STANDARD_POLICY, nullptr, THREAD_STANDARD_POLICY_COUNT);
        if (paced && timed)
            while (mach_absolute_time() < scheduled) mach_wait_until(scheduled);
        for (int c = 0; c < 2; ++c) buf.copyFrom(c, 0, data.data() + i, block);
        midi.clear();
        // In diagnostic mode the two extra clock reads bracket the
        // ordinary wall timing. Keep all file I/O outside the loop.
        const auto cpu = profile ? clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) : 0;
        const auto t = Clock::now();
        plugin->processBlock(buf, midi);
        const auto dt = std::chrono::duration<double, std::micro>(Clock::now() - t).count();
        if (timed) {
            times.push_back(dt);
            if (profile)
                cpuTimes.push_back((clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - cpu) * .001);
        }
        std::copy_n(buf.getReadPointer(0), block, data.begin() + i);
        if (paced && timed) {
            const auto elapsed = mach_absolute_time() - scheduled;
            worstFinish = std::max(worstFinish, elapsed);
            late += elapsed > period;
            scheduled += period;
        }
    }
    const int latency = plugin->getLatencySamples();
    plugin->releaseResources();
    if (!std::all_of(data.begin(), data.end(), [](float x) { return std::isfinite(x); }))
        throw std::runtime_error("Non-finite sample");
    std::ofstream dst(argv[4], std::ios::binary);
    if (!dst.write(reinterpret_cast<const char*>(data.data()), size))
        throw std::runtime_error("Output write failed");
    if (profile) {
        std::ofstream trace(argv[5], std::ios::binary);
        const auto bytes = times.size() * sizeof(double);
        if (!trace.write(reinterpret_cast<const char*>(times.data()), bytes)
            || !trace.write(reinterpret_cast<const char*>(cpuTimes.data()), bytes))
            throw std::runtime_error("Timing output write failed");
    }
    std::sort(times.begin(), times.end());
    auto n = times.size();
    auto quantile = [&](double p) { return times[size_t(std::ceil(n * p)) - 1]; };
    double budget = 1e6 * block / rate;
    std::cout << "BENCH " << found[0]->name << " " << found[0]->version
              << " retune " << argv[2] << " ms latency " << latency
              << " samples, " << n << " callbacks, us mean "
              << std::accumulate(times.begin(), times.end(), 0.) / n
              << " median " << quantile(.5) << " p99 " << quantile(.99)
              << " p99.9 " << quantile(.999) << " max " << times.back()
              << " misses " << (paced ? late : size_t(times.end() - std::upper_bound(times.begin(), times.end(), budget)));
    if (paced) std::cout << " paced worst finish " << worstFinish / ticksPerUs << " us";
    std::cout << std::endl;
} catch (const std::exception& e) {
    std::cerr << e.what() << std::endl;
    return 1;
}
