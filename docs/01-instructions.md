# 01 — Instructions: opcodes, bytes, cycles, flags

Tags and PDF pages as in `00-sources.md`. One cycle = one machine cycle = 12 clock periods.

| File in `docs/tables/` | Content |
|---|---|
| `instructions.tsv` | **the valid table**: 256 opcodes with operands, bytes, cycles, flags |
| `oki_instructions.tsv` | faithful transcription of OKI 15-21, misprints included |
| `check.py` | compares the table with Intel (read again from the INT-PG PDF) and with OKI |

## Result of the check (2026-12-23): PASS

- The Intel instruction definitions (INT-PG 29-76) cover 255 opcodes, none twice; only A5 is missing.
- Bytes and cycles: **255 out of 255 equal to Intel**. Bytes and names were also compared with Table 11
  (INT-PG 26-28): no difference.
- The checker can fail: on a copy with 3 deliberate errors it found all 3.
- The flags are **not** in the automatic comparison: they come from INT-PG 22 and from the instruction
  definitions. An adversarial reviewer read them all again: none missing, none extra.

## Divergences of OKI

| Opcode | OKI prints | Table | Reason |
|---|---|---|---|
| E2, E3 `MOVX A,@Ri` | code `1110 000r` (page 21) | `1110 001r` | misprint: E0 and E1 are other instructions; the OKI map on page 13 and Intel give E2/E3 |
| 85 `MOV direct,direct` | code `1000 011r` (page 18) | `1000 0101` | misprint: the OKI map on page 13 and Intel give 85 |
| 86, 87 `MOV direct,@Ri` | row missing (page 18) | 2 bytes, 2 cycles | present in the OKI map on page 13 and in Intel |
| **C5 `XCH A,direct`** | **2 cycles** (page 18) | **1 cycle** | **[OPEN]**, below |

**C5.** Against the 2 cycles: Intel says 1 (INT-PG 24 and 73) and the OKI map on page 13 does not mark 2 cycles.
The map, however, gets cycles wrong in both directions: it omits them in B5, B6, B7 and marks 2 cycles in 42 and A2,
which have 1 according to OKI 16 and 18 and according to Intel. So it proves nothing. Provisional
value 1. It is settled by a measurement on silicon. The BEAST and MERMAID firmware do not contain C5 (the firmware
gate checks it, `sim/README.md`), so it changes nothing for those two games.

Other OKI misprints, not used: map 13-14 (byte marks in 01, 40, 80, 84, 90, B7, F1, F2; name in 97 and DD-DF);
mnemonic `PL` for `RL`; descriptions of `SJMP`, `LCALL`, `DJNZ Rr`, `SUBB A,Rr`, `CJNE Rr`, `MOVX @Rr,A`.
Intel misprint: `DJNZ direct,rel` with PC+2 (INT-PG 45); it is +3 (INT-PG 44, OKI 20).

## Flags

| Instruction | Effect | Source |
|---|---|---|
| ADD, ADDC | C carry out of bit 7, AC out of bit 3, OV if carry out of bit 6 and not out of bit 7, or vice versa | INT-PG 30-31 |
| SUBB | C, AC, OV as borrows; always subtracts C as well | INT-PG 71 |
| MUL | C=0; OV=1 if the product exceeds 255 | INT-PG 61 |
| DIV | C=0; OV=0, or OV=1 if B=0 | INT-PG 43 |
| DA | first +06 if the low nibble > 9 or AC=1, with carry into the high bits; **then**, on the result, +60 if the high nibble > 9 or C=1. C can only rise; OV does not change. Example: 9A with C=AC=0 gives 00 and C=1. The pseudocode of INT-PG 41, with separate nibbles, is misleading | INT-PG 40; OKI 15 |
| CJNE | C=1 if the first operand is smaller (unsigned), otherwise 0 | INT-PG 36 |
| RRC, RLC, SETB C, CLR C, CPL C, ANL/ORL/MOV C | C | INT-PG 22 |
| P | 1 if the number of ones in A is odd, updated by the hardware in every instruction cycle | INT-PG 12 |

Writing PSW (byte D0, or bits D1-D7) changes the flags directly (INT-PG 22). Bit D0 is P: the hardware controls it.

## Rules the table does not state

- **MOV direct,direct**: after the opcode comes the source first, then the destination (OKI 18).
- **POP SP**: SP goes down, then receives the value read (INT-PG 65).
- **PUSH**: SP goes up, then the data is copied (INT-PG 65): `PUSH SP` saves SP already incremented **[INF]**.
- **RETI**: like RET, and in addition reopens the interrupts of the same level; after RETI at least one
  more instruction is executed before any pending interrupt (INT-94 132; INT-PG 66).
- **ACALL/AJMP**: the 5 high bits are those of the PC after +2 (INT-PG 29, 33).
- **LCALL, LJMP, MOV DPTR**: high byte first. The CALLs save the low PC, then the high; RET reads the high first
  (INT-PG 29, 52, 57, 66).
- **MOVC, JMP @A+DPTR**: A unsigned, 16-bit sum, DPTR does not change (INT-PG 49, 58).
- **MUL**: low byte in A, high in B (INT-PG 61). **DIV**: quotient in A, remainder in B (INT-PG 43).
- **XCHD**: exchanges only bits 3-0 (INT-PG 74).
- **@Ri** and the stack always go to internal RAM, never to the SFRs (INT-PG 22). With 128 bytes, above 7F the
  PUSHes are lost and the POPs undetermined (INT-94 19).
- **MOVC A,@A+PC**: PC already incremented (INT-PG 58; OKI 18).
- **Ports, read of the latch and not of the pin** (INT-94 117): ANL, ORL, XRL, JBC, CPL, INC, DEC,
  DJNZ, `MOV Px.y,C`, `CLR Px.y`, `SETB Px.y`, when the destination is the port. The last three
  read 8 bits, change one and write the byte back. XCH is not in the list: it reads the pin **[INF]**.

## [OPEN]

1. C5: 1 or 2 cycles on the OKI silicon.
2. A5: Intel "reserved" (INT-PG 27), empty box in OKI 13. In the table, 1 byte and 1 cycle, provisional.
3. DIV with B=0: A and B undefined for Intel (INT-PG 43).
4. `MOV A,ACC` (E5 E0): "not a valid instruction" (INT-PG 53). Provisional: A does not change.
