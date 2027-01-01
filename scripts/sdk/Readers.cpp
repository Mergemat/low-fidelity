#include "Readers.hpp"

using namespace mud;
extern "C" {
uint64_t lf_size() { return readerSlots; }
void lf_reset(double* state, size_t size, double rate) {
    auto* r = new (state + size - readerSlots) Readers{};
    r->tracker[0].reset(float(rate));
}
void lf_midi(double* state, size_t size, int32_t index, float value) {
    readers(state, size).setMidi(index, value);
}

// The note serial distinguishes a same-frame retrigger from a held key.
// Bends follow the sounding channel, including when a held note resumes.
double lf_order(double* state, size_t size, double slot) {
    if (!(slot >= 0 && slot < MUD_VOICE_COUNT)) return 0;
    const auto& bank = readers(state, size).notes;
    return double(bank.keys[bank.slots[int(slot)].id].order);
}
double lf_bend(double* state, size_t size, double slot) {
    if (!(slot >= 0 && slot < MUD_VOICE_COUNT)) return 0;
    const auto& bank = readers(state, size).notes;
    return bank.channels[Readers::NoteBank::channel(bank.slots[int(slot)].id)].bend;
}
double lf_voice(double* state, size_t size, double slot) {
    if (!(slot >= 0 && slot < MUD_VOICE_COUNT)) return 0;
    const auto& v = readers(state, size).notes.slots[int(slot)];
    return Readers::NoteBank::key(v.id) + 0.5 * v.velocity;
}

double lf_track(double* state, size_t size, double x, double lo, double hi) {
    return readers(state, size).tracker[0].push(float(x), float(lo), float(hi));
}
double lf_periodicity(double* state, size_t size) {
    return readers(state, size).tracker[0].confidence;
}
double lf_nearest(double*, size_t, double pitch, double a, double b, double c, double d, double e, double f) {
    return Readers::nearestNote(float(pitch), 24.f, float(a), float(b), float(c), float(d), float(e), float(f));
}
}
