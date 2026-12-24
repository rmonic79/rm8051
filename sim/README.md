# sim/ — verification benches

Every bench here builds the RTL with Verilator, runs it, prints its checks and a verdict, and
exits non-zero on failure. The program bench and the firmware gate print one line per check
(`ok` or `ERR`, the value, the expected range); the instruction bench prints only its errors,
then the number of trials, the minimum per opcode and the error count.

## Requirements

Verilator 5.x (`verilator_bin`), make, a C++ toolchain and Python 3, all in `PATH`; the script
was run in the MinGW64 environment of MSYS2. If `VERILATOR_ROOT` is not set, `run.sh` takes it
from the location of `verilator_bin`. The firmware gate
also needs the MAME sets of the two games, `djboy.zip` (`beast.9s`) and `hvyunit.zip`
(`mermaid.bin`): `prep_fw.py` reads them in memory and checks their CRC, and no ROM enters
the repository.

`run.sh` finds the repository from its own location. These can be set from the environment:
`W`, the work folder where the builds and the logs go (default `sim/build`); `ROMS`, the folder
with the two MAME sets (default `reference/roms`); `RTL`, the RTL folder (default `rtl`);
`PYTHON`, the Python 3 interpreter. `sim/build` and `reference/` are kept out of git.
`prep_fw.py` takes the folder of the MAME sets and the output folder as arguments.

## Running them

```sh
bash sim/run.sh            # RTL lint, then the three benches: about half a minute
bash sim/run.sh instr      # instruction bench; an optional second argument sets the number of trials (default 51200)
bash sim/run.sh prog       # program bench
bash sim/run.sh fw         # firmware gate: about 15 seconds
ROMS=/path/to/the/mame/sets bash sim/run.sh fw
```

With no argument (`all`) the script first lints the RTL with Verilator `-Wall`, which must give
no warning, then runs the instruction bench in parallel with the other two, which run one after
the other (three builds at once need too much memory). Each bench ends with a
`RESULT <bench> PASS` or `RESULT <bench> FAIL` line; the exit code is non-zero if any bench fails.

## What the benches are

| bench | files | what it checks | coverage |
|---|---|---|---|
| `instr` | `tb_instr.sv`, `main_instr.cpp` | one instruction at a time, from a random full state loaded through the savestate, against a reference model written in the bench from `docs/01-instructions.md` and `docs/02-timing.md`: after the instruction the whole state (PC, program address, phase, A, B, SP, DPTR, PSW, port latches, TMOD, TCON, timers 0 and 1, IE, IP, pending and in-service interrupts, the vector, the sampled pins) and all 128 bytes of RAM; during it the MOVX strobes, address and data. Bytes and cycles of each opcode are read from `docs/tables/instructions.tsv` | 51,200 trials, every opcode at least 199 times, ROM and RAM random; `cen` on every clock or at random; timers near overflow and interrupts enabled at random. The first 11 trials are the numeric examples printed in the Intel guide (INT-PG). The serial port and PCON are left to the program bench |
| `prog` | `sys_top.sv`, `main_sys.cpp` | short programs on the whole chip, expected values from `docs/02-timing.md`: the serial port in its four modes (start bit, start to TI, byte and RB8 received through a TXD-to-RXD loopback; in mode 0 transmit and receive: clock pulses, data, the cycle of TI and RI); the response to an edge-triggered INT0 against 1-, 2- and 4-cycle instructions (more than 3 and fewer than 9 cycles, one service per edge); nested priorities in both directions; Idle (wake-up by interrupt, resume after the instruction) and Power Down (phase stopped, exit only through reset) | INT0: 200 edges at random points. Savestate: two chips run side by side for 400,000 periods with both timers, the serial port and every interrupt active; at random points (1028 times) one of them is saved, loaded with a random state, run for 20 periods and restored, RAM included, and the two must stay identical at every period |
| `fw` | `sys_top.sv`, `main_fw.cpp`, `prep_fw.py` | the real firmware of the two MCUs the core was written for, BEAST (DJ Boy) and MERMAID (Heavy Unit). Board connections from the MAME drivers of the two games, the host side written from the protocol read in the two ROMs, expected values worked out by hand: the byte delivered at power-up; the firmware's own RAM test through the stack; DIP switches and inputs; coins, credits, their ceiling of 9 and the coin counters; every command of the two command tables; the period of the timer 1 interrupt; the firmware's watchdog; a savestate while the firmware runs; no instruction fetched outside the code reachable in the ROM, and none of A5, C5, DIV, MUL | RAM test 256 bytes of 256; 24 random combinations of DIP switches and inputs; 38 commands for BEAST and 45 for MERMAID, each from the same saved state, plus the start-up command; 72 saves and restores. `prep_fw.py` lists the reachable code by following the vectors, the command tables and the state table: 1426 instructions in BEAST, 1040 in MERMAID; the bench executes 756 and 667 of them |

## How the benches were validated

- Each bench can fail: four copies of the RTL, each with one deliberate error, were run through
  the benches with `RTL` pointing at them, and all four errors were found.
- `docs/tables/check.py`, which checks the opcode table against Intel and OKI, found all three
  errors put on purpose in a copy of the table.
- Limit: the RTL, the reference model and the benches have the same author, so a wrong reading
  of the sources would pass in both. Against that there are only the adversarial review of the
  documents and the numeric examples printed by Intel.
