// This file is part of rm8051, an 80C51 microcontroller in SystemVerilog.
// Copyright (c) 2026 Umberto Parisi (rmonic79)
//
// rm8051 is free software: you can redistribute it and/or modify it under the terms of the GNU General Public
// License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any
// later version. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the
// implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for
// more details: LICENSE in the root of the repository, or <https://www.gnu.org/licenses/>.
//
// A commercial license, for use without the obligations of the GPL (for example in closed-source products), is
// available from the author, who can also be contacted for other licensing needs.

// Driver of the instruction bench: clocks tb_instr until it is done (at most 200,000,000 clocks) and prints its
// verdict. +NT=<n> on the command line sets the number of trials.
#include "Vtb_instr.h"
#include "verilated.h"
double sc_time_stamp() { return 0; }
int main(int argc, char** argv) {
	Verilated::commandArgs(argc, argv);
	Vtb_instr* t = new Vtb_instr;
	unsigned long n = 0;
	while (!t->done && n < 200000000UL) { t->clk = 0; t->eval(); t->clk = 1; t->eval(); n++; }
	printf("clocks %lu\n%s\n", n, t->done && t->errors == 0 ? "RESULT instructions PASS" : "RESULT instructions FAIL");
	return !(t->done && t->errors == 0);
}
