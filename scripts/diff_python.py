#!/usr/bin/env python3
"""Differential test comparing real Python itertools/functools against moonstl/iter and moonstl/fn."""

from functools import lru_cache
from itertools import compress, islice, pairwise
import heapq
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main():
    seq = [3, 1, 4, 1, 5, 9, 2, 6]
    py_pairwise = [list(p) for p in pairwise(seq)]
    py_islice = list(islice(seq, 1, 7, 2))
    py_compress = list(compress(seq, [True, False, True, False, True, True, False, True]))
    py_kmerge = list(heapq.merge([1, 4, 7], [2, 3, 9], [0, 5]))

    @lru_cache(maxsize=2)
    def square(x: int) -> int:
        return x * x

    lru_seq = [square(1), square(2), square(1), square(3), square(2)]
    lru_info = square.cache_info()

    mbt_main = """///|
fn main {
  let seq : Array[Int32] = [3, 1, 4, 1, 5, 9, 2, 6]
  let pw = @iter.pairwise(seq[:].iter()).map(fn(p) { [p.0, p.1] }).to_array()
  let sl = @iter.islice(seq[:].iter(), start=1, stop=Some(7), step=2).to_array()
  let comp = @iter.compress(
    seq[:].iter(),
    [true, false, true, false, true, true, false, true][:].iter(),
  ).to_array()
  let km = @iter.kmerge([
    [1, 4, 7][:].iter(),
    [2, 3, 9][:].iter(),
    [0, 5][:].iter(),
  ][:]).to_array()
  let cache = try @fn.Memoized::new_lru(capacity=2, fn(x : Int32) { x * x }) catch {
    _ => abort("lru")
  }
  let lru_out = [cache.call(1), cache.call(2), cache.call(1), cache.call(3), cache.call(2)]
  let st = cache.stats()
  println(
    "{\\"pairwise\\":\\{pw},\\"islice\\":\\{sl},\\"compress\\":\\{comp},\\"kmerge\\":\\{km},\\"lru_out\\":\\{lru_out},\\"hits\\":\\{st.hits},\\"misses\\":\\{st.misses}}",
  )
}
"""
    with tempfile.TemporaryDirectory(prefix="moonstl-diff-") as tmp:
        tp = Path(tmp)
        (tp / "src").mkdir()
        (tp / "moon.mod").write_text(
            'name = "moonstl-diff-probe"\n'
            'version = "0.1.0"\n'
            'source = "src"\n'
            'import {\n'
            '  "moonbitstack/moonstl@0.4.0",\n'
            '}\n',
            encoding="utf-8",
        )
        (tp / "moon.work").write_text(
            f'members = [\n  ".",\n  "{ROOT.as_posix()}",\n]\n',
            encoding="utf-8",
        )
        (tp / "src" / "moon.pkg").write_text(
            'pkgtype(kind: "executable")\n'
            'import {\n'
            '  "moonbitstack/moonstl/iter",\n'
            '  "moonbitstack/moonstl/fn",\n'
            '}\n',
            encoding="utf-8",
        )
        (tp / "src" / "main.mbt").write_text(mbt_main, encoding="utf-8")
        subprocess.run(["moon", "update"], cwd=tp, check=True)
        res = subprocess.run(
            ["moon", "run", "src", "--target", "native"],
            cwd=tp,
            check=True,
            capture_output=True,
            text=True,
        )
        got = json.loads(res.stdout.strip().splitlines()[-1])

    assert got["pairwise"] == py_pairwise, f"pairwise mismatch: {got['pairwise']} != {py_pairwise}"
    assert got["islice"] == py_islice, f"islice mismatch: {got['islice']} != {py_islice}"
    assert got["compress"] == py_compress, f"compress mismatch: {got['compress']} != {py_compress}"
    assert got["kmerge"] == py_kmerge, f"kmerge mismatch: {got['kmerge']} != {py_kmerge}"
    assert got["lru_out"] == lru_seq, f"lru_out mismatch: {got['lru_out']} != {lru_seq}"
    assert got["hits"] == lru_info.hits and got["misses"] == lru_info.misses, (
        f"lru stats mismatch: {got['hits']}/{got['misses']} != {lru_info.hits}/{lru_info.misses}"
    )
    print("diff_python passed: pairwise, islice, compress, kmerge, lru_cache (6/6 exact match)")


if __name__ == "__main__":
    main()
