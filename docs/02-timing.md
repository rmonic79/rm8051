# 02 — Timing: machine cycle, ports, timers, interrupts, serial port, reset

Tags and PDF pages as in `00-sources.md`. "Cycle" = machine cycle.
**[INF]** = our inference, not written in the sources. **[OPEN]** = the sources do not say it.

## 1. The machine cycle

6 states S1-S6, each of 2 phases P1 and P2, each phase = 1 oscillator period: **12 periods**
(INT-94 24; OKI 4). In our chip: 1 phase = 1 `cen`. At 6 MHz a cycle lasts 2 us.

| Phase | No. | Event | Source |
|---|---|---|---|
| S1P1 | 0 | the port pin shows the value written by the instruction just finished | INT-94 115, 143; OKI 4 |
| S1 | 0-1 | opcode read (1st program read); with external ROM the data is sampled in S1P1 | INT-94 24 fig. 15, 142 fig. 36 |
| S2P2 | 3 | TF2 rises (8052) | INT-94 133 |
| S3P1 | 4 | timers 0 and 1 advance (S3P1 is written for the counter function; for the timer function OKI gives S3 without a phase **[INF]**) | INT-94 118; OKI 4 |
| S4 | 6-7 | 2nd program read: byte 2, or discarded; with external ROM the data is sampled in S4P1 | INT-94 24, 142 fig. 36 |
| S5P1 | 8 | sampling of pins P0-P3 | INT-94 143 fig. 39; OKI 4 (S5) |
| S5P2 | 9 | sampling of INT0, INT1, T0, T1, T2, RST, RXD in mode 0; IE0, IE1, TF0, TF1, RI, TI, EXF2 rise | INT-94 118, 133, 134, 143 |
| S6P2 | 11 | write of the port latch and of SBUF, in the last cycle of the instruction | INT-94 115, 125 |

**Program reads**: two per cycle, always; if the byte is not needed it is discarded and PC does not advance.
The only exception is MOVX: no read in its second cycle (INT-94 25). Timing is the same with internal or
external ROM (INT-94 25). 3-byte instructions: the third byte is the S1 read of cycle 2 **[INF]**.

**Internal registers and SFRs other than ports and SBUF**: the write phase is not stated. S6P2
of the last cycle is used, as for the ports **[INF]**.

## 2. Ports

- Write: latch in S6P2 of the last cycle, pin in S1P1 of the next cycle.
- Read: pin sampled in S5P1; read-modify-write instructions read the **latch**
  (list in `01-instructions.md`).
- 2-cycle instructions that read a port (`JB P3.x`, `CJNE A,Px`, `MOV Rn,Px`): in which of the two
  cycles the sample is taken is **[OPEN]**. Provisional: cycle 1.
- The alternate functions of P3 act only if the latch of that bit is 1; the pin can always be
  read as an alternate input (INT-94 115).
- P1-P3: internal pull-up. P0: open drain, with the latch at 1 the pin floats (INT-94 115).
- With external memory the P0 latch is written to FF; the P2 latch does not change (INT-94 115, 117).

## 3. MOVX

Cycle 1 S5: address on P0 (DPL or Ri) and P2 (DPH, or the P2 latch with `@Ri`). RD or WR low for 6
periods across S1-S3 of cycle 2 (INT-94 25, 142-143).

Intel phases (142-143): low address on P0 from S5P1 to S6P1; P2 from S5P1 to S4P2 of cycle 2; read data sampled in
S3P1 of cycle 2; write data from S6P2 to S4P1. The ALE of S1-S2 of cycle 2 is missing.

**One-phase divergence on the whole external bus** (ALE, PSEN, P0, P2, RD, WR): OKI 4 draws it one phase later than
Intel; for RD/WR S1P2-S4P1 instead of S1P1-S3P2. The ports, instead, coincide. Provisional: Intel for the whole
bus. **[OPEN]**

With external ROM (EA active, or PC beyond 0FFF, 1FFF on the 8052) P2 is dedicated to the address (INT-94 117).

## 4. Timers 0 and 1 (INT-94 118-120)

- Timer function: +1 every cycle. Counter function: +1 when T0/T1 is high in one cycle and low in the
  next (samples in S5P2); the new value appears in S3P1 of the cycle **after** the one in which the
  edge was seen. At most one count every 2 cycles.
- Enable: `TRx AND (GATE=0 OR INTx=1)`. Raising TRx does not clear the registers. The phase in which INTx is
  looked at for GATE is not written: the S5P2 sample is used **[INF]**.
- TMOD: bits 7-4 timer 1, 3-0 timer 0, each GATE, C/T, M1, M0. TCON: TF1 TR1 TF0 TR0 IE1 IT1 IE0 IT0.

