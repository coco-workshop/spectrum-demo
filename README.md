# visualizer-demo

A real-time music visualizer for the Tandy Color Computer 3, in 6809 assembly, with two display modes.

The CoCo plays its own music on the built-in 6-bit DAC. The spectrum is **computed from the notes being played**
(which semitone each voice plays and how loud), not measured from the sound: there is no sampling and no FFT, and it
only shows this program's own music. It is drawn in 320x200 with 16 colours, either as a scrolling "waterfall" or as
a perspective "horizon lines" landscape. **SPACE** switches between them.

![Waterfall mode in XRoar, 1987 GIME emulation](docs/xroar-gime87.png)

![Horizon-lines mode in XRoar, 1987 GIME emulation](docs/xroar-gime87-horizon.png)

## Status: v0.4.0

| | |
|---|---|
| Music | 3 square-wave voices mixed into the DAC by a GIME timer FIRQ every 4 scanlines (GIME87: about 3925 Hz); sequencer on a 60 Hz vertical-border IRQ; four songs (keys 1-4), see below |
| Spectrum | per note: a peak in its semitone column, half height beside it, the 3rd and 5th harmonics; the kick adds a falling slope at the low end |
| Waterfall | 256-byte lines (HVEN). The picture is moved by the screen start ($FF9D/$FF9E), 4 lines every 2 frames; only the new front row is drawn. Free-CPU bar on the top line (white = idle time in the last update, grey marks at 25/50/75 %) |
| Waterfall memory | a 1472-line ring over physical pages $00-$2D. When the start address wraps, picture line L is shown from L-1272: lines are copied there as they leave the front row, and the front row is written to both places in the last 11 updates before the wrap |
| Horizon lines | 160-byte lines, two screen buffers ($2E-$31, $32-$35) flipped by the screen start. 8 rows of history (32 columns: louder of each pair of semitones) in perspective, newest in front, drawn front to back with a floating horizon per 4-pixel cell; columns joined by vertical lines; colour by depth. Each buffer keeps a list of what it drew ($36, $37) and clears exactly that before it is drawn again |
| Keys | SPACE switches modes; 1-4 start a song from its beginning. Both are seen by the 60 Hz IRQ (a short tap is not missed). The two modes use separate memory, so each carries on where it was |

### Songs

Written in `src/gen_tables.py` as chords and 8-step melody phrases; bass, arpeggio and kick follow each song's
style. Three voices: bass (with the kick), arpeggio, melody. 256 steps each.

| Key | Song | Tempo | Length before it repeats |
|---|---|---|---|
| 1 | A minor | 128 bpm | 29.9 s |
| 2 | C major, bouncy | 150 bpm | 25.6 s |
| 3 | D minor ballad | 90 bpm | 42.7 s |
| 4 | E minor, driving bass | 150 bpm | 25.6 s |

### Measured (XRoar 1.13.1, 1987 GIME, 512K, 2026-12-13)

Timed against the music sample count (3925 per second), not the wall clock.

