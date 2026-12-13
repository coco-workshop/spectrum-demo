# Changelog

## Unreleased

- Docs and source comments: old names removed; the display is described as computed from the notes. Program
  unchanged.

## v0.4.0 (2026-12-13)

- New names: repository visualizer-demo, program `VISUAL.BIN` / `VISUAL.DSK` (`LOADM"VISUAL":EXEC`), source
  `src/visual.asm`.
- Four songs on keys 1-4, 256 steps each: A minor 128 bpm (29.9 s), C major 150 bpm (25.6 s), D minor ballad 90 bpm
  (42.7 s), E minor 150 bpm (25.6 s). Written as chords and melody phrases in `gen_tables.py`, with a style per song;
  melody rests. The 60 Hz IRQ reads keys 1-4.
- Horizon-lines speed now depends on the song: 8.41-10.02 updates/s in XRoar (1987 GIME); waterfall 29.80-29.89,
  with 0-9 overruns in about 14 s depending on the song. The key scan itself costs almost nothing.
- Checked in XRoar: song switching, SPACE, CHECK build (3 wraps, 0 bad lines), recorded audio (continuous, pitches
  right). The test disk was reported to run fine.
- Release files: `VISUAL.BIN`, `VISUAL.DSK` (`LOADM"VISUAL":EXEC`), replacing the old program and disk files.

## v0.3.0 (2026-12-13)

- Horizon-lines mode: perspective landscape of the last 8 spectra, two flipped screen buffers, floating horizon per
  4-pixel cell, vertical joins, colour by depth, per-buffer erase lists. 10.05 updates/s in XRoar (1987 GIME).
  - The variants measured: 12 rows 5.99/s, 8 rows 8.48/s, 8 rows with half-height peaks 10.02/s (chosen).
  - Fixed: the old buffer was sometimes erased while still on screen. The frame-sync flag was usually already set
    when an update finished (drawing takes several frames), so the wait returned at once. It is now cleared after
    the new start address is written.
- SPACE switches between the modes; the 60 Hz IRQ watches the key. The modes use separate memory and carry on where
  they were. The waterfall ring is now pages $00-$2D (1472 lines); the horizon mode uses $2E-$37.
- The sequencer runs on a 60 Hz GIME vertical-border IRQ instead of the waterfall's main loop.
- Waterfall unchanged otherwise: 29.83-29.87 updates/s; CHECK build 5 wraps, 0 bad lines.
- README: first run on a real CoCo 3 (GIME87) of v0.2.1: free-CPU bar moves between about 17 % and 30 % idle; no
  visible or audible hitch; music sounds right. The README now says plainly that the display is computed from the
  notes, not measured from the sound.

## v0.2.1 (2026-12-13)

- Release includes a disk image (RS-DOS, with the program); `build.sh` makes it with the new `tools/mkdsk.py`.
  Checked in XRoar: `DIR` and `LOADM`/`EXEC`. Program unchanged.

## v0.2.0 (2026-12-13)

Speed: from 21.0 to 29.85 updates per second (target 29.97), measured in XRoar with the 1987 GIME.

- Unrolled vertical span writes (21.0 -> 21.9 updates/s).
- Each picture line is written once; lines are copied to their second place as they leave the front row, and the
  front row is written twice only just before the wrap (-> 27.8).
- Faster job builder; the `tops` table is gone (-> 28.3).
- Column drawing without clipping; the job builder stores each span's entry into the unrolled stores (-> 29.8).
- Ring buffer over pages $00-$37 (1792 lines, 16-bit scroll position): the wrap comes every 398 updates instead of
  every 50 (-> 29.85; 4 overruns per wrap).
- Build switches for measuring: `-DMEASURE`, `-DCHECK`, and switches that leave one part out.

## v0.1.0 (2026-12-13)

First prototype.

- 3-voice square-wave music on the built-in DAC (GIME timer FIRQ, every 4 scanlines) with a 60 Hz sequencer.
- Display computed from the notes being played: semitone columns, neighbours, 3rd and 5th harmonics, kick slope.
- Waterfall display in 320x200x16 with 256-byte lines; hardware scroll through a 400-line ring buffer (every
  line written at L and L+200); only the new front row is drawn.
- Free-CPU bar.
- Measured in XRoar (1987 GIME): 21 updates per second against a target of 30.
