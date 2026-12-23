#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
dmg2raw.py — 把 UDIF(.dmg) 还原成可整盘 dd 的 raw 镜像（支持 LZFSE / zlib / bzip2 / 零填充块）

背景：Hackintosh.club macOS Tahoe 26.7.4.dmg 是 LZFSE 压缩的 UDIF 镜像，
      Etcher/Rufus/dd 直接写会把压缩数据原样写进 U 盘（无法启动）。
      本脚本解析 dmg 尾部 XML plist 的 blkx 块表，逐块解压并按扇区偏移写回 raw。

用法：
    python dmg2raw.py <input.dmg> <output.img>

依赖：pip install lzfse（Windows cp313 有 win_amd64 wheel）
"""
import sys, os, time, struct, plistlib, zlib, bz2

try:
    import lzfse
except ImportError:
    lzfse = None

# UDIF 块类型
T_ZERO = 0x00000002
T_RAW = 0x00000001
T_ADC = 0x80000004
T_ZLIB = 0x80000005
T_BZIP2 = 0x80000006
T_LZFSE = 0x80000007
T_COMMENT = 0x7FFFFFFE
T_END = 0xFFFFFFFF


def parse_chunks(blkx_data):
    """解析单个 blkx 的 mish 块表，返回 [(type, sector, count, compOffset, compLen), ...]"""
    if blkx_data[:4] != b'mish':
        raise ValueError('blkx not mish')
    start, cnt, dataoff, bufs, blocks = struct.unpack('>QQQII', blkx_data[8:40])
    chunks = []
    off = 204
    while off + 8 <= len(blkx_data):
        t, _comment = struct.unpack('>II', blkx_data[off:off + 8])
        if t == T_END:
            break
        if off + 40 > len(blkx_data):
            break
        sect, sc, coff, clen = struct.unpack('>QQQQ', blkx_data[off + 8:off + 40])
        chunks.append((t, sect, sc, coff, clen))
        off += 40
    return start, cnt, chunks


def decode_chunk(t, blob, comp_len, sc):
    """把压缩块还原为扇区数据；返回 bytes（长度 = sc*512），零填充块返回 None"""
    if t == T_ZERO:
        return None
    if t == T_RAW:
        if len(blob) != sc * 512:
            # 某些镜像 raw 块就是原样数据，不足补零
            if len(blob) < sc * 512:
                return blob + b'\x00' * (sc * 512 - len(blob))
        return blob
    if t == T_ZLIB:
        out = zlib.decompress(blob)
    elif t == T_BZIP2:
        out = bz2.decompress(blob)
    elif t == T_LZFSE:
        if lzfse is None:
            raise RuntimeError('需要 lzfse 包：pip install lzfse')
        out = lzfse.decompress(blob)
    else:
        raise RuntimeError('不支持的块类型 0x%08x' % t)
    expect = sc * 512
    if len(out) != expect:
        raise RuntimeError('块解码长度不符: got %d expect %d (type 0x%x)' % (len(out), expect, t))
    return out


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(1)
    src, dst = sys.argv[1], sys.argv[2]

    t0 = time.time()
    fsrc = open(src, 'rb')
    fsize = os.path.getsize(src)

    # 1) 读 koly 尾部
    fsrc.seek(-512, os.SEEK_END)
    trailer = fsrc.read(512)
    if trailer[:4] != b'koly':
        raise RuntimeError('不是 UDIF dmg（缺少 koly 尾）')
    xml_off, xml_len = struct.unpack('>QQ', trailer[216:232])
    total_sectors = struct.unpack('>Q', trailer[492:500])[0]
    print('koly ok: xml@%d len=%d totalSectors=%d raw_size=%.2f GiB'
          % (xml_off, xml_len, total_sectors, total_sectors * 512 / 2**30))

    fsrc.seek(xml_off)
    xml = fsrc.read(xml_len)
    pl = plistlib.loads(xml)
    blkx_list = pl['resource-fork']['blkx']
    data_fork_off = pl.get('DataForkOffset', 0) if isinstance(pl, dict) else 0
    print('blkx entries:', len(blkx_list), 'DataForkOffset:', data_fork_off)

    # 2) 汇总所有块
    jobs = []  # (abs_sector, sc, type, coff, clen)
    for e in blkx_list:
        name = e.get('Name', '?')
        start, cnt, chunks = parse_chunks(e['Data'])
        for (t, sect, sc, coff, clen) in chunks:
            jobs.append((start + sect, sc, t, coff, clen, name))
    jobs.sort(key=lambda x: x[0])
    total_chunks = len(jobs)
    print('chunks:', total_chunks)

    # 3) 顺序写 raw
    fout = open(dst, 'wb')
    fout.truncate(total_sectors * 512)
    done_bytes = 0
    last_report = time.time()
    for i, (abs_sect, sc, t, coff, clen, name) in enumerate(jobs, 1):
        if t == T_ZERO:
            done_bytes += sc * 512
            continue
        fsrc.seek(data_fork_off + coff)
        blob = fsrc.read(clen)
        out = decode_chunk(t, blob, clen, sc)
        fout.seek(abs_sect * 512)
        fout.write(out)
        done_bytes += len(out)
        now = time.time()
        if now - last_report >= 5 or i == total_chunks:
            last_report = now
            el = now - t0
            print('  [%4d/%d] %5.1f%%  %6.2f GiB written  %.1f MiB/s'
                  % (i, total_chunks, done_bytes / (total_sectors * 512) * 100,
                     done_bytes / 2**30, (done_bytes / 2**20) / max(el, 0.1)), flush=True)
    fout.flush()
    fout.truncate(total_sectors * 512)
    fout.close()
    fsrc.close()
    print('done: %s  (%.2f GiB, %.1fs)' % (dst, os.path.getsize(dst) / 2**30, time.time() - t0))

    # 4) 自检：GPT 签名 + 分区表
    with open(dst, 'rb') as f:
        f.seek(512)
        hdr = f.read(92)
        if hdr[:8] != b'EFI PART':
            print('WARNING: GPT 签名不对:', hdr[:8]); return
        part_lba = struct.unpack('<Q', hdr[72:80])[0]
        n_ent = struct.unpack('<I', hdr[80:84])[0]
        ent_sz = struct.unpack('<I', hdr[84:88])[0]
        print('GPT ok: entries@LBA %d x %d (size %d)' % (part_lba, n_ent, ent_sz))
        f.seek(part_lba * 512)
        for k in range(min(n_ent, 8)):
            ent = f.read(ent_sz)
            if len(ent) < 128:
                break
            if ent[:16] == b'\x00' * 16:
                continue
            first, last = struct.unpack('<QQ', ent[32:48])
            nm = ent[56:128].decode('utf-16-le', 'replace').rstrip('\x00')
            print('   part%d: LBA %d..%d (%.1f MiB)  name=%r' % (k, first, last, (last - first + 1) * 512 / 2**20, nm))


if __name__ == '__main__':
    main()
