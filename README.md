# Low Fidelity

AU · VST3 · Standalone · macOS on Apple Silicon

| Plugin | What it does | Download |
| --- | --- | --- |
| [C60](C60) | Cassette saturation with tape wear, wow, flutter and hiss | [ZIP](https://github.com/Mergemat/low-fidelity/releases/download/v0.1.1/C60-macOS-arm64.zip) |
| [just grain](JustGrain) | A four-voice granular instrument with sample import and MIDI | [ZIP](https://github.com/Mergemat/low-fidelity/releases/download/v0.1.1/JustGrain-macOS-arm64.zip) |
| [Pitch Please](PitchPlease) | Vocal pitch correction with editable scales and MIDI targets | [ZIP](https://github.com/Mergemat/low-fidelity/releases/download/v0.1.1/PitchPlease-macOS-arm64.zip) |

[All releases](https://github.com/Mergemat/low-fidelity/releases) · Ad hoc signed, without Apple notarization.

## Build

Each plugin is a self-contained [MUD](https://mud.omarov.sh) project. Use MUD 0.3.1 or newer.

```sh
mud test PitchPlease/Sound.mud
mud build PitchPlease/Sound.mud --out out
mud validate PitchPlease/Sound.mud --out out --editor
```

Run `scripts/test.sh` for the sound tests. For a universal Mac archive, run `scripts/package.sh C60 dist` on Apple Silicon with Rosetta.

## Releases

Set the version in the plugin’s own `mud.toml`. Push a matching tag such as `C60-v0.1.2`, `JustGrain-v0.1.2` or `PitchPlease-v0.1.2`. CI builds and validates that plugin on macOS, Windows and Linux before publishing its archives, sources and SHA-256 checksums. The manual workflow runs the same builds without publishing.

## License

The plugin sources are [MIT](LICENSE). The native bundles include JUCE under [AGPLv3](AGPL-3.0.txt). Each release includes the matching MUD and JUCE sources. See [MUD dependencies](https://github.com/Mergemat/mud/blob/main/docs/THIRD-PARTY.md).
