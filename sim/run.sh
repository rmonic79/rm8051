#!/bin/bash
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

# rm8051 — the benches, one command, one verdict per bench.
#
#   bash sim/run.sh [instr|prog|fw|all] [trials]
#
# Needs Verilator (verilator_bin), make and a C++ compiler in PATH (the MSYS2 mingw64 shell on Windows), and Python 3.
# "all" (the default): RTL lint, then the three benches, "instr" in parallel with the other two. Exit code 0 only if
# everything passes. Variables: W = work folder (default sim/build); ROMS = folder with the MAME sets djboy.zip and
# hvyunit.zip, needed only by "fw" (default reference/roms); RTL = the RTL folder (default rtl); PYTHON = the Python 3
# interpreter.
S=$(cd "$(dirname "$0")/.." && (pwd -W 2>/dev/null || pwd))
command -v verilator_bin > /dev/null || { echo "verilator_bin not found in PATH"; exit 1; }
[ -n "$VERILATOR_ROOT" ] || export VERILATOR_ROOT=$(cd "$(dirname "$(command -v verilator_bin)")/../share/verilator" && (pwd -W 2>/dev/null || pwd))
PY=${PYTHON:-$(command -v python || command -v python3)}
RTL=${RTL:-$S/rtl}; W=${W:-$S/sim/build}; ROMS=${ROMS:-$S/reference/roms}; mkdir -p "$W"; cd "$W" || exit 1
R="$RTL/rm8051_pkg.sv $RTL/rm8051.sv"
F="--cc --exe -O3 -Wno-fatal -Wno-lint -Wno-style -Wno-PROCASSINIT -CFLAGS -D_GLIBCXX_ASSERTIONS"
instr() {
	awk -F'\t' '!/^#/{printf "%x%x\n",$4,$5}' $S/docs/tables/instructions.tsv > tab.hex
	verilator_bin $F --top-module tb_instr $R $S/sim/tb_instr.sv $S/sim/main_instr.cpp -Mdir oi > oi.log 2>&1 &&
	make -s -C oi -f Vtb_instr.mk -j3 OPT_FAST=-O2 >> oi.log 2>&1 || { cat oi.log; return 1; }
	./oi/Vtb_instr +NT=${1:-51200}
}
prog() {
	verilator_bin $F --top-module sys_top $R $S/sim/sys_top.sv $S/sim/main_sys.cpp -Mdir os > os.log 2>&1 &&
	make -s -C os -f Vsys_top.mk -j3 OPT_FAST=-O2 >> os.log 2>&1 || { cat os.log; return 1; }
	./os/Vsys_top
}
fw() {       # the real firmware of DJ Boy and Heavy Unit, about 15 seconds
	"$PY" $S/sim/prep_fw.py "$ROMS" fw || return 1
	verilator_bin $F --top-module sys_top $R $S/sim/sys_top.sv $S/sim/main_fw.cpp -Mdir of > of.log 2>&1 &&
	make -s -C of -f Vsys_top.mk -j3 OPT_FAST=-O2 >> of.log 2>&1 || { cat of.log; return 1; }
	./of/Vsys_top fw/beast.hex fw/beast.pc 1 > beast.log 2>&1 & x=$!
	./of/Vsys_top fw/mermaid.hex fw/mermaid.pc 0 > mermaid.log 2>&1 & y=$!
	wait $x; rx=$?; wait $y; ry=$?; cat beast.log mermaid.log; return $((rx|ry))
}
case ${1:-all} in
fw) fw ;;
instr) instr $2 ;;
prog) prog ;;
all)
	verilator_bin --lint-only -Wall --top-module rm8051 $R > lint.log 2>&1 || { cat lint.log; exit 1; }
	echo "RTL lint: zero warnings"
	instr $2 > instr.log 2>&1 & a=$!
	prog > prog.log 2>&1; rb=$?; fw > fw.log 2>&1; rc=$?       # one after the other: three builds at once run out of memory
	wait $a; ra=$?; cat instr.log prog.log fw.log; exit $((ra|rb|rc)) ;;
esac
