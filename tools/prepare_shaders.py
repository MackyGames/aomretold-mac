#!/usr/bin/env python3
"""Prepares the DX12 shaders of Age of Mythology: Retold for Metal.

Reads ``game/render/ShaderCacheDX12.bar`` (BAR v6 archive of the BANG engine),
opens every ``.hlslc`` it holds and pulls out the DXBC container with the DXIL
bytecode that Apple Metal Shader Converter needs.

Modes (they can be combined in a single invocation):

  --manifest OUT.tsv
      Writes the deterministic manifest (sorted by name) with columns
      ``hash  name  stage  sm  size_bytes  flags``. ``hash`` is the SHA-256 of
      the extracted DXBC container; ``flags`` comes from the SFI0 chunk.
  --extract DIR
      Writes each DXBC container as ``DIR/<name>.dxil``. DIR must be outside
      the repo: the bytecode belongs to the game and is not versioned.
  --convert DIR --out-metallib DIR_OUT
      Converts every ``.dxil`` in DIR to ``.metallib`` in parallel with
      ``metal-shaderconverter`` and reports successes and failures (shaders
      with ray query counted apart).

Uses only the Python 3 standard library. Writes nothing to the game
directory: it opens it read-only.

BAR v6 format (little-endian), verified on ShaderCacheDX12.bar:

  0x000  char[4]  "ESPN"
  0x004  u32      version = 6
  0x008  u32      0x44332211 (byte order mark)
  0x00C  u8[264]  reserved (zeros)
  0x114  u32      checksum (unidentified algorithm; not validated)
  0x118  u32      number of files
  0x11C  u32      reserved
  0x120  u64      offset of the file table
  0x128  u64      reserved
  0x130  ...      file data

  Table: wstr root folder, u32 number of entries and, per entry:
    u64 offset, u32 size_on_disk, u32 size_uncompressed,
    u32 size_in_memory, wstr relative path, u32 compression (0 = none)
  where wstr = u32 character count + UTF-16LE without terminator.

.hlslc v7 format (engine's own header + DXBC):

  u32 version = 7, wstr .hlsl source file, wstr entry point,
  u32 engine stage (0 VS, 1 PS, 2 GS, 3 HS, 4 DS, 5 CS), u32 unknown,
  u8 unknown, u32 n_defines + n × (wstr name, wstr value),
  u32 n_includes + n × (wstr path, 16-byte SYSTEMTIME),
  u32[3] numthreads (0 outside compute), u32 unknown, u8[3] unknown,
  u32 dxbc_size, DXBC container, 52-byte trailer (u32 12 + zeros).
"""

from __future__ import annotations

import argparse
import collections
import hashlib
import os
import re
import shutil
import struct
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path

BAR_MAGIC = b"ESPN"
BAR_VERSION = 6
BAR_ENDIAN_MARK = 0x44332211
BAR_HEADER_SIZE = 0x130

HLSLC_VERSION = 7
DXBC_MAGIC = b"DXBC"

# DXIL program kind (high 16 bits of the program version).
STAGES = {0: "ps", 1: "vs", 2: "gs", 3: "hs", 4: "ds", 5: "cs",
          6: "lib", 7: "rgen", 8: "isect", 9: "ahit", 10: "chit",
          11: "miss", 12: "callable", 13: "ms", 14: "as"}

# SFI0 bits (D3D_SHADER_REQUIRES_* / D3D12_SHADER_FEATURE_*).
SFI0_FLAGS = {
    0x1: "doubles",
    0x2: "early_depth",
    0x4: "uav_every_stage",
    0x8: "uav64",
    0x10: "minprec",
    0x20: "doubles_ext",
    0x40: "shader_ext_11_1",
    0x80: "cmp_filter_9",
    0x100: "tiled",
    0x200: "stencil_ref",
    0x400: "inner_coverage",
    0x800: "typed_uav",
    0x1000: "rov",
    0x2000: "vp_rt_index",
    0x4000: "waveops",
    0x8000: "int64",
    0x10000: "viewid",
    0x20000: "barycentrics",
    0x40000: "lowprec16",
    0x80000: "shading_rate",
    0x100000: "rayquery",
    0x200000: "sampler_feedback",
    0x400000: "atomic64_typed",
    0x800000: "atomic64_gs",
    0x1000000: "deriv_mesh",
    0x2000000: "res_heap_index",
    0x4000000: "smp_heap_index",
    0x8000000: "wave_mma",
    0x10000000: "atomic64_heap",
}

