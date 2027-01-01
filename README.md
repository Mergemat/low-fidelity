# Low Fidelity

[Pitch Please](PitchPlease) is a vocal pitch-correction plugin built with [MUD](https://mud.omarov.sh/). Choose a scale, edit the allowed notes or use MIDI to set the target pitch.

[Download Pitch Please 0.1.3](https://github.com/Mergemat/low-fidelity/releases/tag/PitchPlease-v0.1.3) for **VST3 and standalone** on macOS (Apple Silicon and Intel), Windows x64 and Linux (x64 and ARM64). The macOS download also includes an **Audio Unit**. Mac builds are ad hoc signed and unnotarized.

For Pitch Please, see the [earlier measurements](verification/PitchPlease/arrival.md)
and the [tuning guide and listening tests](verification/PitchPlease/results.md).

## Build from source

Pitch Please is written directly in Blood against [MUD 0.0.3](https://github.com/Mergemat/mud/releases/tag/v0.0.3) (`scripts/sdk/versions.sh`). The supported native targets are Apple Silicon, Windows x64, Linux x64 and Linux ARM64. The 0.1.3 Mac download still includes Intel support.

Install the [MUD 0.0.3 kit](https://mud.omarov.sh/) (which bundles the `mud` CLI, pinned Blood compiler, `mud-naga`, JUCE and `pluginval`) and the [native build tools](https://github.com/Mergemat/mud/blob/main/docs/PORTABLE.md) for your platform. Linux and Windows also need Vulkan headers and the loader for native shader views. You can also point `MUD_CLI` or `MUD_SOURCE` at a local MUD checkout.

Run these commands from the Low Fidelity root:

```sh
scripts/test.sh
scripts/build.sh PitchPlease
scripts/package.sh PitchPlease out-pitch
```

The build script writes to `dist/` by default. The packaging script validates the VST3 with `pluginval` (or the MUD VST3 probe on Linux ARM64) and creates a new directory for the archive, checksum and validation report. Keep the DSP DLL beside the Windows standalone executable.

### Performance

```sh
scripts/bench.sh
scripts/mud audition PitchPlease --out out/pitch-audition
```

The benchmark runs automated 64-frame callbacks at 48 kHz. The callback budget is 1,333 µs. Results measure native kernels in the CLI. Host and editor overhead depend on your DAW.

## Releases

To release version 0.1.4, set the version in [mud.toml](PitchPlease/mud.toml) and [plugin.blood](PitchPlease/src/plugin.blood) to `0.1.4`, commit and push the change, then tag that commit.

```sh
bash scripts/release.sh plan PitchPlease-v0.1.4
git tag -a PitchPlease-v0.1.4 -m "Pitch Please 0.1.4"
git push origin PitchPlease-v0.1.4
```

[CI](https://github.com/Mergemat/low-fidelity/actions/workflows/plugins.yml) checks the tag, tests Pitch Please and validates its native builds before publishing four downloads, matching sources and `SHA256SUMS`. Pull requests run tests. Use **Run workflow** to validate builds without publishing.

## License

The plugin sources use the [MIT License](LICENSE). The native bundles include JUCE under [AGPLv3](AGPL-3.0.txt). See [MUD dependencies](https://github.com/Mergemat/mud/blob/main/docs/THIRD-PARTY.md).
