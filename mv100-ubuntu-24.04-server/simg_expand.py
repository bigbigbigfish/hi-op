#!/usr/bin/env python3
import struct, sys
src, dst = sys.argv[1], sys.argv[2]
with open(src, 'rb') as f, open(dst, 'wb') as out:
    hdr = f.read(28)
    magic, major, minor, fhsz, chsz, blk, total_blks, total_chunks, crc = struct.unpack('<IHHHHIIII', hdr)
    assert magic == 0xED26FF3A, hex(magic)
    if fhsz > 28:
        f.seek(fhsz)
    written = 0
    for i in range(total_chunks):
        chdr = f.read(chsz)
        ctype, _res, chunk_blks, total_sz = struct.unpack('<HHII', chdr[:12])
        data_sz = total_sz - chsz
        if ctype == 0xCAC1:  # RAW
            remaining = data_sz
            while remaining:
                buf = f.read(min(1024*1024, remaining))
                assert buf
                out.write(buf)
                remaining -= len(buf)
            written += chunk_blks
        elif ctype == 0xCAC2:  # FILL
            fill = f.read(4)
            assert data_sz == 4
            out.write(fill * (chunk_blks * blk // 4))
            written += chunk_blks
        elif ctype == 0xCAC3:  # DONT_CARE
            out.seek(chunk_blks * blk, 1)
            written += chunk_blks
        elif ctype == 0xCAC4:  # CRC
            f.seek(data_sz, 1)
        else:
            raise ValueError(f'unknown chunk type {ctype:#x}')
    out.truncate(total_blks * blk)
    print(f'blk={blk} total_blks={total_blks} chunks={total_chunks} written_blks={written} size={total_blks*blk}')
    assert written == total_blks