# Stage in the .hlslc header (engine enum: VS and PS swapped compared to DXIL).
HLSLC_STAGES = {0: "vs", 1: "ps", 2: "gs", 3: "hs", 4: "ds", 5: "cs"}

MANIFEST_COLUMNS = ("hash", "name", "stage", "sm", "size_bytes", "flags")

MSC_NAME = "metal-shaderconverter"
MSC_STANDARD_PATHS = (
    "/usr/local/bin/metal-shaderconverter",
    "/opt/metal-shaderconverter/bin/metal-shaderconverter",
    "/opt/homebrew/bin/metal-shaderconverter",
)
MSC_INSTALL_HELP = """\
Apple Metal Shader Converter (metal-shaderconverter) was not found.

How to install it:
  1. Go to https://developer.apple.com/metal/shader-converter/ with your Apple ID
     (free developer account) and download the .pkg installer.
  2. Run it. It puts the binary in /usr/local/bin/metal-shaderconverter and the
     library in /usr/local/lib/libmetalirconverter.dylib.
  3. Requires macOS 13 or later. Check with: metal-shaderconverter --version
  4. Run this command again, or pass the path with --msc-bin.

Do not use copies of libmetalirconverter.dylib bundled inside other apps
(CrossOver, D3DMetal): they are not redistributable.
"""


class FormatError(ValueError):
    """The file does not match the expected format."""


class _Reader:
    """Sequential little-endian reader over a byte buffer."""

    def __init__(self, data: bytes | memoryview, pos: int = 0):
        self.data = data
        self.pos = pos

    def take(self, n: int) -> bytes:
        if n < 0 or self.pos + n > len(self.data):
            raise FormatError(f"read out of range at 0x{self.pos:x} (+{n})")
        chunk = bytes(self.data[self.pos:self.pos + n])
        self.pos += n
        return chunk

    def u8(self) -> int:
        return self.take(1)[0]

    def u32(self) -> int:
        return struct.unpack("<I", self.take(4))[0]

    def u64(self) -> int:
        return struct.unpack("<Q", self.take(8))[0]

    def wstr(self) -> str:
        return self.take(2 * self.u32()).decode("utf-16-le")


# --------------------------------------------------------------------------
# BAR v6
# --------------------------------------------------------------------------

@dataclass(frozen=True)
class BarEntry:
    name: str
    offset: int
    size: int
    size_uncompressed: int
    size_in_memory: int
    compression: int


@dataclass
class BarArchive:
    """BAR v6 archive loaded in memory."""

    data: bytes
    root: str
    checksum: int
    entries: list[BarEntry]

    @classmethod
    def from_path(cls, path: str | os.PathLike) -> "BarArchive":
        with open(path, "rb") as fh:  # read-only
            return cls.from_bytes(fh.read())

    @classmethod
    def from_bytes(cls, data: bytes) -> "BarArchive":
        if len(data) < BAR_HEADER_SIZE:
            raise FormatError("file too short for a BAR header")
        r = _Reader(data)
        if r.take(4) != BAR_MAGIC:
            raise FormatError("invalid BAR signature (expected ESPN)")
        version = r.u32()
        if version != BAR_VERSION:
            raise FormatError(f"unsupported BAR version {version} (expected 6)")
        if r.u32() != BAR_ENDIAN_MARK:
            raise FormatError("0x44332211 mark missing")
        r.pos = 0x114
        checksum = r.u32()
        file_count = r.u32()
        r.u32()
        table_offset = r.u64()
        if not BAR_HEADER_SIZE <= table_offset <= len(data):
            raise FormatError(f"table offset out of range: 0x{table_offset:x}")

        r.pos = table_offset
        root = r.wstr()
        count = r.u32()
        if count != file_count:
            raise FormatError(f"inconsistent count: header {file_count}, table {count}")
        entries = []
        for _ in range(count):
            offset = r.u64()
            size, size_unc, size_mem = r.u32(), r.u32(), r.u32()
            name = r.wstr()
            compression = r.u32()
            if offset < BAR_HEADER_SIZE or offset + size > table_offset:
                raise FormatError(f"entry out of range: {name}")
            entries.append(BarEntry(name, offset, size, size_unc, size_mem, compression))
        return cls(data, root, checksum, entries)

    def read(self, entry: BarEntry) -> bytes:
        if entry.compression != 0 or entry.size != entry.size_uncompressed:
            raise FormatError(f"compressed entry not supported: {entry.name}")
        return self.data[entry.offset:entry.offset + entry.size]


