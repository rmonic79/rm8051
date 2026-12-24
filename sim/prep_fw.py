# This file is part of rm8051, an 80C51 microcontroller in SystemVerilog.
# Copyright (c) 2026 Umberto Parisi (rmonic79)
#
# rm8051 is free software: you can redistribute it and/or modify it under the terms of the GNU General Public
# License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any
# later version. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the
# implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for
# more details: LICENSE in the root of the repository, or <https://www.gnu.org/licenses/>.
#
# A commercial license, for use without the obligations of the GPL (for example in closed-source products), is
# available from the author, who can also be contacted for other licensing needs.

# Prepares the firmware for main_fw.cpp. Usage: python prep_fw.py ROMS OUT. Reads the ROMs from the MAME sets djboy.zip and
# hvyunit.zip in the folder ROMS (in memory) and writes to the folder OUT the .hex image and the .pc list of reachable
# instruction addresses, following vectors, command tables and state table. No ROM enters the repository.
import os, sys, zipfile, zlib
if len(sys.argv) != 3: sys.exit('usage: python prep_fw.py ROMS OUT')
Z, W = sys.argv[1], sys.argv[2]
ROM = {'beast': ('djboy.zip', 'beast.9s', 0xebe0f5f3, (0xd0, 0x1b0)), 'mermaid': ('hvyunit.zip', 'mermaid.bin', 0x88c5dd27, (0xcf, 0x16f))}   # name, CRC, jump tables
LEN = {int(c[0], 16): int(c[3]) for c in (l.rstrip('\n').split('\t') for l in open(os.path.dirname(os.path.abspath(__file__)) + '/../docs/tables/instructions.tsv', encoding='utf-8') if l[0] != '#')}
os.makedirs(W, exist_ok=True)
for name, (z, f, crc, (a, e)) in ROM.items():
    if not os.path.isfile(os.path.join(Z, z)): sys.exit(f'{os.path.join(Z, z)}: not found (ROMS = the folder with djboy.zip and hvyunit.zip)')
    b = zipfile.ZipFile(os.path.join(Z, z)).read(f)
    if zlib.crc32(b) != crc: sys.exit(f'{f}: CRC mismatch')
    todo = [0, 3, 0xb, 0x1b] + [b[p + 1] << 8 | b[p] for p in range(a, e, 2)]; seen = set()
    while todo:
        p = todo.pop()
        while p < len(b) and p not in seen:
            o = b[p]; q = p + LEN[o]; seen.add(p); rel = q + (b[q - 1] ^ 0x80) - 0x80
            if o & 15 == 1: todo.append(q & 0xf800 | (o >> 5) << 8 | b[p + 1])                       # AJMP, ACALL
            elif o in (0x02, 0x12): todo.append(b[p + 1] << 8 | b[p + 2])                             # LJMP, LCALL
            elif o in (0x10, 0x20, 0x30, 0x40, 0x50, 0x60, 0x70, 0x80, 0xd5) or 0xb4 <= o <= 0xbf or 0xd8 <= o <= 0xdf: todo.append(rel)
            if o & 31 == 1 or o in (0x02, 0x22, 0x32, 0x73, 0x80): break
            p = q
    open(os.path.join(W, name + '.hex'), 'w').write('\n'.join('%02x' % x for x in b) + '\n'); open(os.path.join(W, name + '.pc'), 'w').write('\n'.join('%04x' % x for x in sorted(seen)) + '\n')
    print(name, len(b), 'bytes,', len(seen), 'instructions')
