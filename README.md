# Low Fidelity

[Pitch Please](PitchPlease) is a vocal pitch-correction plugin built with [MUD](https://mud.omarov.sh/). Choose a scale, edit the allowed notes or use MIDI to set the target pitch.

[Download Pitch Please 0.1.3](https://github.com/Mergemat/low-fidelity/releases/tag/PitchPlease-v0.1.3) for **VST3 and standalone** on macOS (Apple Silicon and Intel), Windows x64 and Linux (x64 and ARM64). The macOS download also includes an **Audio Unit**. Mac builds are ad hoc signed and unnotarized.

For Pitch Please, see the [earlier measurements](verification/PitchPlease/arrival.md)
and the [tuning guide and listening tests](verification/PitchPlease/results.md).

## Build from source

This branch targets the Blood rewrite of MUD 0.0.1. The supported native targets are Apple Silicon, Windows x64, Linux x64 and Linux ARM64. The 0.1.3 Mac download still includes Intel support.

Install Git, Node.js 20 or later, Blood 0.0.21, and the [native build tools](https://github.com/Mergemat/mud/blob/main/docs/PORTABLE.md) for your platform. Linux and Windows also need Vulkan headers and the loader for native shader views. Use Bash or Git Bash. Setup can use the Blood binary from a local MUD kit. It needs stable Rust and Cargo if the MUD 0.6.0 editor compiler isn't installed.

Use a full [MUD checkout](https://github.com/Mergemat/mud) at `../mud` or set `MUD_SOURCE` to its location. Run these commands from the Low Fidelity root.

```sh
scripts/test.sh
scripts/build.sh PitchPlease
scripts/mud validate PitchPlease/Sound.mud
scripts/package.sh PitchPlease out-pitch
```

The build script writes to `dist/` by default. The packaging script creates a new directory for the archive, checksum and validation report. Keep the DSP DLL beside the Windows standalone executable.

### Project SDK

Use `scripts/mud` for DSP commands and `scripts/build.sh` to link the native editor. First use materializes the [pinned revisions](scripts/sdk/versions.sh) in a per-checkout cache. Set `LF_BUILD` to change the cache location, `BLOOD_BIN` to select Blood or `MUD_VIEW_CLI` to point to the 0.6.0 executable. Setup leaves your MUD checkout and installation untouched.

* [The compiler fixes](scripts/sdk/fixes.patch) carry the local upstream changes for large programs, spectral latency and band validation on top of the pinned commit.
* [The project extensions](scripts/sdk/mud.patch) add MIDI voice allocation, pitch tracking and note selection. The adapter uses preallocated per-instance state and MUD 0.6.0's reader implementations.
* The previous view compiler supplies the Canvas editor and presets. The build checks plugin identity, parameter order, units, defaults, ranges, smoothing and meter bindings before linking.
* The test analyzer uses complete Hann frames up to 262,144 samples to resolve narrow pitch bands.

### Performance

```sh
scripts/bench.sh
scripts/mud render audition PitchPlease/Sound.mud --out out/pitch-audition
```

The benchmark runs automated 64-frame callbacks at 48 kHz. The callback budget is 1,333 µs. Results measure native kernels in the CLI. Host and editor overhead depend on your DAW.

## Releases

To release version 0.1.4, set the version in [mud.toml](PitchPlease/mud.toml) to `0.1.4`, commit and push the change, then tag that commit.

```sh
bash scripts/release.sh plan PitchPlease-v0.1.4
git tag -a PitchPlease-v0.1.4 -m "Pitch Please 0.1.4"
git push origin PitchPlease-v0.1.4
```

[CI](https://github.com/Mergemat/low-fidelity/actions/workflows/plugins.yml) checks the tag, tests Pitch Please and validates its native builds before publishing four downloads, matching sources and `SHA256SUMS`. Pull requests run tests. Use **Run workflow** to validate builds without publishing.

## License

The plugin sources use the [MIT License](LICENSE). The native bundles include JUCE under [AGPLv3](AGPL-3.0.txt). See [MUD dependencies](https://github.com/Mergemat/mud/blob/main/docs/THIRD-PARTY.md).