def build_bar(root: str, files: list[tuple[str, bytes]]) -> bytes:
    """Builds an uncompressed BAR v6. Used by the synthetic tests."""

    def wstr(s: str) -> bytes:
        return struct.pack("<I", len(s)) + s.encode("utf-16-le")

    body = bytearray()
    table = bytearray(wstr(root) + struct.pack("<I", len(files)))
    for name, payload in files:
        offset = BAR_HEADER_SIZE + len(body)
        body += payload
        n = len(payload)
        table += struct.pack("<QIII", offset, n, n, n) + wstr(name) + struct.pack("<I", 0)
    header = bytearray(BAR_HEADER_SIZE)
    header[0:12] = BAR_MAGIC + struct.pack("<II", BAR_VERSION, BAR_ENDIAN_MARK)
    struct.pack_into("<IIIQ", header, 0x114, 0, len(files), 0, BAR_HEADER_SIZE + len(body))
    return bytes(header + body + table)


# --------------------------------------------------------------------------
# DXBC / DXIL
# --------------------------------------------------------------------------

@dataclass
class DxilInfo:
    """Metadata of a DXBC container with DXIL."""

    stage: str
    sm: str
    feature_flags: int
    module_hash: str
    chunks: list[str]

    @property
    def flag_names(self) -> list[str]:
        return [n for bit, n in SFI0_FLAGS.items() if self.feature_flags & bit]


def parse_dxbc(blob: bytes) -> DxilInfo:
    """Reads the HASH, SFI0 and DXIL chunks of a DXBC container."""
    r = _Reader(blob)
    if r.take(4) != DXBC_MAGIC:
        raise FormatError("container without DXBC signature")
    r.take(16)  # container digest
    if r.u32() != 1:
        raise FormatError("DXBC container version is not 1")
    total = r.u32()
    if total != len(blob):
        raise FormatError(f"DXBC size {total} differs from the blob {len(blob)}")
    offsets = [r.u32() for _ in range(r.u32())]

    chunks: dict[str, bytes] = {}
    for off in offsets:
        cr = _Reader(blob, off)
        fourcc = cr.take(4).decode("ascii", "replace")
        chunks[fourcc] = cr.take(cr.u32())

    if "DXIL" not in chunks:
        raise FormatError("container without DXIL chunk (DXBC SM5?)")
    program_version = struct.unpack_from("<I", chunks["DXIL"], 0)[0]
    kind = program_version >> 16
    major, minor = (program_version >> 4) & 0xF, program_version & 0xF
    sfi0 = chunks.get("SFI0", b"")
    flags = struct.unpack_from("<Q", sfi0, 0)[0] if len(sfi0) >= 8 else 0
    hash_chunk = chunks.get("HASH", b"")
    module_hash = hash_chunk[4:20].hex() if len(hash_chunk) >= 20 else ""
    return DxilInfo(STAGES.get(kind, f"kind{kind}"), f"{major}.{minor}",
                    flags, module_hash, list(chunks))


# --------------------------------------------------------------------------
# .hlslc
# --------------------------------------------------------------------------

