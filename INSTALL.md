# Low Fidelity for Apple Silicon

Quit your DAW before changing plugin files. Choose the format you use.

- Audio Unit — copy the .component to ~/Library/Audio/Plug-Ins/Components/
- VST3 — copy the .vst3 to ~/Library/Audio/Plug-Ins/VST3/
- Standalone — copy the .app to Applications.

Reopen your DAW and rescan. Look under Low Fidelity. If you have Silt, Grains (the instrument) or Chirp installed, keep a backup outside the plugin folders. Those builds share plugin IDs with C60, JustGrain and PitchPlease.

These builds are ad hoc signed and have no Apple notarization. macOS may block them. You can build from source using the instructions in the repository.

Plugin source and build instructions are at https://github.com/Mergemat/low-fidelity. The MIT notice covers the plugin source. The native builds include JUCE under AGPLv3. See the source and license files distributed with the release.
