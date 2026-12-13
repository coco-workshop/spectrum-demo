*************************************************************
* VISUAL - CoCo 3 music visualizer (repository: visualizer-demo)
*
* - music: 3 square-wave voices on the built-in 6-bit DAC, mixed in a
*   GIME timer FIRQ every 4 scanlines (GIME87: about 3925 Hz); four
*   songs (keys 1-4), sequencer on a 60 Hz vertical-border IRQ
* - the display shows the notes being played (semitone columns,
*   harmonics, kick): computed from the music data, not measured from
*   the sound (no sampling, no FFT)
* - waterfall mode: 320x200x16, 256-byte lines (HVEN), hardware scroll
*   via the screen start ($FF9D/$FF9E); every 2 frames the picture moves
*   up SP lines and only the new front row is drawn. Ring buffer pages
*   $00-$2D: the picture line at ring L is also needed at L-RINGB once
*   the start address wraps (see zone, mirror). Free-CPU bar on top.
* - horizon-lines mode: perspective landscape of the last NR spectra,
*   two flipped buffers, floating horizon, erase lists (see HORIZON-
*   LINES MODE). SPACE switches modes.
*
* Build: sh build.sh   (or: python3 gen_tables.py, then)
*        lwasm -9 --format=decb -o VISUAL.BIN visual.asm
* Run:   LOADM"VISUAL":EXEC   (reset to exit)
* Licence: GPL-3.0-or-later
*************************************************************

SP      equ     4               lines scrolled per tick
HMAX    equ     40              tallest peak, lines
BASEY   equ     195             front-row baseline (screen line)
ZTOP    equ     BASEY-HMAX      first line the front row can touch
NCOL    equ     64              columns of 4 pixels (2 bytes)
XOFF    equ     16              first byte of column 0
SCRPG   equ     $00             first 8K page of the ring (physical $00000)
RPAGES  equ     46              waterfall ring: pages $00-$2D = 1472 lines (512K)
HBUF0   equ     $2E             horizon buffer 0: pages $2E-$31
HBUF1   equ     $32             horizon buffer 1: pages $32-$35
LISTPG  equ     $36             horizon erase lists: pages $36 (buffer 0), $37 (buffer 1)
RINGB   equ     RPAGES*32-200   ring line L and L-RINGB hold the same picture line
VB      equ     SCRPG*1024      screen start for ring line 0 (physical >> 3)
NOTEC   equ     8               display column of note 0 (C2)
DWSTART equ     RINGB+ZTOP-199  from this scroll position on, the front row is also
*                               written to the second copy (lines still being drawn
*                               when the scroll wraps)

*************************************************************
* direct page $0D00
*************************************************************
        org     $0D00
ph0     rmb     2
inc0    rmb     2
vol0    rmb     1               volumes are level*4 (DAC bits 7-2)
ph1     rmb     2
inc1    rmb     2
vol1    rmb     1
ph2     rmb     2
inc2    rmb     2
vol2    rmb     1
acc     rmb     1
note0   rmb     1
note1   rmb     1
note2   rmb     1
bvol    rmb     1
kickf   rmb     1
kickt   rmb     1               kick started during this tick
seqf    rmb     1
step    rmb     1
fpar    rmb     1
scr     rmb     2               ring line shown at screen line 0 (0..RINGB-SP)
idle    rmb     2
lidle   rmb     2
barstep rmb     2
barlen  rmb     1
mode    rmb     1               0 = bar zone, 1 = front-row zone
za      rmb     1
zb      rmb     1
ylo     rmb     1
yhi     rmb     1
lb      rmb     2               ring line of screen line 0, this copy
kk      rmb     1               address high byte = y + kk
cb      rmb     1
cnt     rmb     1
ystar   rmb     1               zone: first line of copy B's second part
tmp     rmb     2
frames  rmb     2               frame count (FS edges seen)
ticks   rmb     2               tick count
scnt    rmb     2               music samples (MEASURE builds)
ovr     rmb     2               MEASURE builds: updates that overran 2 frames
chkn    rmb     2               CHECK builds: wraps checked
chkerr  rmb     2               CHECK builds: lines whose two copies differ
chky    rmb     1               CHECK builds: last bad screen line
* horizon-lines mode
rp      rmb     2               history row being drawn
ry      rmb     2               this row's height -> screen line table
sp      rmb     2               this row's segment table
xa      rmb     1               cell being drawn
wc      rmb     1               cells left in the segment
py      rmb     1               previous column's line (for the join)
bt      rmb     1               bottom line of a vertical span
cw      rmb     2               this row's colour word
ep      rmb     2               erase-list pointer
epend0  rmb     2               end of buffer 0's erase list
epend1  rmb     2               end of buffer 1's erase list
bb      rmb     1               back buffer (0/1)
hi      rmb     1               history slot of the newest row
krow    rmb     1               row counter
jcol    rmb     1               column counter
keyprev rmb     1               SPACE state at the last poll ($08 = up)
keyhit  rmb     1               set by irq on a new press of SPACE
kdig    rmb     1               keys 1-4 at the last poll (bit set = up)
tkick   rmb     2               song tracks
tbass   rmb     2
tarp    rmb     2
tmel    rmb     2
tempo   rmb     1               frames per step
slen    rmb     1               steps (0 = 256)
prevt   rmb     1               mkjobs: left neighbour's edge line
tl      rmb     1               mkjobs: scratch
spec    rmb     NCOL            peak heights 0..HMAX
pmax    rmb     NCOL            lowest edge line drawn last tick (must follow spec)
dpend   equ     *

        setdp   $0D

