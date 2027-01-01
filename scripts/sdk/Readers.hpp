#pragma once
#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <new>
#include <type_traits>

// The Blood kernel owns the voice allocator and pitch tracker state.
#define MUD_VOICE_COUNT 1
#define MUD_MIDI_INPUT 1

namespace mud {
struct Readers {
#include "voices.inc"
#include "pitch.inc"
#include "notes.inc"
#include "inputs.inc"
};
static_assert(std::is_trivially_destructible_v<Readers>);
static_assert(alignof(Readers) <= alignof(double));
constexpr size_t readerSlots = (sizeof(Readers) + sizeof(double) - 1) / sizeof(double);
inline Readers& readers(double* state, size_t size) noexcept {
    return *std::launder(reinterpret_cast<Readers*>(state + size - readerSlots));
}
} // namespace mud
