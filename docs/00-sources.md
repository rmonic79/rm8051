# 00 — Sources: provenance and classification

The register of **where everything comes from**. It is updated as the work goes on.
The material is in `reference/`, which is not part of the release (Intel and OKI
documents, under copyright, for internal use).

## Rule

**Allowed**: any public fact, official or not, that **is not code** and **is not
tied to GPL code**. **Not allowed**: reading anyone else's code, under any licence
(the source code of any existing 8051 core, emulator or simulator).

**Order of weight**, when two sources contradict each other (the divergence is recorded here):
1. our own measurements on real chips (none so far);
2. manufacturer documents. For the 80C51 of the Kaneko boards **OKI weighs more than Intel**: it is
   the silicon mounted on the DJ Boy board (the BEAST; the MERMAID of Heavy Unit is an 8751). For
   8031/8051/8751/8052, Intel applies;
3. third-party measurements on real chips (none so far);
4. third-party books and compilations (none so far);
5. summaries without an author: cross-checking only.

Every fact in the following documents cites the tag and the **PDF page**.

## Sources in use — `reference/datasheet/`, downloaded on 2026-12-23

| Tag | File | What it is | Text | Pages |
|---|---|---|---|---|
| **OKI** | `OKI_MSM80C31F_MSM80C51F_datasheet.pdf` | OKI datasheet E2E1037-19-41, March 1995. 39 pages | good | PDF = printed |
| **INT-94** | `Intel_MCS-51_Family_Users_Guide_short_NTHU.pdf` | Intel, *MCS 51 Microcontroller Family User's Manual*, 272383-002, February 1994. Partial copy: chapters 1-3, 144 pages | poor OCR: **numbers and tables are read on the image** | chap. 1: `1-n` = PDF n+6; chap. 2: `2-n` = PDF n+30; chap. 3: `3-n` = PDF n+108 |
| **INT-PG** | `Intel_270249_MCS-51_Programmers_Guide_Instruction_Set.pdf` | Intel, *Programmer's Guide and Instruction Set*, 270249-003, November 1992. 76 pages. Same subject as chap. 2 of INT-94 | good, but loses part of the punctuation | PDF = printed + 3 |

| Tag | md5 | Origin |
|---|---|---|
| OKI | `7c92802e2ef610969e4f4ef7ab37eecd` | keil.com, `msm80cx1f_ds.pdf` |
| INT-94 | `2db74a00c6282cd3bbc16dd110cb060e` | ocw.nthu.edu.tw |
| INT-PG | `84fa7705203552af6d8669eefea4357e` | elektrotanya.com, `270249.pdf` |

## Where to find what (PDF pages)

| Subject | Primary source | Check |
|---|---|---|
| Machine cycle: 6 states S1-S6, 12 clock periods | OKI 4 (diagram) | INT-94 24-26 |
| Program access, ALE/PSEN, MOVX | OKI 4, 27-32 | INT-94 25, 117, 141-143 |
| Opcode map | OKI 13-14 | INT-PG 26-28 |
| Bytes, cycles and operation of every instruction | OKI 15-21 | INT-PG 22-25 (table), 29-76 (detail and flags) |
| Internal RAM, banks, bit area | OKI 9-10 | INT-PG 5-8 |
| SFRs: addresses and bits | OKI 11 | INT-PG 9-15, 18, 20; reset values INT-94 135, INT-PG 10 |
| Ports, read-modify-write | INT-94 114-117 | OKI 4, 8 |
| Timers 0 and 1 | INT-94 118-120 | INT-PG 15-17 |
| Timer 2 (8052) | INT-94 120-125 | INT-PG 18-19, 21 |
| Serial port | INT-94 121-131 | INT-PG 20-21; OKI 33-34 |
| Interrupts: sampling, priority, latency | INT-94 131-134 | INT-PG 13-14 |
| Reset, Idle, Power Down | INT-94 134-137 | OKI 1, 8 |

## Known gaps — `[OPEN]`

1. **OKI extensions**: the datasheet mentions floating ports in Power Down (page 1) and an
   `HPDI` function on pin P3.5/T1 (page 6, QFP package only), but does not say how they are
   enabled (checked on the images as well). PCON is not detailed (page 11).
2. **Opcode A5** and **cycles of C5** (`XCH A,direct`: 2 cycles for OKI, 1 for Intel): see `01-instructions.md`.
3. **Unimplemented SFR addresses**: for Intel a read gives random data and a write has no
   effect (INT-94 113). Provisional: FF.
4. **Internal state, state by state**: the sources give the points visible from outside
   (sampling, outputs, timers), not every internal step.

## Not sources

- **Oracle**: another 8051 implementation, as a black box only: outputs compared, never its code,
  and not for timing.
- **Firmware** `beast.9s` and MERMAID: test material, not a specification of the 8051.
- **Conformance programs**: we write them ourselves from the tables above.

## Clean-room hygiene of the session

The documents and the RTL were written in one working session. Opened in the folder of another
project, it had in its context the **index** of that project's notes, which names the 8051 core
used before and its wrapper without describing their internals. The linked files were not
opened. About that core it read only the project's own notes on it: its purpose, the known risks
of its integration and the resources it used in the fitter.
