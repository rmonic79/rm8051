# Status — version 1.0

## What is in this repository

- **The chip**: `rm8051` (`rtl/rm8051.sv`) and its package `rm8051_pkg` (`rtl/rm8051_pkg.sv`): state structure,
  instruction decoder, savestate width.
- **The documents** (`docs/`) and the opcode table with its checker (`docs/tables/`).
- **The benches** (`sim/`) and the script that runs them.
- **A Quartus project** of the core on its own (`quartus/`).

## On hardware

In use on real hardware (MiSTer, DE10-Nano) in the author's arcade core rmKanekoPandora, in place of the MCU core it
shipped with: the BEAST of DJ Boy, an OKI MSM80C51F, and the MERMAID of Heavy Unit, an 8751, both with 4 KB of internal
program memory and at 6 MHz.
Tested on 2026-12-24: both games work as they did before.

## Verification of this tree

All of it re-run on the contents of this commit (`bash sim/run.sh` and `docs/tables/check.py`):

| bench | result |
|---|---|
| RTL lint, Verilator `-Wall` | zero warnings |
| instruction bench `instr`: 51,200 trials from a random state, every opcode at least 199 times, the 11 numeric examples printed by Intel; bytes and cycles from `docs/tables/instructions.tsv`; timers 0 and 1 and interrupts in the comparison | PASS, 0 errors |
| program bench `prog`: serial port in the four modes, interrupt latency (more than 3, fewer than 9 cycles), priorities, Idle, Power Down; 1028 saves and restores in mid-run | PASS; trace identical to a chip never interrupted |
| firmware gate `fw`, BEAST (DJ Boy) | PASS, 0 errors |
| firmware gate `fw`, MERMAID (Heavy Unit) | PASS, 0 errors |
| opcode table, `docs/tables/check.py` against Intel and OKI | bytes and cycles 255 of 255 equal to Intel; RESULT PASS |

During development each check was shown to fail: four copies of the RTL with a deliberate error each, run through the
benches, all four found; three errors put on purpose in a copy of the opcode table, all three found by `check.py`.

What the firmware gate covers, the same for both firmware: the firmware's own RAM test through the stack (SP starts at
FF), 256 bytes of 256; DIP switches and inputs in 24 random combinations, read as the board wiring says; credits, their
ceiling of 9 and the coin counters; every command of the two command tables, 38 for BEAST and 45 for MERMAID, and the
start-up command, tested apart; the timer 1 interrupt every 8968 cycles; the firmware's watchdog after 65,546 cycles,
a pulse on P3.1 of exactly 512 cycles; 72 saves and restores in mid-run with an identical trace; never an address
outside the known code, never `A5`, `C5`, `DIV` or `MUL`, which the reachable code (1426 instructions in BEAST, 1040 in
MERMAID, tables included) does not contain: the open points on `C5` and `A5` do not affect these two games.

Limits of the firmware gate: it executes 756 of the 1426 instructions of BEAST and 667 of the 1040 of MERMAID, the rest
being game states the host of the bench does not reach; the host is simulated, not the real Z80. Both firmware use
`JB P3.2`, which reads a port in a 2-cycle instruction: point 1 of `docs/02-timing.md` §10 is still to be measured on
silicon.

Limit of all the benches: the RTL, the reference model and the benches have the same author. A wrong reading of the
sources would pass in both; against that there are only the adversarial review of the documents and the numeric
examples printed by Intel.

**Quartus** (`quartus/`, Quartus 17.0 Lite, 5CSEBA6U23I7, 96 MHz, no multicycle, one seed; `rm8051` instance, ROM and
savestate included): 757 ALMs (40 of them for the RAM in MLAB), 433 registers, 4 M10K (32,768 bits); setup slack
+1.925 ns, hold slack +0.159 ns; Fmax 117.76 MHz at 100 °C, 120.64 MHz at −40 °C. The budget was 2228 ALMs, 4 M10K
and a slack of at least zero at 96 MHz.

## Interface notes

- `cen` is one pulse per **oscillator period**, 12 per machine cycle; it may come on every clock.
- `rst` is active high, synchronous and immediate, and wins over everything; the duration of the reset is up to the
  system. The internal RAM is not changed by reset.
- INT0, INT1, T0, T1, RXD are the pins P3.2, P3.3, P3.4, P3.5, P3.0: the system puts an interrupt line on `p3_i[2]` or
  `p3_i[3]`.
- `pN_o` is what the chip drives; the chip reads `pN_i & pN_o`, so a 0 it drives reads back as 0.
- The internal ROM is loaded through `prog_addr`, `prog_din`, `prog_we`. Beyond 0FFFh the core reads FFh.
- Savestate: `ss_dout[320:0]` is the state; `ss_load` for one clock loads `ss_din`, then at least 2 clocks with
  `cen` = 0. The 128-byte RAM goes through the `ss_ram_*` port, with `cen` = 0. A save can be taken at any `cen`. The
  savestate format is this core's own.

Facts read in the BEAST and MERMAID ROMs, useful to whoever integrates them:

- if the host sends no command for 65,536 cycles (131 ms at 6 MHz), the firmware pulls P3.1 low and stops answering;
- at power-up the firmware delivers a byte FF to the host;
- the MCU reads P1 after it has already acknowledged with P0.0: the byte must stay still for at least 9 clock periods
  after the acknowledge;
- BEAST masks the coin counters with the last command received (`ANL A,0Fh`).

## Before changing anything

- **Cycle timing is not negotiable**: the instruction bench must keep 0 errors and the firmware gate must pass on both
  firmware.
- **The opcode table is data**: `docs/tables/instructions.tsv` is read by the instruction bench (bytes and cycles) and by
  `sim/prep_fw.py` (lengths). It is generated by `docs/tables/check.py --generate` from the OKI transcription and the
  corrections recorded in `docs/01-instructions.md`: change it there.
- **The budget**: 2228 ALMs and 4 M10K for the 80C51 with ROM and savestate, slack at least zero at 96 MHz with no
  multicycle. The figures above come from one build with one seed.
- **`rtl/` is copied as it is into the cores that use it**: a change here has to be carried into those copies.

## Third-party material

None in the repository. `reference/` holds, locally, the Intel and OKI documents cited in `docs/` (listed, with
checksums and origin, in `docs/00-sources.md`); they are under copyright and `.gitignore` keeps them out. The firmware
ROMs are read from the MAME sets at run time by `sim/prep_fw.py` and never written into the repository.

## History

- 2026-12-23: documents and opcode table from the Intel and OKI sources, checked by an adversarial review; RTL; benches
  and firmware gate PASS; Quartus measurement within the budget.
- 2026-12-24: integrated into rmKanekoPandora and tested on MiSTer hardware, DJ Boy and Heavy Unit; release 1.0.
