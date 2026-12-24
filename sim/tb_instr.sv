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

// Per-instruction bench: random full state through ss_load, one instruction, full comparison with a reference
// model written from docs/01 and docs/02. Bytes and cycles come from docs/tables/instructions.tsv (tab.hex).
// The first ND trials are the numeric examples printed in the Intel guide (INT-PG).
module tb_instr import rm8051_pkg::*; (input logic clk, output logic done, output int errors);

	localparam int ND = 11;
	int NT;
	logic cen = 0, rst = 1, prog_we = 0, ss_load = 0, ss_ram_en = 1, ss_ram_we = 0;
	logic [7:0] pi0 = 0, pi1 = 0, pi2 = 0, pi3 = 0, po0, po1, po2, po3, x_dout, x_din = 0, prog_din = 0, ss_ram_din = 0, ss_ram_dout;
	logic [15:0] x_addr;
	logic x_rd, x_wr;
	logic [11:0] prog_addr = 0;
	logic [6:0] ss_ram_addr = 0;
	st_t ss_din, q;
	logic [SSW-1:0] ss_dout;
	assign q = ss_dout;

	rm8051 dut (.clk, .cen, .rst, .p0_i(pi0), .p1_i(pi1), .p2_i(pi2), .p3_i(pi3), .p0_o(po0), .p1_o(po1), .p2_o(po2), .p3_o(po3),
		.x_addr, .x_dout, .x_din, .x_rd, .x_wr, .prog_addr, .prog_din, .prog_we,
		.ss_load, .ss_din, .ss_dout, .ss_ram_en, .ss_ram_we, .ss_ram_addr, .ss_ram_din, .ss_ram_dout);

	logic [7:0] mrom [0:4095];
	logic [7:0] mram [0:127];
	logic [7:0] tab  [0:255];        // {bytes, cycles}
	int hits [0:255];

	// ------------------------------------------------ reference model
	st_t e;
	logic [15:0] exa;
	logic [7:0] exd;
	int exn;

	function automatic logic [7:0] pin(input int n);
		case (n)
		0: return pi0 & e.p0;
		1: return pi1 & e.p1;
		2: return pi2 & e.p2;
		default: return pi3 & e.p3;
		endcase
	endfunction

	function automatic logic [7:0] rdsfr(input logic [7:0] ad, input logic latch);
		logic odd;
		odd = 0;
		for (int i = 0; i < 8; i++) if (e.a[i]) odd = !odd;
		case (ad)
		128: return latch ? e.p0 : pin(0);
		144: return latch ? e.p1 : pin(1);
		160: return latch ? e.p2 : pin(2);
		176: return latch ? e.p3 : pin(3);
		129: return e.sp;
		130: return e.dptr[7:0];
		131: return e.dptr[15:8];
		135: return {e.smod, 3'b111, e.gf1, e.gf0, e.pd, e.idl};
		136: return e.tcon;
		137: return e.tmod;
		138: return e.tl0;
		139: return e.tl1;
		140: return e.th0;
		141: return e.th1;
		152: return e.scon;
		153: return e.sbuf;
		168: return {e.ea, 2'b11, e.ie};
		184: return {3'b111, e.ip};
		208: return {e.cy, e.ac, e.f0, e.rs, e.ov, e.f1, odd};
		224: return e.a;
		240: return e.b;
		default: return 8'hff;
		endcase
	endfunction

	function automatic logic [7:0] rddir(input logic [7:0] ad, input logic latch);
		return (ad < 128) ? mram[ad[6:0]] : rdsfr(ad, latch);
	endfunction

	function automatic void wrdir(input logic [7:0] ad, input logic [7:0] v);
		if (ad < 128) mram[ad[6:0]] = v;
		else case (ad)
		128: e.p0 = v;
		144: e.p1 = v;
		160: e.p2 = v;
		176: e.p3 = v;
		129: e.sp = v;
		130: e.dptr[7:0] = v;
		131: e.dptr[15:8] = v;
		136: e.tcon = v;
		137: e.tmod = v;
		138: e.tl0 = v;
		139: e.tl1 = v;
		140: e.th0 = v;
		141: e.th1 = v;
		168: begin e.ea = v[7]; e.ie = v[4:0]; end
		184: e.ip = v[4:0];
		208: {e.cy, e.ac, e.f0, e.rs, e.ov, e.f1} = v[7:1];
		224: e.a = v;
		240: e.b = v;
		default: ;
		endcase
	endfunction

	function automatic void wrram(input logic [7:0] ad, input logic [7:0] v);
		if (ad < 128) mram[ad[6:0]] = v;
	endfunction

	function automatic void timers();
		int v;
		bit run, t3;
		t3 = e.tmod[1:0] == 3;
		e.of0 = 0; e.of1 = 0; e.of1s = 0;
		// timer 1
		run = (t3 || e.tcon[6]) && (!e.tmod[7] || e.i1_l) && (!e.tmod[6] || e.ed1);
		if (run) case (e.tmod[5:4])
			0: begin v = int'(e.th1) * 32 + int'(e.tl1) % 32 + 1; if (v == 8192) begin v = 0; e.of1s = 1; end
			         e.th1 = 8'(v / 32); e.tl1 = (e.tl1 & 8'he0) | 8'(v % 32); end
			1: begin v = int'(e.th1) * 256 + int'(e.tl1) + 1; if (v == 65536) begin v = 0; e.of1s = 1; end
			         e.th1 = 8'(v / 256); e.tl1 = 8'(v % 256); end
			2: if (e.tl1 == 255) begin e.tl1 = e.th1; e.of1s = 1; end else e.tl1 = e.tl1 + 1;
			default: ;
		endcase
		if (!t3) e.of1 = e.of1s;
		// timer 0
		run = e.tcon[4] && (!e.tmod[3] || e.i0_l) && (!e.tmod[2] || e.ed0);
		if (run) case (e.tmod[1:0])
			0: begin v = int'(e.th0) * 32 + int'(e.tl0) % 32 + 1; if (v == 8192) begin v = 0; e.of0 = 1; end
			         e.th0 = 8'(v / 32); e.tl0 = (e.tl0 & 8'he0) | 8'(v % 32); end
			1: begin v = int'(e.th0) * 256 + int'(e.tl0) + 1; if (v == 65536) begin v = 0; e.of0 = 1; end
			         e.th0 = 8'(v / 256); e.tl0 = 8'(v % 256); end
			2: if (e.tl0 == 255) begin e.tl0 = e.th0; e.of0 = 1; end else e.tl0 = e.tl0 + 1;
			3: begin if (e.tl0 == 255) e.of0 = 1; e.tl0 = e.tl0 + 1; end
		endcase
		if (t3 && e.tcon[6]) begin if (e.th0 == 255) e.of1 = 1; e.th0 = e.th0 + 1; end
	endfunction

	function automatic void s5p2();
		logic [7:0] p;
		p = pin(3);
		if (e.tcon[0]) begin if (e.i0_l && !p[2]) e.tcon[1] = 1; end else e.tcon[1] = !p[2];
		if (e.tcon[2]) begin if (e.i1_l && !p[3]) e.tcon[3] = 1; end else e.tcon[3] = !p[3];
		if (e.of0) e.tcon[5] = 1;
		if (e.of1) e.tcon[7] = 1;
		e.ed0 = e.t0_l && !p[4];
		e.ed1 = e.t1_l && !p[5];
		{e.t1_l, e.t0_l, e.i1_l, e.i0_l} = p[5:2];
	endfunction

	function automatic void addsub(input logic [7:0] v, input int c, input bit minus, output logic [7:0] r, output bit cy, output bit ac, output bit ov);
		int f, h, g;
		if (!minus) begin f = int'(e.a) + int'(v) + c; h = int'(e.a[3:0]) + int'(v[3:0]) + c; g = int'($signed(e.a)) + int'($signed(v)) + c; end
		else        begin f = int'(e.a) - int'(v) - c; h = int'(e.a[3:0]) - int'(v[3:0]) - c; g = int'($signed(e.a)) - int'($signed(v)) - c; end
		r = 8'(f); cy = f > 255 || f < 0; ac = h > 15 || h < 0; ov = g > 127 || g < -128;
	endfunction

	function automatic void predict(input st_t i);
		logic [7:0] op, b2, b3, rn, ri, src, v, na, wv, wa8, bv;
		logic [3:0] col;
		logic [2:0] bn;
		logic [15:0] npc, tgt;
		int row, cyc, best, lv, t;
		bit wA, wD, wR, bitw, taken, cy, ac, ov, wC, wAO, go, blk, tb;
		e = i; exn = 0; exa = 0; exd = 0;
		op = mrom[i.pc[11:0]]; b2 = mrom[12'(i.pc + 1)]; b3 = mrom[12'(i.pc + 2)];
		row = int'(op[7:4]); col = op[3:0];
		cyc = int'(tab[op][3:0]);
		npc = i.pc + 16'(tab[op][7:4]);
		{wA, wD, wR, bitw, wC, wAO, go, blk, tb} = '0; na = 0; wv = 0; wa8 = 0; cy = 0; ac = 0; ov = 0; best = -1; lv = 0; bn = 0;
		rn = {3'b0, i.rs, op[2:0]}; ri = 0; src = 0; v = 0;
		for (int c = 0; c < cyc; c++) begin
			timers();
			if (c == 0) begin
				ri = mram[{2'b0, i.rs, 2'b0, op[0]}];
				// source operand of the regular columns
				if (col == 4) src = b2;
				else if (col == 5) src = rddir(b2, row <= 1 || row == 13);
				else if (col == 6 || col == 7) src = mram[ri[6:0]];
				else if (col >= 8) src = mram[rn[6:0]];
				tgt = npc + 16'($signed((tab[op][7:4] == 3) ? b3 : b2));
				taken = 0;
				// bit operand
				bv = b2[7] ? {b2[7:3], 3'b0} : 8'h20 + 8'(b2[6:3]); bn = b2[2:0];
				if (op == 8'h00 || op == 8'ha5) ;
				else if (col == 1) begin
					if (op[4]) begin wrram(e.sp + 1, npc[7:0]); wrram(e.sp + 2, npc[15:8]); e.sp = e.sp + 2; end
					npc = {npc[15:11], op[7:5], b2};
				end
				else if (op == 8'h02) npc = {b2, b3};
				else if (op == 8'h12) begin wrram(e.sp + 1, npc[7:0]); wrram(e.sp + 2, npc[15:8]); e.sp = e.sp + 2; npc = {b2, b3}; end
				else if (op == 8'h22 || op == 8'h32) begin npc = {mram[e.sp[6:0]], mram[7'(e.sp - 1)]}; e.sp = e.sp - 2; end
				else if (op == 8'h73) npc = i.dptr + 16'(i.a);
				else if (op == 8'h80) taken = 1;
				else if (op == 8'h40) taken = i.cy;
				else if (op == 8'h50) taken = !i.cy;
				else if (op == 8'h60) taken = i.a == 0;
				else if (op == 8'h70) taken = i.a != 0;
				else if (op == 8'h90) e.dptr = {b2, b3};
				else if (op == 8'ha3) e.dptr = i.dptr + 1;
				else if (op == 8'h83 || op == 8'h93) begin
					logic [15:0] ca;
					ca = (op[4] ? i.dptr : npc) + 16'(i.a);
					wA = 1; na = (ca < 4096) ? mrom[ca[11:0]] : 8'hff;
				end
				else if (row >= 14 && (col == 0 || col == 2 || col == 3)) begin
					exn = 6; exa = (col == 0) ? i.dptr : {i.p2, ri}; exd = i.a; e.p0 = 8'hff;
					if (row == 14) begin wA = 1; na = x_din; end
				end
				else if (op == 8'hc0) begin e.sp = e.sp + 1; wR = 1; wa8 = e.sp; wv = rddir(b2, 0); end
				else if (op == 8'hd0) begin wv = mram[e.sp[6:0]]; e.sp = e.sp - 1; wD = 1; wa8 = b2; end
				else if (op inside {8'h10, 8'h20, 8'h30, 8'h72, 8'h82, 8'h92, 8'ha0, 8'ha2, 8'hb0, 8'hb2, 8'hc2, 8'hd2}) begin
					v = rddir(bv, op inside {8'h10, 8'h92, 8'hb2, 8'hc2, 8'hd2}); tb = v[bn];
					case (op)
					8'h10: begin taken = tb; if (tb) begin wD = 1; v[bn] = 0; end end
					8'h20: taken = tb;
					8'h30: taken = !tb;
					8'h72: begin wC = 1; cy = i.cy || tb; end
					8'h82: begin wC = 1; cy = i.cy && tb; end
					8'ha0: begin wC = 1; cy = i.cy || !tb; end
					8'hb0: begin wC = 1; cy = i.cy && !tb; end
					8'ha2: begin wC = 1; cy = tb; end
					8'h92: begin wD = 1; v[bn] = i.cy; end
					8'hb2: begin wD = 1; v[bn] = !tb; end
					8'hc2: begin wD = 1; v[bn] = 0; end
					default: begin wD = 1; v[bn] = 1; end
					endcase
					wa8 = bv; wv = v; bitw = wD;
				end
				else if (op == 8'hb3) begin wC = 1; cy = !i.cy; end
				else if (op == 8'hc3) begin wC = 1; cy = 0; end
				else if (op == 8'hd3) begin wC = 1; cy = 1; end
				else if (op == 8'h03) begin wA = 1; na = {i.a[0], i.a[7:1]}; end
				else if (op == 8'h13) begin wA = 1; na = {i.cy, i.a[7:1]}; wC = 1; cy = i.a[0]; end
				else if (op == 8'h23) begin wA = 1; na = {i.a[6:0], i.a[7]}; end
				else if (op == 8'h33) begin wA = 1; na = {i.a[6:0], i.cy}; wC = 1; cy = i.a[7]; end
				else if (col == 2 || col == 3) begin        // 42 43 52 53 62 63
					v = rddir(b2, 1); wv = (col == 2) ? i.a : b3; wD = 1; wa8 = b2;
					wv = (row == 4) ? v | wv : (row == 5) ? v & wv : v ^ wv;
				end
				else if (op == 8'h04) begin wA = 1; na = i.a + 1; end
				else if (op == 8'h14) begin wA = 1; na = i.a - 1; end
				else if (op == 8'hc4) begin wA = 1; na = {i.a[3:0], i.a[7:4]}; end
				else if (op == 8'he4) begin wA = 1; na = 0; end
				else if (op == 8'hf4) begin wA = 1; na = 8'hff ^ i.a; end
				else if (op == 8'hd4) begin
					t = int'(i.a); cy = i.cy;
					if (t % 16 > 9 || i.ac) t = t + 6;
					if (t > 255) begin cy = 1; t = t - 256; end
					if (t / 16 > 9 || cy) t = t + 96;
					if (t > 255) begin cy = 1; t = t - 256; end
					wA = 1; na = 8'(t); wC = 1;
				end
				else if (op == 8'ha4) begin
					t = int'(i.a) * int'(i.b);
					wA = 1; na = 8'(t % 256); e.b = 8'(t / 256); e.ov = t > 255; wC = 1; cy = 0;
				end
				else if (op == 8'h84) begin
					wA = 1; wC = 1; cy = 0; e.ov = i.b == 0;
					if (i.b == 0) begin na = 8'hff; e.b = i.a; end          // undefined for Intel: as implemented
					else begin na = i.a / i.b; e.b = i.a % i.b; end
				end
				else begin
					// columns 4..F; destination in the same column
					if (col == 5) begin wa8 = b2; end
					else if (col == 6 || col == 7) wa8 = ri;
					else wa8 = rn;
					case (row)
					0: begin wv = src + 1; if (col == 5) wD = 1; else wR = 1; end
					1: begin wv = src - 1; if (col == 5) wD = 1; else wR = 1; end
					2: begin addsub(src, 0, 0, na, cy, ac, ov); wA = 1; wC = 1; wAO = 1; end
					3: begin addsub(src, int'(i.cy), 0, na, cy, ac, ov); wA = 1; wC = 1; wAO = 1; end
					4: begin wA = 1; na = i.a | src; end
					5: begin wA = 1; na = i.a & src; end
					6: begin wA = 1; na = i.a ^ src; end
					7: if (col == 4) begin wA = 1; na = b2; end
					   else if (col == 5) begin wD = 1; wv = b3; end
					   else begin wR = 1; wv = b2; end
					8: begin wD = 1; wv = src; wa8 = (col == 5) ? b3 : b2; end
					9: begin addsub(src, int'(i.cy), 1, na, cy, ac, ov); wA = 1; wC = 1; wAO = 1; end
					10: begin wR = 1; wv = rddir(b2, 0); end
					11: begin
						wC = 1;
						if (col <= 5) begin cy = i.a < src; taken = i.a != src; end
						else begin cy = src < b2; taken = src != b2; end
					end
					12: begin wA = 1; na = src; wv = i.a; if (col == 5) wD = 1; else wR = 1; end
					13: if (col == 6 || col == 7) begin wA = 1; na = {i.a[7:4], src[3:0]}; wR = 1; wv = {src[7:4], i.a[3:0]}; end
					    else begin wv = src - 1; taken = wv != 0; if (col == 5) wD = 1; else wR = 1; end
					14: begin wA = 1; na = src; end
					15: begin wv = i.a; if (col == 5) wD = 1; else wR = 1; end
					default: ;
					endcase
				end
				if (taken) npc = tgt;
			end
			if (c == cyc - 1) begin
				for (int l = 1; l >= 0; l--) for (int n = 0; n < 5; n++)
					if (best < 0 && e.pend[n] && i.ie[n] && i.ea && int'(i.ip[n]) == l) begin best = n; lv = l; end
				go = best >= 0 && !e.isv_h && (lv == 1 || !e.isv_l);
			end
			s5p2();
			e.pend = {e.scon[0] || e.scon[1], e.tcon[7], e.tcon[3], e.tcon[5], e.tcon[1]};
		end
		blk = op == 8'h32 || (wD && (wa8 == 8'ha8 || wa8 == 8'hb8));
		e.irqs = go && !blk;
		e.iq_go = go; if (best >= 0) begin e.iq_n = 3'(best); e.iq_lv = lv == 1; end
		if (op == 8'h32) begin if (e.isv_h) e.isv_h = 0; else e.isv_l = 0; end
		if (wA) e.a = na;
		if (wC) e.cy = cy;
		if (wAO) begin e.ac = ac; e.ov = ov; end
		if (wR) wrram(wa8, wv);
		if (wD) begin
			if (bitw && wa8 == 8'h88) begin v = e.tcon; v[bn] = wv[bn]; wv = v; end
			wrdir(wa8, wv);
		end
		e.pc = npc;
	endfunction

	// ------------------------------------------------ stimulus
	int fs = 0, k = 0, trial = 0, need = 0, given = 0, nx = 0;
	logic [7:0] opc, o2, o3;
	st_t st;
	bit rnd_cen;

	function automatic logic [7:0] okdir();       // no serial port, no PCON: covered by the program bench
		logic [7:0] a;
		do a = ($urandom % 2 == 0) ? 8'($urandom) : 8'h80 + 8'($urandom % 128);
		while (a == 8'h87 || a == 8'h98 || a == 8'h99);
		return a;
	endfunction
	function automatic logic [7:0] okbit();
		logic [7:0] a;
		do a = 8'($urandom); while (a[7:3] == 5'b10011);
		return a;
	endfunction

	function automatic void ck(input string n, input logic [15:0] got, input logic [15:0] want);
		if (got !== want) begin
			errors = errors + 1;
			if (errors <= 25) $display("ERR trial %0d op %02x %02x %02x: %s = %04x, expected %04x", trial, opc, o2, o3, n, got, want);
		end
	endfunction

	function automatic void setup();
		logic [SSW-1:0] w;
		w = '0;
		for (int i = 0; i <= SSW / 32; i++) w = (w << 32) | SSW'($urandom);
		st = w;
		st.ph = 0; st.mc = 0; st.hold = 0; st.irqs = 0; st.pd = 0; st.idl = 0;
		st.tx_n = 0; st.rx_n = 0; st.ti_p = 0; st.ri_p = 0; st.tx_roll = 0; st.scon[4] = 0;
		st.pc = 16'($urandom % 4080); st.sp = ($urandom % 8 == 0) ? 8'($urandom) : 8'($urandom % 120 + 2);
		if ($urandom % 4 == 0) st.a = 8'($urandom % 3);
		if ($urandom % 4 == 0) begin st.th0 = 8'hff; st.tl0 = 8'hfe + 8'($urandom % 2); end
		if ($urandom % 4 == 0) begin st.th1 = 8'hff; st.tl1 = 8'hfe + 8'($urandom % 2); end
		if ($urandom % 2 == 0) st.dptr = 16'($urandom % 4096);
		opc = 8'(trial); o2 = okdir(); o3 = 8'($urandom);
		if (opc[3:0] == 4'h0 || opc[3:0] == 4'h2) o2 = okbit();
		if (opc == 8'hc0 || opc == 8'hd0 || opc[3:0] == 4'h2) while (o2 == 8'h87 || o2[7:3] == 5'b10011) o2 = okdir();
		if (opc == 8'h85) o3 = okdir();
		{pi0, pi1, pi2, pi3} <= $urandom;
		x_din <= 8'($urandom);
		if (trial < ND) begin
			st.rs = 0; st.ea = 0;
			case (trial)
			0: begin opc = 8'h38; st.a = 8'hc3; st.cy = 1; end                 // ADDC A,R0        INT-PG 31
			1: begin opc = 8'h9a; st.a = 8'hc9; st.cy = 1; end                 // SUBB A,R2        INT-PG 71
			2: begin opc = 8'hd4; st.a = 8'hbe; st.cy = 0; st.ac = 0; end      // DA after 56+67+1 INT-PG 41
			3: begin opc = 8'hd4; st.a = 8'hc9; st.cy = 0; st.ac = 0; end      // DA after 30+99   INT-PG 41
			4: begin opc = 8'ha4; st.a = 8'h50; st.b = 8'ha0; end              // MUL              INT-PG 61
			5: begin opc = 8'h84; st.a = 8'hfb; st.b = 8'h12; end              // DIV              INT-PG 43
			6: begin opc = 8'hd0; o2 = 8'h81; st.sp = 8'h32; end               // POP SP           INT-PG 65
			7: begin opc = 8'hc6; st.a = 8'h3f; end                            // XCH A,@R0        INT-PG 73
			8: begin opc = 8'hbf; o2 = 8'h60; end                              // CJNE R7,#60H     INT-PG 36
			9: begin opc = 8'h10; o2 = 8'he2; st.a = 8'h56; end                // JBC ACC.2        INT-PG 47
			10: begin opc = 8'h22; st.sp = 8'h0b; end                          // RET              INT-PG 66
			default: ;
			endcase
		end
	endfunction

	// RAM cell needed by each printed example
	function automatic void example_ram(output logic [6:0] a0, output logic [7:0] v0, output logic [6:0] a1, output logic [7:0] v1);
		a0 = 7'h7f; v0 = mram[7'h7f]; a1 = 7'h7f; v1 = v0;
		case (trial)
		0: begin a0 = 0; v0 = 8'haa; end
		1: begin a0 = 2; v0 = 8'h54; end
		6: begin a0 = 7'h32; v0 = 8'h20; end
		7: begin a0 = 0; v0 = 8'h20; a1 = 7'h20; v1 = 8'h75; end
		8: begin a0 = 7; v0 = 8'h56; end
		10: begin a0 = 7'h0a; v0 = 8'h23; a1 = 7'h0b; v1 = 8'h01; end
		default: ;
		endcase
	endfunction

	function automatic void example_check();
		case (trial)
		0: begin ck("Intel A", {8'd0, q.a}, 16'h6e); ck("Intel C AC OV", {13'd0, q.cy, q.ac, q.ov}, 16'b101); end
		1: begin ck("Intel A", {8'd0, q.a}, 16'h74); ck("Intel C AC OV", {13'd0, q.cy, q.ac, q.ov}, 16'b001); end
		2: begin ck("Intel A", {8'd0, q.a}, 16'h24); ck("Intel C", {15'd0, q.cy}, 1); end
		3: begin ck("Intel A", {8'd0, q.a}, 16'h29); ck("Intel C", {15'd0, q.cy}, 1); end
		4: begin ck("Intel BA", {q.b, q.a}, 16'h3200); ck("Intel C OV", {14'd0, q.cy, q.ov}, 16'b01); end
		5: begin ck("Intel BA", {q.b, q.a}, 16'h110d); ck("Intel C OV", {14'd0, q.cy, q.ov}, 16'b00); end
		6: ck("Intel SP", {8'd0, q.sp}, 16'h20);
		7: begin ck("Intel A", {8'd0, q.a}, 16'h75); ck("Intel RAM20", {8'd0, dut.ram[7'h20]}, 16'h3f); end
		8: begin ck("Intel C", {15'd0, q.cy}, 1); ck("Intel jump", q.pc, st.pc + 16'd3 + 16'($signed(o3))); end
		9: begin ck("Intel A", {8'd0, q.a}, 16'h52); ck("Intel jump", q.pc, st.pc + 16'd3 + 16'($signed(o3))); end
		10: begin ck("Intel PC", q.pc, 16'h0123); ck("Intel SP", {8'd0, q.sp}, 16'h09); end
		default: ;
		endcase
	endfunction

	logic [6:0] ra0, ra1;
	logic [7:0] rv0, rv1;

	initial begin
		$readmemh("tab.hex", tab);
		if (!$value$plusargs("NT=%d", NT)) NT = 51200;
		errors = 0; done = 0;
		for (int i = 0; i < 256; i++) hits[i] = 0;
	end

	always @(posedge clk) begin
		prog_we <= 0; ss_ram_we <= 0; ss_load <= 0;
		case (fs)
		0: begin                                   // random ROM and RAM
			rst <= 1; prog_we <= 1; prog_addr <= 12'(k); prog_din <= 8'($urandom);
			ss_ram_we <= 1; ss_ram_en <= 1; ss_ram_addr <= 7'(k); ss_ram_din <= 8'($urandom);
			k <= k + 1;
			if (k == 4096) begin fs <= 1; k <= 0; prog_we <= 0; ss_ram_we <= 0; end
		end
		1: begin rst <= 0; k <= k + 1; if (k == 3) begin fs <= 2; k <= 0; end end
		2: begin
			if (trial == 0) begin for (int i = 0; i < 4096; i++) mrom[i] = dut.rom[i]; for (int i = 0; i < 128; i++) mram[i] = dut.ram[i]; end
			setup(); fs <= 3; k <= 0;
			example_ram(ra0, rv0, ra1, rv1);
		end
		3: begin                                   // instruction bytes, example RAM
			prog_we <= 1; prog_addr <= 12'(st.pc + 16'(k)); prog_din <= (k == 0) ? opc : (k == 1) ? o2 : o3;
			mrom[12'(st.pc + 16'(k))] = (k == 0) ? opc : (k == 1) ? o2 : o3;
			if (trial < ND && k < 2) begin
				ss_ram_en <= 1; ss_ram_we <= 1; ss_ram_addr <= (k == 0) ? ra0 : ra1; ss_ram_din <= (k == 0) ? rv0 : rv1;
				mram[(k == 0) ? ra0 : ra1] = (k == 0) ? rv0 : rv1;
			end
			k <= k + 1; if (k == 2) begin fs <= 4; k <= 0; end
		end
		4: begin
			ss_ram_en <= 0; st.pa = st.pc; ss_din <= st; ss_load <= 1; fs <= 5; k <= 0;
			predict(st); need <= 12 * int'(tab[opc][3:0]); given <= 0; nx <= 0; rnd_cen = $urandom % 2 == 0;
		end
		5: begin k <= k + 1; if (k == 2) fs <= 6; end    // 2 quiet clocks
		6: begin
			if (given < need && (!rnd_cen || $urandom % 3 == 0)) begin cen <= 1; given <= given + 1; end else cen <= 0;
			if (cen && (x_rd || x_wr)) begin
				nx <= nx + 1; ck("x_addr", x_addr, exa); if (x_wr) ck("x_dout", {8'd0, x_dout}, {8'd0, exd});
			end
			if (given == need && !cen) fs <= 7;
		end
		7: begin
			ck("PC", q.pc, e.pc); ck("PA", q.pa, e.pc); ck("phase", {10'd0, q.mc, q.ph}, 0);
			ck("A", {8'd0, q.a}, {8'd0, e.a}); ck("B", {8'd0, q.b}, {8'd0, e.b}); ck("SP", {8'd0, q.sp}, {8'd0, e.sp});
			ck("DPTR", q.dptr, e.dptr); ck("PSW", {9'd0, q.cy, q.ac, q.f0, q.rs, q.ov, q.f1}, {9'd0, e.cy, e.ac, e.f0, e.rs, e.ov, e.f1});
			ck("P0P1", {q.p0, q.p1}, {e.p0, e.p1}); ck("P2P3", {q.p2, q.p3}, {e.p2, e.p3});
			ck("TMOD TCON", {q.tmod, q.tcon}, {e.tmod, e.tcon}); ck("T0", {q.th0, q.tl0}, {e.th0, e.tl0}); ck("T1", {q.th1, q.tl1}, {e.th1, e.tl1});
			ck("IE IP", {q.ea, q.ie, q.ip, 5'd0}, {e.ea, e.ie, e.ip, 5'd0}); ck("pend", {11'd0, q.pend}, {11'd0, e.pend});
			ck("irq", {13'd0, q.irqs, q.isv_h, q.isv_l}, {13'd0, e.irqs, e.isv_h, e.isv_l});
			if (e.irqs) ck("vector", {12'd0, q.iq_n, q.iq_lv}, {12'd0, e.iq_n, e.iq_lv});
			ck("samples", {10'd0, q.i0_l, q.i1_l, q.t0_l, q.t1_l, q.ed0, q.ed1}, {10'd0, e.i0_l, e.i1_l, e.t0_l, e.t1_l, e.ed0, e.ed1});
			ck("strobe MOVX", 16'(nx), 16'(exn));
			for (int i = 0; i < 128; i++) if (dut.ram[i] !== mram[i]) begin ck($sformatf("RAM[%02x]", i), {8'd0, dut.ram[i]}, {8'd0, mram[i]}); mram[i] = dut.ram[i]; end
			example_check();
			hits[opc] = hits[opc] + 1;
			trial <= trial + 1;
			if (trial + 1 == NT) begin
				int mn; mn = hits[0]; for (int i = 1; i < 256; i++) if (hits[i] < mn) mn = hits[i];
				$display("instructions tried %0d, minimum per opcode %0d, errors %0d", NT, mn, errors);
				done <= 1; fs <= 8;
			end
			else fs <= 2;
		end
		default: ;
		endcase
	end
endmodule
