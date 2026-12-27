"""extract_icon.py on a synthetic PE32+: no game file is needed."""
import io
import struct
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).parent.parent / "tools"))
import extract_icon

RVA, RAW = 0x1000, 0x400


def directory(entries):
    return struct.pack("<12x2H", 0, len(entries)) + b"".join(struct.pack("<II", *e) for e in entries)


def pe_with(resources):
    """PE32+ with one section holding [(type, name, data)]."""
    kinds = sorted({k for k, _, _ in resources})
    sub = 0x80000000
    size = 16 + 8 * len(kinds) + sum(16 + 8 * sum(k == r[0] for r in resources) for k in kinds) + len(resources) * (24 + 16)
    root, names, leaves, blob = [], b"", b"", b""
    names_at = 16 + 8 * len(kinds)
    leaves_at = names_at + sum(16 + 8 * sum(k == r[0] for r in resources) for k in kinds)
    for kind in kinds:
        root.append((kind, sub | (names_at + len(names))))
        entries = []
        for _, name, data in (r for r in resources if r[0] == kind):
            at = leaves_at + len(leaves)
            entries.append((name, sub | at))
            leaves += directory([(1033, at + 24)]) + struct.pack("<4I", RVA + size + len(blob), len(data), 0, 0)
            blob += data
        names += directory(entries)
    section = directory(root) + names + leaves + blob
    assert len(section) - len(blob) == size
    optional = bytearray(240)
    struct.pack_into("<H", optional, 0, 0x20B)
    struct.pack_into("<II", optional, 112 + 16, RVA, len(section))
    out = bytearray(RAW)
    struct.pack_into("<I", out, 0x3C, 0x80)
    out[0x80:0x84] = b"PE\0\0"
    struct.pack_into("<2H12x2H", out, 0x84, 0x8664, 1, len(optional), 0)
    out[0x98:0x98 + len(optional)] = optional
    struct.pack_into("<8s6I2HI", out, 0x98 + len(optional), b".rsrc", len(section), RVA, len(section), RAW, 0, 0, 0, 0, 0)
    return bytes(out) + section


def group(*icons):
    return struct.pack("<3H", 0, 1, len(icons)) + b"".join(
        struct.pack("<4B2HIH", w, w, 0, 0, 1, 32, size, name) for w, size, name in icons)


def read(resources):
    return list(extract_icon.resources(io.BytesIO(pe_with(resources))))


def test_icon_keeps_every_image_byte_for_byte():
    found = read([(3, 1, b"small"), (3, 2, b"the large one"), (14, 101, group((16, 5, 1), (0, 13, 2)))])
    ico = extract_icon.icon_file([d for k, _, d in found if k == 14], {n: d for k, n, d in found if k == 3})
    assert struct.unpack_from("<3H", ico) == (0, 1, 2)
    images = []
    for i in range(2):
        *_, length, at = struct.unpack_from("<4B2HII", ico, 6 + 16 * i)
        images.append(ico[at:at + length])
    assert images == [b"small", b"the large one"]


def test_executable_without_icon(tmp_path):
    exe = tmp_path / "a.exe"
    exe.write_bytes(pe_with([(3, 1, b"loose")]))
    with pytest.raises(SystemExit, match="no icon"):
        extract_icon.main(["", str(exe), str(tmp_path / "a.ico")])


def test_not_a_pe():
    with pytest.raises(ValueError):
        list(extract_icon.resources(io.BytesIO(bytes(256))))