| Mode | Behaviour |
|---|---|
| 0 | 13 bits: THx (8) + TLx bits 4-0; bits 7-5 of TLx undetermined |
| 1 | 16 bits |
| 2 | TLx 8 bits; on overflow it raises TFx and reloads TLx from THx, THx does not change |
| 3 | Timer 0: TL0 uses the controls of timer 0 and TF0; TH0 counts cycles, uses **TR1 and TF1**. Timer 1: stopped |

With timer 0 in mode 3, timer 1 remains usable (switched on and off by leaving and entering its own mode 3),
for example as baud rate generator, but without interrupt.

**TF0/TF1 rise in S5P2 of the cycle in which the timer overflows** (INT-94 133). The hardware
clears them when it jumps to the routine.

## 5. Interrupts (INT-94 131-134)

| Order within a level | Source | Vector | Cleared by hardware |
|---|---|---|---|
| 1 | IE0 | 0003 | only if edge-triggered (IT0=1) |
| 2 | TF0 | 000B | yes |
| 3 | IE1 | 0013 | only if edge-triggered (IT1=1) |
| 4 | TF1 | 001B | yes |
| 5 | RI + TI | 0023 | no |
| 6 | TF2 + EXF2 (8052) | 002B | no |

IE: EA (bit 7), ET2 (5), ES (4), ET1 (3), EX1 (2), ET0 (1), EX0 (0). With EA=0 no interrupt. IP: same bits without
EA; 1 = high level. Between different levels the high one wins (INT-94 131-132). TF2 has its own timing (section 7).

Sequence: flags sampled in S5P2 -> polled in the next cycle -> hardware LCALL of 2 cycles. The LCALL saves
PC and not PSW. The LCALL does **not** start if:
1. an interrupt of equal or higher level is in progress;
2. the polling cycle is not the last cycle of the instruction in progress;
3. the instruction in progress is RETI or a write to IE or IP: at least one more is executed first.

- Every cycle the polling starts again from scratch, on the S5P2 values of the previous cycle: a flag that
  dropped before that sample is lost; one that dropped after it still starts the LCALL.
- IEx and TFx are cleared "when the routine is jumped to": the cycle is not written. The first cycle of the
  LCALL is used **[INF]**.
- Level-triggered (ITx=0): IEx follows the inverted pin. Edge-triggered: high in one cycle, low in the next.
- Response with a single active interrupt: **more than 3 and fewer than 9 cycles**.
- A high-level interrupt active before S5P2 of the first cycle of the LCALL of a low-level one is serviced
  right after it, without executing instructions of the low-level routine.
- A RET instead of RETI returns to the program but leaves the interrupt "in progress".
- Software can set and clear every flag, with the same effect as the hardware.
- Condition 3: the rule says "any write to IE or IP" (page 132), but three other places say "access"
  (caption of fig. 24, pages 133 and 134). **Write** is used. **[OPEN]** for a read alone.

## 6. Serial port (INT-94 121-131)

| Mode | Bits | Rate |
|---|---|---|
| 0 | 8, synchronous: data on RXD, clock on TXD | fosc/12 |
| 1 | 10: start, 8, stop | timer 1 overflow / 32 (/16 with SMOD=1) |
| 2 | 11: start, 8, ninth, stop | fosc/64 (fosc/32 with SMOD=1) |
| 3 | 11 | as mode 1 |

- LSB first. Writing SBUF starts the transmission; reading SBUF reads a separate register.
- **Mode 0 TX**: one whole cycle between the write of SBUF and the start; clock low in S3-S5, high in S6-S2;
  shift in S6P2; TI in S1P1 of the 10th cycle after the write.
- **Mode 0 RX**: starts with REN=1 and RI=0; RXD sampled in S5P2, shift in S6P2; RI in S1P1 of the 10th
  cycle after the write of SCON that cleared RI.
- **Modes 1-3 TX**: starts in S1P1 of the cycle after the next roll-over of the divide-by-16 (not synchronised
  with the write). TI at the 10th roll-over (mode 1) or at the 11th (modes 2 and 3), that is at the start of the stop bit.
- The ninth bit transmitted is TB8, loaded at the write of SBUF (128). TX and RX have **two separate divide-by-16
  counters**: the edge on RXD resets only the receive one (127, 129, 130).
- **Modes 1-3 RX**: with REN=1 the 1->0 edge on RXD resets the divide-by-16; each bit is the majority of samples
  7, 8, 9; invalid start = back to waiting. The byte is loaded and RI rises only if RI=0 and (SM2=0
  or stop=1 in mode 1, ninth bit=1 in modes 2 and 3); otherwise the byte is lost.
