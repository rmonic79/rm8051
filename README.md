# rm8051 — an 80C51 microcontroller in SystemVerilog

![version](https://img.shields.io/badge/version-1.0-blue) [![license](https://img.shields.io/badge/license-GPL--3.0--or--later-green)](LICENSE)

A from-scratch FPGA implementation of the 80C51 microcontroller (Intel MCS-51 family),
written from the manufacturers' documentation, Intel and OKI, and verified instruction by
instruction and cycle by cycle — in simulation, with the two real firmware it was written for,
and on real hardware (MiSTer, DE10-Nano).

The core reproduces the 80C51 **cycle for cycle**: one clock enable is one oscillator period,
twelve make a machine cycle, every instruction takes the machine cycles of the manual, and the
events inside the machine cycle — program reads, port writes, pin sampling, timer steps,
interrupt flags, serial shifts — fall on the phases the documents give. It contains the internal
4 KB ROM and 128-byte RAM, the four ports, timers 0 and 1 in their four modes, the serial port in
its four modes, the five interrupt sources on two priority levels, Idle and Power Down, and the
`MOVX` interface to external data memory. It is not a translation of an existing core.

---

## Table of contents

- [Status](#status) · [Design goals](#design-goals) · [How it is built](#how-it-is-built)
- [Using the core](#using-the-core) · [Repository layout](#repository-layout)
- [How this was written](#how-this-was-written) · [Verification](#verification) · [Reproducing the tests](#reproducing-the-tests)
- [What is not here](#what-is-not-here) · [Documentation](#documentation) · [License](#license)

---

## Status

Working and in use. It runs on real hardware in the author's MiSTer arcade core
rmKanekoPandora, as the MCU that handles controls, DIP switches and coins of DJ Boy (the BEAST,
an OKI MSM80C51F at 6 MHz) and of Heavy Unit (the MERMAID). In the author's test on 2026-12-24
both games work as they did before the change.

What is implemented: the complete instruction set (256 opcodes), the internal ROM and RAM, the
SFRs of the 80C51, ports with the read of the latch in read-modify-write instructions, timers 0
and 1, the serial port, interrupts, Idle and Power Down, `MOVX`, and a savestate of the complete
state that can be read at any time and loaded in one clock.

**Release 1.0** is the 80C51. An 8751 in normal operation, such as the MERMAID, is the same chip with its
program in the internal memory. The 8052 and external program memory (and with it the ROMless 8031) are
not implemented yet ([What is not here](#what-is-not-here)).

## Design goals

rm8051 was written to be **cycle accurate** — the twelve phases of the machine cycle, with the
events of the silicon on the phases the documents give — and, within a budget fixed in advance,
to be **small and fast**: at most 2228 ALMs and 4 M10K blocks for the whole
80C51, ROM and savestate included, and a setup slack of at least zero at 96 MHz on a Cyclone V
with no multicycle constraint. The savestate is part of the design from the first day.

Measured on the Quartus project of the core on its own (`quartus/`: Quartus 17.0 Lite,
5CSEBA6U23I7, 96 MHz, no multicycle, one seed; every input and output of the core registered in
the shell, so every path is timed; figures of the `rm8051` instance):

| | rm8051 | Budget |
|---|---|---|
| ALMs | 757 (40 of them for the RAM in MLAB) | 2228 |
| Registers | 433 | — |
| M10K | 4 (32,768 bits: the ROM) | 4 |
| Setup slack, worst case | +1.925 ns | ≥ 0 |
| Hold slack, worst case | +0.159 ns | ≥ 0 |
| Fmax at 100 °C / −40 °C | 117.76 / 120.64 MHz | 96 MHz |

Size and maximum clock depend on the design around the core and on the tools; the project in
`quartus/` measures the core on its own.

## How it is built

- **One clock, one enable per oscillator period.** A phase counter (0 to 11, S1P1 to S6P2) and a
  machine-cycle counter time every step of every instruction; each event is tied to its phase.
- **Direct decode, no microcode.** A function of the package turns the opcode into a control
  word — machine cycles, bytes, operand addressing, ALU operation, write enables — registered one
  clock after the opcode is fetched. It is not part of the state.
- **The hardware call of an interrupt is an `LCALL`.** When an interrupt is taken, the opcode
  `12h` and the bytes of the vector enter the instruction path in place of the program bytes, so
  the call goes through the normal `LCALL` steps.
- **One ALU, one 16-bit adder.** An 8-bit ALU, `DA` in two halves, `MUL` by shift and add and `DIV`
  by restoring division, eight steps each; a single 16-bit adder serves the PC, relative jumps,
  `MOVC`, `JMP @A+DPTR` and `INC DPTR`.
- **Memories.** The 4 KB ROM is block RAM, loaded through its own port; the 128-byte RAM is in MLAB
  with an asynchronous read; every SFR is in flip-flops.
- **Parallel savestate.** The whole state of the chip except the RAM is one packed structure,
  321 bits: `ss_dout` is that structure, readable at any time, and `ss_din` loads it in one clock.
  The RAM has its own savestate port.

## Using the core

The chip is `rm8051` (`rtl/rm8051.sv`), with its package `rm8051_pkg` (`rtl/rm8051_pkg.sv`,
compile it first): two files, no other dependency.

| Port | Dir | Notes |
|---|---|---|
| `clk` | in | the only clock |
| `cen` | in | clock enable: **one pulse per oscillator period**, 12 per machine cycle (a 6 MHz part: `cen` at 6 MHz). It may come on every clock |
| `rst` | in | **active high, synchronous**, immediate; it wins over everything. The duration of the reset is up to the system. The RAM is not changed by reset, as on the chip |
| `p0_i` … `p3_i` | in | the levels on the pins |
| `p0_o` … `p3_o` | out | what the chip drives: port latch and alternate outputs. The chip reads `pN_i & pN_o`, so a 0 driven by the chip reads back as 0, as on the silicon |
| `prog_addr[11:0]`, `prog_din[7:0]`, `prog_we` | in | load of the internal 4 KB ROM |
| `x_addr[15:0]`, `x_dout[7:0]`, `x_din[7:0]`, `x_rd`, `x_wr` | | external data memory (`MOVX`) |
| `ss_load`, `ss_din[320:0]` | in | savestate load |
| `ss_dout[320:0]` | out | savestate: the state itself |
| `ss_ram_en`, `ss_ram_we`, `ss_ram_addr[6:0]`, `ss_ram_din[7:0]`, `ss_ram_dout[7:0]` | | savestate port of the 128-byte RAM |

- **INT0, INT1, T0, T1, RXD are the pins P3.2, P3.3, P3.4, P3.5, P3.0**, as on the chip: there are
  no separate interrupt inputs. TXD leaves on P3.1, WR on P3.6, RD on P3.7.
- **`MOVX`** uses its own bus instead of multiplexing P0 and P2: `x_addr` is DPTR, or P2 and Ri for
  `@Ri`; `x_rd` or `x_wr` is high for the 6 periods from S1P1 to S3P2 of the second machine cycle,
  and RD or WR goes low on P3.7 or P3.6 at the same time.
- **Program memory** is the internal ROM: beyond 0FFFh the core reads FFh.
- **Savestate**: `ss_load` high for one clock loads `ss_din`, then at least 2 clocks with `cen` = 0
  before the next `cen`. The RAM is read and written through `ss_ram_*` with `cen` = 0. A save can
  be taken at any `cen`, in the middle of an instruction. The width is `rm8051_pkg::SSW`.

## Repository layout

```
rtl/              the chip: two SystemVerilog files
docs/             behaviour and timing, with the source of every claim noted
docs/tables/      the opcode table, the transcription of the OKI table, and their checker
sim/              Verilator benches and the script that runs them
quartus/          Quartus project of the core on its own
reference/        the Intel and OKI documents, used locally; not versioned
```

## How this was written

The method was fixed before the first line of RTL: documents from the allowed sources first,
RTL from the documents, benches against the documents.

### Which sources were allowed

Any public fact, official or not, that is not code and is not tied to GPL code. In practice
three manufacturer documents:

1. **OKI**, *MSM80C31F/MSM80C51F* datasheet (1995) — the silicon of the BEAST on the DJ Boy board.
   For that chip, OKI weighs more than Intel.
2. **Intel**, *MCS 51 Microcontroller Family User's Manual* (272383-002, 1994).
3. **Intel**, *MCS-51 Programmer's Guide and Instruction Set* (270249-003, 1992).

And the list of what was deliberately **not** used:

- **no source of any existing 8051 core, emulator or simulator**, under any licence: not copied,
  not paraphrased, not recalled;
- no summaries without an author, except as a cross-check.

The board connections used by the firmware bench (which signal is on which pin, the DIP
switches) come from the MAME drivers of the two games: they describe the boards, not the CPU.
`docs/00-sources.md` is the full register, with the versions, checksums and origin of the
documents.

### Document first, RTL second

`docs/` describes the behaviour and the timing from the sources, **each claim with its source and
PDF page inline**. The opcode table (`docs/tables/instructions.tsv`: 256 opcodes with operands,
bytes, cycles and flags) is generated from a faithful transcription of the OKI tables with every
correction recorded and justified, and checked automatically against Intel: bytes and cycles
agree with the Intel instruction definitions on all 255 opcodes Intel defines, bytes and names
with the Intel opcode table; A5 is reserved. The flags were read again by an adversarial
reviewer. The instruction bench and the firmware tools read the table directly.

### Where the sources are silent, it says so

The documents mark what the sources do not say (**[OPEN]**) and what is inferred (**[INF]**), and
state the value the core uses there — `docs/01-instructions.md` (the cycles of `C5`, opcode `A5`,
`DIV` by zero, `MOV A,ACC`) and `docs/02-timing.md` (the cycle in which 2-cycle instructions sample
a port, the phase at which a self-changing SFR is read, the first fetch after reset, a one-phase
difference between OKI and Intel on the external bus).

### The firmware is test material

The BEAST and MERMAID ROMs are used to test the core, not as a specification of the 8051. They
are read from the MAME sets at run time and are not in this repository.

## Verification

The benches in `sim/` and the hardware:

1. **RTL lint** — Verilator with `-Wall`: zero warnings.
2. **Instruction bench** — 51,200 trials, each one instruction from a random full state loaded
   through the savestate, every opcode at least 199 times, compared with a reference model
   written from the documents: the whole state and RAM after the instruction, the `MOVX` bus
   during it; bytes and cycles read from the opcode table; timers 0 and 1 and the interrupt
   request included. The first 11 trials are the numeric examples printed in the Intel guide.
   0 errors.
3. **Program bench** — the serial port in its four modes, the interrupt latency (more than 3 and
   fewer than 9 cycles), priorities, Idle, Power Down; and 1028 saves and restores while a program
   runs with timers, serial port and every interrupt active, with a trace identical to a chip
   never interrupted.
4. **The benches can fail** — four copies of the RTL with a deliberate error each: all four found.
5. **Firmware gate** — the real BEAST and MERMAID firmware against a host written from their
   protocol, zero errors on both: the firmware's own RAM test, 256 bytes of 256; DIP switches and
   inputs in 24 random combinations; credits, their ceiling of 9 and the coin counters; every
   command of the two command tables (38 for BEAST, 45 for MERMAID, and the start-up command);
   the timer 1 interrupt every 8968 cycles; the firmware's watchdog after 65,546 cycles, a pulse on
   P3.1 of exactly 512 cycles; 72 saves and restores with an identical trace; no fetch outside the
   code reachable in the ROM, and no `A5`, `C5`, `DIV` or `MUL`, which that code (1426 instructions
   in BEAST, 1040 in MERMAID) does not contain.
6. **Timing and size** — the Quartus figures under [Design goals](#design-goals).
7. **Hardware** — the core is built into rmKanekoPandora, loaded on a MiSTer and tested by the
   author on 2026-12-24: DJ Boy and Heavy Unit work as before.

The RTL, the reference model and the benches have the same author, so a wrong reading of the
sources would pass in both; against that there are the adversarial review of the documents, the
numeric examples printed by Intel, and the two real firmware. The firmware gate runs 756 of the
1426 instructions of BEAST and 667 of the 1040 of MERMAID: the rest belongs to game states the
simulated host does not reach.

## Reproducing the tests

You need **Verilator** (5.x), make, a C++ toolchain and Python 3 in `PATH`; the script was run in the
MSYS2 mingw64 shell. The firmware gate also needs the MAME sets `djboy.zip` and `hvyunit.zip`, in
`reference/roms` or in the folder named by `ROMS` (`sim/README.md`).

```sh
bash sim/run.sh                       # or: ROMS=/path/to/the/mame/sets bash sim/run.sh
```

lints the RTL and runs the three benches in about half a minute. The program bench and the
firmware gate print one line per check (`ok` or `ERR`, the value, the expected range), the
instruction bench only its errors; each bench ends with its verdict, and these lines sum it up:

```
RTL lint: zero warnings
instructions tried 51200, minimum per opcode 199, errors 0
RESULT instructions PASS
RESULT programs PASS
RESULT BEAST PASS
RESULT MERMAID PASS
```

`bash sim/run.sh fw` runs the firmware gate alone, in about 15 seconds. `sim/README.md` describes
each bench.

## What is not here

- **No 8052 yet**: no timer 2, 128 bytes of RAM, 4 KB of ROM.
- **No external program memory yet**, and so no 8031: no `EA`, `ALE` or `PSEN`; beyond 0FFFh the core reads FFh.
- **Not the EPROM modes of the 8751** (programming, verify, security bit): the program is loaded through `prog_*`.
- **No multiplexed bus**: `MOVX` has its own ports.
- **No high impedance.** Inside an FPGA a pin is an input and an output: the chip reads
  `pN_i & pN_o`.
- **Not the OKI extensions** that the datasheet names without saying how they are enabled (`HPDI`
  on P3.5, floating ports in Power Down).
- **Points only silicon can settle**, with the value used now: `C5` takes 1 cycle (OKI prints 2,
  Intel 1); `A5` is a 1-byte, 1-cycle no-operation; `DIV` by zero gives A = FFh and B = the old A;
  `MOV A,ACC` leaves A unchanged; 2-cycle instructions sample a port in their first cycle (both
  firmware use `JB P3.2`); unimplemented SFR bits read 1, unimplemented SFR addresses read FFh.

## Documentation

`docs/` is the specification the RTL was written from, one file per subject, each fact with the
source and the PDF page:

| File | What it covers |
|---|---|
| `00-sources.md` | the sources, their weight, where to find what, the known gaps, what was not used |
| `01-instructions.md` | the opcode table and its check, the divergences of OKI, the flags, the rules the table does not state |
| `02-timing.md` | machine cycle, ports, `MOVX`, timers, interrupts, serial port, timer 2 of the 8052, reset, Idle, Power Down, SFRs and reset values |
| `tables/instructions.tsv` | the 256 opcodes: mnemonic, operands, bytes, cycles, flags |
| `tables/oki_instructions.tsv` | the OKI instruction tables as printed, misprints included |
| `tables/check.py` | generates the opcode table and checks it against Intel and OKI |

## License

rm8051 is Copyright (c) 2026 Umberto Parisi (rmonic79). It is released under the
**GNU General Public License, version 3 or (at your option) any later version**: the full text
is in [LICENSE](LICENSE), and every source file carries the same notice.

For use without the obligations of the GPL — for example in a closed-source product — a
**commercial license** is available from the author, who can also be contacted for other
licensing needs: rmonic79 on GitHub.
