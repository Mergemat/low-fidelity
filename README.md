# Low Fidelity

AU · VST3 · Standalone · macOS on Apple Silicon

| Plugin | What it does | Download |
| --- | --- | --- |
| [C60](C60) | Cassette saturation with tape wear, wow, flutter and hiss | [ZIP](https://github.com/Mergemat/low-fidelity/releases/latest/download/C60-macOS-arm64.zip) |
| [just grain](JustGrain) | A four-voice granular instrument with sample import and MIDI | [ZIP](https://github.com/Mergemat/low-fidelity/releases/latest/download/JustGrain-macOS-arm64.zip) |
| [Pitch Please](PitchPlease) | Vocal pitch correction with editable scales and MIDI targets | [ZIP](https://github.com/Mergemat/low-fidelity/releases/latest/download/PitchPlease-macOS-arm64.zip) |

[All releases](https://github.com/Mergemat/low-fidelity/releases) · Ad hoc signed, without Apple notarization.

## Build

Install [MUD](https://mud.omarov.sh) on an Apple Silicon Mac. Each folder is a complete project.

```sh
mud test PitchPlease/Sound.mud
mud build PitchPlease/Sound.mud --out out
mud validate PitchPlease/Sound.mud --out out --editor
```

Run `scripts/test.sh` for all sound tests and `scripts/package.sh dist` for a fresh set of validated AU, VST3 and standalone bundles. CI builds the three plugins on main. Push a tag like `v0.1.0` to publish the tested archives and SHA-256 checksums.

## License

The plugin sources are [MIT](LICENSE). The native bundles include JUCE under [AGPLv3](AGPL-3.0.txt). Each release includes the matching MUD and JUCE sources. See [MUD dependencies](https://github.com/Mergemat/mud/blob/main/docs/THIRD-PARTY.md).
