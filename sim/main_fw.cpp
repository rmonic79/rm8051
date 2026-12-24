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

// Real firmware bench: BEAST (DJ Boy) and MERMAID (Heavy Unit). Board logic from the MAME drivers, host side written from
// the protocol read in the two ROMs, expected values worked out by hand. Args: image.hex, list of legal addresses, 1 = BEAST.
#include "Vsys_top.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
double sc_time_stamp() { return 0; }
typedef std::vector<int> V;
static int errs = 0;
static void ck(const char* n, long got, long lo, long hi) {
	bool ok = got >= lo && got <= hi; if (!ok) errs++;
	printf("%s %s: %ld (expected %ld..%ld)\n", ok ? "ok  " : "ERR ", n, got, lo, hi);
}
static V hex(const char* p) { V r; int v; FILE* f = fopen(p, "r"); while (f && fscanf(f, "%x", &v) == 1) r.push_back(v); if (f) fclose(f); return r; }
static const long TK = 8969 * 12;                      // timer 1 period
struct Snap { VlWide<11> s; int ram[128], brd[8]; };
struct B {
	Vsys_top* t = new Vsys_top; bool beast; V rom; std::vector<char> legal, seen; long op[256] = {0};
	int in[4] = {0xff, 0xff, 0xff, 0xff}, d1 = 0xff, d2 = 0xff;                                  // ports 0-2, DIP as in the driver
	int bl = 0, blp = 0, sl = 0, slp = 0, p0 = 0xff, p3 = 0xff, cc = 0, live = 0;
	long n = 0, bad = 0, bad1 = -1, t1 = -1, tc = -1, fall = -1, low = -1, c1 = 0, c2 = 0; int spmx = 0; V tick; unsigned long long h = 0;
	void clk() { t->clk = 0; t->eval(); t->clk = 1; t->eval(); }
	int dsw() { int a = beast ? ~d1 : d1, b = beast ? ~d2 : d2, s = (p0 >> 5) & 3; return ((b >> (4 + s)) & 1) << 3 | ((b >> s) & 1) << 2 | ((a >> (4 + s)) & 1) << 1 | ((a >> s) & 1); }
	void cen() {
		static const int sel[4] = {1, 2, 0, 3};
		t->p0_i = 0; t->p1_i = (p0 & 1) ? 0 : bl; t->p2_i = in[sel[(p0 >> 2) & 3]];
		t->p3_i = dsw() << 4 | (blp ? 0 : 4) | (slp ? 8 : 0);
		if (t->o_ph == 0 && t->o_mc == 0 && !t->o_irqs) {
			int pc = t->o_pc;
			if (pc >= (int)rom.size() || !legal[pc]) { if (!bad++) bad1 = pc; } else { op[rom[pc]]++; seen[pc] = 1; }
			if (pc == 0x1b) { if (t1 >= 0) tick.push_back(int(n - t1)); t1 = n; }
			if (pc == 0x81) tc = n;
			if (live && t->o_sp > spmx) spmx = t->o_sp;
		}
		t->cen = 1; clk(); t->cen = 0; n++;
		int q = t->p0_o, r = t->p3_o;
		if (!(p0 & 2) && (q & 2)) { sl = t->p1_o; slp = 1; }
		if (!(q & 1)) blp = 0;
		if (!(p0 & 16) && (q & 16)) { int c = t->p2_o & 3; c1 += c & ~cc & 1; c2 += (c & ~cc & 2) >> 1; cc = c; }
		if ((p3 & 2) && !(r & 2)) fall = n;
		if (!(p3 & 2) && (r & 2)) low = n - fall;
		p0 = q; p3 = r; h = (h ^ (q | t->p1_o << 8 | (unsigned long long)t->p2_o << 16 | (unsigned long long)r << 24)) * 1099511628211ull;
	}
	void run(long c) { while (c-- > 0) cen(); }
	bool send(int v) { for (long i = 0; blp && i < 300000; i++) cen(); if (blp) return false; run(60); bl = v;      // the host needs time to see the ack
		 blp = 1; return true; }
	int recv() { for (long i = 0; !slp && i < 300000; i++) cen(); if (!slp) return -1; run(rand() % 400); int v = sl; slp = 0; return v; }
	V ask(int c, int k) { V r; send(c); while (k-- > 0) r.push_back(recv()); run(3000); if (slp) r.push_back(999); return r; }
	void save(Snap& s) {
		s.s = t->ss_dout; int b[8] = {bl, blp, sl, slp, p0, p3, cc, live}; memcpy(s.brd, b, sizeof b); t->ss_ram_en = 1;
		for (int i = 0; i < 128; i++) { t->ss_ram_addr = i; t->eval(); s.ram[i] = t->ss_ram_dout; } t->ss_ram_en = 0; t->eval();
	}
	void put(const Snap& s, bool board) {
		t->ss_ram_en = t->ss_ram_we = 1; for (int i = 0; i < 128; i++) { t->ss_ram_addr = i; t->ss_ram_din = s.ram[i]; clk(); } t->ss_ram_we = t->ss_ram_en = 0;
		t->ss_din = s.s; t->ss_load = 1; clk(); t->ss_load = 0; clk(); clk();
		if (board) { bl = s.brd[0]; blp = s.brd[1]; sl = s.brd[2]; slp = s.brd[3]; p0 = s.brd[4]; p3 = s.brd[5]; cc = s.brd[6]; live = s.brd[7]; t1 = -1; }
	}
};
int main(int argc, char** argv) {
	Verilated::commandArgs(argc, argv); srand(11);
	B b; b.beast = atoi(argv[3]); b.rom = hex(argv[1]); V lg = hex(argv[2]); b.legal.assign(4096, 0); b.seen.assign(4096, 0); for (int x : lg) b.legal[x] = 1;
	Vsys_top* t = b.t; bool bs = b.beast;
	const V cnt = bs ? V{3, 1, 3, -1, 7, 8, 5, 3, 8, 6, 3, 6, 3, 3} : V{-1, 7, 2, 1, 6, 4, 4, 4, 2, 2, 2, 2, 2};     // answers per command
	const int INIT = bs ? 3 : 0, STAT = bs ? 8 : 1, NH = bs ? 25 : 33;
	printf("== %s: %zu bytes\n", bs ? "BEAST" : "MERMAID", b.rom.size());
	t->rst = 1; t->cen = 0; t->ss_load = 0; t->ss_ram_en = t->ss_ram_we = 1;
	for (int i = 0; i < 4096; i++) { t->prog_we = 1; t->prog_addr = i; t->prog_din = i < (int)b.rom.size() ? b.rom[i] : 0xff; t->ss_ram_addr = i & 127; t->ss_ram_din = 0x55; b.clk(); }
	t->prog_we = t->ss_ram_en = t->ss_ram_we = 0; b.clk(); t->rst = 0; b.clk();
	b.d1 = 0x5a; b.d2 = 0xc3; b.run(20000);
	// start-up command: RAM test through the stack (SP = FF), twice, then DIP and configuration
	ck("byte delivered at power-up", b.recv(), 0xff, 0xff);
	b.send(INIT); int e = 0;
	for (int k = 0; k < 2; k++) {
		static int p[128]; for (int& x : p) x = k ? x ^ 0xff : rand() & 0xff;
		for (int x : p) { b.send(0); b.send(x); }
		b.send(1); for (int i = 127; i >= 0; i--) { b.send(0); e += b.recv() != p[i]; }
		b.send(k ? 0xff : 1);
	}
	ck("firmware RAM test, wrong bytes out of 256", e, 0, 0); if (e) return 1;
	auto dip = [&](int d) { return bs ? d : d ^ 0xff; };
	int r1 = b.recv(); ck("DIP 1", r1, dip(b.d1), dip(b.d1)); if (bs) b.send(r1);
	int r2 = b.recv(); ck("DIP 2", r2, dip(b.d2), dip(b.d2)); if (bs) b.send(r2);
	for (int i = 0; i < 4; i++) b.send(1); for (int i = 0; i < 4; i++) b.send(0x23); b.send(1); b.run(3000); b.live = 1;
	b.tick.clear(); b.t1 = -1; b.run(6 * TK); int lo = 1 << 30, hi = 0; for (int x : b.tick) { lo = x < lo ? x : lo; hi = x > hi ? x : hi; }
	ck("timer 1 interrupts in 6 ticks", b.tick.size() + 1, 6, 6); ck("minimum period, cen", lo, 8968 * 12, 8969 * 12); ck("maximum period, cen", hi, 8968 * 12, 8969 * 12);
	b.ask(STAT, cnt[STAT]);                                // keeps the firmware watchdog quiet
	// status command with random inputs and DIP
	auto status = [&] { V x = {b.in[0] & 0x7f, b.in[1] & 0x7f, 0, dip(b.d1), dip(b.d2)}; x[2] = !bs ? b.in[2] & 0x7f : (((x[3] & 1) ? b.in[1] : b.in[2]) | 0x80); return x; };
	e = 0; for (int i = 0; i < 24; i++) {
		b.in[0] = rand() | 0x4c; b.in[0] &= 0xff; b.in[1] = rand() & 0xff; b.in[2] = rand() & 0xff; b.d1 = rand() & 0xff; b.d2 = rand() & 0xff; b.run(TK * 21 / 10);
		V x = status(), r = b.ask(STAT, cnt[STAT]); bool ok = r.size() == (size_t)cnt[STAT]; for (int j = 0; ok && j < 5; j++) ok = r[j] == x[j];
		if (!ok && !e++) { printf("   first error, got"); for (int y : r) printf(" %02x", y); printf(" expected"); for (int y : x) printf(" %02x", y); printf("\n"); }
	}
	ck("inputs and DIP read, errors out of 24", e, 0, 0);
	for (int& x : b.in) x = 0xff; b.d1 = b.d2 = 0xff; b.run(TK * 21 / 10); b.ask(STAT, cnt[STAT]); Snap s0; b.save(s0);
	// coins: 2 coins = 3 credits (configured 23), service = 1 credit, ceiling 9
	// BEAST masks the coin counters with the last command received (ANL A,0Fh = R7 of bank 1): 0B lets them through, 08 does not
	const int CC = bs ? 0x0b : STAT, ci = bs ? 3 : 5; const int bit[7] = {4, 4, 0x40, 8, 8, 4, 4}, want[7] = {0, 3, 4, 4, 7, 7, 9}; b.c1 = b.c2 = 0; e = 0; printf("   credits:");
	for (int i = 0; i < 7; i++) {
		b.in[0] = 0xff ^ bit[i]; b.run(TK * 21 / 10); b.in[0] = 0xff; b.run(TK * 21 / 10);
		V r = b.ask(CC, cnt[CC]); int c = (int)r.size() == cnt[CC] ? r[ci] : -1; printf(" %d", c); e += c != want[i];
	}
	printf("\n"); for (int i = 0; i < 7; i++) { b.run(4 * TK); b.ask(CC, cnt[CC]); }
	ck("wrong credits out of 7", e, 0, 0); ck("coin counter 1 pulses", b.c1, 4, 4); ck("coin counter 2 pulses", b.c2, 2, 2);
	// every command of the two tables, each from the same saved state
	e = 0; int sent = 0; for (int c = 0; c < (int)cnt.size() + NH; c++) {
		int v = c < (int)cnt.size() ? c : 0x80 + c - (int)cnt.size(), k = v < 0x80 ? cnt[v] : 0; if (k < 0) continue;
		b.put(s0, true); if (bs ? v == 0x83 || v == 0x92 : v == 0x85) b.ask(bs ? 0x8d : 0x84, 0);   // these step the state back: move it on first
		V r = b.ask(v, k); b.run(2 * TK); V q = b.ask(STAT, cnt[STAT]); bool ok = r.size() == (size_t)k && q.size() == (size_t)cnt[STAT];
		for (int x : r) ok = ok && x >= 0; for (int x : q) ok = ok && x >= 0; sent++; if (!ok) { e++; printf("   command %02x: %zu answers, %d expected\n", v, r.size(), k); }
	}
	ck("commands tried", sent, cnt.size() + NH - 1, cnt.size() + NH - 1); ck("commands with a wrong answer", e, 0, 0);
	// savestate while the firmware runs
	unsigned long long hs[2]; int saves = 0; for (int k = 0; k < 2; k++) {
		b.put(s0, true); b.h = 0; b.in[0] = 0xfb; b.send(STAT);
		for (long i = 0; i < 2 * TK; i++) {
			b.cen(); if (b.slp && i % 700 == 0) b.slp = 0;
			if (k && i % 3001 == 0) { Snap s; b.save(s); for (int w = 0; w < 11; w++) t->ss_din[w] = rand() * 65537u; t->ss_load = 1; b.clk(); t->ss_load = 0; b.clk(); b.put(s, false); saves++; }
		}
		hs[k] = b.h; b.in[0] = 0xff;
	}
	ck("savestate: traces different", hs[0] != hs[1], 0, 0); ck("savestate: saves", saves, 60, 80);
	// silent host: the firmware pulls P3.1 low after 65536 cycles, for 512 cycles
	b.put(s0, true); b.ask(STAT, cnt[STAT]); b.fall = b.low = -1; b.run(8 * TK);
	ck("watchdog: wait, cen", b.fall - b.tc, 65545 * 12, 65552 * 12); ck("watchdog: duration, cen", b.low, 6144, 6144);
	int cov = 0, ops = 0; for (char x : b.seen) cov += x; for (long x : b.op) ops += x != 0;
	ck("instructions outside the known code", b.bad, 0, 0); if (b.bad) printf("   first: %04lx\n", b.bad1);
	ck("maximum SP after start-up", b.spmx, 0x5f, 0x7f); ck("A5, C5, DIV, MUL executed", b.op[0xa5] + b.op[0xc5] + b.op[0x84] + b.op[0xa4], 0, 0);
	printf("   instructions executed %d of %zu, distinct opcodes %d, periods %ld\n", cov, lg.size(), ops, b.n);
	printf("RESULT %s %s\n", bs ? "BEAST" : "MERMAID", errs ? "FAIL" : "PASS"); return errs != 0;
}
