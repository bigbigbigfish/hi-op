#!/usr/bin/env python3
"""Convert a raw (optionally gzipped) ext4 image to an Android sparse
image (simg), skipping zero blocks.

Usage:
  make_simg.py <rootfs.ext4[.gz]> <out.simg>
  make_simg.py --verify <in.simg>

The input is streamed twice (chunk map, then data), so a 6GiB rootfs
never has to be unpacked to a 6GiB raw file first.  Converting the
ext4 image OpenWrt already built (instead of re-creating one from
rootfs.tar.gz) also preserves root ownership and permissions, which
a tar extract + mke2fs -d as a non-root CI user would lose.
"""
import gzip
import struct
import sys

BLK = 4096
MAGIC = 0xED26FF3A
CHUNK_RAW, CHUNK_FILL, CHUNK_DONT_CARE, CHUNK_CRC32 = 0xCAC1, 0xCAC2, 0xCAC3, 0xCAC4
ZERO = b"\0" * BLK
MAX_CHUNK_BLOCKS = 65536  # 256MiB; keeps every chunk total_sz well under 2^32


def open_input(path):
    if path.endswith(".gz"):
        return gzip.open(path, "rb")
    return open(path, "rb")


def read_block(f):
    """Read exactly one block; return b'' at EOF, raise on a partial block."""
    buf = b""
    while len(buf) < BLK:
        part = f.read(BLK - len(buf))
        if not part:
            break
        buf += part
    if buf and len(buf) != BLK:
        raise SystemExit(f"input size is not a multiple of {BLK}: trailing {len(buf)} bytes")
    return buf


def chunk_map(path):
    chunks = []  # [type, start_block, block_count]
    total = 0
    with open_input(path) as f:
        while True:
            block = read_block(f)
            if not block:
                break
            typ = CHUNK_DONT_CARE if block == ZERO else CHUNK_RAW
            if chunks and chunks[-1][0] == typ and chunks[-1][2] < MAX_CHUNK_BLOCKS:
                chunks[-1][2] += 1
            else:
                chunks.append([typ, total, 1])
            total += 1
    if total == 0:
        raise SystemExit("input is empty")
    return total, chunks


def convert(src, dst):
    total, chunks = chunk_map(src)
    with open_input(src) as f, open(dst, "wb") as out:
        out.write(struct.pack("<IHHHHIIII", MAGIC, 1, 0, 28, 12, BLK, total, len(chunks), 0))
        block_index = 0
        for typ, start, count in chunks:
            assert start == block_index
            size = 12 + (count * BLK if typ == CHUNK_RAW else 0)
            out.write(struct.pack("<HHII", typ, 0, count, size))
            for _ in range(count):
                block = read_block(f)
                if not block:
                    raise SystemExit("input shrank between passes")
                if typ == CHUNK_RAW:
                    out.write(block)
                block_index += 1
        if read_block(f):
            raise SystemExit("input grew between passes")
    print(f"simg: {total} blocks ({total * BLK // 1024 // 1024}MiB) -> {len(chunks)} chunks")


def verify(path):
    with open(path, "rb") as f:
        header = f.read(28)
        if len(header) != 28:
            raise SystemExit("simg too short for header")
        magic, major, minor, file_hdr_sz, chunk_hdr_sz, blk_sz, total_blks, total_chunks, _ = \
            struct.unpack("<IHHHHIIII", header)
        if magic != MAGIC or blk_sz != BLK or file_hdr_sz != 28 or chunk_hdr_sz != 12:
            raise SystemExit(f"bad simg header: magic={magic:#x} blk_sz={blk_sz} "
                             f"file_hdr_sz={file_hdr_sz} chunk_hdr_sz={chunk_hdr_sz}")
        seen_blks = 0
        for i in range(total_chunks):
            raw = f.read(12)
            if len(raw) != 12:
                raise SystemExit(f"chunk {i}: truncated chunk header")
            typ, _reserved, count, size = struct.unpack("<HHII", raw)
            if typ == CHUNK_RAW:
                expect = 12 + count * blk_sz
            elif typ == CHUNK_FILL:
                expect = 12 + 4
            elif typ == CHUNK_DONT_CARE:
                expect = 12
            elif typ == CHUNK_CRC32:
                expect = 12 + 4
                count = 0
            else:
                raise SystemExit(f"chunk {i}: unknown type {typ:#x}")
            if size != expect:
                raise SystemExit(f"chunk {i}: type {typ:#x} count {count} "
                                 f"total_sz {size} != expected {expect}")
            f.seek(size - 12, 1)
            seen_blks += count
        if f.read(1):
            raise SystemExit("trailing bytes after last chunk")
    if seen_blks != total_blks:
        raise SystemExit(f"chunk blocks {seen_blks} != header total_blks {total_blks}")
    print(f"simg verify OK: {total_blks} blocks ({total_blks * blk_sz // 1024 // 1024}MiB), "
          f"{total_chunks} chunks")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--verify":
        verify(sys.argv[2])
    elif len(sys.argv) == 3:
        convert(sys.argv[1], sys.argv[2])
    else:
        raise SystemExit(__doc__)
