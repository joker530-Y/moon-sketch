"""Build isolated public-API drivers. Only pinned package ZIPs are unpacked."""

import hashlib
import os
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUR = "joker530-Y/moon-sketch"
F = "Hhsqoo/moon-frequency-sketch"
D = "yhsrtty/moon-distinct-sketch"
K = "cauchyQ/moon-sketch-kit"
PINS = {
    "release": (
        OUR,
        "0.1.0",
        "e6161d6c4c94d12078f509cc0146df26162fe875c91b0fdfd5740a9c34b1f396",
    ),
    "frequency": (
        F,
        "0.2.0",
        "4caeecd733e63fdb33def893f63d60c2acba7c8fb6140b4a1e199a4b5d1b4d83",
    ),
    "distinct": (
        D,
        "0.2.1",
        "58a5f17b4d9db7273bc104330ba2c4c2b2501fe91a2db49a4ea5b644f9e35807",
    ),
    "previous": (
        D,
        "0.2.0",
        "147101351a9b25c95493310e9ddd7301c26ae6650399deab36a8b01b4fa97f34",
    ),
    "kit": (
        K,
        "0.1.0",
        "e8ac6bfb4c93b4abc60c20e9c54f36e461197f3842b322a06c4dec79e9f159f6",
    ),
}
QUERIES = {"cms": 100000, "hll": 512, "quantile": 50000}
Q = "[50, 90, 95, 99][i % 4]"
# Package, state type, constructor, single mutation, read, finalization.
DRIVERS = {
    "ours": [
        (
            "cms",
            "CountMinSketch",
            "CountMinSketch::new(2048,4)",
            "s.add_string(x)",
            "s.estimate_string(x).to_double()",
            "",
        ),
        (
            "hll",
            "HyperLogLog",
            "HyperLogLog::new(12)",
            "s.add_string(x)",
            "s.count()",
            "",
        ),
        (
            "tdigest",
            "TDigest",
            "TDigest::new()",
            "s.add(x.to_double())",
            's.quantile(x.to_double()/100.0) catch { _ => abort("q") }',
            "s.compress()",
        ),
    ],
    "frequency": [
        (
            "sketch/cms",
            "CountMinSketch",
            "CountMinSketch::new(4,2048)",
            "s.add_str(x,1L)",
            "s.estimate_str(x).to_double()",
            "",
        ),
        (
            "sketch/cardinality",
            "HyperLogLog",
            "HyperLogLog::new(12).unwrap()",
            "s.add_str(x)",
            "s.estimate().to_double()",
            "",
        ),
        (
            "sketch/quantile",
            "TDigest",
            "TDigest::new(100).unwrap()",
            "s.add(x.to_double()).unwrap()",
            "s.quantile(x.to_double()/100.0).unwrap()",
            "s.compress()",
        ),
    ],
    "distinct": [
        (
            "src/countmin",
            "CountMinSketch",
            "CountMinSketch::new(4,2048)",
            "s.add(x,1L)",
            "s.estimate_frequency(x).to_double()",
            "",
        ),
        (
            "src/hll",
            "HyperLogLog",
            "HyperLogLog::new(12)",
            "s.add_string(x)",
            "s.cardinality()",
            "",
        ),
        (
            "src/quantile",
            "QuantileSummary",
            "QuantileSummary::new(@lib.QuantileConfig::new(0.01,200))",
            "s.add(x.to_double())",
            "s.quantile(x.to_double()/100.0).unwrap()",
            "",
        ),
    ],
    "kit": [
        (
            "",
            "CountMinSketch",
            "count_min_new(2048,4)",
            "s = @lib.count_min_add(s,x)",
            "@lib.count_min_estimate(s,x).to_double()",
            "",
        ),
        (
            "",
            "HyperLogLogLite",
            "hll_new(4096)",
            "s = @lib.hll_add(s,x)",
            "@lib.hll_estimate(s)",
            "",
        ),
        (
            "",
            "QuantileSummary",
            "quantile_new()",
            "s = @lib.quantile_add(s,x)",
            "@lib.quantile_value(s,x).unwrap().to_double()",
            "s = @lib.quantile_sorted(s)",
        ),
    ],
}


