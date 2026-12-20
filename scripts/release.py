"""Plan and check one plugin release. Publishing is confined to the tag job."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile
import tomllib
import zipfile

PLUGINS = {"C60": "C60", "JustGrain": "just grain", "PitchPlease": "Pitch Please"}
TARGETS = {
    "macos-universal": ("macOS · Apple Silicon + Intel", "zip"),
    "windows-x64": ("Windows x64", "zip"),
    "linux-x64": ("Linux x64", "tar.gz"),
    "linux-arm64": ("Linux ARM64", "tar.gz"),
}


def plan(tag):
    plugin = tag.split("-v", 1)[0]
    if plugin not in PLUGINS:
        raise ValueError(f"Unknown plugin in {tag}")
    version = tomllib.loads(Path(plugin, "mud.toml").read_text())["version"]
    expected = f"{plugin}-v{version}"
    if not re.fullmatch(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}", version) or tag != expected:
        raise ValueError(f"Expected {expected}, got {tag}")
    return plugin, version


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def check_product(folder, plugin, version, target, suffix):
    package = folder / f"{plugin}-{target}.{suffix}"
    if digest(package) != (folder / f"{target}.sha256").read_text().strip():
        raise ValueError(f"Checksum mismatch for {package}")
    checks = json.loads((folder / "validation.json").read_text())
    mac = target == "macos-universal"
    if not checks or not all(r["ok"] and r["reference"] and r["name"] == plugin for r in checks):
        raise ValueError(f"Missing native validation for {target}")
    if mac and {r["architecture"] for r in checks} != {"arm64", "x86_64"}:
        raise ValueError("Missing a Mac architecture")
    module = f"{plugin}/{plugin}.vst3/Contents/Resources/moduleinfo.json"
    if suffix == "zip":
        with zipfile.ZipFile(package) as archive:
            names = set(archive.namelist())
            metadata = archive.read(module)
    else:
        with tarfile.open(package) as archive:
            names = set(archive.getnames())
            metadata = archive.extractfile(module).read()
    files = {"LICENSE", "AGPL-3.0.txt"}
    if mac:
        files.update(f"{plugin}.{ext}/Contents/MacOS/{plugin}" for ext in ("component", "app", "vst3"))
    elif target == "windows-x64":
        files.update([f"{plugin}.exe", f"{plugin}.vst3/Contents/x86_64-win/{plugin}.vst3"])
    else:
        arch = "aarch64" if target == "linux-arm64" else "x86_64"
        files.update([plugin, f"{plugin}.vst3/Contents/{arch}-linux/{plugin}.so"])
    if any(f"{plugin}/{file}" not in names for file in files):
        raise ValueError(f"Incomplete package for {target}")
    # JUCE's moduleinfo accepts trailing commas.
    if set(re.findall(r'"Version"\s*:\s*"([^"]+)"', metadata.decode())) != {version}:
        raise ValueError(f"Incorrect VST3 version for {target}")
    return package


def assemble(tag):
    plugin, version = plan(tag)
    out = Path("dist")
    out.mkdir()
    notes = []
    for target, (label, suffix) in TARGETS.items():
        folder = Path("artifacts", f"mud-products-{target}")
        package = check_product(folder, plugin, version, target, suffix)
        dest = out / f"{plugin}-{version}-{target}.{suffix}"
        shutil.copyfile(package, dest)
        url = f"https://github.com/Mergemat/low-fidelity/releases/download/{tag}/{dest.name}"
        notes.append(f"[{label}]({url})")
    Path("notes.md").write_text(" · ".join(notes) + "\n\nVST3 and standalone on all platforms. AU on macOS. Mac builds are ad hoc signed and unnotarized.\n")
    src = out / f"{plugin}-{version}-source.tar.gz"
    subprocess.run(["git", "archive", "--format=tar.gz", f"--prefix={plugin}-{version}/",
                    "-o", src, "HEAD", "--", plugin, "LICENSE", "AGPL-3.0.txt"], check=True)
    subprocess.run(["git", "-C", "sdk", "archive", "--format=tar.gz", "--prefix=MUD/",
                    "-o", (out / "MUD-source.tar.gz").resolve(), "HEAD"], check=True)
    # Match the compiler's own pinned JUCE source and digest.
    sdk = Path("sdk/src/toolchain.rs").read_text().split("const JUCE: Archive", 1)[1].split("};", 1)[0]
    url = re.search(r'url: "(https://codeload.github.com/juce-framework/JUCE/tar.gz/[0-9a-f]{40})"', sdk)[1]
    juce = out / "JUCE-source.tar.gz"
    subprocess.run(["curl", "-fsSL", "--retry", "3", url, "-o", juce], check=True)
    if digest(juce) != re.search(r'digest: "([0-9a-f]{64})"', sdk)[1]:
        raise ValueError("JUCE checksum mismatch")
    sums = "".join(f"{digest(p)}  {p.name}\n" for p in sorted(out.iterdir()))
    (out / "SHA256SUMS").write_text(sums)


if __name__ == "__main__":
    command, tag = sys.argv[1:]
    if command == "plan":
        plugin, version = plan(tag)
        print(f"plugin={plugin}")
        print(f"title={PLUGINS[plugin]} {version}")
    elif command == "assemble":
        assemble(tag)
    else:
        sys.exit("Expected plan or assemble")