@dataclass
class HlslcShader:
    """A .hlslc from the cache: engine header + DXBC container."""

    name: str
    source: str
    entry_point: str
    header_stage: int
    defines: list[tuple[str, str]]
    includes: list[str]
    numthreads: tuple[int, int, int]
    dxbc: bytes
    info: DxilInfo = field(init=False)

    def __post_init__(self) -> None:
        self.info = parse_dxbc(self.dxbc)

    @property
    def sha256(self) -> str:
        return hashlib.sha256(self.dxbc).hexdigest()


def parse_hlslc(name: str, data: bytes) -> HlslcShader:
    r = _Reader(data)
    version = r.u32()
    if version != HLSLC_VERSION:
        raise FormatError(f"{name}: unsupported hlslc version {version}")
    source = r.wstr()
    entry_point = r.wstr()
    header_stage = r.u32()
    r.u32()
    r.u8()
    defines = [(r.wstr(), r.wstr()) for _ in range(r.u32())]
    includes = []
    for _ in range(r.u32()):
        includes.append(r.wstr())
        r.take(16)  # SYSTEMTIME of the include's last modification
    numthreads = (r.u32(), r.u32(), r.u32())
    r.take(4 + 3)
    size = r.u32()
    dxbc = r.take(size)
    shader = HlslcShader(name, source, entry_point, header_stage, defines,
                         includes, numthreads, dxbc)
    expected = HLSLC_STAGES.get(header_stage)
    if expected != shader.info.stage:
        raise FormatError(f"{name}: header stage {expected} != DXIL {shader.info.stage}")
    return shader


def load_shaders(bar_path: str | os.PathLike) -> list[HlslcShader]:
    """Opens the BAR and returns the parsed .hlslc files, sorted by name."""
    archive = BarArchive.from_path(bar_path)
    return shaders_from_archive(archive)


def shaders_from_archive(archive: BarArchive) -> list[HlslcShader]:
    shaders = [parse_hlslc(normalize_name(e.name), archive.read(e))
               for e in archive.entries if e.name.lower().endswith(".hlslc")]
    shaders.sort(key=lambda s: s.name)
    return shaders


def normalize_name(bar_name: str) -> str:
    return bar_name.replace("\\", "/")


# --------------------------------------------------------------------------
# Modes
# --------------------------------------------------------------------------

def manifest_rows(shaders: list[HlslcShader]) -> list[tuple[str, ...]]:
    return [(s.sha256, s.name, s.info.stage, s.info.sm, str(len(s.dxbc)),
             ",".join(s.info.flag_names) or "-") for s in shaders]


