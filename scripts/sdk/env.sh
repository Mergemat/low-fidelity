# Source from the repository root. Keep build products and the patched
# compiler private to this checkout, including its loaded-kernel cache.
source scripts/sdk/versions.sh
export LF_BUILD=${LF_BUILD:-${XDG_CACHE_HOME:-$HOME/.cache}/low-fidelity/$(printf '%s' "$PWD" | git hash-object --stdin)}
export MUD_ROOT="$LF_BUILD/sdk"
export MUD_TOOLS_DIR=${MUD_TOOLS_DIR:-$LF_BUILD/tools}
ext=
if [[ ${OS:-} == Windows_NT ]]; then
  ext=.exe
  export LF_BUILD=$(cygpath -m "$LF_BUILD")
  export MUD_ROOT=$(cygpath -m "$MUD_ROOT")
  export MUD_TOOLS_DIR=$(cygpath -m "$MUD_TOOLS_DIR")
fi
export MUD_CLI="$MUD_ROOT/mud$ext"
home=${MUD_HOME:-$HOME/.local/share/mud}
# Reuse CMake and Ninja from a previous MUD bootstrap on macOS.
if [[ $(uname -s) == Darwin ]]; then
  for dir in "$home"/sdk/cmake-*/CMake.app/Contents/bin "$home"/sdk/ninja-*; do
    if [[ -d $dir ]]; then PATH="$PATH:$dir"; fi
  done
fi
export BLOOD_BIN=${BLOOD_BIN:-$home/current/toolchain/blood$ext}
if [[ ! -x $BLOOD_BIN ]]; then
  BLOOD_BIN=$(command -v blood) || { echo 'Install Blood 0.0.21 or set BLOOD_BIN' >&2; exit 1; }
fi
if [[ $ext ]]; then BLOOD_BIN=$(cygpath -m "$BLOOD_BIN"); fi
fingerprint=$({
  "$BLOOD_BIN" --version
  cat scripts/setup.sh scripts/sdk/*
  cat PitchPlease/Sound.mud PitchPlease/mud.toml PitchPlease/*.wgsl PitchPlease/bank.json PitchPlease/View.mudx
} | git hash-object --stdin)
export MUD_CACHE_DIR="$LF_BUILD/kernels/$fingerprint"
