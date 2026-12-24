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

// Wrapper for the program bench: rm8051 plus the fields the C++ side looks at.
module sys_top import rm8051_pkg::*; (
	input  logic clk, cen, rst, input logic [7:0] p0_i, p1_i, p2_i, p3_i, output logic [7:0] p0_o, p1_o, p2_o, p3_o,
	input  logic [11:0] prog_addr, input logic [7:0] prog_din, input logic prog_we,
	input  logic ss_load, input logic [SSW-1:0] ss_din, output logic [SSW-1:0] ss_dout,
	input  logic ss_ram_en, ss_ram_we, input logic [6:0] ss_ram_addr, input logic [7:0] ss_ram_din, output logic [7:0] ss_ram_dout,
	output logic [15:0] o_pc, output logic [7:0] o_a, o_ir, o_scon, o_sbuf, o_pcon, o_sp, output logic [3:0] o_ph, output logic [1:0] o_mc,
	output logic o_cy, o_irqs, o_hold
);
	st_t q;
	assign q = ss_dout;
	assign {o_pc, o_a, o_ir, o_scon, o_sbuf, o_ph, o_mc, o_cy, o_irqs, o_hold} = {q.pc, q.a, q.ir, q.scon, q.sbuf, q.ph, q.mc, q.cy, q.irqs, q.hold};
	assign o_sp = q.sp;
	assign o_pcon = {q.smod, 3'd0, q.gf1, q.gf0, q.pd, q.idl};
	wire unused = &{1'b0, q, xa, xd, xr, xw};
	wire [15:0] xa; wire [7:0] xd; wire xr, xw;
	rm8051 u (.clk, .cen, .rst, .p0_i, .p1_i, .p2_i, .p3_i, .p0_o, .p1_o, .p2_o, .p3_o, .x_addr(xa), .x_dout(xd), .x_din(8'h00), .x_rd(xr), .x_wr(xw),
		.prog_addr, .prog_din, .prog_we, .ss_load, .ss_din, .ss_dout, .ss_ram_en, .ss_ram_we, .ss_ram_addr, .ss_ram_din, .ss_ram_dout);
endmodule