| | |
|---|---|
| Update rate per song | horizon: song 1 8.41, song 2 9.88, song 3 10.02, song 4 8.58 per second (busier songs draw more and taller peaks). Waterfall: 29.80-29.89 per second for every song (target 29.97: one update per 2 frames) |
| Waterfall overruns | in about 14-15 s: song 1 9, song 2 9, song 3 0, song 4 4; all in the double-write stretch before a wrap (every 318 updates, about 10.6 s) |
| Waterfall CPU per update | normal updates about 20 % idle; the double-write updates about 3 % idle on average (measured with v0.2.0's single tune and larger ring; not re-measured) |
| Music interrupt | about 19,700 of the 59,660 cycles in 2 frames (33 %) |
| Waterfall picture copies | CHECK build: both copies of every displayed line compared at the last update before each wrap; 5 wraps, 0 differences, with a switch to the horizon mode and back in between |
| Horizon picture | 30 of 30 screenshots complete after the frame-sync fix (see CHANGELOG v0.3.0) |
| Keys | 6 SPACE presses, 6 switches; keys 2, 3, 4, 1 each set the song's tempo and tables and restart it |
| Sound | recorded from XRoar's audio output (SDL disk driver): continuous, and the pitches are right (song 1: A2 at 110 Hz, G5 at 781 Hz) |

Horizon variants measured before choosing 8 rows with 28-line front peaks (updates per second): 12 rows and
56-line peaks 5.99, 12 rows and 28-line peaks 6.56, 8 rows and 56-line peaks 8.48, 8 rows and 28-line peaks 10.02.
Rows and peak height are build settings (`HZ_NR`, `HZ_H`).

### Real hardware (CoCo 3 with GIME87, 2026-12-13)

Waterfall (v0.2.1, then named `SPECTRUM.DSK`): runs from the disk; the picture matches the emulator. Free-CPU bar (idle time in the last
update): seen moving between about 17 % and 30 % (low end read from a photo: 11-12 of 64 columns; high end observed
by eye). XRoar averaged about 20 % on normal updates (range not recorded). By eye and ear: no visible or audible
hitch, and the music sounds right. The update rate and the overruns themselves were not measured on hardware.

v0.4.0 test disk (commit db73157): the four songs were reported to run fine.

**Not yet done:** the horizon-lines mode and mode switching on hardware (not reported separately), an instrumented update-rate measurement on
hardware, the 1986 GIME (its timer counts one line more, so the music would play about 20 % flat).

### Possible next steps

- Buffered music (mix blocks of samples in a loop, output them from a light FIRQ): estimated 15-20 % of the CPU
  freed in both modes. Not measured.
- Unrolled drawing and erasing in the horizon mode: estimated about 20 % more. Not measured.

### How the speed was found

Each step was measured on its own (see [CHANGELOG.md](CHANGELOG.md)). Waterfall: unrolled line writes gave little;
writing each line once instead of twice, a cheaper job builder, and drawing without clipping gave most of it.
Horizon: the number of rows matters far more than the peak height.

## Building

Needs lwtools (lwasm) and Python 3.

```sh
sh build.sh          # -> build/VISUAL.BIN and build/VISUAL.DSK
```

Test and measurement switches (pass them to `build.sh`):

| Switch | Effect |
|---|---|
| `-DMEASURE` | counts music samples (`scnt`) and updates that overran 2 frames (`ovr`); read them with the devenv tools |
| `-DCHECK` | compares both copies of the picture before each wrap (`chkn` wraps checked, `chkerr` bad lines) |
| `-DNOMUSIC`, `-DNOFRONT`, `-DNOBAR`, `-DNOMKJOBS`, `-DNOSPECT`, `-DNOMKBAR`, `-DNOSEQ` | leave one part out, to measure its cost |
| `-DHORIZON` | start in the horizon-lines mode |
| `-DSONG=n` | start-up song, 0-3 (keys 1-4) |
| `-DNODIGITS` | leave out the scan of keys 1-4 |
| `-DHNODRAW`, `-DHNOERASE` | horizon mode without drawing / erasing, to measure their cost |

Horizon geometry (environment variables for `build.sh`): `HZ_NR` rows (default 8), `HZ_H` front-row lines per unit
of height (default 0.7, i.e. 28-line peaks).

The emulator setup used for testing (lwtools and XRoar on a virtual display, memory reads over XRoar's GDB target) is
described in coco-workshop/neo-private, `tools/devenv`.

`tools/mkdsk.py` makes the RS-DOS disk image (35 tracks) holding `VISUAL.BIN`.
`src/gen_tables.py` writes `src/tables.inc` (note increments for the sample rate, the song, palette, colours,
the unrolled stores, and the horizon mode's perspective tables).

## Running

`VISUAL.DSK` (or `VISUAL.BIN` on any disk):

```
LOADM"VISUAL":EXEC
```

Checked in XRoar: `DIR` lists `VISUAL   BIN 2 B 4` (4 granules) and the command above runs it. Keys: 1-4 pick the
song, SPACE switches the display mode.

SPACE switches between the waterfall and horizon-lines modes. Reset to exit. Needs 512K: the program uses physical
pages $00-$37.

## Licence

Code: GPL-3.0-or-later ([LICENSE](LICENSE)). Documentation and pictures: CC BY-SA 4.0.
Copyright (c) 2026 Daniel Spears.