*************************************************************
        org     $0E00
start   orcc    #$50
        lds     #$0D00          own stack: BASIC's (near $7F00) is inside the $4000-$9FFF window
        lda     #$0D
        tfr     a,dp
        sta     $FFD9           1.79 MHz
        lda     #$4C            CoCo 3 mode, MMU, GIME interrupts off
        sta     $FF90
        clr     $FF92
        clr     $FF93
        lda     $FF01           PIA0: HS/FS flags only, sound mux = DAC
        anda    #$F6
        sta     $FF01
        lda     $FF03
        anda    #$F6
        sta     $FF03
        lda     $FF23           sound on
        ora     #$08
        sta     $FF23

        ldx     #$FFB0
        ldu     #pal
        ldb     #16
ipal    lda     ,u+
        sta     ,x+
        decb
        bne     ipal

* clear the ring, pages $20-$2C
        lda     #SCRPG
        sta     <tmp
icp     lda     <tmp
        sta     $FFA2
        ldu     #$6000
        ldd     #0
        ldx     #0
icl     pshu    d,x
        cmpu    #$4000
        bne     icl
        inc     <tmp
        lda     <tmp
        cmpa    #$38            all of $00-$37 (ring and horizon buffers)
        bne     icp

* clear direct-page variables, set the edge tables to the baseline
        ldx     #$0D00
idp     clr     ,x+
        cmpx    #dpend
        bne     idp
        ldx     #pmax
        lda     #BASEY
ibl     sta     ,x+
        cmpx    #dpend
        bne     ibl

* video: 320x200x16, 256-byte lines, ring line 0 at the top
        lda     #$80
        sta     $FF98
        lda     #$3E
        sta     $FF99
        clr     $FF9C
        ldd     #VB
        sta     $FF9D
        stb     $FF9E
        lda     #$80
        sta     $FF9F

* calibrate: idle count over one tick (2 frames) with nothing running
        jsr     waitfs
        ldd     #0
        std     <idle
        jsr     waitfs
        jsr     waitfs
        ldd     <idle
        lsra                    /64 -> one bar column
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        std     <barstep
        ldd     #0
        std     <idle
        std     <lidle

        jsr     spect
        jsr     mkjobs
        jsr     mkbar

* music: FIRQ from the GIME timer at line rate
        lda     #$7E            JMP firq at the FIRQ secondary vector
        sta     $FEF4
        ldx     #firq
        stx     $FEF5
        clr     $FF91           TINS = 0: count scanlines
        lda     #$20            timer -> FIRQ
        sta     $FF93
        lda     #TIMERN
        sta     $FF95           LSB first, the MSB write starts it
        clr     $FF94
        lda     #$0F            keys 1-4 up
        sta     <kdig
        ifndef  SONG
SONG    equ     0               start-up song (0-3 = keys 1-4)
        endc
        lda     #SONG
        jsr     setsong
* sequencer: IRQ at each vertical border (60 Hz), independent of the
* main loop's update rate
        lda     #$7E            JMP irq at the IRQ secondary vector
        sta     $FEF7
        ldx     #irq
        stx     $FEF8
        ifndef  NOSEQ
        lda     #$08            vertical border -> IRQ
        sta     $FF92
        endc
        lda     #$7C            IEN and FEN on
        sta     $FF90
        ifndef  NOMUSIC
        andcc   #$AF            FIRQ and IRQ on
        else
        andcc   #$EF            IRQ only
        endc

        jsr     hinit           horizon state (its memory is separate)
        lda     #$08
        sta     <keyprev
        ifdef   HORIZON
        jmp     hzenter         start in the horizon-lines mode
        endc

