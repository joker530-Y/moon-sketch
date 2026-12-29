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
VERSION = "0.2.0"  # Public consumer pin, independent of candidate ZIP version.
SHA256 = "5106a3218206ae11274d714ab57dd2f7b03e84d9ade4c7ed2fadc376011b1f0d"
DEP = f"{MODULE}@{VERSION}"
PACKAGES = {"bloom", "cms", "cuckoo", "hash", "hll", "tdigest"}


def run(folder, *args, capture=False):
    return subprocess.run(args, cwd=folder, check=True, text=True, encoding="utf-8",
                          stdout=subprocess.PIPE if capture else (sys.stdout if args[0] == "node" else sys.stderr)).stdout


def unpack(folder, archive=None):
    version = module_version(ROOT)
    if archive is None:
        run(ROOT, "moon", "package")
        archive = ROOT / "_build/publish" / f"{MODULE.replace('/', '-')}-{version}.zip"
    print(f"ZIP SHA-256 {hashlib.sha256(archive.read_bytes()).hexdigest()}", file=sys.stderr)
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


def module_version(folder):
    text = (folder / "moon.mod").read_text(encoding="utf-8")
    versions = re.findall(r'^version = "([^"]+)"$', text, re.M)
    if len(versions) != 1 or f'name = "{MODULE}"' not in text.splitlines():
        raise ValueError("Unexpected module identity")
    return versions[0]


def check_runtime(folder, version):
    source = (folder / "moon_sketch.mbt").read_text(encoding="utf-8")
    if f'pub let version : String = "{version}"' not in source.splitlines():
        raise ValueError("Inconsistent runtime version")


def example(readme, version=VERSION):
    text = readme.read_text(encoding="utf-8")
    dep = f"{MODULE}@{version}"
    commands = re.findall(r"\bmoon (add|view) ([^\s\x60]+)", text)
    badges = re.findall(r"\[Mooncakes ([^\]]+)\]", text)
    if ("add", dep) not in commands or any(pin != dep for _, pin in commands) or any(
        badge != version for badge in badges
    ):
        raise ValueError(f"Inconsistent install instructions in {readme.name}")
    blocks = re.findall(r"\*\*\x60app/(.*?)\x60\*\*\s+\x60{3}moonbit\n(.*?)\n\x60{3}", text, re.S)
    files = dict(blocks)
    if len(blocks) != 3 or set(files) != {"moon.mod", "moon.pkg", "main.mbt"}:
        raise ValueError(f"Missing consumer example in {readme.name}")
    if re.findall(r'"([^"]+@[^"]+)"', files["moon.mod"]) != [dep]:
        raise ValueError(f"Unexpected example pin in {readme.name}")
    return files, text.split("\x60\x60\x60text\n", 1)[1].split("\n\x60\x60\x60", 1)[0]


def examples(folder, version):
    pair = example(folder / "README.md", version)
    if example(folder / "README.en.md", version) != pair:
        raise ValueError(f"README consumers differ in {folder}")
    return pair


def write_example(app, pair):
    app.mkdir()
    for name, content in pair[0].items():
        (app / name).write_text(content + "\n", encoding="utf-8")


def run_example(app, expected, target, label):
    run(app, "moon", "check", "--deny-warn", "--target", target)
    actual = run(app, "moon", "run", ".", "--target", target, capture=True).strip()
    if actual != expected:
        raise ValueError((label, actual, expected))
    print(f"README verified on {target} via {label}", file=sys.stderr, flush=True)


API_BASE = "446ff958e45dcdac2b815098cff049831331852e"


def declarations(text):
    # MBTI for these packages contains opaque types, values, functions and
    # derived error enums. Keep enum variants and derives with their owner.
    pending = []
    for line in text.splitlines():
        if not line or line.startswith("//"):
            continue
        if not line.startswith((" ", "}", ")")) and pending and not pending[-1].startswith("#"):
            yield "\n".join(pending)
            pending = []
        pending.append(line)
    if pending:
        yield "\n".join(pending)


def compare_api(name, before, after):
    missing = {x for x in declarations(before) if not x.startswith("import {")}
    missing.difference_update(declarations(after))
    if missing:
        raise ValueError(f"{name} removed or changed declarations: {sorted(missing)}")


def check_api(installed=None):
    for package in ["", *sorted(PACKAGES)]:
        file = Path(package) / "pkg.generated.mbti"
        old = ((installed / file).read_text(encoding="utf-8") if installed else
               run(ROOT, "git", "show", f"{API_BASE}:{file.as_posix()}", capture=True))
        compare_api(file, old, (ROOT / file).read_text(encoding="utf-8"))
    print(f"Checked 7 public interfaces against {DEP if installed else API_BASE}", file=sys.stderr)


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
    candidate = module_version(ROOT) if args.registry else unpack(library, args.archive)
    docs = ROOT if args.registry else library
    check_runtime(docs, candidate)
    pair = examples(docs, candidate)
    if args.archive:
        # Exercise the exact package before adding either consumer to the workspace.
        run(library, "moon", "check", "--deny-warn", "--target", args.target)
        run(library, "moon", "test", "--target", args.target)
    app = root / "analytics"
    write_example(app, pair)
    gateway = root / "gateway"
    shutil.copytree(ROOT / "examples/gateway", gateway,
                    ignore=shutil.ignore_patterns("_build", ".mooncakes"))
    if f'"{MODULE}@{candidate}"' not in (gateway / "moon.mod").read_text(encoding="utf-8"):
        raise ValueError("Unexpected gateway version")
    if args.registry:
        home = Path(os.environ.get("MOON_HOME", Path.home() / ".moon"))
        run(app, "moon", "update")
        for folder in ([app, gateway] if args.target == "js" else [app]):
            mod = folder / "moon.mod"
            mod.write_text(mod.read_text(encoding="utf-8").split("import {")[0], encoding="utf-8")
            run(folder, "moon", "add", "--no-update", DEP)
            if f'"{DEP}"' not in mod.read_text(encoding="utf-8"):
                raise ValueError("Unexpected dependency selection")
            verify_install(folder, home)
        installed = app / ".mooncakes" / MODULE
        if module_version(installed) != VERSION:
            raise ValueError("Unexpected published version")
        check_runtime(installed, VERSION)
        check_api(installed)
        published = examples(installed, VERSION)
        archive_app = root / "published"
        write_example(archive_app, published)
        run_example(archive_app, published[1], args.target, "published README")
        verify_install(archive_app, home)
    else:
        run(root, "moon", "work", "init", "analytics", "gateway", "library")
    run_example(app, pair[1], args.target, "registry" if args.registry else "ZIP")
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
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--archive", type=Path, help="Verify and test an existing ZIP against this checkout")
    mode.add_argument("--registry", action="store_true", help="Use moon add after publication")
    parser.add_argument("--target", default="js", choices=["wasm", "wasm-gc", "js", "native"])
    parser.add_argument("--stdin", action="store_true", help="Replay normalized JSONL instead of demo traffic")
    mode.add_argument("--api-only", action="store_true", help="Compare generated interfaces with the release commit")
    options = parser.parse_args()
    if options.api_only:
        if options.stdin:
            parser.error("--api-only runs separately")
        check_api()
        sys.exit(0)
    if options.stdin and options.target != "js":
        parser.error("--stdin requires --target js")
    with tempfile.TemporaryDirectory(prefix="moon-sketch-") as tmp:
        check(Path(tmp), options)
