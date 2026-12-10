"""Tests for tools/prepare_shaders.py.

They run without the game disc: the manifest is versioned and the BAR parser
is tested with a synthetic archive built in memory.
"""

import collections
import io
import re
import struct
import sys
import tempfile
import unittest
from contextlib import redirect_stderr
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "tools"))

import prepare_shaders as ps  # noqa: E402

MANIFEST = REPO / "shaders" / "manifest.tsv"
HEX64 = re.compile(r"^[0-9a-f]{64}$")


def load_manifest():
    lines = MANIFEST.read_text(encoding="utf-8").splitlines()
    return lines[0].split("\t"), [line.split("\t") for line in lines[1:]]


class ManifestTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.header, cls.rows = load_manifest()

    def test_header(self):
        self.assertEqual(tuple(self.header), ps.MANIFEST_COLUMNS)

    def test_row_count_and_shape(self):
        self.assertEqual(len(self.rows), 2964)
        for row in self.rows:
            self.assertEqual(len(row), 6, row)

    def test_shader_models(self):
        sm = collections.Counter(r[3] for r in self.rows)
        self.assertEqual(sm, {"6.2": 2925, "6.5": 39})

    def test_stages(self):
        stages = collections.Counter(r[2] for r in self.rows)
        self.assertEqual(stages, {"ps": 1500, "vs": 1108, "cs": 334,
                                  "hs": 10, "ds": 10, "gs": 2})

    def test_flags(self):
        flags = collections.Counter(f for r in self.rows for f in r[5].split(",") if f != "-")
        self.assertEqual(flags["rayquery"], 17)
        self.assertEqual(flags["lowprec16"], 36)
        self.assertEqual(flags["waveops"], 10)
        self.assertEqual(flags["minprec"], 867)
        self.assertEqual(flags["typed_uav"], 2)
        known = set(ps.SFI0_FLAGS.values())
        self.assertTrue(set(flags) <= known, set(flags) - known)

    def test_rayquery_split(self):
        # 14 compute (AMD FFX denoiser) + 3 PopcornFX pixel shaders, all SM 6.5.
        rq = [r for r in self.rows if "rayquery" in r[5].split(",")]
        self.assertTrue(all(r[3] == "6.5" for r in rq))
        self.assertEqual(collections.Counter(r[2] for r in rq), {"cs": 14, "ps": 3})

    def test_hashes_and_sizes(self):
        for r in self.rows:
            self.assertRegex(r[0], HEX64)
            self.assertGreater(int(r[4]), 0)
        self.assertEqual(len({r[0] for r in self.rows}), len(self.rows))

    def test_sorted_unique_names(self):
        names = [r[1] for r in self.rows]
        self.assertEqual(names, sorted(names))
        self.assertEqual(len(set(names)), len(names))
        self.assertTrue(all(n.endswith(".hlslc") and "\\" not in n for n in names))


def make_dxbc(kind, major, minor, flags):
    """Minimal DXBC container with HASH, SFI0 and DXIL chunks."""
    chunks = [
        (b"SFI0", struct.pack("<Q", flags)),
        (b"HASH", struct.pack("<I", 0) + bytes(range(16))),
        (b"DXIL", struct.pack("<I", (kind << 16) | (major << 4) | minor) + b"\0" * 12),
    ]
    head = 32 + 4 * len(chunks)
    offsets, body = [], b""
    for fourcc, data in chunks:
        offsets.append(head + len(body))
        body += fourcc + struct.pack("<I", len(data)) + data
    total = head + len(body)
    return (b"DXBC" + b"\0" * 16 + struct.pack("<III", 1, total, len(chunks))
            + struct.pack(f"<{len(offsets)}I", *offsets) + body)


def wstr(s):
    return struct.pack("<I", len(s)) + s.encode("utf-16-le")


def make_hlslc(engine_stage, dxbc, numthreads=(0, 0, 0)):
    return (struct.pack("<I", 7) + wstr("demo\\shader.hlsl") + wstr("Main")
            + struct.pack("<IIB", engine_stage, 6, 0)
            + struct.pack("<I", 1) + wstr("ENABLE_16_BIT") + wstr("")
            + struct.pack("<I", 1) + wstr("demo\\common.hlsl") + b"\0" * 16
            + struct.pack("<III", *numthreads) + b"\0" * 7
            + struct.pack("<I", len(dxbc)) + dxbc
            + struct.pack("<I", 12) + b"\0" * 48)