*************************************************************
* main loop: frame A draws, frame B prepares
*************************************************************
main    ldx     <ticks
        leax    1,x
        stx     <ticks
        ifdef   MEASURE
        lda     $FF03           FS already set: the last update overran 2 frames
        bpl     mm0
        ldx     <ovr
        leax    1,x
        stx     <ovr
mm0
        endc
        jsr     waitfs          ---- frame A
        ldd     <scr            new screen start: VB + scr*32
        aslb
        rola
        aslb
        rola
        aslb
        rola
        aslb
        rola
        aslb
        rola
        addd    #VB
        sta     $FF9D
        stb     $FF9E
        ifndef  NOBAR
        clr     <mode           bar, lines 0-1
        clr     <za
        lda     #1
        sta     <zb
        jsr     zone
        endc
        lda     #1              front row, lines ZTOP-199
        sta     <mode
        lda     #ZTOP
        sta     <za
        lda     #199
        sta     <zb
        ifndef  NOFRONT
        jsr     zone
        jsr     mirror
        endc
        ifdef   CHECK
        jsr     ckwrap
        endc

        jsr     waitfs          ---- frame B
        ldd     <idle
        std     <lidle
        ldd     #0
        std     <idle
        ifndef  NOMKBAR
        jsr     mkbar
        endc
        ifndef  NOSPECT
        jsr     spect
        endc
        ldd     <scr
        addd    #SP
        cmpd    #RINGB
        blo     msc
        subd    #RINGB
msc     std     <scr
        ifndef  NOMKJOBS
        jsr     mkjobs
        endc
        jsr     space
        lbne    hzenter         SPACE: switch to the horizon-lines mode
        bra     main

* wfenter: back to the waterfall; its ring and state are untouched
wfenter lda     #$80            HVEN: 256-byte lines
        sta     $FF9F
        ldd     <scr
        aslb
        rola
        aslb
        rola
        aslb
        rola
        aslb
        rola
        aslb
        rola
        addd    #VB
        sta     $FF9D
        stb     $FF9E
        lda     $FF02           wait for a fresh frame sync
        jsr     waitfs
        jmp     main

* space: Z clear (NE) if SPACE was pressed since the last call
* (irq looks at the key every frame, so a short tap is not missed)
space   orcc    #$10            IRQ off while taking the flag
        lda     <keyhit
        clr     <keyhit
        andcc   #$EF
        tsta
        rts

*************************************************************
* wait for the PIA FS flag, counting idle loops (13 cycles each)
*************************************************************
waitfs  ldx     <idle
wfl     leax    1,x
        lda     $FF03
        bpl     wfl
        stx     <idle
        lda     $FF02
        ldx     <frames
        leax    1,x
        stx     <frames
        rts

*************************************************************
* FIRQ: mix three square waves into the DAC
*************************************************************
firq    pshs    d
        lda     $FF93           acknowledge
        ldd     <ph0
        addd    <inc0
        std     <ph0
        rola                    C = top bit of the phase
        ldb     #0
        sbcb    #0              $FF or 0
        andb    <vol0
        stb     <acc
        ldd     <ph1
        addd    <inc1
        std     <ph1
        rola
        ldb     #0
        sbcb    #0
        andb    <vol1
        addb    <acc
        stb     <acc
        ldd     <ph2
        addd    <inc2
        std     <ph2
        rola
        ldb     #0
        sbcb    #0
        andb    <vol2
        addb    <acc
        orb     #$02            keep RS-232 out at mark
        stb     $FF20
        ifdef   MEASURE
        inc     <scnt+1
        bne     fq1
        inc     <scnt
fq1
        endc
        puls    d
        rti

*************************************************************
* zone: run za..zb for copy A (ring line scr+y) and, near the wrap, copy B
*************************************************************
zone    lda     <za
        sta     <ylo
        lda     <zb
        sta     <yhi
        ldd     <scr
        std     <lb
        jsr     region          copy A: ring line scr+y, always
        lda     <mode
        beq     zn9             the bar never needs copy B
        ldd     <scr
        cmpd    #DWSTART
        blo     zn9
        lda     <za             near the wrap: all front-row lines are at
        sta     <ylo            ring RINGB or above; copy B is RINGB lower
        lda     <zb
        sta     <yhi
        ldd     <scr
        subd    #RINGB
        std     <lb
        jmp     region
