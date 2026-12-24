#!/usr/bin/env python3
"""Extract the application icon from the user's own AoMRT_s.exe, exactly as shipped.

    extract_icon.py <AoMRT_s.exe> <output.ico> [<output.png>]

Writes the first icon group (the one Windows shows for the file) with every size it has, and the largest image as
PNG. The artwork belongs to the game: both outputs stay out of git.
"""
import struct
import sys

RT_ICON, RT_GROUP_ICON = 3, 14


def resources(f):
    """(type, name, data) of every resource, in directory order."""
    f.seek(0x3C)
    pe = struct.unpack("<I", f.read(4))[0]
    f.seek(pe)
    if f.read(4) != b"PE\0\0":
        raise ValueError("not a PE file")
    count, opt = struct.unpack("<2xH12xH2x", f.read(20))
    header = f.read(opt)
    dirs = 112 if struct.unpack_from("<H", header)[0] == 0x20B else 96
    rva, size = struct.unpack_from("<II", header, dirs + 2 * 8)
    sections = [struct.unpack("<8s6I2HI", f.read(40)) for _ in range(count)]

    def offset(va):
        for _, vsize, start, raw_size, raw, *_ in sections:
            if start <= va < start + max(vsize, raw_size):
                return raw + va - start
        raise ValueError(f"address {va:#x} is in no section")

    if not rva:
        return
    f.seek(offset(rva))
    tree = f.read(size)

    def entries(at):
        named, ids = struct.unpack_from("<HH", tree, at + 12)
        for i in range(named + ids):
            yield struct.unpack_from("<II", tree, at + 16 + 8 * i)

    for kind, sub in entries(0):
        for name, langs in entries(sub & 0x7FFFFFFF):
            for _, leaf in entries(langs & 0x7FFFFFFF):
                data_rva, length = struct.unpack_from("<II", tree, leaf)
                f.seek(offset(data_rva))
                yield kind, name, f.read(length)
                break


def icon_file(groups, icons):
    """An .ico with the images of the first group."""
    n = struct.unpack_from("<3H", groups[0])[2]
    head, body = struct.pack("<3H", 0, 1, n), b""
    for i in range(n):
        fields = struct.unpack_from("<4B2HIH", groups[0], 6 + 14 * i)
        image = icons[fields[7]]
        head += struct.pack("<4B2HII", *fields[:6], len(image), 6 + 16 * n + len(body))
        body += image
    return head + body


def main(argv):
    if len(argv) not in (3, 4):
        sys.exit(__doc__)
    groups, icons = [], {}
    with open(argv[1], "rb") as f:
        for kind, name, data in resources(f):
            if kind == RT_GROUP_ICON:
                groups.append(data)
            elif kind == RT_ICON:
                icons[name] = data
    if not groups:
        sys.exit("the executable has no icon")
    with open(argv[2], "wb") as out:
        out.write(icon_file(groups, icons))
    if len(argv) == 4:
        from PIL import Image

        image = Image.open(argv[2])
        image.size = max(image.info["sizes"])
        image.load()
        image.save(argv[3])
        print(f"{len(groups)} icon group(s); largest image {image.size[0]}x{image.size[1]}")


if __name__ == "__main__":
    main(sys.argv)
