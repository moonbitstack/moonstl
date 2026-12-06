#!/usr/bin/env python3
"""Build the moonstl showcase site.

Steps:
  1. regenerate site/api.json from the package interfaces (scripts/gen_api.py)
  2. compile the browser bridge in a temporary workspace to WebAssembly (wasm-gc)
  3. copy that module to site/moonstl.wasm, where the page instantiates it

The site is then served statically (e.g. `python -m http.server` from site/).
Running this after any library change keeps the demos and the API reference in
step with the code.
"""

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
BRIDGE = SITE / "bridge"
WASM_DST = SITE / "moonstl.wasm"


def run(cmd, **kw):
    print("$", " ".join(str(c) for c in cmd))
    subprocess.run(cmd, check=True, **kw)


def main():
    # 1. API reference straight from the interfaces.
    run([sys.executable, str(ROOT / "scripts" / "gen_api.py")])

    # 2. Compile the bridge in a temporary workspace to wasm-gc.
    with tempfile.TemporaryDirectory(prefix="moonstl-bridge-") as tmp:
        tmp_path = Path(tmp)
        shutil.copytree(BRIDGE / "src", tmp_path / "src")
        (tmp_path / "moon.mod").write_text(
            'name = "moonstl-site-bridge"\n'
            'version = "0.1.0"\n'
            'source = "src"\n'
            'import {\n'
            '  "moonbitstack/moonstl@0.3.0",\n'
            '  "moonbitstack/moonjson@0.5.2",\n'
            '}\n',
            encoding="utf-8",
        )
        (tmp_path / "moon.work").write_text(
            f'members = [\n  ".",\n  "{ROOT.as_posix()}",\n]\n',
            encoding="utf-8",
        )
        run(["moon", "update"], cwd=tmp_path)
        run(["moon", "build", "--target", "wasm-gc", "--release"], cwd=tmp_path)
        wasm_src = (
            tmp_path
            / "_build"
            / "wasm-gc"
            / "release"
            / "build"
            / "moonstl-site-bridge"
            / "main"
            / "main.wasm"
        )
        if not wasm_src.exists():
            sys.exit("bridge module not found at %s" % wasm_src)
        shutil.copyfile(wasm_src, WASM_DST)

    print(
        "site ready: %s  (%d KB wasm-gc module, %s api.json)"
        % (SITE, WASM_DST.stat().st_size // 1024, "site/api.json")
    )


if __name__ == "__main__":
    main()
