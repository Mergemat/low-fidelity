// Join the new kernel ABI and the native Canvas scene. The old DSP is
// never linked. Check both exports agree before handing them to JUCE.
import { readFileSync, writeFileSync } from 'node:fs'
import { taps } from './taps.mjs'
import { join } from 'node:path'
import { execFileSync } from 'node:child_process'
const [name, generated] = process.argv.slice(2)
const read = (dir, file) => readFileSync(join(dir, file), 'utf8')
const scene = join(process.env.LF_BUILD, 'scene', name, 'export', 'generated')
const meta = JSON.parse(read(generated, 'metadata.json'))
const view = JSON.parse(read(scene, 'metadata.json'))
for (const key of ['name', 'code', 'kind', 'midi', 'midi_output']) {
    if (meta[key] !== view[key]) throw Error('Incompatible ' + key + ' for ' + name)
}
const info = JSON.parse(execFileSync(process.env.MUD_CLI, ['explain', join(name, 'Sound.mud'), '--json']))
const editor = read(scene, 'plugin.hpp').replace('#define MUD_SURROUND 1\n', '')
const rows = [...editor.matchAll(/^  \{"(\w+)","[^"]+","([^"]+)",([^,]+),([^,]+),([^,]+),([^,]+),/gm)]
if (rows.length !== info.params.length) throw Error('Inconsistent parameter count')
for (const [i, p] of info.params.entries()) {
    const [, id, unit, ...values] = rows[i]
    const expected = [p.min, p.max, p.default, p.smooth_ms]
    if (id !== p.id || unit !== p.unit || values.some((s, j) => Math.abs(parseFloat(s) - expected[j]) > 0.00001)) {
        throw Error('Inconsistent native parameter ' + p.id)
    }
}
const indices = taps.map(id => {
    const index = info.observations.indexOf(id)
    if (index < 0) throw Error('Missing tap ' + id)
    return index
})
const dsp = read(generated, 'plugin.hpp')
if (!dsp.includes('struct Choice {')) throw Error('Unsupported portable ABI')
let header = dsp.slice(0, dsp.indexOf('struct Choice {')) + '}\n'
if (meta.midi) {
    header = '#include "Readers.hpp"\n' + header
    header = header.replace(/#define MUD_OBSERVATIONS \d+/, '#define MUD_OBSERVATIONS ' + indices.length)
        .replace(/    float noteLevel\(int\).*\n/, `
    Readers& runtime() noexcept { return readers(state.data(), state.size()); }
    float noteLevel(int key) noexcept { return state.empty() ? 0 : runtime().noteLevel(key); }
`)
        .replace(/    float observation\(int idx\)[\s\S]+?\n    }/, `
    std::array<float, ${info.observations.length}> observations{};
    float observation(int idx) const noexcept {
        static constexpr size_t taps[] = {${indices.join(', ')}};
        if (state.empty() || unsigned(idx) >= MUD_OBSERVATIONS) return 0;
        return observations[taps[idx]];
    }`)
        .replace('faults = 0;\n        if', 'faults = 0;\n        observations.fill(0);\n        if')
        .replace(/        faults \+= mud_kernel_process\(.*;/, `$&
        mud_kernel_observations(state.data(), state.size(), observations.data(), observations.size());`)
    if (!header.includes('observations.data()') || !header.includes('Readers& runtime()')) {
        throw Error('Unsupported MIDI kernel ABI')
    }
}
writeFileSync(join(generated, 'kernel.hpp'), header)
writeFileSync(join(generated, 'plugin.hpp'), editor)
writeFileSync(join(generated, 'metadata.json'), JSON.stringify({...meta, ...view}))
