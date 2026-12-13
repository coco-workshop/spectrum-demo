# spectrum-demo

A real-time music spectrum visualizer for the Tandy Color Computer 3, in 6809 assembly.

The CoCo plays its own music on the built-in 6-bit DAC. The spectrum comes straight from the notes being played
(no sampling, no FFT) and is drawn as a scrolling 16-colour "waterfall" landscape in 320x200.

![SPECTRUM in XRoar, 1987 GIME emulation](docs/xroar-gime87.png)

## Status: v0.1.0, first prototype

| | |
|---|---|
| Music | 3 square-wave voices mixed into the DAC by a GIME timer FIRQ every 4 scanlines (GIME87: about 3925 Hz); 60 Hz sequencer, 32-step loop (kick, bass, arpeggio, melody) |
| Spectrum | per note: a peak in its semitone column, half height beside it, the 3rd and 5th harmonics; the kick adds a falling slope at the low end |
| Display | 320x200x16, 256-byte lines (HVEN). The picture is moved by the screen start ($FF9D/$FF9E), 4 lines every 2 frames; only the new front row is drawn |
| Free-CPU bar | top line: white = idle time in the last update, grey marks at 25/50/75 % |

### Measured (XRoar 1.13.1, 1987 GIME, 2026-12-13)

| Build | Result |
|---|---|
| Music + display | **21 updates/s; target 30.** One update takes about 2.86 frames instead of 2; no idle time. Timed against the music sample count |
| No music, no front row, no bar | 81 % of the CPU idle (sequencer, spectrum and job building only) |

**Not yet done:** real hardware, listening to the sound (the emulator ran without audio output here), the 1986 GIME
(its timer counts one line more, so the music would play about 20 % flat).

### Next

1. Unrolled vertical span writes (now 21 cycles per line).
2. Write each screen line once and copy it to the second half of the ring buffer when it leaves the drawing area,
   instead of writing every line twice.

Then the horizon-lines (perspective) mode.

## Building

Needs lwtools (lwasm) and Python 3.

```sh
sh build.sh          # -> build/SPECTRUM.BIN
```

`src/gen_tables.py` writes `src/tables.inc` (note increments for the sample rate, the song, palette, colours).

## Running

```
LOADM"SPECTRUM":EXEC
```

Reset to exit. Needs 512K: the ring buffer uses physical pages $20-$2C.

## Licence

Code: GPL-3.0-or-later ([LICENSE](LICENSE)). Documentation and pictures: CC BY-SA 4.0.
Copyright (c) 2026 Daniel Spears.
