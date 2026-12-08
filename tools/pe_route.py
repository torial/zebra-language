"""pe_route.py FILE -- print the BUILD ROUTE fingerprint of a PE (Windows) or ELF (Linux) image.

Used by cli_check.sh's "one link decision" leg (BUG-720 / BUG-747). That leg asked the run path
and `--emit-exe` to build BYTE-IDENTICAL executables, and the premise is false on Windows: zig's
self-hosted (fast) backend is not byte-reproducible. Two `--emit-exe` builds of one program at
one path differed 2 times in 26, cold or warm -- `SizeOfImage` and `.text`'s VirtualSize, and once
the whole layout from the entry point on (2026-11-16). What stayed fixed across every differing
pair is what tells the ROUTE apart: the file size (the self-hosted linker preallocates), the
linker version in the optional header (0.0 there; LLD writes its own), and the section names.
An LLVM/LLD build of the same program differs in all three.

ELF, 2026-12-08: the same premise is false on Linux, and the leg compared ELF images byte for
byte -- red on every Linux CI run since the leg landed. Measured by cross-building one hello
program for x86_64-linux at one path: three fast-backend builds each differed from the first
(~2,500 bytes, in the code), while the file size, every section's name and size, and `.comment`
(`zig 0.17.1`) were identical; the LLVM/LLD build of the same program changed all three (a third
the size, other sections, `.comment` = `Linker: LLD 22.1.8`). So an ELF image is fingerprinted by
file size, `.comment` and section names: the PE recipe, with `.comment` as the linker's mark.

Prints `pe size=<n> linker=<maj>.<min> sections=<a,b,...>`, `elf size=<n> comment=<text>
sections=<a,b,...>`, or `not-pe` for anything else (the caller then compares bytes, as before).
Exits 2 on a truncated or malformed header: a fingerprint that could not be read must never
compare equal to one that was.
"""
import struct
import sys


def elf_fingerprint(data):
    if len(data) < 0x40 or data[4] != 2 or data[5] != 1:
        raise ValueError("not a complete 64-bit little-endian ELF header")
    shoff = struct.unpack_from("<Q", data, 0x28)[0]
    shentsize, shnum, shstrndx = struct.unpack_from("<HHH", data, 0x3A)
    if shnum == 0 or shstrndx >= shnum or shoff + shentsize * shnum > len(data):
        raise ValueError("section header table out of range")
    secs = []
    for k in range(shnum):
        name, _typ, _flags, _addr, off, size = struct.unpack_from("<IIQQQQ", data, shoff + k * shentsize)
        secs.append((name, off, size))
    strtab = secs[shstrndx][1]
    names = []
    for n, _, _ in secs:
        end = data.index(b"\x00", strtab + n)
        names.append(data[strtab + n:end].decode("ascii", "replace"))
    comment = "none"
    for (_, off, size), nm in zip(secs, names):
        if nm == ".comment":
            comment = data[off:off + size].replace(b"\x00", b"|").decode("ascii", "replace").strip("|")
    return "elf size=%d comment=%s sections=%s" % (len(data), comment, ",".join(x for x in names if x))


def fingerprint(path):
    data = open(path, "rb").read()
    if data[:4] == b"\x7fELF":
        return elf_fingerprint(data)
    if data[:2] != b"MZ":
        return "not-pe"
    lfanew = struct.unpack_from("<I", data, 0x3C)[0]
    if data[lfanew:lfanew + 4] != b"PE\0\0":
        raise ValueError("no PE signature at e_lfanew")
    nsec = struct.unpack_from("<H", data, lfanew + 6)[0]
    opt_size = struct.unpack_from("<H", data, lfanew + 20)[0]
    opt = lfanew + 24
    table = opt + opt_size
    if nsec == 0 or table + 40 * nsec > len(data):
        raise ValueError("section table out of range")
    names = [data[table + 40 * k: table + 40 * k + 8].rstrip(b"\0").decode("ascii", "replace")
             for k in range(nsec)]
    return "pe size=%d linker=%d.%d sections=%s" % (len(data), data[opt + 2], data[opt + 3], ",".join(names))


def main():
    if len(sys.argv) != 2:
        print("usage: pe_route.py FILE", file=sys.stderr)
        return 2
    try:
        print(fingerprint(sys.argv[1]))
    except (OSError, ValueError, struct.error) as e:
        print("pe_route: cannot read %s: %s" % (sys.argv[1], e), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
