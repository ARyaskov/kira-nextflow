"""Write tiny synthetic BigWig and indexed VCF inputs using the standard library."""
from pathlib import Path
from struct import pack
import sys
import zlib


def bigwig():
    # One chromosome, one uncompressed bedGraph section and a single R-tree leaf.
    runs = [(0, 3, 2.0), (4, 5, 0.0), (5, 7, -1.0)]
    summary = pack("<Qdddd", 6, -1, 2, 4, 14)
    chroms = pack("<IIIIQQ", 0x78CA8C91, 1, 4, 8, 1, 0)
    chroms += pack("<BBH4sII", 1, 0, 1, b"chr1", 0, 20)
    section = pack("<IIIIIBBH", 0, 0, 7, 0, 0, 1, 0, len(runs))
    section += b"".join(pack("<IIf", *run) for run in runs)
    chrom_offset = 64 + len(summary)
    data_offset = chrom_offset + len(chroms)
    index_offset = data_offset + 8 + len(section)
    bounds = (0, 0, 0, 7)
    tree = pack("<IIQIIIIQII", 0x2468ACE0, 1, 1, *bounds, index_offset, 1, 0)
    tree += pack("<BBHIIIIQQ", 1, 0, 1, *bounds, data_offset + 8, len(section))
    magic = 0x888FFC26
    header = pack("<IHHQQQHHQQIQ", magic, 4, 0, chrom_offset, data_offset,
                  index_offset, 0, 0, 0, 64, 0, 0)
    return header + summary + chroms + pack("<Q", 1) + section + tree + pack("<I", magic)


def block(data):
    """One small BGZF block. An empty payload produces the canonical EOF marker."""
    encoder = zlib.compressobj(wbits=-15)
    body = encoder.compress(data) + encoder.flush()
    header = bytes.fromhex("1f8b08040000000000ff060042430200")
    return header + pack("<H", len(body) + 25) + body + pack("<II", zlib.crc32(data), len(data))


def fixtures(directory):
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "track.bw").write_bytes(bigwig())
    (directory / "regions.bed").write_text("chr1\t0\t5\nchr1\t5\t10\nchr1\t10\t12\n")
    (directory / "genome").write_text("chr1\t20\n")
    header = (b"##fileformat=VCFv4.3\n##contig=<ID=chr1,length=20>\n"
              b"#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n")
    records = b"chr1\t3\t.\tA\tC\t.\tPASS\t.\nchr1\t9\t.\tGT\tG\t.\tPASS\t.\n"
    data = block(header + records)
    (directory / "calls.vcf.gz").write_bytes(data + block(b""))
    # The two records share the first 16 KiB tabix bin and linear index entry.
    index = b"TBI\x01" + pack("<8i", 1, 2, 1, 2, 0, 35, 0, 5) + b"chr1\x00"
    index += pack("<iiiQQiQ", 1, 4681, 1, len(header), len(data) << 16, 1, len(header))
    (directory / "calls.vcf.gz.tbi").write_bytes(block(index) + block(b""))


if __name__ == "__main__":
    fixtures(Path(sys.argv[1]))