zn9     rts

*************************************************************
* mirror: the SP lines at ZTOP..ZTOP+SP-1 are final after this tick's
* drawing; if they are at ring RINGB or above, copy them RINGB lines lower
* (source at $4000-$7FFF, destination at $8000-$BFFF)
*************************************************************
mirror  ldd     <scr
        addd    #ZTOP+SP        D = ring line after the last final one
        subd    #RINGB
        bls     mr9             none at RINGB or above
        cmpd    #SP
        blo     mr0
        ldd     #SP
mr0     stb     <cnt            lines to copy (1..SP)
        ldd     <scr
        addd    #ZTOP+SP
        subb    <cnt
        sbca    #0              D = first line to copy (>= RINGB)
        std     <tmp
        jsr     mrmap
        stb     $FFA2
        incb
        stb     $FFA3
        adda    #$40
        ldb     #XOFF
        tfr     d,u             U = source
        ldd     <tmp
        subd    #RINGB
        jsr     mrmap
        stb     $FFA4
        incb
        stb     $FFA5
        adda    #$80
        ldb     #XOFF
        tfr     d,y             Y = destination
mr1     lda     #NCOL/2         4 bytes per pass
        sta     <ystar          (free here: zone is done)
mr2     pulu    d,x
        std     ,y++
        stx     ,y++
        dec     <ystar
        bne     mr2
        leau    256-2*NCOL,u
        leay    256-2*NCOL,y
        dec     <cnt
        bne     mr1
        lda     #$3D            BASIC's page back at $A000
        sta     $FFA5
mr9     rts

        ifdef   CHECK
*************************************************************
* check: at the last scroll position before the wrap, every displayed
* line at ring RINGB or above must equal its copy RINGB lines lower
* (bar lines 0-1 excluded: they never have a copy B)
*************************************************************
ckwrap  ldd     <scr
        cmpd    #RINGB-SP
        bne     ck9
        ldx     <chkn
        leax    1,x
        stx     <chkn
        lda     #4              first screen line at ring >= RINGB
ck1     sta     <ystar
        tfr     a,b
        clra
        addd    <scr
        std     <tmp            ring line L = scr + y
        jsr     mrmap
        stb     $FFA2
        adda    #$40
        ldb     #XOFF
        tfr     d,u
        ldd     <tmp
        subd    #RINGB
        jsr     mrmap
        stb     $FFA4
        adda    #$80
        ldb     #XOFF
        tfr     d,y
        ldb     #2*NCOL
ck2     lda     ,u+
        cmpa    ,y+
        bne     ck3
        decb
        bne     ck2
        bra     ck4
ck3     ldx     <chkerr
        leax    1,x
        stx     <chkerr
        lda     <ystar
        sta     <chky
ck4     lda     <ystar
        inca
        cmpa    #200
        bne     ck1
ck9     rts
        endc

* mrmap: D = ring line -> B = its 8K page, A = its line within the page
mrmap   pshs    d
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        addb    #SCRPG
        lda     1,s
        anda    #31
        leas    2,s
        rts

*************************************************************
* region: map 3 pages at $4000-$9FFF, then draw lines ylo..yhi
*************************************************************
region  ldd     <lb
        addb    <ylo
        adca    #0              D = ring line of ylo
        std     <tmp
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        addb    #SCRPG
        stb     $FFA2
        incb
        stb     $FFA3
        incb
        stb     $FFA4
        lda     <tmp+1
        anda    #31
        adda    #$40
        suba    <ylo
        sta     <kk
        lda     <mode
        bne     rg1
        jmp     dobar
rg1
        ifndef  NOSTRIP
        jsr     strip
        endc
        jmp     jobs

* bar: copy barbuf (128 bytes) to each line ylo..yhi
dobar   lda     <ylo
db1     pshs    a
        adda    <kk
        ldb     #XOFF
        tfr     d,x
        ldy     #barbuf
        ldb     #NCOL
db2     ldu     ,y++
        stu     ,x++
        decb
        bne     db2
        puls    a
        cmpa    <yhi
        beq     db3
        inca
        bra     db1
db3     rts

