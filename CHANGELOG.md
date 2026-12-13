# Changelog

## Unreleased

- README: first run on a real CoCo 3 (GIME87); free-CPU bar moves between about 17 % and 30 % idle; no visible or
  audible hitch; music sounds right.

## v0.2.1 (2026-12-13)

- Release includes `SPECTRUM.DSK` (RS-DOS disk image with `SPECTRUM.BIN`); `build.sh` makes it with the new
  `tools/mkdsk.py`. Checked in XRoar: `DIR` and `LOADM"SPECTRUM":EXEC`. Program unchanged.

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
- Spectrum from the notes being played: semitone columns, neighbours, 3rd and 5th harmonics, kick slope.
- Waterfall display in 320x200x16 with 256-byte lines; hardware scroll through a 400-line ring buffer (every
  line written at L and L+200); only the new front row is drawn.
- Free-CPU bar.
- Measured in XRoar (1987 GIME): 21 updates per second against a target of 30.
