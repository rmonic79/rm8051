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

// Program bench: serial port, interrupts, Idle, Power Down, savestate in mid-run. Expected values from docs/02.
#include "Vsys_top.h"
#include "verilated.h"
#include <cstring>
#include <vector>
#include <cstdlib>
double sc_time_stamp() { return 0; }
typedef std::vector<int> P;
static int errs = 0;
static void ck(const char* n, long got, long lo, long hi) {
	bool ok = got >= lo && got <= hi;
	if (!ok) errs++;
	printf("%s %s: %ld (expected %ld..%ld)\n", ok ? "ok  " : "ERR ", n, got, lo, hi);
}
struct M {
	Vsys_top* t = new Vsys_top;
	long n = 0;                                    // cen given
	void clk() { t->clk = 0; t->eval(); t->clk = 1; t->eval(); }
	void cen() { t->cen = 1; clk(); t->cen = 0; t->eval(); n++; }
	void load(const P& p, int at = 0) { for (size_t i = 0; i < p.size(); i++) { t->prog_we = 1; t->prog_addr = at + i; t->prog_din = p[i]; clk(); } t->prog_we = 0; clk(); }
	void reset() {
		t->rst = 1; t->cen = 0; t->ss_load = 0; t->ss_ram_en = 1; t->p0_i = t->p1_i = t->p2_i = t->p3_i = 0xff;
		for (int i = 0; i < 128; i++) { t->ss_ram_we = 1; t->ss_ram_addr = i; t->ss_ram_din = 0; clk(); }
		t->ss_ram_we = 0; t->ss_ram_en = 0; clk(); clk(); t->rst = 0; clk(); n = 0;
	}
	int ram(int a) { t->ss_ram_en = 1; t->ss_ram_addr = a; t->eval(); int v = t->ss_ram_dout; t->ss_ram_en = 0; t->eval(); return v; }
	void wipe() { for (int i = 0; i < 4096; i++) { t->prog_we = 1; t->prog_addr = i; t->prog_din = 0; clk(); } t->prog_we = 0; clk(); }
	bool fetch(int pc) { return t->o_mc == 0 && t->o_ph == 0 && t->o_pc == pc && !t->o_irqs; }
};

static void serial(M& m, int scon, int smod, const char* nm, long bit, long tol) {
	m.wipe();
	m.load({0x75,0x89,0x20, 0x75,0x8D,0xFD, 0x75,0x8B,0xFD, 0x75,0x87,smod, 0x75,0x98,scon, 0xD2,0x8E, 0x75,0x99,0xA5,
	        0x30,0x98,0xFD, 0xE5,0x99, 0xA2,0x9A, 0x80,0xFE});           // JNB RI,$ / MOV A,SBUF / MOV C,RB8 / SJMP $
	m.reset();
	long fall = -1, rise = -1, ti = -1, wr = -1; int prev = 1, tx = 1;
	for (long i = 0; i < 40000; i++) {
		m.t->p3_i = 0xfe | tx; m.cen(); tx = (m.t->p3_o >> 1) & 1;         // loopback TXD -> RXD
		if (prev && !tx && fall < 0) fall = m.n;
		if (!prev && tx && rise < 0) rise = m.n;
		if ((m.t->o_scon & 2) && ti < 0) ti = m.n;
		if (m.t->o_ir == 0x30 && wr < 0) wr = m.n;
		prev = tx;
	}
	int m1 = (scon >> 6) == 1;
	printf("-- %s\n", nm);
	ck("start bit, in periods", rise - fall, bit - tol, bit + tol);       // A5: D0 = 1
	ck("start to TI, in periods", ti - fall, bit * (m1 ? 9 : 10) - tol, bit * (m1 ? 9 : 10) + 12 + tol);
	ck("byte received", m.t->o_a, 0xA5, 0xA5);
	ck("RB8", m.t->o_cy, m1 ? 1 : (scon >> 3) & 1, m1 ? 1 : (scon >> 3) & 1);
}