* strip: clear lines 200-SP..199 (scrolled in from the old top)
strip   lda     #200-SP
st1     cmpa    <ylo
        blo     st3
        cmpa    <yhi
        bhi     st4
        pshs    a
        adda    <kk
        ldb     #XOFF+2*NCOL
        tfr     d,u
        ldd     #0
        ldx     #0
        ldy     #0
        lda     #21
        sta     <cnt
        clra
st2     pshu    d,x,y           21 x 6 + 2 = 128 bytes
        dec     <cnt
        bne     st2
        pshu    d
        puls    a
st3     inca
        cmpa    #200
        bne     st1
st4     rts

* jobs: per column an edge span (colour) and an erase span (0). The front
* row is always drawn as the whole region ZTOP..199 and every span lies
* inside it (see mkjobs), so there is no clipping.
* job (8 bytes): +0 edge entry into spanu, +2 edge bottom line,
*                +3 erase entry or 0, +5 erase bottom line, +6 colour word
jobs    ldy     #jobtab
        lda     #XOFF
        sta     <cb
jb1     ldu     6,y
        lda     2,y
        adda    <kk
        ldb     <cb
        tfr     d,x             X = bottom line of the edge span
        jsr     [,y]
        ldd     3,y
        beq     jb2             nothing to erase
        lda     5,y
        adda    <kk
        ldb     <cb
        tfr     d,x
        ldu     #0
        jsr     [3,y]
jb2     leay    8,y
        lda     <cb
        adda    #2
        sta     <cb
        cmpa    #XOFF+2*NCOL
        bne     jb1
        rts

*************************************************************
* irq: GIME vertical border, once per frame
*************************************************************
irq     lda     $FF92           acknowledge
        ifndef  NODIGITS
        jsr     digits          keys 1-4: song
        endc
        jsr     seq
        lda     #$7F            SPACE: column 7, row 3 (0 = down)
        sta     $FF02
        lda     $FF00
        ldb     #$FF
        stb     $FF02
        anda    #$08
        ldb     <keyprev
        sta     <keyprev
        bne     iq9             up now
        tstb                    down now, up before: a new press
        beq     iq9
        inc     <keyhit
iq9     rti

*************************************************************
* digits: a new press of 1-4 starts that song (called from irq)
* keys 1-4: columns 1-4 ($FD $FB $F7 $EF), row 4
*************************************************************
digits  clra                    A = song number being looked at
        ldb     #$FD
dg1     stb     $FF02
        pshs    b
        ldb     $FF00
        andb    #$10            0 = down
        bne     dg3             up: remember it
        pshs    a               down: new press if it was up before
        ldb     #1
        tsta
        beq     dg2b
dg2a    lslb
        deca
        bne     dg2a
dg2b    andb    <kdig
        beq     dg2c            already down before
        lda     ,s
        jsr     setsong
dg2c    puls    a
        pshs    a               clear its 'up' bit
        ldb     #1
        tsta
        beq     dg2e
dg2d    lslb
        deca
        bne     dg2d
dg2e    comb
        andb    <kdig
        stb     <kdig
        puls    a
        bra     dg4
dg3     pshs    a               set its 'up' bit
        ldb     #1
        tsta
        beq     dg3b
dg3a    lslb
        deca
        bne     dg3a
dg3b    orb     <kdig
        stb     <kdig
        puls    a
dg4     puls    b
        inca
        orcc    #$01            next column: rotate the 0 left
        rolb
        cmpa    #4
        bne     dg1
        ldb     #$FF
        stb     $FF02
        rts

* setsong: A = song 0-3; start it from the beginning
setsong ldx     #songtab
        ldb     #10
        mul                     (A*B: A = song)
        leax    d,x
        lda     ,x
        sta     <tempo
        lda     1,x
        sta     <slen
        ldd     2,x
        std     <tkick
        ldd     4,x
        std     <tbass
        ldd     6,x
        std     <tarp
        ldd     8,x
        std     <tmel
        clr     <step
        clr     <seqf
        clr     <kickf
        clr     <vol0
        clr     <vol1
        clr     <vol2
        clr     <bvol
        rts

*************************************************************
* seq: 60 Hz sequencer and envelopes (called from irq)
*************************************************************
seq     dec     <seqf
        lbpl    sq5
        lda     <tempo
        deca
        sta     <seqf
        ldx     <tkick
        ldb     <step
        abx
        lda     ,x
        beq     sq1
        lda     #KICKLEN
        sta     <kickf
        sta     <kickt