def driver(app, name, module, algo, alternate):
    variant = {"previous": "distinct", "release": "ours"}.get(name, name)
    pkg, state, create, add, read, finish = DRIVERS[variant][list(QUERIES).index(algo)]
    path = module + ("/" + pkg if pkg else "")
    imports = [f'"{path}" @lib', '"moonbitlang/core/bench"', '"moonbitlang/core/env"']
    snapshot = ""
    if variant == "ours":
        snapshot = ("s.to_bytes()", f"@lib.{state}::from_bytes(data)")
    if variant == "frequency" and algo == "cms":
        imports.append(f'"{module}/codec"')
        snapshot = (
            "Bytes::from_array(@codec.cms_serialize(s).map(v => v.to_byte()))",
            "@codec.cms_deserialize(data.to_array().map(v => v.to_int())).unwrap()",
        )
    if variant == "distinct" and algo != "cms":
        imports.append(f'"{module}/src/serde"')
        snapshot = (
            f"Bytes::from_array(@serde.serialize_{algo}(s))",
            f"@serde.deserialize_{algo}(data.to_array())"
            + (".unwrap()" if algo == "quantile" else ""),
        )
    if snapshot:
        encode, decode = snapshot
        if variant == "ours" or (variant == "distinct" and algo == "quantile"):
            result = (
                "(try Ok(" + decode + ") catch { e => Err(e) })"
                if variant == "ours"
                else decode.removesuffix(".unwrap()")
            )
            decode = (
                "match "
                + result
                + ' { Ok(v) => v; Err(_) => { println("REJECT"); return } }'
            )
        imports.append('"moonbitlang/core/encoding/base64"')
        snapshot = f"""let raw = {encode}
  println(@base64.encode(raw))
  let data = match @env.get_env_var("WIRE") {{
    Some(encoded) => @base64.decode(encoded)
    None => raw
  }}
  let restored = {decode}
  println(values(restored,seed).map(v => v.to_string()).join(","))"""
    template = (HERE / "driver.mbt.in").read_text()
    x = {
        "cms": 'seed.to_string()+":"+(if skew && j%5 != 0 { j%16 } else { j%8192 }).to_string()',
        "hll": 'seed.to_string()+":"+(if skew { j%10000 } else { j }).to_string()',
        "quantile": "if skew { (if j < n*901/1000 { 10000 } else { 1000000 }) + j*1000/n } else { j }",
    }[algo]
    key = {
        "cms": 'seed.to_string()+":"+(i%8192).to_string()',
        "hll": "0",
        "quantile": Q,
    }[algo]
    if alternate:
        if algo == "cms":
            if variant == "ours":
                create = "CountMinSketch::new(8192,4,compact=true)"
            if variant == "kit":
                create = "count_min_new(4096,4)"
        if algo == "hll":
            x = 'seed.to_string()+":event:"+(((if skew { j%10000 } else { j }).to_int64()*104729L)%1000000007L).to_string()'
        if algo == "quantile":
            template = (
                template.replace("let j =", "let k =")
                .replace(
                    "let x = INPUT",
                    "let j = ((k+10L*k*k)%n.to_int64()).to_int()\n    let x = INPUT",
                )
                .replace("% n.to_int64()).to_int()", "% n.to_int64())")
            )
    replacements = {
        "STATE": "@lib." + state,
        "CREATE": "@lib." + create,
        "MUT": "mut" if variant == "kit" else "",
        "INPUT": x,
        "ADD": add,
        "FINISH": finish,
        "KEY": key,
        "READ": read,
        "SNAP": snapshot,
        "SAMPLES": {"cms": 8192, "hll": 1, "quantile": 4}[algo],
        "QUERIES": QUERIES[algo],
        "WARM": min(2000, QUERIES[algo]),
    }
    for token, value in replacements.items():
        template = template.replace(token, str(value))
    if algo != "cms":
        template = template.replace("i : Int, seed : Int", "i : Int, _seed : Int")
    if algo == "hll":
        template = template.replace("let x = 0", "").replace(
            "i : Int, _seed", "_i : Int, _seed"
        )
    if variant != "ours":
        template = template.replace(" raise {", " {")
    folder = app / algo
    folder.mkdir(exist_ok=True)
    (folder / "main.mbt").write_text(template)
    (folder / "moon.pkg").write_text(
        "import { "
        + ", ".join(imports)
        + ' }\noptions("is-main":true,"native-stub":["alloc.c"])\n'
    )
    shutil.copy(HERE / "alloc.c", folder)


def build(dest, name, alternate=False):
    work = dest / name
    app = work / "app"
    app.mkdir(parents=True, exist_ok=True)
    library = work / "library"
    if name == "ours":
        module = OUR
        manifest = (ROOT / "moon.mod").read_text(encoding="utf-8")
        version = re.search(r'^version = "([^"]+)"$', manifest, re.M)[1]
        library.mkdir(exist_ok=True)
        shutil.copy(ROOT / "moon.mod", library)
        for pkg in ["hash", "cms", "hll", "tdigest"]:
            shutil.copytree(ROOT / pkg, library / pkg, dirs_exist_ok=True)
    else:
        module, version, checksum = PINS[name]
        cache = Path(
            os.environ.get(
                "ARCHIVES",
                Path(os.environ.get("MOON_HOME", Path.home() / ".moon"))
                / "registry/cache",
            )
        )
        archive = cache / module / (version + ".zip")
        if hashlib.sha256(archive.read_bytes()).hexdigest() != checksum:
            raise ValueError(archive)
        with zipfile.ZipFile(archive) as z:
            z.extractall(library)
    (app / "moon.mod").write_text(
        f'name = "study/lab"\nimport {{ "{module}@{version}", }}\n'
    )
    for algo in QUERIES:
        driver(app, name, module, algo, alternate)
    if not (work / "moon.work").exists():
        subprocess.run(["moon", "work", "init", "app", "library"], cwd=work, check=True)
    for target in ("js", "native"):
        subprocess.run(
            ["moon", "build", "--target", target, "--release", "-q"],
            cwd=app,
            check=True,
        )


if __name__ == "__main__":
    alternate = "--alternate" in sys.argv
    if alternate:
        sys.argv.remove("--alternate")
    for name in sys.argv[2:] or ["ours", *PINS]:
        build(Path(sys.argv[1]).resolve(), name, alternate)
