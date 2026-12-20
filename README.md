# Low Fidelity

[Downloads](https://github.com/Mergemat/low-fidelity/releases) · [Installation](INSTALL.md) · [MUD](https://mud.omarov.sh)

| Plugin | What it does |
| --- | --- |
| [C60](C60) | Cassette saturation with tape wear, wow, flutter and hiss |
| [just grain](JustGrain) | A four-voice granular instrument with sample import and MIDI |
| [Pitch Please](PitchPlease) | Vocal pitch correction with editable scales and MIDI targets |

[Grains](Grains) and [Spectrum](Spectrum) are smaller examples of live granulation and spectral processing.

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