sq1     ldx     <tbass
        ldb     <step
        abx
        lda     ,x
        cmpa    #$FF
        beq     sq2
        sta     <note0
        lda     #18*4
        sta     <bvol
sq2     ldx     <tarp
        ldb     <step
        abx
        lda     ,x
        sta     <note1
        lda     #12*4
        sta     <vol1
        ldx     <tmel
        ldb     <step
        abx
        lda     ,x
        cmpa    #$FF            hold
        beq     sq3
        cmpa    #$FE            rest
        bne     sq4
        clr     <vol2
        bra     sq3
sq4     sta     <note2
        lda     #16*4
        sta     <vol2
sq3     ldb     <step
        incb
        cmpb    <slen           (0 = 256 steps: wraps by itself)
        bne     sq3a
        clrb
sq3a    stb     <step
* voice 0: kick (pitch drop) or bass
sq5     ldb     <kickf
        beq     sq6
        decb
        stb     <kickf
        lslb
        ldx     #kickinc
        abx
        ldd     ,x
        std     <inc0
        lda     #21*4
        sta     <vol0
        bra     sq7
sq6     ldb     <note0
        lslb
        ldx     #inctab
        abx
        ldd     ,x
        std     <inc0
        lda     <bvol
        sta     <vol0
        cmpa    #8*4            bass decays to level 8
        bls     sq7
        suba    #4
        sta     <bvol
* voice 1: arpeggio, short pluck
sq7     ldb     <note1
        lslb
        ldx     #inctab
        abx
        ldd     ,x
        std     <inc1
        lda     <vol1
        suba    #8
        bcc     sq8
        clra
sq8     sta     <vol1
* voice 2: melody, slow decay to level 6
        ldb     <note2
        lslb
        ldx     #inctab
        abx
        ldd     ,x
        std     <inc2
        com     <fpar
        beq     sq9
        lda     <vol2
        cmpa    #6*4
        bls     sq9
        suba    #4
        sta     <vol2
sq9     rts

*************************************************************
* spect: decay the peaks, add the playing notes, make the edge lines
*************************************************************
spect   ldx     #spec
sc1     ldb     ,x
        beq     sc2
        tfr     b,a             h - h/4 - 1
        lsra
        lsra
        pshs    a
        subb    ,s+
        decb
sc2     stb     ,x+
        cmpx    #spec+NCOL
        bne     sc1
        lda     <kickt          kick: broad low burst
        beq     sc4
        clr     <kickt
        clra
        ldb     #HMAX
sc3     pshs    d
        jsr     peak
        puls    d
        inca
        subb    #4
        cmpa    #NOTEC
        bne     sc3
sc4     lda     <vol0           voices with level > 0 (not during kick)
        ldb     <kickf
        bne     sc5
        ldb     <note0
        jsr     npeak
sc5     lda     <vol1
        ldb     <note1
        jsr     npeak
        lda     <vol2
        ldb     <note2
        jsr     npeak
        rts

* npeak: A = volume*4, B = note; peaks at the note, neighbours, harmonics
npeak   lsra                    level*4 -> height = level*2
        beq     np9
        sta     <cnt
        addb    #NOTEC
        stb     <tmp            column
        tfr     b,a
        ldb     <cnt
        bsr     peak
        lda     <tmp
        deca
        ldb     <cnt
        lsrb
        bsr     peak
        lda     <tmp
        inca
        ldb     <cnt
        lsrb
        bsr     peak
        lda     <tmp            3rd harmonic, +19 semitones
        adda    #19
        ldb     <cnt
        lsrb
        lsrb
        bsr     peak
        lda     <tmp            5th harmonic, +28 semitones
        adda    #28
        ldb     <cnt
        lsrb
        lsrb
        lsrb
        bsr     peak
np9     rts

* peak: spec[A] = max(spec[A], min(B, HMAX)); A >= NCOL ignored
peak    cmpa    #NCOL
        bhs     pk9
        cmpb    #HMAX
        bls     pk1
        ldb     #HMAX
pk1     ldx     #spec
        leax    a,x
        cmpb    ,x
        bls     pk9
        stb     ,x
pk9     rts

*************************************************************
* mkjobs: edge span joins this column's top with the left neighbour's;
* erase span clears from below the edge down to last tick's lowest edge
* pixel (moved up SP lines by the scroll)
*************************************************************
mkjobs  ldx     #spec
        ldy     #jobtab
        lda     #BASEY          column 0 joins itself
        suba    ,x
        sta     <prevt
