# Changelog

## v0.1.0 (2026-12-13)

First prototype.

- 3-voice square-wave music on the built-in DAC (GIME timer FIRQ, every 4 scanlines) with a 60 Hz sequencer.
- Spectrum from the notes being played: semitone columns, neighbours, 3rd and 5th harmonics, kick slope.
- Waterfall display in 320x200x16 with 256-byte lines; hardware scroll through a 400-line ring buffer (every
  line written at L and L+200); only the new front row is drawn.
- Free-CPU bar.
- Measured in XRoar (1987 GIME): 21 updates per second against a target of 30.