int main(int argc, char** argv) {
	Verilated::commandArgs(argc, argv);
	M m;
	serial(m, 0x50, 0x00, "mode 1, timer 1 = FD, SMOD 0", 3 * 12 * 32, 0);
	serial(m, 0x50, 0x80, "mode 1, SMOD 1", 3 * 12 * 16, 0);
	serial(m, 0x90, 0x00, "mode 2, TB8 0, SMOD 0", 64, 12);
	serial(m, 0x98, 0x80, "mode 2, TB8 1, SMOD 1", 32, 12);
	serial(m, 0xD8, 0x00, "mode 3, TB8 1, SMOD 0", 3 * 12 * 32, 0);

	{   // mode 0 transmit
		m.wipe(); m.load({0x75,0x98,0x00, 0x75,0x99,0xA5, 0x30,0x99,0xFD, 0x80,0xFE}); m.reset();
		int prev = 1, v = 0, nb = 0; long wr = -1, ti = -1, low = 0;
		for (int i = 0; i < 600; i++) {
			m.cen(); int c = (m.t->p3_o >> 1) & 1;
			if (wr < 0 && m.fetch(6)) wr = m.n;                               // instruction after the SBUF write: S1P1
			if (!prev && c) { v |= (m.t->p3_o & 1) << nb; nb++; }
			if (!c) low++;
			if (ti < 0 && (m.t->o_scon & 2)) ti = m.n;
			prev = c;
		}
		printf("-- mode 0 transmit\n");
		ck("clock pulses", nb, 8, 8); ck("byte", v, 0xA5, 0xA5); ck("periods low", low, 48, 48);
		ck("periods from SBUF to TI (S1P1 of the 10th cycle)", ti - wr, 9 * 12, 9 * 12);
	}
	{   // mode 0 receive
		m.wipe(); m.load({0x75,0x98,0x10, 0x30,0x98,0xFD, 0xE5,0x99, 0x80,0xFE}); m.reset();
		int prev = 1, nb = 0, d = 0x3A; long wr = -1, ri = -1;
		for (int i = 0; i < 600; i++) {
			m.t->p3_i = 0xfe | ((nb ? d >> (nb - 1) : 1) & 1); m.cen(); int c = (m.t->p3_o >> 1) & 1;
			if (wr < 0 && m.fetch(3)) wr = m.n;
			if (prev && !c) nb++;
			if (ri < 0 && (m.t->o_scon & 1)) ri = m.n;
			prev = c;
		}
		printf("-- mode 0 receive\n");
		ck("byte", m.t->o_a, 0x3A, 0x3A); ck("periods from SCON to RI", ri - wr, 9 * 12, 9 * 12); ck("pulses", nb, 8, 8);
	}
	{   // INT0 on edge: latency and one service per edge, against 1- 2- and 4-cycle instructions
		m.wipe();
		m.load({0x02,0x01,0x00, 0x0F, 0x32});                                   // 0003: INC R7 / RETI
		m.load({0xD2,0x88, 0x75,0xA8,0x81, 0xA4, 0x0E, 0xA3, 0x80,0xFB}, 0x100); // SETB IT0, IE; loop: MUL, INC R6, INC DPTR, SJMP
		m.reset(); for (int i = 0; i < 400; i++) m.cen();
		long mn = 1e9, mx = 0; int bad = 0;
		srand(1);
		for (int k = 0; k < 200; k++) {
			m.t->p3_i = 0xff; for (int i = 0, z = 150 + rand() % 97; i < z; i++) m.cen();
			while (m.t->o_ph != 9) m.cen();                                       // the pin falls just before S5P2
			m.t->p3_i = 0xfb; long t0 = m.n; int w = 0;
			while (!m.fetch(3) && w++ < 300) m.cen();
			if (w >= 300) bad++;
			long l = m.n - t0; if (l < mn) mn = l; if (l > mx) mx = l;
		}
		for (int i = 0; i < 100; i++) m.cen();
		printf("-- edge-triggered external interrupt\n");
		ck("minimum response in periods (more than 3 cycles)", mn, 37, 41); ck("maximum response (fewer than 9 cycles)", mx, 42, 107);
		ck("services missed", bad, 0, 0); ck("services executed (R7)", m.ram(7), 200, 200);
	}
	{   // nested priorities: INT0 low priority, INT1 high; INT1 arrives in the INT0 routine, and vice versa
		m.wipe();
		m.load({0x02,0x01,0x00}); m.load({0x02,0x02,0x00}, 3); m.load({0x02,0x02,0x20}, 0x13);
		m.load({0x75,0x88,0x05, 0x75,0xB8,0x04, 0x75,0xA8,0x85, 0x80,0xFE}, 0x100);
		m.load({0x75,0x30,0x01, 0x00,0x00,0x00,0x00,0x00,0x00, 0x85,0x31,0x32, 0x75,0x30,0x00, 0x32}, 0x200); // low: 30=1 .. 32=31
		m.load({0x85,0x30,0x33, 0x05,0x31, 0x00,0x00,0x00,0x00, 0x32}, 0x220);                                 // high: 33=30, 31++
		m.reset(); for (int i = 0; i < 300; i++) m.cen();
		m.t->p3_i = 0xfb; for (int i = 0; i < 12 * 9; i++) m.cen(); m.t->p3_i = 0xf3; for (int i = 0; i < 600; i++) m.cen();
		printf("-- priorities\n");
		ck("high interrupts low", m.ram(0x33), 1, 1); ck("low resumes afterwards", m.ram(0x32), 1, 1);
		m.t->p3_i = 0xff; for (int i = 0; i < 60; i++) m.cen();
		m.t->p3_i = 0xf7; for (int i = 0; i < 12 * 6; i++) m.cen(); m.t->p3_i = 0xf3; for (int i = 0; i < 600; i++) m.cen();
		ck("low does not interrupt high", m.ram(0x33), 0, 0); ck("low serviced afterwards", m.ram(0x32), 2, 2);
	}
	{   // Idle: wakes on interrupt, resumes after the instruction; Power Down: only reset
		m.wipe();
		m.load({0x02,0x01,0x00, 0x0F, 0x32});
		m.load({0xD2,0x88, 0x75,0xA8,0x81, 0x43,0x87,0x01, 0x0D, 0x80,0xFA}, 0x100);   // loop: ORL PCON,#1 / INC R5 / SJMP
		m.reset();
		for (int k = 0; k < 20; k++) {
			m.t->p3_i = 0xff; for (int i = 0; i < 300; i++) m.cen();
			m.t->p3_i = 0xfb; for (int i = 0; i < 300; i++) m.cen();
		}
		printf("-- Idle and Power Down\n");
		ck("wake-ups (R7)", m.ram(7), 20, 20); ck("resumptions (R5)", m.ram(5), 20, 20); ck("back in Idle", m.t->o_pcon & 1, 1, 1);
		m.wipe(); m.load({0x43,0x87,0x02, 0x0D, 0x80,0xFD}); m.reset(); for (int i = 0; i < 500; i++) m.cen();
		int a = m.t->o_ph; for (int i = 0; i < 5; i++) m.cen();
		ck("Power Down: phase stopped", m.t->o_ph == a, 1, 1); ck("no instruction afterwards", m.ram(5), 0, 0);
		m.t->rst = 1; m.clk(); m.t->rst = 0; m.clk(); ck("exit with reset", m.t->o_pcon & 3, 0, 0);
	}
	{   // savestate in mid-run: B is saved, trashed and restored at random points; A never is. Same trace required.
		M a, b;
		P main_ = {0x75,0x89,0x22, 0x75,0x8D,0xFE, 0x75,0x8B,0xFE, 0x75,0x98,0xD8, 0x75,0xA8,0x9B, 0x75,0xB8,0x10, 0xD2,0x88,
		           0xD2,0x8E, 0xD2,0x8C, 0x75,0x99,0x5A,                               // timers, serial, all interrupts
		           0xE5,0x30, 0x24,0x37, 0xD4, 0xF5,0x30, 0x85,0x30,0xF0, 0xA4, 0x25,0xF0, 0xC0,0xE0, 0x75,0xF0,0x07, 0x84, 0xD0,0xF0,
		           0x90,0x01,0x00, 0x93, 0x65,0x30, 0xF5,0x90, 0xD8,0xFE, 0x80,0xDD};
		for (M* x : {&a, &b}) {
			x->wipe(); x->load({0x02,0x01,0x00, 0x05,0x40,0x32}); x->load({0x05,0x41,0x32}, 0x0b);
			x->load({0xC2,0x98, 0xC2,0x99, 0x85,0x99,0x42, 0x05,0x43, 0x85,0x41,0x99, 0x32}, 0x23);
			x->load(main_, 0x100); x->reset();
		}
		srand(7); long diff = -1; int saves = 0, tx = 1; const long N = 400000;
		for (long i = 0; i < N && diff < 0; i++) {
			int p = 0xfa | tx | ((i / 1001) & 1) << 2;
			a.t->p3_i = b.t->p3_i = p; a.cen(); b.cen(); tx = (a.t->p3_o >> 1) & 1;
			if (memcmp(&a.t->ss_dout, &b.t->ss_dout, sizeof a.t->ss_dout) || a.t->p3_o != b.t->p3_o || a.t->p1_o != b.t->p1_o) diff = i;
			if (rand() % 400 == 0) {
				saves++;
				auto s = b.t->ss_dout; unsigned char r[128];
				for (int j = 0; j < 128; j++) r[j] = b.ram(j);
				for (size_t w = 0; w < sizeof(s) / 4; w++) b.t->ss_din[w] = rand() * 65537u;      // trash state and RAM
				b.t->ss_load = 1; b.clk(); b.t->ss_load = 0; b.clk(); b.clk();
				for (int j = 0; j < 20; j++) b.cen();
				b.t->ss_ram_en = 1; for (int j = 0; j < 128; j++) { b.t->ss_ram_we = 1; b.t->ss_ram_addr = j; b.t->ss_ram_din = r[j]; b.clk(); }
				b.t->ss_ram_we = 0; b.t->ss_ram_en = 0;
				b.t->ss_din = s; b.t->ss_load = 1; b.clk(); b.t->ss_load = 0; b.clk(); b.clk();
			}
		}
		int rd = 0; for (int j = 0; j < 128; j++) rd += a.ram(j) != b.ram(j);
		printf("-- savestate in mid-run: %d saves and restores over %ld periods\n", saves, N);
		ck("first different period (-1 = none)", diff, -1, -1); ck("RAM cells different", rd, 0, 0);
		ck("INT0 interrupts serviced (400000 / 2002)", a.ram(0x40), 198, 200); ck("timer 0 interrupts (400000 / 3072)", a.ram(0x41), 128, 131); ck("serial interrupts", a.ram(0x43), 1, 255);
	}
	printf("%s\n", errs ? "RESULT programs FAIL" : "RESULT programs PASS");
	return errs != 0;
}