mj1     lda     #BASEY
        suba    ,x              A = edge line (BASEY - height), 155..195
        ldb     <prevt          B = left neighbour's
        sta     <prevt
        stb     <tl
        cmpa    <tl
        bls     mj2
        exg     a,b
mj2     stb     2,y             edge: A = top, B = bottom
        pshs    b
        pshs    a
        subb    ,s+             lines - 1
        lslb
        ldu     #spane
        ldd     b,u
        std     ,y
        puls    b
        lda     NCOL,x          last tick's bottom...
        stb     NCOL,x          ...replaced by this tick's
        suba    #SP             ...moved up by the scroll = end of erase
        incb                    erase starts below the edge (>= 156)
        stb     <tl
        cmpa    <tl
        blo     mj3             nothing to erase
        sta     5,y
        suba    <tl             lines - 1
        lsla
        ldu     #spane
        ldd     a,u
        std     3,y
        bra     mj4
mj3     clr     3,y
        clr     4,y
mj4     ldb     ,x+             colour by height
        lslb
        ldu     #colw
        ldd     b,u
        std     6,y
        leay    8,y
        cmpx    #spec+NCOL
        bne     mj1
        rts

*************************************************************
* mkbar: bar length from the idle count, then the 128-byte bar line
*************************************************************
mkbar   clr     <barlen
        ldd     <lidle
mb1     subd    <barstep
        bcs     mb2
        inc     <barlen
        pshs    d
        lda     <barlen
        cmpa    #NCOL
        puls    d
        blo     mb1
mb2     ldx     #barbuf
        clrb
mb3     cmpb    <barlen
        bhs     mb4
        ldu     #$FFFF          idle: white
        bra     mb6
mb4     tfr     b,a
        anda    #15
        cmpa    #15
        bne     mb5
        ldu     #$EEEE          25/50/75 % marks: grey
        bra     mb6
mb5     ldu     #0
mb6     stu     ,x++
        incb
        cmpb    #NCOL
        bne     mb3
        rts

*************************************************************
* HORIZON-LINES MODE
* Two screen buffers, 320x200x16 with 160-byte lines: pages HBUF0 and
* HBUF1 (4 pages each). The back buffer is mapped at $4000-$BFFF while
* drawing. Each buffer has an erase list (addresses of every 2-byte cell
* drawn) in its own page (LISTPG, LISTPG+1), mapped at $C000-$DFFF.
* Before a buffer is drawn again, exactly those cells are cleared.
* Rows: NR spectra of history, row 0 (newest) in front, drawn front to
* back with a floating horizon per 4-pixel cell (hz): a cell is drawn
* only above everything already drawn in its column.
*************************************************************
EPMAX   equ     $DFF0           erase list full: stop recording/drawing
HSTART0 equ     HBUF0*1024      screen start values (physical >> 3)
HSTART1 equ     HBUF1*1024

* hinit: once at start-up
hinit   ldd     #$C000
        std     <epend0
        std     <epend1
        clr     <bb
        lda     #1
        sta     <bb             draw into buffer 1 first
        clr     <hi
        ldx     #hist           empty history
hi0     clr     ,x+
        cmpx    #hist+NR*NCH
        bne     hi0
        rts

* hzenter: show the front buffer (the last one drawn) and carry on
hzenter clr     $FF9F           no HVEN: 160-byte lines
        ldd     #HSTART0
        tst     <bb             front = the one that is not the back buffer
        bne     hz1
        ldd     #HSTART1
hz1     sta     $FF9D
        stb     $FF9E
        lda     $FF02
        jsr     waitfs

hloop   lda     <bb             map the back buffer and its erase list
        lsla
        lsla
        adda    #HBUF0
        sta     $FFA2
        inca
        sta     $FFA3
        inca
        sta     $FFA4
        inca
        sta     $FFA5
        lda     <bb
        adda    #LISTPG
        sta     $FFA6
        ldu     #$C000          erase what this buffer showed last time
        ldd     #0
        tst     <bb
        bne     he1
        ldx     <epend0
        bra     he2
he1     ldx     <epend1
he2     stx     <tmp
        ifdef   HNOERASE
        ldu     <tmp
        endc
he3     cmpu    <tmp
        beq     he4
        std     [,u++]
        bra     he3