def write_manifest(shaders: list[HlslcShader], out: Path) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    with open(out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\t".join(MANIFEST_COLUMNS) + "\n")
        for row in manifest_rows(shaders):
            fh.write("\t".join(row) + "\n")


def extract(shaders: list[HlslcShader], out_dir: Path) -> int:
    for s in shaders:
        dest = out_dir / (s.name.rsplit(".", 1)[0] + ".dxil")
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(s.dxbc)
    return len(shaders)


def find_msc(explicit: str | None) -> str | None:
    if explicit:
        return explicit if os.access(explicit, os.X_OK) else None
    found = shutil.which(MSC_NAME)
    if found:
        return found
    return next((p for p in MSC_STANDARD_PATHS if os.access(p, os.X_OK)), None)


# macOS 15 is the minimum MSC 4.x accepts for globallycoherent textures
# (dx.op.atomicBinOp on a UAV); with the default target they fail.
DEFAULT_MIN_OS = "15.0.0"


def msc_command(msc: str, src: Path, dst: Path, min_os: str,
                root_signature: Path | None = None) -> list[str]:
    cmd = [msc, str(src), "-o", str(dst), f"--minimum-os-build-version={min_os}"]
    if root_signature:
        cmd.append(f"--root-signature={root_signature}")
    return cmd


def failure_reason(output: str, returncode: int) -> str:
    """Last useful line from MSC: the final one is always "Compilation failed"."""
    lines = [l.strip() for l in output.strip().splitlines()
             if l.strip() and l.strip() != "Compilation failed"]
    return lines[-1] if lines else f"code {returncode}"


def _convert_one(msc: str, src: Path, dst: Path, min_os: str = DEFAULT_MIN_OS,
                 root_signature: Path | None = None) -> tuple[bool, str]:
    dst.parent.mkdir(parents=True, exist_ok=True)
    try:
        proc = subprocess.run(msc_command(msc, src, dst, min_os, root_signature),
                              capture_output=True, text=True, timeout=300)
    except subprocess.TimeoutExpired:
        return False, "timeout"
    ok = proc.returncode == 0 and dst.is_file()
    return ok, "" if ok else failure_reason(proc.stderr or proc.stdout, proc.returncode)


def convert(in_dir: Path, out_dir: Path, msc: str, jobs: int,
            min_os: str = DEFAULT_MIN_OS, root_signature: Path | None = None) -> int:
    sources = sorted(in_dir.rglob("*.dxil"))
    if not sources:
        print(f"No .dxil files in {in_dir}. Run --extract first.", file=sys.stderr)
        return 2
    rq = {p for p in sources if parse_dxbc(p.read_bytes()).feature_flags & 0x100000}

    def job(src: Path) -> tuple[Path, bool, str]:
        dst = out_dir / src.relative_to(in_dir).with_suffix(".metallib")
        return (src, *_convert_one(msc, src, dst, min_os, root_signature))

    with ThreadPoolExecutor(max_workers=jobs) as pool:
        results = list(pool.map(job, sources))

    groups = {"normal": [r for r in results if r[0] not in rq],
              "rayquery": [r for r in results if r[0] in rq]}
    for label, group in groups.items():
        passed = sum(1 for _, ok, _ in group if ok)
        print(f"{label}: {passed}/{len(group)} converted")
        for src, ok, msg in group:
            if not ok:
                print(f"  FAILED {src.relative_to(in_dir)}: {msg}")
    reasons = collections.Counter(re.sub(r'"[^"]*"', '"…"', msg)
                                  for _, ok, msg in results if not ok)
    for reason, count in reasons.most_common():
        print(f"cause ({count}): {reason}")
    total_ok = sum(1 for _, ok, _ in results if ok)
    print(f"total: {total_ok}/{len(results)}")
    return 0 if total_ok == len(results) else 1


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--bar", help="path to ShaderCacheDX12.bar (for --manifest/--extract)")
    ap.add_argument("--manifest", type=Path, metavar="OUT.tsv")
    ap.add_argument("--extract", type=Path, metavar="DIR")
    ap.add_argument("--convert", type=Path, metavar="DIR")
    ap.add_argument("--out-metallib", type=Path, metavar="DIR_OUT")
    ap.add_argument("--msc-bin", help="explicit path to metal-shaderconverter")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    ap.add_argument("--min-os", default=DEFAULT_MIN_OS,
                    help=f"MSC --minimum-os-build-version (default {DEFAULT_MIN_OS})")
    ap.add_argument("--root-signature", type=Path, metavar="RS.json",
                    help="JSON root signature for the shaders with unbounded arrays")
    args = ap.parse_args(argv)

    if not (args.manifest or args.extract or args.convert):
        ap.error("give at least one mode: --manifest, --extract or --convert")

    if args.manifest or args.extract:
        if not args.bar:
            ap.error("--manifest and --extract require --bar")
        shaders = load_shaders(args.bar)
        print(f"{len(shaders)} shaders read from {args.bar}")
        if args.manifest:
            write_manifest(shaders, args.manifest)
            print(f"manifest: {args.manifest}")
        if args.extract:
            n = extract(shaders, args.extract)
            print(f"{n} DXIL containers extracted to {args.extract}")

    if args.convert:
        if not args.out_metallib:
            ap.error("--convert requires --out-metallib")
        msc = find_msc(args.msc_bin)
        if not msc:
            print(MSC_INSTALL_HELP, file=sys.stderr)
            return 3
        return convert(args.convert, args.out_metallib, msc, args.jobs,
                       args.min_os, args.root_signature)
    return 0


if __name__ == "__main__":
    sys.exit(main())
