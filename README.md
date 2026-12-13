# spectrum-demo

A real-time music spectrum visualizer for the Tandy Color Computer 3, in 6809 assembly.

The CoCo plays its own music on the built-in 6-bit DAC. The spectrum comes straight from the notes being played
(no sampling, no FFT) and is drawn as a scrolling 16-colour "waterfall" landscape in 320x200.

![SPECTRUM in XRoar, 1987 GIME emulation](docs/xroar-gime87.png)

## Status: v0.2.1

| | |
|---|---|
| Music | 3 square-wave voices mixed into the DAC by a GIME timer FIRQ every 4 scanlines (GIME87: about 3925 Hz); 60 Hz sequencer, 32-step loop (kick, bass, arpeggio, melody) |
| Spectrum | per note: a peak in its semitone column, half height beside it, the 3rd and 5th harmonics; the kick adds a falling slope at the low end |
| Display | 320x200x16, 256-byte lines (HVEN). The picture is moved by the screen start ($FF9D/$FF9E), 4 lines every 2 frames; only the new front row is drawn |
| Screen memory | a 1792-line ring over physical pages $00-$37. When the start address wraps, picture line L is shown from L-1592: lines are copied there as they leave the front row, and the front row is written to both places in the last 11 updates before the wrap |
| Free-CPU bar | top line: white = idle time in the last update, grey marks at 25/50/75 % |

### Measured (XRoar 1.13.1, 1987 GIME, 512K, 2026-12-13)

Timed against the music sample count (3925 per second), not the wall clock.

| | |
|---|---|
| Update rate | **29.85-29.87 per second** (target 29.97: one update per 2 frames) |
| Overruns | 4 updates per wrap took longer than 2 frames, all in the double-write stretch; a wrap comes every 398 updates (about 13 s) |
| CPU per update | normal updates about 20 % idle; the double-write updates about 3 % idle on average |
| Music interrupt | about 19,700 of the 59,660 cycles in 2 frames (33 %) |
| Picture copies | CHECK build: both copies of every displayed line compared at the last update before each wrap; 5 wraps, 0 differences |

### Real hardware (CoCo 3 with GIME87, 2026-12-13)

Runs from `SPECTRUM.DSK`; the picture matches the emulator. Free-CPU bar (idle time in the last update): seen
moving between about 17 % and 30 % (low end read from a photo: 11-12 of 64 columns; high end observed by eye).
XRoar averaged about 20 % on normal updates (range not recorded). The bar changes with how much of the front
row has to be redrawn. By eye and ear: no visible or audible hitch (also not near the wrap, where XRoar counted 4
overruns per wrap), and the music sounds right. The update rate and the overruns themselves were not measured on
hardware.

**Not yet done:** an instrumented update-rate measurement on hardware, the 1986 GIME (its timer counts one line
more, so the music would play about 20 % flat).

### Next

The horizon-lines (perspective) mode.

### How the speed was found

Each step was measured on its own (see [CHANGELOG.md](CHANGELOG.md)): unrolled line writes gave little; writing each
line once instead of twice, a cheaper job builder, and drawing without clipping gave most of it.

## Building

Needs lwtools (lwasm) and Python 3.

```sh
sh build.sh          # -> build/SPECTRUM.BIN and build/SPECTRUM.DSK
```

Test and measurement switches (pass them to `build.sh`):

| Switch | Effect |
|---|---|
| `-DMEASURE` | counts music samples (`scnt`) and updates that overran 2 frames (`ovr`); read them with the devenv tools |
| `-DCHECK` | compares both copies of the picture before each wrap (`chkn` wraps checked, `chkerr` bad lines) |
| `-DNOMUSIC`, `-DNOFRONT`, `-DNOBAR`, `-DNOMKJOBS`, `-DNOSPECT`, `-DNOMKBAR`, `-DNOSEQ` | leave one part out, to measure its cost |

The emulator setup used for testing (lwtools and XRoar on a virtual display, memory reads over XRoar's GDB target) is
described in coco-workshop/neo-private, `tools/devenv`.

`tools/mkdsk.py` makes the RS-DOS disk image (35 tracks) holding `SPECTRUM.BIN`.
`src/gen_tables.py` writes `src/tables.inc` (note increments for the sample rate, the song, palette, colours).

## Running

`release/SPECTRUM.DSK` (or `SPECTRUM.BIN` on any disk):

```
LOADM"SPECTRUM":EXEC
```

Checked in XRoar: `DIR` lists `SPECTRUM BIN 2 B 1` and the command above runs it.

Reset to exit. Needs 512K: the ring buffer uses physical pages $00-$37.

## Licence

Code: GPL-3.0-or-later ([LICENSE](LICENSE)). Documentation and pictures: CC BY-SA 4.0.
Copyright (c) 2026 Daniel Spears.