he4
        ifndef  NOSPECT
        jsr     spect           new column heights -> history (pairs of columns)
        endc
        jsr     hpush
        ifndef  HNODRAW
        jsr     hdraw
        else
        ldd     #$C000
        std     <ep
        endc
        ldd     <ep             remember this buffer's erase list
        tst     <bb
        bne     he5
        std     <epend0
        bra     he6
he5     std     <epend1
he6     ldx     <ticks          (updates)
        leax    1,x
        stx     <ticks
        ldd     #HSTART0        show the buffer just drawn. The GIME takes the
        tst     <bb             start address at (or just before) frame sync,
        beq     he7             so write it now and erase the old buffer only
        ldd     #HSTART1        after the next frame sync
he7     sta     $FF9D
        stb     $FF9E
        lda     $FF02           clear a frame sync seen during drawing: the
        jsr     waitfs          wait must end at one that comes after the write
        lda     <bb
        eora    #1
        sta     <bb
        jsr     space
        lbne    wfenter         SPACE: switch to the waterfall
        lbra    hloop

* hpush: newest column heights into the history ring, 64 -> 32 columns (pair max)
hpush   lda     <hi
        inca
        cmpa    #NR
        blo     hp1
        clra
hp1     sta     <hi
        ldb     #NCH
        mul
        addd    #hist
        tfr     d,y
        ldx     #spec
hp2     lda     ,x+
        cmpa    ,x+
        bhs     hp3
        lda     -1,x
hp3     sta     ,y+
        cmpx    #spec+NCOL
        bne     hp2
        rts

* hdraw: all rows, front to back
hdraw   ldd     #$C000
        std     <ep
        ldx     #hz             horizon: nothing drawn yet
        ldd     #$C8C8          200
hz0     std     ,x++
        cmpx    #hz+80
        bne     hz0
        clr     <krow
hd1     lda     <hi             history row = newest - krow
        suba    <krow
        bpl     hd2
        adda    #NR
hd2     ldb     #NCH
        mul
        addd    #hist
        std     <rp
        ldb     <krow           row tables
        lda     #6
        mul
        addd    #rdesc
        tfr     d,x
        ldd     ,x
        std     <ry
        ldd     2,x
        std     <sp
        ldd     4,x
        std     <cw
        ldx     <rp             first column's line: no join at the left end
        ldb     ,x
        ldx     <ry
        lda     b,x
        sta     <py
        lda     #NCH
        sta     <jcol
hd3     ldx     <rp             h of this column
        ldb     ,x+
        stx     <rp
        ldx     <ry             A = its line
        lda     b,x
        ldx     <sp             first cell, width
        ldb     ,x+
        stb     <xa
        ldb     ,x+
        stb     <wc
        stx     <sp
        tst     <wc
        beq     hd9             column too narrow in this row: skipped
        ldb     <py             join: from the previous column's line
        sta     <py
        stb     <bt
        cmpa    <bt
        bls     hd4             A = top, bt = bottom
        sta     <bt
        tfr     b,a
hd4     ldx     #hz
        ldb     <xa
        abx
        bsr     hspan
        dec     <wc
        beq     hd9
hd5     leax    1,x             rest of the segment at this column's line
        inc     <xa
        lda     <py
        sta     <bt
        bsr     hspan
        dec     <wc
        bne     hd5
hd9     dec     <jcol
        bne     hd3
        inc     <krow
        lda     <krow
        cmpa    #NR
        lbne    hd1
        rts

* hspan: cell xa, lines A (top) .. bt (bottom); X -> hz[xa].
* Draws the part above the horizon and lowers the horizon to A.
hspan   ldb     ,x              visible bottom = min(bt, hz-1)
        decb
        cmpb    <bt
        bhs     hs1
        stb     <bt
hs1     cmpa    <bt
        bhi     hs9             nothing visible
        sta     ,x
        pshs    x
        ldu     <ep
        cmpu    #EPMAX
        bhs     hs8             erase list full
        ldx     #lt             X = cell address on line A
        tfr     a,b
        abx
        abx
        ldx     ,x
        ldb     <xa
        lslb
        abx
        ldb     <bt
        pshs    a
        subb    ,s+
        incb                    lines
        ldy     <cw
hs2     sty     ,x
        stx     ,u++
        leax    160,x
        decb
        bne     hs2
        stu     <ep
hs8     puls    x
hs9     rts

*************************************************************
        include tables.inc
jobtab  rmb     8*NCOL
hz      rmb     80
hist    rmb     NR*NCH
barbuf  rmb     2*NCOL

        end     start
