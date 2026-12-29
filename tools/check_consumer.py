"""Verify the real module ZIP or a published release from an isolated consumer."""
import argparse
import hashlib
import os
import sys
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
MODULE = "joker530-Y/moon-sketch"
VERSION = "0.1.0"  # Public consumer pin, independent of candidate ZIP version.
SHA256 = "e6161d6c4c94d12078f509cc0146df26162fe875c91b0fdfd5740a9c34b1f396"
DEP = f"{MODULE}@{VERSION}"
PACKAGES = {"bloom", "cms", "cuckoo", "hash", "hll", "tdigest"}


def run(folder, *args, capture=False):
    return subprocess.run(args, cwd=folder, check=True, text=True, encoding="utf-8",
                          stdout=subprocess.PIPE if capture else (sys.stdout if args[0] == "node" else sys.stderr)).stdout


def unpack(folder):
    version = re.search(r'^version = "([^"]+)"$', (ROOT / "moon.mod").read_text(encoding="utf-8"), re.M)[1]
    run(ROOT, "moon", "package")
    archive = ROOT / "_build/publish" / f"{MODULE.replace('/', '-')}-{version}.zip"
    tracked = set(run(ROOT, "git", "ls-files", capture=True).splitlines())
    allowed = {"moon.mod", "LICENSE", "README.md", "README.en.md"}
    for path in tracked:
        file = Path(path)
        if (file.parent == Path(".") or file.parent.as_posix() in PACKAGES) and (
            file.suffix in {".mbt", ".mbti"} or file.name == "moon.pkg"
        ):
            allowed.add(path)
    with zipfile.ZipFile(archive) as z:
        if len(z.namelist()) != len(allowed) or set(z.namelist()) != allowed:
            raise ValueError(("unexpected or missing package entries", set(z.namelist()) ^ allowed))
        for name in allowed:
            if z.read(name) != (ROOT / name).read_bytes():
                raise ValueError(("archive content differs", name))
        z.extractall(folder)
    # Reviewed Apache-2.0 text with project attribution, normalized to LF.
    license_text = (folder / "LICENSE").read_text(encoding="utf-8")
    if hashlib.sha256(license_text.encode()).hexdigest() != "cd5b13d0927ad3d9ba15b3439c26bcb71cc47bbc975a072dd421c9ce1ef69c63":
        raise ValueError("Review LICENSE changes before updating the package check")
    manifest = (folder / "moon.mod").read_text(encoding="utf-8")
    for declaration in (f'name = "{MODULE}"', f'version = "{version}"', 'license = "Apache-2.0"',
                        'readme = "README.md"', 'repository = "https://github.com/joker530-Y/moon-sketch"'):
        if declaration not in manifest.splitlines():
            raise ValueError(declaration)
    print(f"Verified {len(allowed)} files in {archive.name}", file=sys.stderr, flush=True)
    return version


def example(readme):
    text = readme.read_text(encoding="utf-8")
    files = dict(re.findall(r"\*\*\x60app/(.*?)\x60\*\*\s+\x60{3}moonbit\n(.*?)\n\x60{3}", text, re.S))
    if set(files) != {"moon.mod", "moon.pkg", "main.mbt"} or f'"{DEP}"' not in files["moon.mod"]:
        raise ValueError(f"Missing consumer example in {readme.name}")
    return files, text.split("\x60\x60\x60text\n", 1)[1].split("\n\x60\x60\x60", 1)[0]


def verify_install(folder, home):
    archive = home / "registry/cache" / MODULE / f"{VERSION}.zip"
    if hashlib.sha256(archive.read_bytes()).hexdigest() != SHA256:
        raise ValueError(f"Archive checksum mismatch for {DEP}")
    installed = folder / ".mooncakes" / MODULE
    with zipfile.ZipFile(archive) as z:
        for name in z.namelist():
            if not name.endswith("/") and (installed / name).read_bytes() != z.read(name):
                raise ValueError(("installed file differs", name))
    print(f"Verified {DEP} SHA-256 {SHA256} for {folder.name}", file=sys.stderr)


def check(root, args):
    library = root / "library"
    if not args.registry:
        candidate = unpack(library)
    docs = ROOT if args.registry else library
    files, expected = example(docs / "README.md")
    if example(docs / "README.en.md") != (files, expected):
        raise ValueError("README consumers differ")
    app = root / "analytics"
    app.mkdir()
    for name, content in files.items():
        (app / name).write_text(content + "\n", encoding="utf-8")
    gateway = root / "gateway"
    shutil.copytree(ROOT / "examples/gateway", gateway,
                    ignore=shutil.ignore_patterns("_build", ".mooncakes"))
    if args.registry:
        # No moon.work, path dependency or vendored library in this mode.
        home = Path(os.environ.get("MOON_HOME", Path.home() / ".moon"))
        run(app, "moon", "update")
        for folder in ([app, gateway] if args.target == "js" else [app]):
            mod = folder / "moon.mod"
            mod.write_text(mod.read_text(encoding="utf-8").split("import {")[0], encoding="utf-8")
            run(folder, "moon", "add", "--no-update", DEP)
            if f'"{DEP}"' not in mod.read_text(encoding="utf-8"):
                raise ValueError("Unexpected dependency selection")
            verify_install(folder, home)
    else:
        for folder in (app, gateway):
            mod = folder / "moon.mod"
            text = mod.read_text(encoding="utf-8")
            if f'"{DEP}"' not in text:
                raise ValueError(f"Expected {DEP} in {folder.name}")
            mod.write_text(text.replace(DEP, f"{MODULE}@{candidate}"), encoding="utf-8")
        run(root, "moon", "work", "init", "analytics", "gateway", "library")
    run(app, "moon", "check", "--deny-warn", "--target", args.target)
    actual = run(app, "moon", "run", ".", "--target", args.target, capture=True).strip()
    if actual != expected:
        raise ValueError(("README output", actual, expected))
    print(f"README verified on {args.target} via {'registry' if args.registry else 'ZIP'}",
          file=sys.stderr, flush=True)
    if args.target != "js":
        return
    run(gateway, "moon", "check", "--deny-warn", "--target", "js")
    run(gateway, "moon", "build", "--release", "--target", "js")
    builds = list(root.rglob("_build/js/release/build/**/gateway.js"))
    if len(builds) != 1:
        raise ValueError(("gateway artifacts", builds))
    run(gateway, "node", "gateway.mjs", str(builds[0]), "--stdin" if args.stdin else "--test")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--registry", action="store_true", help="Use moon add after publication")
    parser.add_argument("--target", default="js", choices=["wasm", "wasm-gc", "js", "native"])
    parser.add_argument("--stdin", action="store_true", help="Replay normalized JSONL instead of demo traffic")
    options = parser.parse_args()
    if options.stdin and options.target != "js":
        parser.error("--stdin requires --target js")
    with tempfile.TemporaryDirectory(prefix="moon-sketch-") as tmp:
        check(Path(tmp), options)
