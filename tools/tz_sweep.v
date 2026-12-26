// tz_sweep.v -- every change of UTC offset, 1970 through 2037, for the zones of the Zig
// route's table, as V's zone database has them (torial/zebra-language GH-173, GH-174).
//
//   v -o tz_sweep tz_sweep.v
//   tz_sweep <selfhost/stdlib_preamble.zig> <out dir>
//
// The names are READ from the Zig runtime's `_tz_table` at run time (82, or it refuses).
// Each zone's offset is asked every `step` seconds (an hour) from 1970-01-01 to 2038-01-01
// UTC and every change is bisected to its second. A change and its reversal that both fall
// inside one step are not seen; several changes inside one step are each found.
//
// Control: America/New_York in 2000 must change twice, on the first Sunday of April at 07:00
// UTC (-5 h to -4 h) and on the last Sunday of October at 06:00 UTC (back), and
// America/Phoenix must not change at all in the range. Otherwise it REFUSES (exit 3) and
// writes nothing.
//
// Writes <out>/transitions.tsv (zone, unix, UTC time, offset before, offset after; seconds)
// and <out>/probes.tsv (zone, unix, offset in seconds): the second before and the first
// second of every change, and noon UTC on 15 January and 15 July of every year, for a
// program on another route to be held against.
module main

import os
import time
import crypto.sha256

const step = i64(3600)
const from_unix = i64(0) // 1970-01-01T00:00:00Z
const to_unix = i64(2145916800) // 2038-01-01T00:00:00Z

struct Row {
	name string
	std  int
	dst  int
	rule int
}

struct Tr {
	unix   i64
	before int
	after  int
}

// the text after `key` up to the next comma, space or brace
fn after_key(line string, key string) string {
	i := line.index(key) or { return '' }
	s := line[i + key.len..]
	mut end := s.len
	for j, c in s {
		if c == `,` || c == ` ` || c == `}` {
			end = j
			break
		}
	}
	return s[..end]
}

fn read_table(path string) ![]Row {
	lines := os.read_lines(path)!
	mut rows := []Row{}
	mut inside := false
	for line in lines {
		if line.starts_with('pub const _tz_table') {
			inside = true
			continue
		}
		if !inside {
			continue
		}
		if line.starts_with('};') {
			break
		}
		if !line.contains('.name = "') {
			continue
		}
		a := line.index('"') or { continue }
		rest := line[a + 1..]
		b := rest.index('"') or { continue }
		rows << Row{
			name: rest[..b]
			std:  after_key(line, '.std = ').int()
			dst:  after_key(line, '.dst = ').int()
			rule: after_key(line, '.rule = ').int()
		}
	}
	return rows
}

fn scan(loc &time.Location) ![]Tr {
	mut out := []Tr{}
	mut prev := loc.offset_at(from_unix)!
	mut last := from_unix // the latest instant known to read `prev`
	mut t := from_unix + step
	for t <= to_unix {
		for {
			cur := loc.offset_at(t)!
			if cur == prev {
				break
			}
			mut lo := last
			mut hi := t
			for hi - lo > 1 {
				mid := lo + (hi - lo) / 2
				if loc.offset_at(mid)! == prev {
					lo = mid
				} else {
					hi = mid
				}
			}
			after := loc.offset_at(hi)!
			out << Tr{
				unix:   hi
				before: prev
				after:  after
			}
			prev = after
			last = hi
		}
		last = t
		t += step
	}
	return out
}

fn utc(t i64) string {
	return time.unix(t).format_ss()
}

fn data_source() {
	println("zone data, by V's rule: ZONEINFO, then (off Windows) the system folders, then the zip in the building V's tree")
	zi := os.getenv('ZONEINFO')
	println('  ZONEINFO: ' + if zi == '' { 'not set' } else { 'set' })
	$if !windows {
		for d in ['/usr/share/zoneinfo', '/usr/share/lib/zoneinfo', '/usr/lib/locale/TZ'] {
			println('  ${d}: ' + if os.is_dir(d) { 'a folder' } else { 'not there' })
		}
		for f in ['/usr/share/zoneinfo/+VERSION', '/usr/share/zoneinfo/tzdata.zi'] {
			if os.is_file(f) {
				ls := os.read_lines(f) or { []string{} }
				if ls.len > 0 {
					println('  ${f} begins: ${ls[0]}')
				}
			}
		}
	}
	zip := os.join_path(@VEXEROOT, 'vlib', 'time', 'tzdata', 'zoneinfo.zip')
	if os.is_file(zip) {
		b := os.read_bytes(zip) or { []u8{} }
		println('  the zip: vlib/time/tzdata/zoneinfo.zip of the building V, ${b.len} bytes, sha256 ${sha256.sum(b).hex()}')
	} else {
		println('  the zip: not there')
	}
}

