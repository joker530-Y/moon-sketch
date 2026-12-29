"""Build the static demo from pinned Mooncakes archives in isolated modules."""
from pathlib import Path
import hashlib
import json
import os
import shutil
import subprocess
import tempfile

SITE = Path(__file__).resolve().parent
ROOT = SITE.parent
HOME = Path(os.environ.get("MOON_HOME", Path.home() / ".moon"))
MODULE = "joker530-Y/moon-sketch"
PINS = {
    "0.1.0": "e6161d6c4c94d12078f509cc0146df26162fe875c91b0fdfd5740a9c34b1f396",
    "0.2.0": "5106a3218206ae11274d714ab57dd2f7b03e84d9ade4c7ed2fadc376011b1f0d",
}


def compile_app(work, out, version):
    folder = work / version
    folder.mkdir()
    (folder / "moon.mod").write_text('name = "demo/pages"\n', encoding="utf-8")
    subprocess.run(["moon", "add", f"{MODULE}@{version}"], cwd=folder, check=True)
    archive = HOME / "registry/cache" / MODULE / f"{version}.zip"
    if hashlib.sha256(archive.read_bytes()).hexdigest() != PINS[version]:
        raise ValueError(f"Unexpected archive for {version}")
    packages = {"study": (ROOT / "cmd/study", f"study-{version}.mjs")}
    if version == "0.2.0":
        packages["gateway"] = (ROOT / "examples/gateway", "gateway.mjs")
    for package, (src, filename) in packages.items():
        target = folder / package
        target.mkdir()
        for source in [src / "moon.pkg", *src.glob("*.mbt")]:
            shutil.copyfile(source, target / source.name)
        subprocess.run(["moon", "build", package, "--target", "js", "--release"],
                       check=True, cwd=folder)
        shutil.copyfile(folder / "_build/js/release/build" / package / f"{package}.js",
                        out / filename)


def build():
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        out = work / "public"
        out.mkdir()
        for version in PINS:
            compile_app(work, out, version)
        for name in ("index.html", "ui.js", "mobile.css", "compare.mjs", "worker.mjs"):
            shutil.copyfile(SITE / name, out / name)
        sample = ROOT / "examples/gateway/sample.jsonl"
        rows = [json.loads(line) for line in sample.read_text(encoding="utf-8").splitlines()]
        (out / "sample.mjs").write_text("export default " + json.dumps(rows) + ";\n", encoding="utf-8")
        core = HOME / "lib/core"
        licenses = [ROOT / "LICENSE", core / "LICENSE", core / "NOTICE"]
        (out / "licenses.txt").write_text("\n".join(p.read_text(encoding="utf-8") for p in licenses), encoding="utf-8")
        subprocess.run(["node", SITE / "test.mjs", out], check=True)
        dest = ROOT / "_build/pages"
        dest.mkdir(parents=True, exist_ok=True)
        if set(dest.iterdir()) - {dest / p.name for p in out.iterdir()}:
            raise ValueError("Unexpected files in _build/pages, use a clean build directory")
        shutil.copytree(out, dest, dirs_exist_ok=True)


if __name__ == "__main__":
    build()