class SyntheticBarTest(unittest.TestCase):
    def setUp(self):
        self.ps_dxbc = make_dxbc(0, 6, 2, 0x10)
        self.cs_dxbc = make_dxbc(5, 6, 5, 0x100000 | 0x40000 | 0x4000)
        self.files = [
            ("shader_cache_meta\\z_cs.hlslc", make_hlslc(5, self.cs_dxbc, (64, 1, 1))),
            ("shader_cache_meta\\a_ps.hlslc", make_hlslc(1, self.ps_dxbc)),
            ("readme.txt", b"not a shader"),
        ]
        self.data = ps.build_bar("game\\render", self.files)

    def test_header_and_table(self):
        bar = ps.BarArchive.from_bytes(self.data)
        self.assertEqual(bar.root, "game\\render")
        self.assertEqual([e.name for e in bar.entries], [f[0] for f in self.files])
        for entry, (_, payload) in zip(bar.entries, self.files):
            self.assertEqual(bar.read(entry), payload)
            self.assertEqual(entry.compression, 0)

    def test_shaders_and_manifest(self):
        shaders = ps.shaders_from_archive(ps.BarArchive.from_bytes(self.data))
        rows = ps.manifest_rows(shaders)
        self.assertEqual([r[1] for r in rows],
                         ["shader_cache_meta/a_ps.hlslc", "shader_cache_meta/z_cs.hlslc"])
        self.assertEqual(rows[0][2:], ("ps", "6.2", str(len(self.ps_dxbc)), "minprec"))
        self.assertEqual(rows[1][2:4], ("cs", "6.5"))
        self.assertEqual(rows[1][5], "waveops,lowprec16,rayquery")
        self.assertEqual(shaders[1].numthreads, (64, 1, 1))
        self.assertEqual(shaders[0].dxbc, self.ps_dxbc)
        self.assertEqual(shaders[0].defines, [("ENABLE_16_BIT", "")])
        self.assertEqual(shaders[0].info.module_hash, bytes(range(16)).hex())

    def test_from_path_extract_and_manifest_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            bar_path = Path(tmp) / "test.bar"
            bar_path.write_bytes(self.data)
            shaders = ps.load_shaders(bar_path)
            out = Path(tmp) / "out"
            self.assertEqual(ps.extract(shaders, out), 2)
            self.assertEqual((out / "shader_cache_meta" / "z_cs.dxil").read_bytes(), self.cs_dxbc)
            m = Path(tmp) / "m.tsv"
            ps.write_manifest(shaders, m)
            first = m.read_bytes()
            ps.write_manifest(ps.load_shaders(bar_path), m)
            self.assertEqual(first, m.read_bytes())

    def test_rejects_bad_magic_and_version(self):
        with self.assertRaises(ps.FormatError):
            ps.BarArchive.from_bytes(b"XXXX" + self.data[4:])
        bad = bytearray(self.data)
        struct.pack_into("<I", bad, 4, 5)
        with self.assertRaises(ps.FormatError):
            ps.BarArchive.from_bytes(bytes(bad))
        with self.assertRaises(ps.FormatError):
            ps.BarArchive.from_bytes(self.data[:0x100])

    def test_rejects_stage_mismatch(self):
        with self.assertRaises(ps.FormatError):
            ps.parse_hlslc("x.hlslc", make_hlslc(0, self.ps_dxbc))  # 0 = VS in the engine

    def test_convert_without_msc_prints_help(self):
        with tempfile.TemporaryDirectory() as tmp:
            err = io.StringIO()
            with redirect_stderr(err):
                rc = ps.main(["--convert", tmp, "--out-metallib", tmp,
                              "--msc-bin", str(Path(tmp) / "does-not-exist")])
            self.assertEqual(rc, 3)
            self.assertIn("developer.apple.com/metal/shader-converter", err.getvalue())


class MscCommandTest(unittest.TestCase):
    def test_default_targets_macos15(self):
        cmd = ps.msc_command("msc", Path("a.dxil"), Path("a.metallib"), ps.DEFAULT_MIN_OS)
        self.assertEqual(cmd, ["msc", "a.dxil", "-o", "a.metallib",
                               "--minimum-os-build-version=15.0.0"])

    def test_root_signature_is_passed(self):
        cmd = ps.msc_command("msc", Path("a.dxil"), Path("a.metallib"), "15.0.0",
                             Path("rs.json"))
        self.assertEqual(cmd[-1], "--root-signature=rs.json")

    def test_failure_reason_skips_generic_last_line(self):
        out = "Unbounded arrays require specifying a root signature\nCompilation failed\n"
        self.assertEqual(ps.failure_reason(out, 1),
                         "Unbounded arrays require specifying a root signature")
        self.assertEqual(ps.failure_reason("Compilation failed\n", 7), "code 7")
        self.assertEqual(ps.failure_reason("", 2), "code 2")


if __name__ == "__main__":
    unittest.main()