fn main() {
	if os.args.len != 3 {
		eprintln('usage: tz_sweep <selfhost/stdlib_preamble.zig> <out dir>')
		exit(2)
	}
	rows := read_table(os.args[1]) or {
		eprintln('tz_sweep: REFUSING -- ${err}')
		exit(3)
	}
	if rows.len != 82 {
		eprintln('tz_sweep: REFUSING -- the table read has ${rows.len} names, not 82')
		exit(3)
	}
	out_dir := os.args[2]
	if !os.is_dir(out_dir) {
		eprintln('tz_sweep: REFUSING -- ${out_dir} is not a folder')
		exit(3)
	}
	mut all := map[string][]Tr{}
	mut missing := []string{}
	mut tr_lines := []string{}
	mut probe_lines := []string{}
	mut summary := []string{}
	for r in rows {
		loc := time.load_location(r.name) or {
			missing << '${r.name} (${err})'
			continue
		}
		trs := scan(loc) or {
			eprintln('tz_sweep: REFUSING -- ${r.name}: ${err}')
			exit(3)
		}
		all[r.name] = trs
		mut offs := map[int]bool{}
		first_off := loc.offset_at(from_unix) or { 0 }
		offs[first_off] = true
		for tr in trs {
			offs[tr.after] = true
			tr_lines << '${r.name}\t${tr.unix}\t${utc(tr.unix)}\t${tr.before}\t${tr.after}'
			probe_lines << '${r.name}\t${tr.unix - 1}\t${tr.before}'
			probe_lines << '${r.name}\t${tr.unix}\t${tr.after}'
		}
		for y in 1970 .. 2038 {
			for m in [1, 7] {
				p := time.new(time.Time{ year: y, month: m, day: 15, hour: 12 }).unix()
				o := loc.offset_at(p) or {
					eprintln('tz_sweep: REFUSING -- ${r.name} at ${p}: ${err}')
					exit(3)
				}
				probe_lines << '${r.name}\t${p}\t${o}'
			}
		}
		mut mins := []int{}
		for k, _ in offs {
			mins << k / 60
		}
		mins.sort()
		span := if trs.len == 0 {
			'no change'
		} else {
			'${trs.len} changes, ${time.unix(trs[0].unix).year}..${time.unix(trs[trs.len - 1].unix).year}'
		}
		summary << '${r.name}\ttable: std ${r.std} dst ${r.dst} rule ${r.rule}\t${span}\toffsets seen (min): ${mins}'
	}
	// ---- the control: the sweep must find what is known, and nothing where nothing is
	ny := all['America/New_York'] or { []Tr{} }
	ny2000 := ny.filter(it.unix >= 946684800 && it.unix < 978307200)
	ok_ny := ny2000.len == 2 && ny2000[0].unix == 954658800 && ny2000[0].before == -18000
		&& ny2000[0].after == -14400 && ny2000[1].unix == 972799200 && ny2000[1].before == -14400
		&& ny2000[1].after == -18000
	ok_phx := 'America/Phoenix' in all && all['America/Phoenix'].len == 0
	if !ok_ny || !ok_phx {
		eprintln('tz_sweep: REFUSING -- the control failed: New York in 2000 read ${ny2000} (want 954658800 -18000 -> -14400 and 972799200 back), Phoenix unchanged: ${ok_phx}')
		exit(3)
	}
	data_source()
	println('step ${step} s, ${utc(from_unix)} to ${utc(to_unix)} UTC; ${rows.len} names read from the table, ${all.len} loaded, ${missing.len} not in the zone data')
	println('control: ok -- New York 2000 changes at ${utc(954658800)} and ${utc(972799200)} UTC, Phoenix never')
	for m in missing {
		println('NOT IN THE ZONE DATA: ${m}')
	}
	for s in summary {
		println(s)
	}
	os.write_file(os.join_path(out_dir, 'transitions.tsv'), tr_lines.join('\n') + '\n') or {
		eprintln('tz_sweep: could not write transitions.tsv: ${err}')
		exit(1)
	}
	os.write_file(os.join_path(out_dir, 'probes.tsv'), probe_lines.join('\n') + '\n') or {
		eprintln('tz_sweep: could not write probes.tsv: ${err}')
		exit(1)
	}
	println('wrote ${tr_lines.len} changes and ${probe_lines.len} probes to ${out_dir}')
}
