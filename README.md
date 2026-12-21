# Low Fidelity

Three open-source audio plugins built with [MUD](https://mud.omarov.sh/).

| Plugin | Sound | Downloads |
| --- | --- | --- |
| [C60](C60) | Cassette saturation with tape wear, wow, flutter and hiss | [C60 0.1.4](https://github.com/Mergemat/low-fidelity/releases/tag/C60-v0.1.4) |
| [just grain](JustGrain) | Four-voice granular synth with sample import and MIDI | [just grain 0.1.4](https://github.com/Mergemat/low-fidelity/releases/tag/JustGrain-v0.1.4) |
| [Pitch Please](PitchPlease) | Vocal pitch correction with editable scales and MIDI targets | [Pitch Please 0.1.2](https://github.com/Mergemat/low-fidelity/releases/tag/PitchPlease-v0.1.2) |

**VST3 and standalone** on macOS (Apple Silicon and Intel), Windows x64 and Linux (x64 and ARM64). **Audio Units** on macOS. Mac builds are ad hoc signed and unnotarized.

For Pitch Please, see the [current measurements](verification/PitchPlease/arrival.md)
and the [tuning guide and listening tests](verification/PitchPlease/results.md).

## Build

Use [MUD 0.4.1 or newer](https://github.com/Mergemat/mud#download-mud) with the [native build tools](https://github.com/Mergemat/mud/blob/main/docs/PORTABLE.md) for your OS. Run from the repository root.

```sh
mud test PitchPlease/Sound.mud
mud build PitchPlease/Sound.mud
mud validate PitchPlease/Sound.mud --editor
```

Products land in `dist/`. For a universal Mac archive run `scripts/package.sh PitchPlease out` on Apple Silicon with Rosetta.

For the [optimized Pitch Please build](verification/PitchPlease/README.md#optimized-stereo-build),
run `scripts/package-pitch.sh ../mud out/pitch-fast` with a local MUD checkout.
This optional build shares the pitch calculation across channels. The ordinary
build and release workflow use the stock compiler.

## Releases

Each plugin has its own `mud.toml` and tag. For a C60 patch, set [its version](C60/mud.toml) to `0.1.5`, commit and push the change, then tag that commit.

```sh
mud inspect C60/Sound.mud --fields name,plugin_version
git tag -a C60-v0.1.5 -m "C60 0.1.5"
git push origin C60-v0.1.5
```

[CI](https://github.com/Mergemat/low-fidelity/actions/workflows/plugins.yml) checks the tag, tests the selected plugin and validates its native builds before publishing four downloads, matching sources and `SHA256SUMS`. The tag prefixes are `C60-v`, `JustGrain-v` and `PitchPlease-v`. Branch pushes start no jobs. Pull requests run tests. Use **Run workflow** to validate a single plugin without publication.

`scripts/test.sh` also runs the [spectral processing](Spectrum) and [live granulation](Grains) test fixtures. These have no releases.

## License

The plugin sources use the [MIT License](LICENSE). The native bundles include JUCE under [AGPLv3](AGPL-3.0.txt). See [MUD dependencies](https://github.com/Mergemat/mud/blob/main/docs/THIRD-PARTY.md).