- RB8 (stop in mode 1, ninth bit in modes 2 and 3) is loaded together with SBUF, under the same conditions.
- **When RI rises, modes 2 and 3**: fig. 19-20 and the text (131) say in the middle of the **ninth bit**; fig. 14 (123)
  says in the middle of the stop bit. The ninth bit is used; the search for a new start begins again one bit time later.
  In mode 1 RI rises in the middle of the stop bit and the search begins again at once (127, 128). **[OPEN]**
- The sources give two rules for TI/RI: S5P2 in general (page 133) and S1P1 for mode 0 (page 125).
  S1P1 is used in mode 0, S5P2 in the others **[INF]**.

## 7. Timer 2, 8052 only (INT-94 120-125)

| RCLK+TCLK | CP/RL2 | Mode |
|---|---|---|
| 0 | 0 | 16-bit reload from RCAP2 on overflow; with EXEN2=1 also on the 1->0 edge of T2EX, which raises EXF2 |
| 0 | 1 | capture: the timer counts and raises TF2 on overflow; with EXEN2=1 the 1->0 edge of T2EX copies TL2/TH2 into RCAP2 and raises EXF2 |
| 1 | X | baud rate: with C/T2=0 it counts at fosc/2, with C/T2=1 it counts the T2 pin; reload from RCAP2, it does **not** raise TF2; with EXEN2=1 T2EX raises EXF2 without reloading. Rate = overflow / 16 |

C/T2=1: counts the 1->0 edges of the T2 pin, in all modes. RCLK selects timer 2 for reception only, TCLK for
transmission only; the other stays on timer 1 (121, 124). TR2=0 stops it. TF2 and EXF2 are cleared by software only. TF2 rises in S2P2 and is polled in the
same cycle (INT-94 133).

## 8. Reset, Idle, Power Down (INT-94 134-137)

- RST sampled in S5P2 of every cycle; it must stay high for at least 2 cycles. The pins keep their state for another
  19 periods after the sample. ALE and PSEN restart 1-2 cycles after the release: the exact cycle of the
  first read is **[OPEN]**.
- **OKI divergence**: 1 us is enough, "even if the oscillator has been stopped" (OKI 8). At 6 MHz the 2 cycles of Intel are 4 us.
  In our chip `rst` is the internal reset, immediate: the core around it decides the duration.
- The internal RAM does not change on reset.
- **Idle** (PCON.0): CPU stopped; interrupts, timers and serial port keep running. It exits with an enabled interrupt
  (clears IDL; after RETI execution resumes from the following instruction) or with RST. The ports keep their state, ALE and PSEN high (136).
- **Power Down** (PCON.1): oscillator stopped, RAM and SFRs preserved; it exits only with RST. If PD and IDL are
  written together PD wins. Ports at the latch values, ALE and PSEN low (137). OKI extensions: `00-sources.md`, gap 1.

## 9. SFRs and reset values (INT-94 135; T2CON INT-PG 10; addresses OKI 11, INT-PG 9 and 11 for the 8052)

| Addr. | Name | Reset | Bit-addressable | | Addr. | Name | Reset | Bit-addressable |
|---|---|---|---|---|---|---|---|---|
| 80 | P0 | FF | yes | | 98 | SCON | 00 | yes |
| 81 | SP | 07 | | | 99 | SBUF | undet. | |
| 82 | DPL | 00 | | | A0 | P2 | FF | yes |
| 83 | DPH | 00 | | | A8 | IE | 0xx00000 | yes |
| 87 | PCON | 0xxx0000 | | | B0 | P3 | FF | yes |
| 88 | TCON | 00 | yes | | B8 | IP | xxx00000 | yes |
| 89 | TMOD | 00 | | | D0 | PSW | 00 | yes |
| 8A/8B | TL0/TL1 | 00 | | | E0 | ACC | 00 | yes |
| 8C/8D | TH0/TH1 | 00 | | | F0 | B | 00 | yes |
| 90 | P1 | FF | yes | | C8, CA-CD | T2CON, RCAP2L, RCAP2H, TL2, TH2 (8052) | 00 | C8 only |

`x` = bit not implemented, "undefined" for Intel (INT-PG 10); provisional: it reads as 1 **[OPEN]**. PCON on HMOS: bit 7 only. On the 8052 IE and IP
also have bit 5 (timer 2).

## 10. [OPEN] points that can affect Kaneko

1. Cycle in which the ports are sampled in 2-cycle instructions (section 2): it moves by one cycle, 2 us, the
   reading of the handshake signals.
2. Phase in which an SFR that changes on its own (TL0, TCON) is read. Provisional S5P1, like the pins.
3. First read after reset (section 8).

The rest (MOVX, serial mode 0, timer 2) matters only if a core uses those functions.
