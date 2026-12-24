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

// Measurement shell of rm8051: it is not the chip, it is there to weigh it. Every input comes from a register of the shell
// and every output goes into a register of the shell, so every path is timed. Only the "u_cpu" row is read.
module rm8051_shell import rm8051_pkg::*; #(parameter integer NI = 81 + SSW, parameter integer NO = 66 + SSW) (
	input  logic clk, input logic [NI-1:0] i_p, output logic [NO-1:0] o_p
);
	logic [NI-1:0] i;
	logic [NO-1:0] o;
	always_ff @(posedge clk) begin i <= i_p; o_p <= o; end
	wire         cen, rst, prog_we, ss_load, ss_ram_en, ss_ram_we;
	wire [7:0]   p0_i, p1_i, p2_i, p3_i, x_din, prog_din, ss_ram_din;
	wire [11:0]  prog_addr;
	wire [6:0]   ss_ram_addr;
	wire [SSW-1:0] ss_din;
	assign {cen, rst, p0_i, p1_i, p2_i, p3_i, x_din, prog_addr, prog_din, prog_we, ss_load, ss_ram_en, ss_ram_we, ss_ram_addr, ss_ram_din, ss_din} = i;
	rm8051 u_cpu (.clk, .cen, .rst, .p0_i, .p1_i, .p2_i, .p3_i, .p0_o(o[7:0]), .p1_o(o[15:8]), .p2_o(o[23:16]), .p3_o(o[31:24]),
		.x_addr(o[47:32]), .x_dout(o[55:48]), .x_din, .x_rd(o[56]), .x_wr(o[57]), .prog_addr, .prog_din, .prog_we,
		.ss_load, .ss_din, .ss_dout(o[66 +: SSW]), .ss_ram_en, .ss_ram_we, .ss_ram_addr, .ss_ram_din, .ss_ram_dout(o[65:58]));
endmodule
