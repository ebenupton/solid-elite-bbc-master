\ ******************************************************************************
\
\ frame.asm - the double-buffered filled renderer's frame layer
\
\ Lives in sideways RAM bank GFXBANK (paged in only for the duration of a call,
\ via GCALL in main RAM). Elite's drawing primitives, when QQ11 = 0 (the space
\ view, the title screen and the death screen: the only screens that draw
\ ships), record what they would have drawn into the display list here; FRAME
\ (called once per main-loop iteration) renders the list into the back buffer
\ and asks the IRQ to show it at the next vertical sync.
\
\ Entry points are reached through the jump table at the start of the bank,
\ GT_* indices below, by LDX #GT_xxx : JSR GCALL.
\
\ ******************************************************************************

\ Entry points are called from main RAM through the G_* stubs (see
\ gstubs.asm), which page this bank in and Elite's bank back afterwards,
\ preserving A, X, Y and C on entry.

FZ = &D2                \ &D2-&E1
fz_p    = FZ            \ general pointer (2)
fz_q    = FZ+2          \ second pointer (2)
fz_dl   = FZ+4          \ ship's XX2 copy (2)
fz_v3   = FZ+6          \ general pointer (2), used by the text overlay
fz_ft   = FZ+8          \ face list pointer (2)
fz_nm   = FZ+10         \ general pointer (2), used by the text overlay
fz_dt   = FZ+10         \ ship's fin / detail list pointer (2)
fz_i    = FZ+12
fz_n    = FZ+13
fz_t    = FZ+14
fz_u    = FZ+15

\ ------------------------------------------------------------------------------
\ State
\ ------------------------------------------------------------------------------

\ Shared with the IRQ handler and Elite (in the glue area, gfx-gvars.asm):
\ GMODE (bit 7 set = space mode, double buffered), GFRONT (0/1 buffer
\ displayed), GFLIP (non-zero = flip pending to GPEND), GPEND, GFORCE
\ (non-zero = draw directly even though QQ11 = 0), GSIGHT, GLASV.

.F_BACK     EQUB 1      \ the buffer being drawn (the one not displayed)
.F_TCH      SKIP 24     \ per text row: bit b set (P) = the row changed since
                        \ buffer b's text steps last ran on it (whole in a
                        \ page: f_text1 reads it every frame, by row)
ASSERT HI(F_TCH) = HI(F_TCH + 23)

.F_NSHIP    EQUB 0      \ ships recorded this frame
.F_STYP     SKIP MAXSH  \ ship type
.F_SNF      SKIP MAXSH  \ number of faces
.F_SPL      SKIP MAXSH  \ the ship's faces' levels in F_SR (F_SHIP)
.F_SPH      SKIP MAXSH
.F_ORD      SKIP MAXSH  \ draw order (indices, far to near)
.F_SX4      SKIP MAXSH  \ LL9's XX4 (vertex visibility cut-off)
.F_DLP      EQUW F_SR   \ next free byte in F_SR

.F_NLINE    EQUB 0      \ enemy laser beams recorded this frame
.F_LX0      SKIP MAXLN
.F_LY0      SKIP MAXLN
.F_LX1      SKIP MAXLN
.F_LY1      SKIP MAXLN

.F_NDOT     EQUB 0      \ dots recorded this frame: distant ships and
.F_DX       SKIP MAXDT  \ explosion clouds, at most one per ship slot
.F_DY       SKIP MAXDT  \ (F_SHPPT: x, y, &80 + the ship type; F_CLOUD:
.F_DC       SKIP MAXDT  \ INF, the slot)


.F_PLON     EQUB 0      \ planet disc recorded this frame
.F_PLX      EQUW 0      \ centre x (16-bit signed screen)
.F_PLY      EQUW 0      \ centre y
.F_PLR      EQUB 0      \ radius
.F_PLT      EQUB 0      \ planet type


\ ------------------------------------------------------------------------------
\ Fixed colours (even-row byte, odd-row byte), by index
\ ------------------------------------------------------------------------------

FC_BLACK = 0
FC_LASER = 1            \ our laser beams
FC_ELASER = 2           \ enemy laser beams
FC_PLINE = 3            \ planet meridians / craters
FC_PART = 4             \ explosion particles
FC_SIGHT = 5            \ laser sights
FC_STAR = 6             \ stardust (logical colour; stars use a solid ink)

FC_PARTB = &FF          \ (the particles' colour byte: F_PDOT)
.F_CPE
 EQUB &00, &FF, &F0, &0F, FC_PARTB, &0F, &FF
F_CPO = F_CPE           \ (the odd rows' bytes are the even rows')

\ F_INIT: one-off initialisation (called by the loader / startup) is in F_SR
\ (elite-gfx.asm), which it leaves to the ship records.

\ ------------------------------------------------------------------------------
\ Text map: 24 rows x 32 columns of desired characters (F_TM). A cell holds
\ its character (&20-&7F), or 0, or, once cleared, &80 + the character it
\ had (empty, remembering it), or &80 (empty: f_drule's mark for a cell a
\ buffer may show anything in). F_TMR counts each row's non-empty cells.
\ F_TCH holds, per row, bit b (P) for buffer b: the row has changed since
\ buffer b's text steps last ran on it. Nothing else records what a buffer
\ shows; between frames, for each buffer b and row:
\
\   * P clear: b shows exactly the row's characters (nothing in an empty
\     cell);
\   * P set: a cell holding c or &80 + c shows c or nothing, one holding 0
\     nothing, one holding &80 anything.
\
\ A cell given a different character (not into an empty, never-shown cell,
\ not its remembered one: f_char1) is erased at once in both buffers' next
\ frames, through their dirty extents (f_mark). A buffer's text steps, in a
\ row with P set, erase each cell with bit 7 set (f_text1), draw every
\ character (f_text2) and clear P; elsewhere they redraw only the
\ characters something was drawn over this frame. So a cell cleared and
\ given its character back (TT66 and a view's title) is left alone in both
\ buffers, as with the original's shown maps. Once both buffers have erased
\ a cleared cell it holds 0 (f_text1). A buffer's screen cleared (TTX66,
\ f_b0new) shows nothing: right for any P, as everything in the map since
\ (the screen's text) set P.
\
\ Outside record and space mode CHPR draws into shadow RAM (buffer 1) and
\ the map changes only so that buffer 0 (main RAM, the last space-mode
\ frame: f_enter) knows what of its text the screen's text has overprinted
\ (f_drule), with one exception: the first DLMAX characters after a screen
\ clear are noted (f_dlx/f_dly/f_dlk, f_dlog) and given to the map at the
\ first change in record or space mode (f_sync), as the screens that carry
\ on in record mode without a TT66 (DEATH's and TITLE's TT66 13, then QQ11
\ = 0; the briefing's LL9B) have drawn at most TTX66K's hyperspace
\ countdown (ee3: three characters) directly, which then stays on the
\ screen (docs/renderer.md, "The text map").
\ ------------------------------------------------------------------------------

DLMAX = 3               \ (TTX66K's ee3: TT11, three digits)

\ f_cell: X = column, Y = row -> the map accessors f_tmld/f_tmst patched to
\ its cell (row*32 + column)

.f_cell
 TYA
 LSR A
 LSR A
 LSR A
 STA f_tmld+2           \ row DIV 8 = high byte of row*32
 TYA
 ASL A
 ASL A
 ASL A
 ASL A
 ASL A                  \ (row MOD 8) * 32
 STX f_tmld+1
 ORA f_tmld+1
 CLC
 ADC #LO(F_TM)
 STA f_tmld+1
 STA f_tmst+1
 LDA f_tmld+2
 ADC #HI(F_TM)
 STA f_tmld+2
 STA f_tmst+2
 RTS

.f_row  EQUB 0
.f_tbit EQUB 0          \ this frame's buffer's bit in F_TCH (1 or 2)
.f_obit EQUB 0          \ and the other buffer's
.f_tany EQUB 0          \ bit b (as F_TCH's): a row has changed for buffer b
                        \ (both set with any F_TCH, f_tchs; b's cleared by
                        \ its frame, which leaves no row changed for it)
.f_tlo  EQUB &FF        \ the rows the text steps look at, f_tlo to f_thi
.f_thi  EQUB 0          \ (none: &FF, 0): every row with a character or
.f_thn  EQUB 0          \ changed (f_tchs widens them; a frame after which
                        \ no row is changed for either buffer narrows them
                        \ to the rows with characters: f_text2, f_thn the
                        \ topmost it saw)

\ f_tchs: text row X has changed, for both buffers (F_TCH): their text
\ steps have work, and look at the row. A = 3; X, Y kept

.f_tchs
 LDA #3
 STA F_TCH,X
 STA f_tany
 CPX f_tlo
 BCS P%+5
 STX f_tlo
 CPX f_thi
 BCC P%+5
 STX f_thi
 RTS

\ f_char1 (F_CHAR, frame_cold.asm; f_sync): character A into the cell at
\ column X, row Y. EOR semantics like the original: printing the same
\ character again removes it.

.f_char1
 CPY #24
 BCS fch9
 CPX #32
 BCS fch9
 STY f_row
 STX f_tcol
 STA f_tmp
 JSR f_cell
 JSR f_tmget            \ X = the cell
 BEQ fch1               \ empty, never shown: store the character
 TXA
 BMI fch3
 CMP f_tmp
 BEQ fch2               \ the same character: remove it
 JSR f_eor              \ the one this cell's character replaced since the
 BCS fch8               \ frame: EOR takes it out again, the cell is unchanged
 JSR f_mark             \ another: replace it (erased in both buffers)
 BRA fch4
.fch3
 AND #&7F               \ cleared: the character it remembers is shown as it
 CMP f_tmp              \ was; another is drawn over an erased cell
 BEQ fch1
 JSR f_mark
.fch1
 LDX f_row
 INC F_TMR,X
.fch4
 LDA f_tmp
 JSR f_tmst
 BRA fch8
.fch2
 JSR f_tmclr
 LDX f_row
 DEC F_TMR,X
.fch8
 LDX f_row
 JMP f_tchs
.fch9
 RTS

\ f_eor: character f_tmp printed over the cell at f_tcol, f_row, which holds
\ another, A. CHPR draws by EOR, and TT107 prints the countdown's next
\ number over the current one and then the current one again, to take it
\ out: so when a cell was given its character over f_tmp since the last
\ frame, printing f_tmp again leaves the cell as it is (C set). Otherwise
\ (C clear) the replacement of A is noted in a ring of RPN cells (the
\ countdown replaces at most three at a time; f_text1 forgets them).

RPN = 4

.f_eor
 STA f_eok
 LDX f_rpn
 CPX #RPN+1
 BCC P%+4
 LDX #RPN
.feo1
 DEX
 BMI feo4
 LDA f_rpr,X
 CMP f_row
 BNE feo1
 LDA f_rpc,X
 CMP f_tcol
 BNE feo1
 LDA f_rpk,X
 CMP f_tmp
 BNE feo1
 LDA #&FF               \ (taken out: forgotten)
 STA f_rpr,X
 SEC
 RTS
.feo4
 LDA f_rpn
 INC f_rpn
 BNE P%+5
 DEC f_rpn              \ (saturates at 255)
 AND #RPN-1
 TAX
 LDA f_row
 STA f_rpr,X
 LDA f_tcol
 STA f_rpc,X
 LDA f_eok
 STA f_rpk,X
 CLC
 RTS

.f_rpn  EQUB 0          \ cells noted since the last frame (to 255)
.f_rpr  SKIP RPN        \ their rows (&FF: none), columns and replaced
.f_rpc  SKIP RPN        \ characters
.f_rpk  SKIP RPN
.f_eok  EQUB 0

.f_tmclr                \ the cell (not empty) cleared: it remembers its
 JSR f_tmget            \ character, which each buffer shows or not as before
 TXA
 ORA #&80
.f_tmst
 STA F_TM               \ patched
 RTS

.f_tmget
.f_tmld
 LDX F_TM               \ patched; sets Z and N on the content
 RTS

.f_ysav EQUB 0
.f_tmp  EQUB 0

\ f_mark: the cell at column f_tcol, row f_row is given a character where a
\ buffer may show another: erase it in both buffers' next frames (buffer 0's
\ only while f_mk0 is set, f_sync), as f_text1's erases do there: its
\ pixels, clipped to the space views' clip window (x 2..253,
\ y 1..191, F_FRAME), into the buffer's dirty extents (R_DIRTYLb/R_DIRTYRb,
\ main RAM), its pixel rows no longer kept in it (KF bit b,
\ gfx-raster_kept.asm), and the rows noted (f_mrt/f_mrb) for f_text1 to
\ give to the rasteriser's dirty row range (R_PRDYT/R_PRDYB, bank 5)

.f_mark
 LDA f_tcol
 ASL A
 ASL A
 ASL A
 PHA
 CMP #2
 BCS P%+4
 LDA #2
 STA fmk_l+1
 PLA
 ORA #7
 CMP #254
 BCC P%+4
 LDA #253
 STA fmk_r+1
 LDA f_row
 ASL A
 ASL A
 ASL A
 STA fmk_y+1            \ the cell's pixel rows 8r .. 8r + 7 (8r + 8: fmk_e)
 ADC #8                 \ (C = 0: r <= 23)
 STA fmk_e+1
 LDX #0                 \ buffer 0, then 1
.fmk0
 LDA fbp_dl,X
 STA fmk_d1+2
 STA fmk_d2+2
 LDA fbp_dr,X
 STA fmk_d3+2
 STA fmk_d4+2
 LDA fmk_kb,X
 STA fmk_k+1
.fmk_y
 LDY #0                 \ patched: 8r
 BNE P%+3               \ (row 0: from y = 1)
 INY
 TYA
 CMP f_mrt,X
 BCS P%+5
 STA f_mrt,X
.fmk1
.fmk_l
 LDA #0                 \ patched: the cell's left end
.fmk_d1
 CMP R_DIRTYL0,Y        \ patched
 BCS P%+5
.fmk_d2
 STA R_DIRTYL0,Y        \ patched
.fmk_r
 LDA #0                 \ patched: its right end
.fmk_d3
 CMP R_DIRTYR0,Y        \ patched
 BCC P%+5
.fmk_d4
 STA R_DIRTYR0,Y        \ patched
 LDA KF,Y
.fmk_k
 AND #0                 \ patched: not buffer X's bit
 STA KF,Y
 INY
.fmk_e
 CPY #0                 \ patched: 8r + 8
 BCC fmk1
 DEY
 TYA
 CMP f_mrb,X
 BCC P%+5
 STA f_mrb,X
 INX
 CPX #2
 BCS fmk9
 LDA f_mk0
 BEQ fmk0
.fmk9
 RTS

.fmk_kb EQUB &FE, &FD   \ (KF: bit b for buffer b, gfx-tramp.asm's tkbit)
.f_mrt  EQUB 255, 255   \ per buffer: the pixel rows f_mark has marked since
.f_mrb  EQUB 0, 0       \ its last frame (top 255: none)
.f_mk0  EQUB 0          \ non-zero: f_mark leaves buffer 1 alone

\ f_delchar0 (F_DELCHAR, frame_cold.asm): clear the text map cell at X =
\ column, Y = row

.f_delchar0
 STY f_ysav
 CPY #24
 BCS fdc9
 CPX #32
 BCS fdc9
 STY f_row
 JSR f_cell
 JSR f_tmget
 BEQ fdc9
 BMI fdc9
 JSR f_tmclr
 LDX f_row
 DEC F_TMR,X
 JSR f_tchs
.fdc9
 LDY f_ysav
 RTS

\ f_clrtext0 (F_CLRTEXT, frame_cold.asm; f_direct0): clear text map rows X
\ to Y inclusive (each cell remembers its character; a row with no
\ character is left as it is). Y is kept

.f_clrtext0
 STY f_ysav
 STY f_tmp
.fct1
 STX f_row
 LDA F_TMR,X            \ (an empty row is clear already)
 BEQ fct6
 LDY f_row
 LDX #0
 JSR f_cell             \ f_tmst -> start of row
 LDA f_tmst+1
 STA fct3+1
 STA fct4+1
 LDA f_tmst+2
 STA fct3+2
 STA fct4+2
 LDY #31
.fct3
 LDA F_TM,Y             \ patched
 BEQ fct5
 ORA #&80
.fct4
 STA F_TM,Y             \ patched
.fct5
 DEY
 BPL fct3
 LDX f_row
 STZ F_TMR,X
 JSR f_tchs
.fct6
 INX
 CPX #24
 BCS fct9
 CPX f_tmp
 BCC fct1
 BEQ fct1
.fct9
 LDY f_ysav
 RTS

\ ------------------------------------------------------------------------------
\ f_direct0 (F_DIRECT, frame_cold.asm): the screen is about to be cleared and
\ drawn directly (TT66): cancel double buffering, show and access main RAM.
\ ------------------------------------------------------------------------------

.f_direct0              \ (Master port: direct mode shows shadow RAM, where
 SEI                    \ Master's own drawing goes, buffer 1)
 LDA #0
 STA GMODE
 STA GFLIP
 STA GSIGHT
 STA GLASV
 LDA #1
 STA GFRONT
 TSB &FE34              \ ACCCON D = 1: show shadow RAM (X as it is)
 CLI
 LDX #0                 \ the text map cleared (Y is kept)
 LDY #23
 JSR f_clrtext0
 LDA #0
 LDX #NDSTAR-1          \ the stars will be re-recorded too (and no
.fdi1                   \ direct-mode stars noted: F_DSS)
 STA R_SS,X
 STA F_DSS,X
 DEX
 BPL fdi1
 RTS

\ ------------------------------------------------------------------------------
\ Recorders (called during the main loop; must only touch Elite variables they
\ are documented to read, and preserve Y)
\ ------------------------------------------------------------------------------

\ F_SHIP: record the ship LL9 is drawing, before it projects the vertices
\ (H_LL42, at part 6): its type (TYPE, or DOD for the Dodo station, whose
\ slot is SST's: GTYPE), faces (GNF) and vertex cut-off
\ (XX4), its faces' levels in F_SR (XX2 as part 5 left it, then L_REC:
\ gfx-light.asm), and in F_RP, a field to an array of MAXSH, its place
\ (INWK 0-8: the sort's z is INWK 6-7, F_SZL and F_SZH), its orientation as
\ part 3 scaled it (XX16) and its blueprint (XX0): all that part 6 (LL42 on)
\ reads, which the frame runs for it (f_proj). A ship slot is recorded at
\ most once a frame, and a ship has at most 15 faces: F_SR holds MAXSH sets
\ of levels.

.F_SHIP
 STY f_ysav
 LDX F_NSHIP
 CPX #MAXSH
 BCC P%+5
 JMP fsh9
 FOR k, 0, 8
  LDA INWK+k
  STA F_RP+k*MAXSH,X
 NEXT
 FOR k, 0, 19           \ (XX16 and XX0 are one block)
  LDA XX16+k
  STA F_RP+(9+k)*MAXSH,X
 NEXT
 LDA F_DLP
 STA F_SPL,X
 STA fsh2+1
 LDA F_DLP+1
 STA F_SPH,X
 STA fsh2+2
 LDA TYPE               \ the faces' type: the station's slot holds the
 CMP #SST               \ Coriolis or the Dodo (NWSPS), whose faces are
 BNE fsh0               \ type DOD's
 LDY GNF                \ the station with none of its faces visible: we are
.fsi1                   \ inside it, past the plane of its slot's face, in the
 LDA XX2-1,Y            \ last iterations before docking (docking needs |x|,
 BNE fsi8               \ |y| and z under 128; the slot's face is 160 out, the
 DEY                    \ Dodo's 196), and it draws nothing: then the frame
 BNE fsi1               \ plots no stars (the count at ff_stars, which f_reset
 STA ff_stars+1         \ puts back) and draws no sun (fpl1, as the station is
.fsi8                   \ recorded before the sun, parked after the ship slots)
 LDA #SST
 LDY XX0
 CPY #LO(SHIP_DODO)
 BNE fsh0
 LDY XX0+1
 CPY #HI(SHIP_DODO)
 BNE fsh0
 LDA #DOD
.fsh0
 STA GTYPE              \ (L_REC reads it)
 STA F_STYP,X
 LDA GNF
 STA F_SNF,X
 LDA XX4
 STA F_SX4,X
 LDY #0
 LDX GNF
 BEQ fsh3
.fsh1
 LDA XX2,Y
.fsh2
 STA &FFFF,Y            \ patched
 INY
 DEX
 BNE fsh1
 LDA GTYPE              \ Master port: the alloy plate's one face has no
 CMP #PLT               \ normal, so LL9 never marks it visible: fill it from
 BNE fsh3               \ both sides (no winding cull)
 LDA fsh2+1
 STA fsh8+1
 LDA fsh2+2
 STA fsh8+2
 LDA #1
.fsh8
 STA &FFFF              \ patched: the XX2 copy's first byte
.fsh3
 JSR L_REC              \ the faces' levels into the XX2 copy (gfx-light.asm,
                        \ main RAM: game context; Y is kept)
 TYA                    \ (Y = nf)
 CLC
 ADC fsh2+1
 STA F_DLP
 LDA fsh2+2
 ADC #0
 STA F_DLP+1
 INC F_NSHIP
.fsh9
 LDY f_ysav
 RTS
ASSERT XX0 = XX16 + 18

\ F_PDOT: a particle of the frame's PTCLS (f_dots; H_DOT, G_PDOT), at
\ X = x, A = y, its size from ZZ as PIXEL's (a dash for ZZ >= 80, a
\ double-height dash below), in the particles' colour, with ACCCON X as the
\ frame has it (GPX: set when the back buffer is shadow RAM) round the
\ rasteriser's call (the cloud is drawn with it clear: PTCLS reads FMLTU,
\ main RAM above &3000). PTCLS keeps K3, which is the rasteriser's RZ_PP ..
\ RZ_Y (&14-&17), and FMLTU's P is R_CT

.F_PDOT
 TAY
 LDA K3
 PHA
 LDA K3+1
 PHA
 LDA K3+2
 PHA
 LDA K3+3
 PHA
 LDA #FC_PARTB
 STA R_COLE
 STA R_COLO
 LDA GPCT
 STA R_CT
 LDA GPX                \ the back buffer (ACCCON X as the frame had it)
 TSB &FE34
 LDA ZZ
 CMP #80
 LDA #3
 BCC P%+3
 DEC A
 JSR T_DOT
 LDA #4
 TRB &FE34
 PLA
 STA K3+3
 PLA
 STA K3+2
 PLA
 STA K3+1
 PLA
 STA K3
 RTS

\ F_PLANET: record the planet: centre (K3, K4) 16-bit, radius K, TYPE

.F_PLANET
 LDA TYPE
 LSR A
 BCS fpl1
 LDA K3
 STA F_PLX
 LDA K3+1
 STA F_PLX+1
 LDA K4
 STA F_PLY
 LDA K4+1
 STA F_PLY+1
 LDA K
 STA F_PLR
 LDA TYPE
 STA F_PLT
 LDA INWK+8             \ the planet's z is 24-bit, and a ship drawn with
 BEQ P%+4               \ faces is nearer than 4096: a planet 65536 or more
 LDA #&FF               \ away is held as z_hi = &FF, further than any such
 ORA INWK+7             \ ship (with INWK+7 alone, a planet 65536-69631 away
                        \ hid the station in front of it on a docking run)
 STA F_PLZH
 LDA INWK+6
 STA F_PLZL
 LDA #&FF
 STA F_PLON
 RTS

.F_PLZH EQUB 0          \ the planet's z (hi, lo), for hiding ships behind it
.F_PLZL EQUB 0
.fpl1                   \ the sun
 LDA K3
 STA F_SUX
 LDA K3+1
 STA F_SUX+1
 LDA K4
 STA F_SUY
 LDA K4+1
 STA F_SUY+1
 LDA K
 STA GSUNR
 LDA ff_stars+1         \ (none inside the station, F_SHIP: its disc goes as a
 STA GSUNON             \ disc that has left the screen does, and no flare)
 RTS

\ ------------------------------------------------------------------------------
\ F_FRAME: render this frame's display list into the back buffer and queue a
\ flip. Called once per main-loop iteration (after M%), and per title-screen
\ iteration.
\ ------------------------------------------------------------------------------

.F_FRAME
 STY f_ysav
 LDA QQ11
 BEQ ff1
 JSR T_KOFF             \ (no kept rows: docs/renderer.md)
 JMP f_reset            \ not a space view: just forget what was recorded

 \ Port (the CPC port's census, made on this code): of &06-&27, the game
 \ reads none of SC (&0A, &0B), P (&0C-&0E), COL (&11) and K3+2..K3+9
 \ (&16-&1D) after the frame returns before writing it, so those are not
 \ kept; K3 and K3+1, K4 (SHPPT reads K3+1 and K4 that PROJ's overflow exit
 \ leaves) and the rest are. FPOISON (a test build) poisons the others at
 \ the frame's end instead, to show that nothing reads them

.ff1                    \ (G_FRAME has run L_SUN, the light for the next
                        \ iteration's ships, in game context)

 \ keep the zero page the rasteriser uses (&06-&27) and the frame layer's
 \ (&D2-&E1, but for FZ+2, LSX, which the game no longer reads), unrolled,
 \ in f_zsv, not on the stack: the frame's ship projection puts the
 \ vertices in XX3, page 1 from &0100, under the stack
 \ (2-build-files/records/stack.mjs)
 FOR z, &06, &27
 IF NOT((z >= &0A AND z <= &0E) OR z = &11 OR (z >= &16 AND z <= &1D))
  LDA z
  STA f_zsv + z - &06
 ENDIF
 NEXT
 FOR z, 0, 15
 IF z <> LSX - FZ
  LDA FZ + z
  STA f_zsv + &22 + z
 ENDIF
 NEXT

 BIT GMODE
 BMI ff5
 JSR f_enter2           \ first space-mode frame since the screen was cleared
                        \ (f_enter, with frame_cold.asm's direct-mode fix-ups)

.ff5                    \ (what touches no screen memory goes before the wait)
 JSR f_bufpatch
 LDA #2                 \ the clip window inside the border (the zero page
 STA R_CL               \ copy is Elite's between frames)
 LDA #253
 STA R_CR
 LDA #1
 STA R_CT
 LDA #191
 STA R_CB
 LDA F_BACK              \ K mode: kept solid rows (gfx-raster_kept.asm)
 JSR T_KFRAME
 LDA F_BACK
 JSR T_SETBUF
 JSR f_text1            \ text cells to be erased: background them (old dirty)
 JSR f_sight1           \ and the sights, if they have gone
 LDA F_NSHIP            \ the ships in their order, the first one projected
 BEQ P%+10              \ (f_sort, f_proj0)
 LDA #&FF
 STA f_pj
 JSR f_sort

.ff2
 LDA GFLIP              \ wait for the previous flip, so the back buffer is
 BNE ff2                \ no longer on screen

 LDA F_BACK             \ let the CPU see the back buffer at &4000-&6FFF
 BEQ ffb0               \ (Master port: ACCCON X only, D is the IRQ's: the
 LDA #4                 \ front buffer, and shadow RAM for the dashboard)
 TSB &FE34
.ffb0

 JSR T_STARERASE        \ undo last time's stars in this buffer
 JSR f_discs            \ the disc layer (sun or planet), incremental
 JSR f_disc2            \ the other disc, if both are on screen (incremental)
.ff_lin                 \ (F_HANGAR points this call at f_hback for its frame)
 JSR f_lines            \ planet meridians, craters, enemy lasers
 LDA F_NSHIP            \ filled ships, far to near (none in most frames:
 BEQ P%+5               \ the call skipped, as each of these three; what
 JSR f_ships            \ they would leave in fz_i and X is not read)
 BIT KMODE              \ (K mode: the kept rows still pending blacked)
 BPL P%+5
 JSR T_KCOMMIT
 LDA F_NDOT             \ particles, distant ships
 BEQ P%+5
 JSR f_dots
 LDA GLASV              \ our laser beams
 BEQ P%+5
 JSR f_lasers
 JSR f_flt              \ the lens flare (gfx-flare6.asm), then the text on top
 JSR f_sight2           \ and the sights
.ff_stars               \ (the count is 0 inside the station: F_SHIP)
 LDA #NOST+1            \ stardust, on black only (last: erasing it next
 STA R_SN               \ time restores black, so it needs no WL/WR): stars
 LDA F_SLV+16           \ 1..NOST (NOSTM is only ever NOST = 20), recorded by
 CMP #&80               \ the hooks straight into R_SX/R_SY/R_SS (R_SS = 0:
 BEQ ffs1               \ none); with a docking slot filled this frame,
 JSR f_slot             \ f_slot (gfx-frame_cold.asm) plots them
 BRA ff_stars9
.ffs1
 JSR T_STARPLOT
.ff_stars9              \ (the frame's drawing done: the harness's frame end)

 BIT f_gz               \ the game's zero page back, if the frame ran game
 BPL P%+5               \ code (f_gkeep)
 JSR f_gback

 FOR z, 0, 15            \ restore the zero page (kept at ff1)
 IF z <> LSX - FZ
  LDA f_zsv + &22 + z
  STA FZ + z
 ENDIF
 NEXT
 FOR z, &06, &27
 IF NOT((z >= &0A AND z <= &0E) OR z = &11 OR (z >= &16 AND z <= &1D))
  LDA f_zsv + z - &06
  STA z
 ELIF FPOISON
  LDA #&A5               \ (a test build: the bytes not kept poisoned)
  EOR MCNT
  STA z
 ENDIF
 NEXT

 LDA #4                 \ CPU back to main RAM, and flip at the next vsync
 TRB &FE34
 LDA #%00000010         \ (Master port: with only the vsync interrupt masked
 STA &FE4E              \ in IER, as H_VSYNC reads GPEND and GFLIP; the timer 1
 LDA F_BACK             \ interrupt at the dashboard split must not be held
 STA GPEND              \ off)
 EOR #1
 STA F_BACK
 LDA #&FF
 STA GFLIP
 LDA #%10000010
 STA &FE4E

.f_reset
 LDA #&80               \ no docking slot (f_poly2 records one, f_slot uses it)
 STA F_SLV+16
 LDA #NOST+1            \ and not inside the station (F_SHIP)
 STA ff_stars+1
.f_lists                \ (F_DIRECT: 6-harness/mfbcmp.mjs counts frames at f_reset)
 LDA #0                 \ empty the per-frame lists
 STA GLASV              \ (Master port: the beams show for one frame per LASLI)
 STA f_bomb             \ (and no bomb bolt yet)
 STA F_NSHIP
 STA F_NLINE
 STA F_NDOT
 STA F_PLON
 STA GSUNON
 LDA #LO(F_SR)
 STA F_DLP
 LDA #HI(F_SR)
 STA F_DLP+1
 LDY f_ysav
 RTS


\ f_enter: switch from direct drawing to double buffering. Main RAM (buffer
\ 0) has just been cleared by TT66 and holds the border; shadow RAM (buffer 1)
\ still holds the last frame of the previous space-mode session, which its
\ rasteriser state, disc colour and shown-text map still describe exactly
\ (direct mode only ever writes main RAM), so it is left alone and repaired
\ incrementally by its next frame. Only the border is copied across.

.f_enter
                        \ Master port: direct mode draws into shadow RAM (buffer
                        \ 1), which TTX66 has just cleared and given its border:
                        \ forget buffer 1's state. Main RAM (buffer 0) still
                        \ holds the last frame of the previous space-mode
                        \ session, which its rasteriser state, disc colour and
                        \ shown-text map still describe (direct mode never
                        \ writes main RAM), so it is left alone and repaired
                        \ incrementally by its next frame; only the border is
                        \ copied across (main RAM has none after F_INIT)
 LDA #HI(&4000)         \ copy byte columns 0 and 63 of every line, and the
 STA fen1+2             \ whole of line 0, from shadow RAM to main RAM
 STA fen2+2
 LDA #HI(&41F8)
 STA fen5+2
 STA fen6+2
.fen0
 LDA #4
 TSB &FE34              \ X = 1: shadow RAM
 LDX #7
.fen1
 LDA &4000,X            \ column 0, lines 0-7 of this character row
 STA F_HW,X
.fen5
 LDA &41F8,X            \ column 63
 STA F_HW+8,X
 DEX
 BPL fen1
 LDA #4
 TRB &FE34              \ X = 0: main RAM
 LDX #7
.fen3
 LDA F_HW,X
.fen2
 STA &4000,X
 LDA F_HW+8,X
.fen6
 STA &41F8,X
 DEX
 BPL fen3
 LDA fen1+2
 CLC
 ADC #2
 STA fen1+2
 STA fen2+2
 ADC #1
 STA fen5+2
 STA fen6+2
 CMP #&71
 BNE fen0
 LDA #4
 TSB &FE34
 LDX #0                 \ line 0: bytes 0, 8, 16, ... (every 8th byte of
.fen7                   \ pages &40 and &41)
 LDA &4000,X
 STA F_HW,X
 LDA &4100,X
 STA F_HW2,X            \ (F_HW, F_HW2: 512 bytes; rebuilt after)
 TXA
 CLC
 ADC #8
 TAX
 BNE fen7
 LDA #4
 TRB &FE34
.fen8
 LDA F_HW,X
 STA &4000,X
 LDA F_HW2,X
 STA &4100,X
 TXA
 CLC
 ADC #8
 TAX
 BNE fen8

 LDA #1                 \ buffer 1's state: empty (TTX66 blacked it)
 STA F_BACK
 STZ F_SGS+1
 JSR T_SETBUF
 JSR T_RESETBUF
 LDA #&FF
 STA F_DCOL+1
 STA f_mrt+1            \ (and no cells f_mark erased: its text shows nothing,
 STZ f_mrb+1            \ right for any F_TCH: the text map, frame.asm)
 STZ F_BACK             \ buffer 1 is on show: draw into buffer 0 first
 STZ GFLIP
 LDA #&80
 STA GMODE
 RTS


\ ------------------------------------------------------------------------------
\ Zero page used by the frame layer during F_FRAME (saved and restored along
\ with the rasteriser's &06-&27): Elite's XX2/K3/K4 workspace, dead between
\ main-loop iterations.
\ ------------------------------------------------------------------------------


\ ------------------------------------------------------------------------------
\ Buffer-dependent operands: f_bufpatch points this layer's accesses to the
\ current buffer's rasteriser arrays (R_DIRTYLb etc.).
\ ------------------------------------------------------------------------------

MACRO FPATCH lab, a0, a1
 LDA F_BACK
 BNE P%+14
 LDA #LO(a0)
 STA lab+1
 LDA #HI(a0)
 STA lab+2
 BNE P%+12
 LDA #LO(a1)
 STA lab+1
 LDA #HI(a1)
 STA lab+2
ENDMACRO

.f_bufpatch             \ (each array's two copies differ only in the high byte)
 LDX F_BACK
 LDA fbp_dl,X
 STA fdc_dl1+2
 STA fdc_dl2+2
 STA ft_wd1+2
 STA fsw_d1+2
 INC A                  \ (f_sight2's rows SGY-SGOUT-1 .. SGY+SGOUT+1 are in
 STA fsg_dl1+2          \ the next page: asserted there)
 STA fsg_dl2+2
 LDA fbp_dr,X
 STA fdc_dr1+2
 STA fdc_dr2+2
 STA ft_wd2+2
 STA fsw_d2+2
 INC A
 STA fsg_or+2
 STA fsg_or2+2
 STA fsg_dr1+2
 STA fsg_dr2+2
 LDA fbp_ol,X
 STA fdc_ol+2
 LDA fbp_or,X
 STA fdc_or+2
 RTS
.fbp_dl EQUB HI(R_DIRTYL0), HI(R_DIRTYL1)
.fbp_dr EQUB HI(R_DIRTYR0), HI(R_DIRTYR1)
.fbp_ol EQUB HI(R_DISCL0), HI(R_DISCL1)
.fbp_or EQUB HI(R_DISCR0), HI(R_DISCR1)
ASSERT LO(R_DIRTYL0) = LO(R_DIRTYL1) AND LO(R_DIRTYR0) = LO(R_DIRTYR1)
ASSERT LO(R_DISCL0) = LO(R_DISCL1) AND LO(R_DISCR0) = LO(R_DISCR1)

\ ------------------------------------------------------------------------------
\ The disc layer
\ ------------------------------------------------------------------------------

\ f_discs: choose which of the sun and planet is the incremental disc layer
\ (the bigger one), fill R_NDISCL/R and run R_DISCROWS. f_disc2 then draws the
\ other, if any, behind it (R_DISC2).

.f_discs
 LDA #0
 STA f_lay
 STA f_sec
 LDA GSUNON             \ sun drawn by SUN this frame?
 BEQ fds2
 LDA F_PLON
 BEQ fds1               \ sun only
 LDA GSUNR
 CMP F_PLR
 BCC fds3               \ planet bigger: planet layer, sun secondary
 LDA #2
 STA f_sec              \ sun layer, planet secondary
.fds1
 LDA #1
 STA f_lay
 BNE fds4
.fds2
 LDA F_PLON
 BEQ fds4               \ neither
 LDA #2
 STA f_lay
 BNE fds4
.fds3
 LDA #2
 STA f_lay
 LDA #1
 STA f_sec
.fds4
 LDA f_lay              \ if the layer's colour differs from what this buffer
 LDX F_BACK             \ holds, nothing of the old disc is intact: fold the
 CMP F_DCOL,X           \ old disc spans into the old dirty extents
 BEQ fds5
 STA F_DCOL,X
 JSR f_discdirty
.fds5
 LDA f_lay
 BEQ fds9
 CMP #1
 BEQ fds6
 LDA #FC_PLANE          \ (the planet's colour A: the beach ball's sea)
 STA R_DCE
 LDA #FC_PLANO
 STA R_DCO
 JSR f_plrows           \ planet spans into R_NDISCL/R, R_NDT/R_NDB
 JSR f_bounds           \ and its surface detail as colour boundaries
 CLC                    \ (C clear: the disc layer, R_DISCROWS)
 JMP T_DISCROWS
.fds6
 LDA #FC_SUNE
 STA R_DCE
 LDA #FC_SUNO
 STA R_DCO
 JSR f_sunrows
 JSR f_nobounds
 CLC                    \ (C clear: the disc layer, R_DISCROWS)
 JMP T_DISCROWS
.fds9
 LDA #1                 \ no disc
 STA R_NDT
 STZ R_NDB
 STZ F_DROK             \ (R_DISCROWS empties the old rows: none are kept)
 CLC                    \ (C clear: the disc layer, R_DISCROWS)
 JMP T_DISCROWS

.f_lay EQUB 0           \ disc layer: 0 none, 1 sun, 2 planet
.f_sec EQUB 0           \ secondary disc

.f_discdirty            \ DIRTY[b][y] |= DISC[b][y] for all rows
 LDY #191
.fdd1
.fdc_ol
 LDA R_DISCL0,Y         \ patched
.fdc_dl1
 CMP R_DIRTYL0,Y        \ patched
 BCS fdd2
.fdc_dl2
 STA R_DIRTYL0,Y        \ patched
.fdd2
.fdc_or
 LDA R_DISCR0,Y         \ patched
.fdc_dr1
 CMP R_DIRTYR0,Y        \ patched
 BCC fdd3
.fdc_dr2
 STA R_DIRTYR0,Y        \ patched
.fdd3
 DEY
 CPY #&FF
 BNE fdd1
 RTS

\ f_sunrows / f_plrows: a disc's spans into R_NDISCL/R and R_NDT/R_NDB, from
\ its centre (16-bit screen coordinates) and radius (8-bit), using a cached
\ half-width table per disc (rebuilt only when the radius changes)

.f_sunrows
 LDA F_SUX
 STA f_cx
 LDA F_SUX+1
 STA f_cxh
 LDA F_SUY
 STA f_cy
 LDA F_SUY+1
 STA f_cy+1
 LDA GSUNR
 STA f_r
 CMP f_hw2r
 BEQ fsu1
 STA f_hw2r
 LDA #LO(F_HW2)
 STA fhw_st+1
 LDA #HI(F_HW2)
 STA fhw_st+2
 JSR f_hwbuild
.fsu1
 LDA #LO(F_HW2)
 STA fpr_ld+1
 STA fpr_ld2+1
 LDA #HI(F_HW2)
 STA fpr_ld+2
 STA fpr_ld2+2
 JMP f_discspans

.f_plrows
 LDA F_PLX
 STA f_cx
 LDA F_PLX+1
 STA f_cxh
 LDA F_PLY
 STA f_cy
 LDA F_PLY+1
 STA f_cy+1
 LDA F_PLR
 STA f_r
 CMP f_hwr
 BEQ fpr1
 STA f_hwr
 LDA #LO(F_HW)
 STA fhw_st+1
 LDA #HI(F_HW)
 STA fhw_st+2
 JSR f_hwbuild
.fpr1
 LDA #LO(F_HW)
 STA fpr_ld+1
 STA fpr_ld2+1
 LDA #HI(F_HW)
 STA fpr_ld+2
 STA fpr_ld2+2       \ (and on into f_discspans, which follows)

\ f_discspans: the disc's rows, as fdk_build makes them, or those it made
\ last time when nothing they depend on has changed: the same disc (its
\ half-width table), centre (f_cx, f_cxh, f_cy) and radius, the same window
\ (R_CL, R_CR, R_CT, R_CB), and no polygon since (R_POLY's edge tables share
\ R_NDISCL/R: it clears F_DROK). Rows NDT..NDB are then as fdk_build left
\ them (R_DISCROWS and f_disc2 write only the rows outside them, except
\ when they empty a buffer's old rows, a frame with no disc (fds9) or no
\ second disc (fd29), which clear F_DROK), and R_NDT and R_NDB are put back. (The planet's position, size and window are the
\ same in a quarter of the builds of the gate's run.) What changes as a disc
\ moves (the low bytes of cy and cx, and r) is compared first and, when it
\ has changed, is all that is noted, with F_DROK clear: the rest of the key
\ is noted by the next build, if the disc has not moved by then

.f_discspans
 LDA f_cy               \ cy, cx (low bytes) and r as last time? If not, the
 CMP fdk_y              \ disc has moved
 BNE fdk_mv
 LDA f_cx
 CMP fdk_x
 BNE fdk_mv
 LDA f_r
 CMP fdk_r
 BNE fdk_mv
 BIT F_DROK             \ the rest of the key noted, the rows kept?
 BPL fdk_new
 LDA f_cy+1
 CMP fdk_k
 BNE fdk_new
 LDA f_cxh
 CMP fdk_k+1
 BNE fdk_new
 LDA fpr_ld2+2          \ the half-width table (the planet's or the sun's)
 CMP fdk_k+2
 BNE fdk_new
 LDX #3                 \ the window
.fdk1
 LDA R_CL,X
 CMP fdk_k+3,X
 BNE fdk_new
 DEX
 BPL fdk1
 LDA fdk_t              \ the rows are as they were made: R_NDT and R_NDB
 STA R_NDT
 LDA fdk_b
 STA R_NDB
 RTS
.fdk_mv                 \ moved: note cy, cx and r only, no rows kept
 LDA f_cy
 STA fdk_y
 LDA f_cx
 STA fdk_x
 LDA f_r
 STA fdk_r
 STZ F_DROK
 JMP fdk_build
.fdk_new                \ not moved: make the rows, and note the rest
 JSR fdk_build
 LDA f_cy+1
 STA fdk_k
 LDA f_cxh
 STA fdk_k+1
 LDA fpr_ld2+2
 STA fdk_k+2
 LDX #3
.fdk2
 LDA R_CL,X
 STA fdk_k+3,X
 DEX
 BPL fdk2
 LDA R_NDT
 STA fdk_t
 LDA R_NDB
 STA fdk_b
 LDA #&80
 STA F_DROK
 RTS
.fdk_y EQUB 0           \ the last build's cy, cx (low bytes) and r
.fdk_x EQUB 0
.fdk_r EQUB 0
.fdk_k SKIP 7           \ the last kept rows' cy and cx (high bytes), table, window
.fdk_t EQUB 0           \ and their R_NDT and R_NDB
.fdk_b EQUB 0

.fds_none
 LDA #1
 STA R_NDT
 STZ R_NDB
 RTS

.fdk_build              \ rows of the disc (f_cx, f_cy, f_r) within the window
                        \ (every exit sets R_NDT and R_NDB)
 LDA f_cy               \ fz_p = top row = cy - r, fz_q = bottom row = cy + r
 SEC
 SBC f_r
 STA fz_p
 LDA f_cy+1
 SBC #0
 STA fz_p+1
 LDA f_cy
 CLC
 ADC f_r
 STA fz_q
 LDA f_cy+1
 ADC #0
 STA fz_q+1
 BMI fds_none           \ bottom above the screen
 BNE fdx1               \ bottom below row 255: clamp
 LDA fz_q
 CMP R_CB
 BCC fdx2
.fdx1
 LDA R_CB
 STA fz_q
.fdx2
 LDA fz_p+1             \ top
 BMI fdx3               \ above row 0: clamp
 BNE fds_none           \ below row 255
 LDA fz_p
 CMP R_CT
 BCS fdx4
.fdx3
 LDA R_CT
 STA fz_p
.fdx4
 LDA fz_q               \ empty if top > bottom
 CMP fz_p
 BCC fds_none
 STA R_NDB
 LDA fz_p
 STA R_NDT
 SEC                    \ d = top - cy (16-bit signed, |d| <= r)
 SBC f_cy
 STA fz_t
 LDA #0
 SBC f_cy+1
 STA fz_u
 LDA f_cxh             \ fast path if the whole disc is inside the window
 BEQ fds_z              \ horizontally: cx - r >= CL and cx + r <= CR
 LDA #&80               \ high byte of cx nonzero: fpr_b1 and fpr_b2 become
 BRA fds_pat            \ BRA
.fds_z
 LDA f_cx
 SEC
 SBC f_r
 BCC fds_slow
 CMP R_CL
 BCC fds_slow
 LDA f_cx
 CLC
 ADC f_r
 BCS fds_slow
 SBC R_CR               \ (C = 0) borrow iff cx + r <= CR
 BCS fds_slow
 JMP fds_fast           \ (the fast path follows the slow one, out of
                        \ branch range)
.fds_slow               \ (the disc crosses the window's side, or the screen's)
 LDA #&89               \ high byte of cx zero: fpr_b1 and fpr_b2 become
.fds_pat                \ BIT #imm (no-ops: they keep X and C)
 STA fpr_b1
 STA fpr_b2
 JMP fcs                \ the rows in pairs about cy if it can (fcs), else:
.fpr_old
 LDY R_NDT
 LDX #&E8               \ X = |d| through the loop, stepped by fpr_id: INX
 LDA fz_u               \ (&E8) if d >= 0, else DEX (&CA) until d reaches 0
 BPL fpr4
 EOR fz_t               \ (d < 0: fz_u = &FF as |d| <= r <= 255, so A = NOT d)
 INC A
 STA fz_t
 LDX #&CA
.fpr4
 STX fpr_id
 LDX fz_t               \ |d|
.fpr2
.fpr_ld2
 LDA F_HW,X             \ patched: half-width
 STA fz_n
 CLC                    \ right = cx + n, clamped: < CL (or
.fpr_cx
 ADC #0                 \ patched: f_cx (the low byte of cx lives in this
                        \ operand); negative): empty; > CR (or > 255): CR
.fpr_b1
 BRA fpr10              \ patched: BRA if the high byte of cx is nonzero (out
                        \ of line), else BIT #imm (a no-op)
 BCS fpr5               \ high byte of cx + n = 1
.fpr11
 CMP R_CL
 BCC fpr8
 CMP R_CR
 BCC fpr6
.fpr5
 LDA R_CR
.fpr6
 STA R_NDISCR,Y
 LDA f_cx               \ left = cx - n: negative: CL; > 255 or > CR: empty;
 SEC                    \ < CL: CL
 SBC fz_n
.fpr_b2
 BRA fpr13              \ patched as fpr_b1
 BCC fpr3               \ high byte of cx - n = -1
.fpr14
 CMP R_CR
 BEQ fpr7
 BCS fpr8
 CMP R_CL
 BCS fpr7
.fpr3
 LDA R_CL
 BRA fpr7
.fpr10                  \ right, A = low byte, C = carry, high byte of cx
 STA fz_t               \ nonzero (X = |d| kept; fz_t is free in the loop)
 LDA f_cxh
 ADC #0                 \ high byte of cx + n
 BMI fpr8               \ minus: empty
 BNE fpr5               \ plus: CR
 LDA fz_t               \ zero
 BRA fpr11
.fpr17
 LDA fz_t               \ (fpr13: high byte zero)
 BRA fpr14
.fpr13                  \ left, A = low byte, C = no borrow, high byte of cx
 STA fz_t               \ nonzero
 LDA f_cxh
 SBC #0                 \ high byte of cx - n
 BEQ fpr17
 BMI fpr3               \ (plus: empty)
.fpr8
 LDA #0                 \ empty row: R = 0, L = 255
 STA R_NDISCR,Y
 DEC A
.fpr7
 STA R_NDISCL,Y
.fpr9
.fpr_id
 INX                    \ patched: DEX while d < 0; when |d| reaches 0
 BNE fpr16              \ step up from then on (fz_u is not kept)
 LDA #&E8
 STA fpr_id
.fpr16
 CPY fz_q               \ (= R_NDB: stored from fz_q at fdx4, unchanged here)
 INY
 BCC fpr2
 RTS

.fds_fast               \ here r <= 127 and |d| <= r, so d fits a signed byte
 LDA f_cx
 STA fsy_cr+1           \ patch cx and 2cx + 1 (mod 256) into both loops
 STA fdf_cr+1
 SEC
 ROL A
 STA fsy_cl+1
 STA fdf_cl+1
 LDA fz_q               \ A = B - T (B = R_NDB = fz_q, T = R_NDT = fz_p)
 SEC
 SBC fz_p               \ (C = 1 after: B >= T)
 LDY fz_t               \ Y = d = T - cy (|d| <= 127, so N = sign of d)
 BPL fdd                \ d >= 0: all rows at or below cy
 CLC
 ADC fz_t               \ A = b = B - cy, C = 1 iff b >= 0
 BCS fdsym              \ b >= 0: cy is in T..B
                        \ b < 0 (C = 0): rows T..B are cy - k for k = -b..a
 EOR #&FF               \ (a = -d), walked up from B
 TAY
 INY                    \ Y = -b
 LDX fz_q               \ X = B
 LDA #2
 SBC fz_t               \ (C = 0) A = a + 1 (C = 0 after)
 STA fdf_cp+1
 LDA #&CA               \ DEX
 BNE fdxs
.fdd                    \ d >= 0 (A = B - T, C = 1, Y = d): rows T..B are cy + k
 ADC fz_t               \ for k = d..b; A = B - T + d + 1 = b + 1 <= 128 (C = 0)
 STA fdf_cp+1
 LDX fz_p               \ X = T
 LDA #&E8               \ INX
.fdxs
 STA fdf_st
.fdf1                   \ X = row, Y = k = |row - cy|, C = 0 here
.fpr_ld
 LDA F_HW,Y             \ patched: half-width table
.fdf_cr
 ADC #0                 \ patched: cx (A = cx + n <= cx + r <= 255, so C = 0)
 STA R_NDISCR,X
 EOR #&FF
.fdf_cl
 ADC #0                 \ patched: 2cx + 1 (A = 2cx + 1 + ~(cx + n) = cx - n)
 STA R_NDISCL,X
.fdf_st
 INX                    \ patched: INX (rows below cy) or DEX (rows above cy)
 INY
.fdf_cp
 CPY #0                 \ patched: last k, plus 1 (C = 0 until then)
 BNE fdf1
 RTS

.fdsym                  \ (A = b, C = 1; a = cy - T = -d > 0)
 TAY                    \ Y = b
 CLC
 ADC fz_t               \ A = b - a, C = 1 iff b >= a
 BEQ fdse
 BCC fdsu
 INY                    \ b > a: rows cy - k and cy + k together for k = 0..a,
 STY fdf_cp+1           \ then rows cy + k for k = a + 1..b
 LDA #&E8               \ INX
 STA fdf_st
 LDA #1
 SBC fz_t               \ (C = 1) A = a + 1 (C = 0 after)
 STA fsy_cp+1
 ADC f_cy               \ A = cy + a + 1 <= B + 1 (C = 0 after)
 STA fsx_x+1
 LDA #&A2               \ LDX #
 BRA fds_c
.fdsu                   \ b < a (C = 0): rows cy - k and cy + k together for
 INY                    \ k = 0..b, then rows cy - k for k = b + 1..a
 STY fsy_cp+1           \ (C = 0 still)
 LDA #2
 SBC fz_t               \ (C = 0) A = a + 1
 STA fdf_cp+1
 LDA #&CA               \ DEX
 STA fdf_st
 LDA #&89               \ BIT # (X is already row cy - b - 1)
 BRA fds_c
.fdse                   \ b = a (C = 1, Y = a): rows cy - k and cy + k for k = 0..a
 INY
 STY fsy_cp+1           \ a + 1
 LDA #&60               \ RTS
.fds_c
 STA fsx_x              \ what follows the symmetric loop
 LDA fpr_ld+2           \ the symmetric loop reads n(k) at table + k (page
 STA fsy_ld+2           \ aligned: no page crossing)
 LDA f_cy               \ X = row cy - k, Y = k, from k = 0; rows cy + k are
 TAX                    \ written at (table + cy) + k
 CLC
 ADC #LO(R_NDISCR)      \ (cy <= R_CB = 191: no carry, see the ASSERT)
 STA fsy_sr+1
 TXA
 ADC #LO(R_NDISCL)
 STA fsy_sl+1
 LDA #HI(R_NDISCL)
 ADC #0                 \ (C = 0 after)
 STA fsy_sl+2
 LDY #0
.fsyl                   \ C = 0 here
.fsy_ld
 LDA F_HW,Y             \ patched: half-width table (high byte)
.fsy_cr
 ADC #0                 \ patched: cx
 STA R_NDISCR,X
.fsy_sr
 STA R_NDISCR,Y         \ patched: R_NDISCR + cy (low byte)
 EOR #&FF
.fsy_cl
 ADC #0                 \ patched: 2cx + 1
 STA R_NDISCL,X
.fsy_sl
 STA R_NDISCL,Y         \ patched: R_NDISCL + cy
 DEX
 INY
.fsy_cp
 CPY #0                 \ patched: last k, plus 1 (C = 0 until then)
 BNE fsyl
.fsx_x
 LDX #0                 \ patched: LDX #first tail row, BIT # (no-op) or RTS
 CLC                    \ (Y = k of the first tail row already)
 JMP fdf1
 ASSERT LO(R_NDISCR) + 191 < 256 AND LO(F_HW) = LO(F_HW2)

\ fcs: the slow path's rows (the disc crosses the window's side, or cx is off
\ the screen) when cy is one of them: rows cy - k and cy + k together, as
\ fdsym does, with the clipping done by thresholds on the half-width n,
\ worked out once from cx (16-bit) and the window, instead of the 16-bit sums
\ and compares per row. For a row with half-width n, the slow loop gives:
\   an empty row (R = 0, L = 255) if cx + n < CL or cx - n > CR, i.e.
\     n < max(CL - cx, cx - CR) = nmin;
\   else R = CR if n >= CR - cx = nC, else cx + n (its low byte: the sum is
\     on the screen), and L = CL if n >= cx - CL + 1 = mC1, else cx - n.
\ Each threshold is clamped to 0 .. r + 1 (n <= r: r + 1 is "never"); with
\ r = 255 a threshold above 255 cannot be held in a byte, so fcs leaves the
\ rows to the slow loop then (fpr_old), and when cy is not a row. The pairs
\ run for k = 0 .. min(cy - T, B - cy), or until the first empty row (n only
\ falls as k rises, so the rest are empty too, or rows on one side only);
\ what is left on either side, rows T .. cy - k and cy + k .. B, goes
\ through the slow loop (fpr2), which makes them exactly as before

.fpr_oldj
 JMP fpr_old
.fcs
 LDA f_cy+1             \ cy must be a row: 0 <= cy, T <= cy <= B
 BNE fpr_oldj
 LDA f_cy
 CMP R_NDT
 BCC fpr_oldj
 CMP R_NDB
 BEQ fcs1
 BCS fpr_oldj
.fcs1
 SEC                    \ nC = CR - cx
 LDA R_CR
 SBC f_cx
 TAY
 LDA #0
 SBC f_cxh
 JSR fcth
 BCS fpr_oldj
 STA fcs_c+1
 SEC                    \ mC1 = cx - CL + 1 (as cx - CL with C set)
 LDA f_cx
 SBC R_CL
 TAY
 LDA f_cxh
 SBC #0
 INY
 BNE P%+3
 INC A
 JSR fcth
 BCS fpr_oldj
 STA fcs_m+1
 SEC                    \ nmin = max(CL - cx, cx - CR)
 LDA R_CL
 SBC f_cx
 TAY
 LDA #0
 SBC f_cxh
 JSR fcth
 BCS fpr_oldj
 STA fcs_e+1
 SEC
 LDA f_cx
 SBC R_CR
 TAY
 LDA f_cxh
 SBC #0
 JSR fcth
 BCS fpr_oldj
 CMP fcs_e+1
 BCC P%+5
 STA fcs_e+1
 LDA fpr_ld2+2          \ the half-width table (its low byte: ASSERT above)
 STA fcs_ld+2
 STA fcs_ld2+2
 LDA f_cx               \ cx and cx + 1 (low bytes)
 STA fcs_x+1
 INC A
 STA fcs_x1+1
 LDA f_cy               \ rows cy + k at (table + cy) + k
 TAX
 CLC
 ADC #LO(R_NDISCR)      \ (no carry: ASSERT above)
 STA fcs_sr+1
 TXA
 ADC #LO(R_NDISCL)
 STA fcs_sl+1
 LDA #HI(R_NDISCL)
 ADC #0
 STA fcs_sl+2
 TXA                    \ m + 1 = min(cy - T, B - cy) + 1
 SEC
 SBC R_NDT
 STA fz_i
 LDA R_NDB
 SBC f_cy               \ (C = 1: cy >= T)
 CMP fz_i
 BCC P%+4
 LDA fz_i
 INC A
 STA fcs_cp+1
 LDY #0                 \ X = row cy - k, Y = k, from k = 0
 CLC
.fcs_l                  \ C = 0 here
.fcs_ld
 LDA F_HW,Y             \ patched: the half-width table (high byte)
.fcs_e
 CMP #0                 \ patched: nmin (n below it: an empty row, and the
 BCC fcs_t              \ rest: leave them to the slow loop)
.fcs_c
 CMP #0                 \ patched: nC (n at or above it: R = CR)
 BCS fcs_rc
.fcs_x
 ADC #0                 \ patched: cx (C = 0)
.fcs_r
 STA R_NDISCR,X
.fcs_sr
 STA R_NDISCR,Y         \ patched: R_NDISCR + cy (low byte)
.fcs_ld2
 LDA F_HW,Y             \ patched: the half-width table (high byte)
.fcs_m
 CMP #0                 \ patched: mC1 (n at or above it: L = CL)
 BCS fcs_lc
 EOR #&FF               \ (C = 0) cx + 1 + NOT n = cx - n
.fcs_x1
 ADC #0                 \ patched: cx + 1
.fcs_lf
 STA R_NDISCL,X
.fcs_sl
 STA R_NDISCL,Y         \ patched: R_NDISCL + cy
 DEX
 INY
.fcs_cp
 CPY #0                 \ patched: m + 1 (C = 0 until then)
 BNE fcs_l
 BRA fcs_t
.fcs_rc
 LDA R_CR
 BRA fcs_r
.fcs_lc
 LDA R_CL
 BRA fcs_lf
.fcs_t                  \ k = Y: rows T .. cy - k and cy + k .. B are left
 STY fz_i
 LDA f_cy               \ rows T .. cy - k, if cy - k >= T: the slow loop
 SEC                    \ from T (|d| = cy - T, stepping down) to cy - k
 SBC fz_i
 BCC fcs_t2
 CMP R_NDT
 BCC fcs_t2
 STA fz_q
 LDA f_cy
 SEC
 SBC R_NDT
 TAX
 LDA #&CA               \ DEX
 STA fpr_id
 LDY R_NDT
 JSR fpr2
.fcs_t2
 LDA f_cy               \ rows cy + k .. B, if cy + k <= B: the slow loop
 CLC                    \ from cy + k (|d| = k, stepping up) to B
 ADC fz_i
 BCS fcs_t9
 CMP R_NDB
 BEQ P%+4
 BCS fcs_t9
 TAY
 LDA R_NDB
 STA fz_q
 LDX fz_i
 LDA #&E8               \ INX
 STA fpr_id
 JMP fpr2
.fcs_t9
 RTS

.fcth                   \ (A Y) = a threshold (high byte, low byte): A = it
 TAX                    \ clamped to 0 .. r + 1, C set if that is 256 (r =
 BMI fct0               \ 255): see fcs
 BNE fctb
 TYA
 CMP f_r
 BCC fctx
 BEQ fctx
.fctb
 LDA f_r
 CLC
 ADC #1
 RTS
.fct0
 LDA #0
.fctx
 CLC
 RTS

f_cx = fpr_cx + 1       \ (the operand of ADC # in the slow disc loop)
.f_cxh EQUB 0           \ high byte of cx
 EQUB 0, 0              \ (spare: keeps the layout after this unchanged)
.f_cy EQUW 0
.f_r  EQUB 0
.f_hwr EQUB 0           \ radius F_HW was built for (0 = none)
.f_hw2r EQUB 0          \ radius F_HW2 was built for

\ f_hwbuild: table[d] = floor(sqrt(r*r - d*d)) for d = 0..r (r = f_r, table
\ patched into fhw_st), by walking x down from r while x*x + d*d > r*r
\ (error e = r*r - d*d - x*x, 16-bit signed)

.f_hwbuild
 LDX f_r                \ x = r
 LDA #0
 STA fz_p               \ e = 0 (d = 0, x = r)
 STA fz_p+1
 LDY #0                 \ d
.fhw1
 TXA
.fhw_st
 STA F_HW,Y             \ patched
 CPY f_r
 BEQ fhw9
 TYA                    \ e -= 2d + 1 ; d++
 ASL A
 STA fz_t
 LDA #0
 ROL A
 STA fz_u
 LDA fz_p
 CLC                    \ (C = 0: SBC takes the + 1 too)
 SBC fz_t
 STA fz_p
 LDA fz_p+1
 SBC fz_u
 STA fz_p+1
 INY
.fhw2
 LDA fz_p+1             \ while e < 0: e += 2x - 1 ; x--
 BPL fhw1
 TXA
 ASL A
 STA fz_t
 LDA #0
 ROL A
 STA fz_u
 LDA fz_t
 SEC
 SBC #1
 STA fz_t
 BCS P%+4
 DEC fz_u
 LDA fz_p
 CLC
 ADC fz_t
 STA fz_p
 LDA fz_p+1
 ADC fz_u
 STA fz_p+1
 DEX
 JMP fhw2
.fhw9
 RTS

\ f_disc2: the secondary disc (both the sun and the planet on screen: more
\ often since the sun stays near the planet, SUNSC). It is the
\ smaller disc, and the sun and the planet are the same size (PLANET's radius
\ 24576 / z for both), so it is the further: R_DISC2 (gfx-raster_disc2.asm)
\ draws what the layer's span (this buffer's R_DISCL/R, as T_DISCROWS has
\ just left them) leaves of each of its rows, incrementally, as the layer is
\ drawn. With no secondary disc it is called only to erase what this buffer
\ still holds of one (R_S2T: its rows). It fills the rows R_DISC2 reads
\ beyond the new ones (the old rows) with empty spans.

.f_disc2
 LDA f_sec
 BEQ fd29
 CMP #1
 BEQ fd21
 LDA #FC_PLANE          \ (the planet's colour A: the beach ball's sea)
 STA R_COLE
 LDA #FC_PLANO
 STA R_COLO
 JSR f_plrows
 BRA fd22
.fd21
 LDA #FC_SUNE
 STA R_COLE
 LDA #FC_SUNO
 STA R_COLO
 JSR f_sunrows
.fd22                   \ R_DISC2 reads the new spans over this buffer's old
 LDX F_BACK             \ rows too (R_S2T..R_S2B): empty there, outside
 LDA R_S2B,X            \ NDT..NDB (rows lo .. hi: old + new)
 CMP R_NDB
 BCS fd23
 LDA R_NDB
.fd23
 STA fz_t               \ hi
 LDY R_S2T,X
 CPY R_NDT
 BCC fd24
 LDY R_NDT              \ lo
.fd24
 CPY R_NDT              \ lo .. NDT-1
 BCS fd26
 CPY fz_t
 BEQ fd25
 BCS fd27
.fd25
 LDA #&FF
 STA R_NDISCL,Y
 LDA #0
 STA R_NDISCR,Y
 INY
 BNE fd24
.fd26
 LDY R_NDB              \ NDB+1 .. hi
.fd2a
 CPY fz_t
 BCS fd27
 INY
 LDA #&FF
 STA R_NDISCL,Y
 LDA #0
 STA R_NDISCR,Y
 BRA fd2a
.fd27
 SEC                    \ (C set: R_DISC2)
 JMP T_DISCROWS
.fd29
 LDX F_BACK
 LDA R_S2T,X
 INC A
 BEQ fd28               \ (none in this buffer either)
 LDA #&FF               \ no rows (as R_DISC2 keeps them: 255, 0)
 STA R_NDT
 STZ R_NDB
 STZ F_DROK             \ (fd22 empties the old second disc's rows, which may
 BRA fd22               \ be among the kept rows: none are kept)
.fd28
 RTS

\ ------------------------------------------------------------------------------
\ Lines, ships, dots, lasers, stars
\ ------------------------------------------------------------------------------

.f_setcol               \ A = fixed colour index -> R_COLE/R_COLO
 TAX
 LDA F_CPE,X
 STA R_COLE
 LDA F_CPO,X
 STA R_COLO
 RTS

.f_line8                \ line from (fz_t, fz_u) to (X, Y), 8-bit coordinates
 STX R_X1
 STY R_Y1
 LDA fz_t
 STA R_X0
 LDA fz_u
 STA R_Y0
 LDA #0
 STA R_X0+1
 STA R_Y0+1
 STA R_X1+1
 STA R_Y1+1
 JMP T_LINE

.f_lines
 BIT f_bomb             \ the bomb's bolt, if any, first (as recorded before
 BPL fln3               \ the beams, in the main loop's part 3)
 LDA #FC_PLINE
 JSR f_setcol
 LDA #0
 STA fz_i
.fln2
 LDX fz_i
 LDA F_BX,X
 STA fz_t
 LDA F_BY,X
 STA fz_u
 LDY F_BY+1,X
 LDA F_BX+1,X
 TAX
 JSR f_line8
 INC fz_i
 LDA fz_i
 CMP #9
 BCC fln2
.fln3
 LDA F_NLINE            \ then the enemy beams
 BEQ fln9
 LDA #FC_ELASER
 JSR f_setcol
 LDA #0
 STA fz_i
.fln1
 LDX fz_i
 LDA F_LX0,X
 STA fz_t
 LDA F_LY0,X
 STA fz_u
 LDA F_LY1,X
 TAY
 LDA F_LX1,X
 TAX
 JSR f_line8
 INC fz_i
 LDX fz_i
 CPX F_NLINE
 BCC fln1
.fln9
 RTS

\ f_sort: insertion-sort the ships far to near (F_ORD), before the frame's
\ wait for the flip; then project the first to be drawn (f_proj0), which
\ needs no screen memory either. f_ships draws each one (f_ship) after it.

.f_sort
 LDX #0                 \ F_ORD = 0, 1, 2, ... sorted by z descending
.fss1
 TXA
 STA F_ORD,X
 INX
 CPX F_NSHIP
 BCC fss1
 LDX #1
.fss2
 CPX F_NSHIP
 BCS fss6
 LDA F_ORD,X            \ insert element X
 STA fz_t
 TXA
 TAY
.fss3
 DEY
 BMI fss5
 LDA F_ORD,Y            \ compare z(fz_t) > z(F_ORD,Y)? then shift
 STA fz_u
 STX fz_n
 LDX fz_t
 LDA F_SZL,X
 STA fz_i
 LDA F_SZH,X
 LDX fz_u
 CMP F_SZH,X
 BCC fss4               \ new is nearer: stop
 BNE fss7               \ new is further: shift
 LDA fz_i
 CMP F_SZL,X
 BCC fss4
 BEQ fss4
.fss7
 LDX fz_n
 LDA fz_u
 STA F_ORD+1,Y
 JMP fss3
.fss4
 LDX fz_n
.fss5
 INY                    \ the place after Y (Y = -1, &FF, when it goes first:
 LDA fz_t               \ F_ORD+1,Y is then a page on, not F_ORD)
 STA F_ORD,Y
 INX
 BNE fss2
.fss6
 JMP f_proj0

.f_ships
 LDA #0
 STA fz_i
.fss8
 LDX fz_i
 CPX F_NSHIP
 BCS fss9
 LDA F_ORD,X
 JSR f_ship
 INC fz_i
 BNE fss8
.fss9
 RTS

\ f_sdot: ship X's distant dot, where SHPPT would draw it (128 + 256 * x / z,
\ 96 - 256 * y / z: on the screen if within 0-255 and 0-189), in its dot
\ colour, drawn under its faces. LL9 fills a ship from the dot's range (its
\ blueprint's byte #13) in, and the faces of one so far away project to
\ slivers less than a pixel wide, which the rasteriser does not draw: so from
\ z_hi = FC_DOTZ[type] out (gfx-faces.asm: nearer, the faces cover the dot)
\ the dot is drawn too; and a ship f_ship does not fill (FC_MINVIS) is drawn
\ as the dot alone. LL10 has left |x| and |y| less than z. The rasteriser's
\ temporaries RZ_T0-T5 are free here (named here: the Tube's build assembles
\ this before them)

fsd_zl = &20 : fsd_zh = &21 : fsd_rl = &22 : fsd_q = &24 : fsd_x = &25

.f_sdot
 LDA F_SZL,X            \ (fsd_zh fsd_zl) = z
 STA fsd_zl
 LDA F_SZH,X
 STA fsd_zh
 LDA F_RP+0*MAXSH,X     \ x
 LDY F_RP+1*MAXSH,X
 JSR fsd_div
 LDY F_RP+2*MAXSH,X     \ x_sign
 BMI fsq1
 EOR #&80               \ 128 + q, q < 128
 BPL fsq9
 BMI fsq2
.fsq1
 EOR #&FF               \ 128 - q, q <= 128
 SEC
 ADC #128
 BCC fsq9
.fsq2
 STA fsd_x
 LDA F_RP+3*MAXSH,X     \ y
 LDY F_RP+4*MAXSH,X
 JSR fsd_div
 LDY F_RP+5*MAXSH,X     \ y_sign
 BMI fsq3
 EOR #&FF               \ 96 - q, q <= 96
 SEC
 ADC #96
 BCC fsq9
 BCS fsq4
.fsq3
 CLC                    \ 96 + q < 190
 ADC #96
 BCS fsq9
 CMP #2*96-2
 BCS fsq9
.fsq4
 STA fsd_q
 LDY F_STYP,X
 LDA FC_DOTE,Y
 STA R_COLE
 LDA FC_DOTO,Y
 STA R_COLO
 LDX fsd_x
 LDY fsd_q
 LDA #3
 JMP T_DOT
.fsq9
 RTS

\ fsd_div: A = 256 * (Y A) / z (fsd_zh fsd_zl), rounded down, for (Y A) < z; X kept.
\ The remainder's high byte is in A; fsd_q's first 1 marks the eighth step

.fsd_div
 STA fsd_rl
 TYA
 LDY #1
 STY fsd_q
.fqv1
 ASL fsd_rl
 ROL A
 BCS fqv2               \ (a 17-bit remainder: more than z)
 CMP fsd_zh
 BCC fqv3
 BNE fqv2
 LDY fsd_rl              \ (high bytes equal: the low bytes decide)
 CPY fsd_zl
 BCC fqv3
.fqv2
 TAY                    \ remainder - z (C set)
 LDA fsd_rl
 SBC fsd_zl
 STA fsd_rl
 TYA
 SBC fsd_zh
 SEC
.fqv3
 ROL fsd_q
 BCC fqv1
 LDA fsd_q
 RTS
ASSERT fsd_zl = RZ_T0 AND fsd_x = RZ_T5

.f_si   EQUB 0          \ ship index being drawn
.f_nf   EQUB 0
.f_f    EQUB 0          \ face number
.f_x4   EQUB 0
.f_cnt  EQUB 0          \ item counter (details, fins)
.f_k    EQUB 0          \ fin pass: number of its two faces visible

\ f_ship: draw one ship. Every face is flat-shaded (FC_FACETAB: n + 16 * hue
\ ramp, unit normal, n XX3 offsets; the record's XX2 copy holds the face's
\ level, gfx-light.asm, and f_col its ramp entry). The visible faces are drawn,
\ then the surface details over them and the fins (see faces.asm for the
\ order); not a fin with neither of its faces visible, behind the body, as LL9
\ has not projected its vertex on the body edge (the missile's list only those
\ two faces), and XX3 holds whatever was there before.

.f_ship                 \ A = ship index
 TAX
 STX f_si
 LDY F_STYP,X
 LDA F_SX4,X            \ ships whose polygon vertices may be stale: the
 STA f_x4               \ dot alone
 CMP FC_MINVIS,Y
 BEQ P%+7
 BCC P%+5
 JMP f_sdot
 TYA
 ASL A
 TAY
 LDA FC_FACETAB,Y
 STA fz_ft
 LDA FC_FACETAB+1,Y
 STA fz_ft+1
 LDA FC_DETTAB,Y        \ fins, then details
 STA fz_dt
 LDA FC_DETTAB+1,Y
 STA fz_dt+1
 LDA F_SPL,X            \ the faces' levels
 STA fz_dl
 LDA F_SPH,X
 STA fz_dl+1
 LDA F_SNF,X
 STA f_nf
 JSR f_proj             \ the vertices on the screen, into XX3

 JSR f_behind           \ hidden behind the planet?
 BCC P%+3
 RTS
.fsh_nf0                \ (past f_behind: harness/mstation.mjs)

 LDX f_si               \ a small ship: its distant dot under its faces
 LDY F_STYP,X
 LDA F_SZH,X
 CMP FC_DOTZ,Y
 BCC P%+5
 JSR f_sdot

 LDA #0
 STA f_f
 BEQ fsh_face
.fsh_skip               \ hidden face: just step over its entry
 LDY #0
 LDA (fz_ft),Y
 AND #15
 STA fz_n
 JMP fsh_next
.fsh_face
 LDY f_f
 CPY f_nf
 BCS fsh_done
 LDA (fz_dl),Y          \ visibility
 BEQ fsh_skip
 STA fz_t
 LDY #0
 LDA (fz_ft),Y          \ n + 16 * ramp
 AND #15
 STA fz_n
 CMP #3
 BCC fsh_next
 STA R_PN
 LDA fz_t               \ the face's level
 AND #31
 TAX
 LDA (fz_ft),Y          \ its hue ramp
 LSR A
 LSR A
 LSR A
 LSR A
 JSR f_col              \ lit: R_COLE, R_COLO, R_COL2, R_COL3
 CLC                    \ the face's vertex offsets at fz_ft + 4
 LDA fz_ft
 ADC #4
 STA fsh_o+1
 LDA fz_ft+1
 ADC #0
 STA fsh_o+2
 LDX #0                 \ gather the vertices
.fsh_v
.fsh_o
 LDY &FFFF,X            \ XX3 offset (patched)
 LDA XX3,Y
 STA R_PXL,X
 LDA XX3+1,Y
 STA R_PXH,X
 LDA XX3+2,Y
 STA R_PYL,X
 LDA XX3+3,Y
 STA R_PYH,X
 INX
 CPX fz_n
 BCC fsh_v
 BIT fz_t               \ far faces (XX2 = 255, bit 6 of the copy: Elite skipped
 BVC fsh_draw           \ the normal test) are culled by their winding on
                        \ screen, in the ship's handedness (bit 5)
 JSR f_winding
 BCC fsh_next
.fsh_draw
 JSR T_POLY
.fsh_next
 LDA fz_n               \ next face list entry: n + 4 bytes on
 CLC
 ADC #4
 ADC fz_ft
 STA fz_ft
 BCC P%+4
 INC fz_ft+1
 INC f_f
 JMP fsh_face

.fsh_done               \ details: skip the fins (7 bytes each) to the count
 LDY #0
 LDA (fz_dt),Y
 STA f_cnt
 ASL A
 ASL A
 ASL A
 SEC
 SBC f_cnt              \ 7 * count (C = 1: no borrow)
 SEC
 ADC fz_dt
 STA fz_q
 LDA fz_dt+1
 ADC #0
 STA fz_q+1
 LDA (fz_q),Y
 BEQ fdt8
 STA f_cnt
 INC fz_q
 BNE fdt1
 INC fz_q+1
.fdt1
 JSR f_item
 DEC f_cnt
 BNE fdt1
.fdt8
 LDY #0                 \ the other fins: one face visible, then both (the
 LDA (fz_dt),Y          \ fin nearest the viewer)
 BEQ fdt9
 LDA #1
 JSR f_fins
 LDA #2
 JMP f_fins
.fdt9
 RTS

\ f_item: draw the detail at (fz_q) if it is within its visibility distance
\ and face1 or face2 is visible: n = 2 a line, else a polygon (culled by its
\ winding if XX2 = 255). Then fz_q -> the next item.

.f_item
 LDY #0
 LDA (fz_q),Y           \ visibility distance
 CMP f_x4
 BCC fit8
 INY
 LDA (fz_q),Y           \ face1 + 16 * face2
 AND #15
 TAY
 LDA (fz_dl),Y
 BNE fit1
 LDY #1
 LDA (fz_q),Y
 LSR A
 LSR A
 LSR A
 LSR A
 TAY
 LDA (fz_dl),Y
 BEQ fit8
.fit1
 STA fz_t
 JSR f_itemv            \ colour and vertices
 LDA fz_n
 CMP #3
 BCC fit3
 STA R_PN
 BIT fz_t               \ (XX2 = 255: cull by winding)
 BVC fit2
 JSR f_winding
 BCC fit8
.fit2
 JSR f_poly2            \ (T_POLY, and the docking slot's outline)
 JMP fit8
.fit3
 LDA R_PXL              \ a line
 STA R_X0
 LDA R_PXH
 STA R_X0+1
 LDA R_PYL
 STA R_Y0
 LDA R_PYH
 STA R_Y0+1
 LDA R_PXL+1
 STA R_X1
 LDA R_PXH+1
 STA R_X1+1
 LDA R_PYL+1
 STA R_Y1
 LDA R_PYH+1
 STA R_Y1+1
 JSR T_LINE
.fit8
 LDY #3                 \ next item: 4 + n bytes on
 LDA (fz_q),Y
 CLC
 ADC #4
 ADC fz_q
 STA fz_q
 BCC P%+4
 INC fz_q+1
 RTS

\ f_itemv: the item at (fz_q): its colour (lit at the brighter of its two
\ faces' levels, or unlit), fz_n = n, R_PX/R_PY[0..n-1]

.f_itemv
 LDY #1                 \ face1 + 16 * face2: the brighter level (a hidden
 LDA (fz_q),Y           \ face's is 0)
 AND #15
 TAY
 LDA (fz_dl),Y
 AND #31
 STA fz_u
 LDY #1
 LDA (fz_q),Y
 LSR A
 LSR A
 LSR A
 LSR A
 TAY
 LDA (fz_dl),Y
 AND #31
 CMP fz_u
 BCS P%+4
 LDA fz_u
 TAX
 LDY #2
 LDA (fz_q),Y           \ colour byte: a hue ramp, or &80 + an unlit colour
 JSR f_col              \ R_COLE, R_COLO, R_COL2, R_COL3
 LDY #3
 LDA (fz_q),Y
 STA fz_n
 INY
 LDX #0
.fiv1
 STY fz_u
 LDA (fz_q),Y           \ XX3 offset
 TAY
 LDA XX3,Y
 STA R_PXL,X
 LDA XX3+1,Y
 STA R_PXH,X
 LDA XX3+2,Y
 STA R_PYL,X
 LDA XX3+3,Y
 STA R_PYH,X
 LDY fz_u
 INY
 INX
 CPX fz_n
 BCC fiv1
 RTS

\ f_fins: A = k (1 or 2): draw the fins (two-sided triangles standing on the
\ body edge between face1 and face2) with exactly k of those two faces
\ visible. A fin with one or both visible is in front of the body, and only
\ the fin on the corner facing the viewer (both visible) can hide another fin.
\ (One with neither visible is behind the body and is not drawn: f_ship.)

.f_fins
 STA f_k
 LDY #0
 LDA (fz_dt),Y
 STA f_cnt
 LDA fz_dt
 CLC
 ADC #1
 STA fz_q
 LDA fz_dt+1
 ADC #0
 STA fz_q+1
.ffi1
 LDY #0
 LDA (fz_q),Y           \ visibility distance
 CMP f_x4
 BCC ffi8
 LDX #0                 \ X = number of the two faces visible
 INY
 LDA (fz_q),Y
 AND #15
 TAY
 LDA (fz_dl),Y
 BEQ P%+3
 INX
 LDY #1
 LDA (fz_q),Y
 LSR A
 LSR A
 LSR A
 LSR A
 TAY
 LDA (fz_dl),Y
 BEQ P%+3
 INX
 CPX f_k
 BNE ffi8
 JSR f_itemv
 LDA #3
 STA R_PN
 JSR T_POLY
.ffi8
 LDA fz_q               \ next fin: 7 bytes on
 CLC
 ADC #7
 STA fz_q
 BCC P%+4
 INC fz_q+1
 DEC f_cnt
 BNE ffi1
 RTS

\ f_col: A = a face's or item's colour byte, X = the level (0..31): the
\ colour R_COLE, R_COLO, R_COL2, R_COL3 (rows y AND 3 = 0..3). A = 0..8: entry
\ X of that hue ramp (gfx-light6.asm), a 4x4 dither packed as w = a + 32 b +
\ 1024 c, whose rows are H[a] EOR H[c] EOR HL[b] (H = HL AND &F0); A = &80 +
\ k: the unlit colour k (black, cyan, magenta, yellow).

.fc_fix
 AND #3
 TAY
 LDA LT_FIX,Y
 STA R_COLE
 STA R_COLO
 STA R_COL2
 STA R_COL3
 RTS
.f_col
 TAY
 BMI fc_fix
 LDA LT_RL,Y
 STA fcl+1
 CLC
 ADC #32
 STA fch+1
 LDA LT_RH,Y
 STA fcl+2
 ADC #0
 STA fch+2
.fch
 LDA &FFFF,X            \ (patched) w's high byte: c = hi >> 2
 STA fc_hi
 LSR A
 LSR A
 TAY
.fcl
 LDA &FFFF,X            \ (patched) w's low byte: a = lo AND 31
 STA fc_lo
 AND #31
 TAX
 FOR r, 0, 3            \ H[a] EOR H[c]
  LDA LT_HL0+17*r,X
  EOR LT_HL0+17*r,Y
  AND #&F0
  STA fc_row+r
 NEXT
 LDA fc_hi              \ b = (hi AND 3) * 8 + lo DIV 32
 AND #3
 ASL fc_lo
 ROL A
 ASL fc_lo
 ROL A
 ASL fc_lo
 ROL A
 TAY
 LDA LT_HL0,Y           \ EOR HL[b]
 EOR fc_row
 STA R_COLE
 LDA LT_HL0+17,Y
 EOR fc_row+1
 STA R_COLO
 LDA LT_HL0+34,Y
 EOR fc_row+2
 STA R_COL2
 LDA LT_HL0+51,Y
 EOR fc_row+3
 STA R_COL3
 RTS
ASSERT LT_HL1 = LT_HL0 + 17 AND LT_HL2 = LT_HL0 + 34 AND LT_HL3 = LT_HL0 + 51

.fc_lo  EQUB 0
.fc_hi  EQUB 0
.fc_row SKIP 4

\ f_dots: the distant ships' dots and the explosion clouds, in the order
\ recorded. A cloud is drawn by PTCLS itself (T_GAME at PTCLR: bank 4,
\ ACCCON X clear), from its ship's line heap, with the game's zero page kept
\ (f_gkeep); a slot no longer holding an exploding ship (its data block's
\ byte #31 bit 5) has nothing to draw

.f_dots
 LDA #0
 STA fz_i
.fdo2
 LDX fz_i
 CPX F_NDOT
 BCS fdo9
 LDA F_DC,X
 BPL fdo5
 AND #&7F               \ a ship type: its dot colour
 TAY
 LDA FC_DOTE,Y
 STA R_COLE
 LDA FC_DOTO,Y
 STA R_COLO
 LDY F_DY,X
 LDA F_DX,X
 TAX
 LDA #3
 JSR T_DOT
.fdo4
 INC fz_i
 BNE fdo2
.fdo5                   \ a cloud: A = its slot
 TAY
 LDA FRIN,Y             \ (main RAM below &3000: bankcheck: ok)
 BEQ fdo4
 LDA F_DX,X
 STA fz_p
 LDA F_DY,X
 STA fz_p+1
 LDY #31
 LDA (fz_p),Y
 AND #%00100000
 BEQ fdo4
 JSR f_gkeep
 LDY #33                \ XX19 = the heap, from the data block
 LDA (fz_p),Y
 STA XX19
 INY
 LDA (fz_p),Y
 STA XX19+1
 LDA #LO(PTCLR)
 LDX #HI(PTCLR)
 JSR T_GAME
 BRA fdo4
.fdo9
 RTS

\ f_lasers: our laser beams (LASLI's four lines from LASX,LASY to the bottom
\ of the view) and the sights

.f_lasers
 LDA GLASV
 BEQ fla2
 LDA #FC_LASER
 JSR f_setcol
 LDA LASX
 STA fz_t
 LDA LASY
 STA fz_u
 LDX #32
 LDY #2*Y-1
 JSR f_line8
 LDX #224
 LDY #2*Y-1
 JSR f_line8
 LDX #48
 LDY #2*Y-1
 JSR f_line8
 LDX #208
 LDY #2*Y-1
 JSR f_line8
.fla2
.fla9
 RTS

\ ------------------------------------------------------------------------------
\ Text overlay
\ ------------------------------------------------------------------------------

F_TCOL = &FF            \ text ink: yellow (logical colour 3)

\ f_rowptr: X = text row -> fz_p = F_TM + 32*row (X kept)

.f_rowptr
 TXA
 LSR A
 LSR A
 LSR A
 STA fz_p+1
 TXA
 ASL A
 ASL A
 ASL A
 ASL A
 ASL A
 CLC
 ADC #LO(F_TM)
 STA fz_p
 LDA fz_p+1
 ADC #HI(F_TM)
 STA fz_p+1
 RTS

\ f_text1: this buffer's text before the repair. The rows f_mark marked since
\ its last frame go into the rasteriser's dirty row range (R_MARKDIRTY with an
\ empty extent: only the rows). Then in each row that changed since its last
\ text steps (F_TCH), the cleared cells are erased, given back their
\ background by marking them dirty; one the other buffer has erased already
\ is forgotten (0). A row with no character is then done.

.f_text1
 LDX F_BACK
 LDY f_mrt,X
 CPY #192
 BCS ft10
 LDA #255
 STA R_XL
 STZ R_XR
 JSR T_MARKDIRTY        \ (keeps R_XL, R_XR)
 LDX F_BACK
 LDY f_mrb,X
 JSR T_MARKDIRTY
 LDX F_BACK
 LDA #255
 STA f_mrt,X
 STZ f_mrb,X
.ft10
 STZ f_rpn              \ (f_eor's replacements: a frame apart, not EOR's)
 LDA F_BACK             \ this buffer's bit in F_TCH, and the other's
 INC A
 STA f_tbit
 EOR #3
 STA f_obit
 LDA f_tany             \ (no row has changed for this buffer)
 AND f_tbit
 BNE P%+3
 RTS
 LDX f_thi              \ rows f_thi..f_tlo (each row is independent)
.ft11
 LDA F_TCH,X
 AND f_tbit
 BEQ ft18x
 STX fz_i
 JSR f_rowptr
 LDY #31
.ft12
 LDA (fz_p),Y           \ cleared (bit 7): erase it
 BPL ft17
 STY fz_u
 TYA
 ASL A
 ASL A
 ASL A
 STA R_XL
 ORA #7
 STA R_XR
 JSR f_clipx
 BCC ft16
 LDA fz_i               \ lines 8r..8r+7 within the clip window
 ASL A
 ASL A
 ASL A
 STA fz_t
 CLC
 ADC #8
 STA fz_n
 LDY fz_t
.ft13                   \ Y = row (T_MARKDIRTY preserves Y, R_XL, R_XR)
 CPY R_CT
 BCC ft14
 CPY R_CB
 BEQ P%+4
 BCS ft16
 JSR T_MARKDIRTY
.ft14
 INY
 CPY fz_n
 BCC ft13
.ft16
 LDY fz_u
 LDX fz_i
 LDA F_TCH,X            \ the other buffer erased it at its last frame: no
 AND f_obit             \ buffer shows it now
 BNE ft17
 LDA #0
 STA (fz_p),Y
.ft17
 DEY
 BPL ft12
 LDX fz_i
 LDA F_TMR,X            \ no character to draw: the row is done (else
 BNE ft18x              \ f_text2 finishes it)
 LDA F_TCH,X
 EOR f_tbit
 STA F_TCH,X
.ft18x
 CPX f_tlo
 BEQ P%+5
 DEX
 BPL ft11               \ (always)
 RTS

.f_clipx                \ clamp R_XL..R_XR to the clip window; C set if empty
 LDA R_XL
 CMP R_CL
 BCS P%+6
 LDA R_CL
 STA R_XL
 LDA R_XR
 CMP R_CR
 BCC P%+6
 LDA R_CR
 STA R_XR
 LDA R_XR
 CMP R_XL
 RTS                    \ C clear if XR < XL... invert below

\ f_text2: draw the characters of each row that changed since this buffer's
\ last text steps (F_TCH, whose bit is then cleared), and elsewhere those
\ whose pixels something overwrote this frame

.ft2j
 JMP ft2g              \ (f_text2's general walk, out of the fast path's reach)

.f_text2
 LDX f_tlo              \ the usual case first: one row to look at (f_tlo =
 BMI ft2j               \ f_thi), with characters, unchanged for this buffer
 CPX f_thi              \ (F_TCH), and nothing written over it this frame:
 BNE ft2j               \ then the walk below would draw nothing, and leave
 LDA F_TMR,X            \ only fz_i = f_thn = the row, and f_tany as below
 BEQ ft2j
 LDA F_TCH,X
 AND f_tbit
 BNE ft2j
 TXA                    \ Y = 8 * row (row <= 23)
 ASL A
 ASL A
 ASL A
 TAY
 LDA F_BACK             \ R_WL/R_WR and this buffer's DIRTY over the 8 lines:
 BNE ft2f1              \ written <=> R non-zero
 LDA R_WR,Y
 FOR i, 1, 7
  ORA R_WR+i,Y
 NEXT
 FOR i, 0, 7
  ORA R_DIRTYR0+i,Y
 NEXT
 BRA ft2f2
.ft2f1
 LDA R_WR,Y
 FOR i, 1, 7
  ORA R_WR+i,Y
 NEXT
 FOR i, 0, 7
  ORA R_DIRTYR1+i,Y
 NEXT
.ft2f2
 BNE ft2g               \ something written: the walk
 STX fz_i
 STX f_thn
 LDA f_tany
 AND f_obit
 STA f_tany
 RTS

.ft2g
 LDX #&FF               \ (fz_i: the last row with a character, if any)
 STX fz_i
 BIT f_tlo              \ (no row to look at)
 BMI ft2z
 LDX f_thi              \ rows f_thi..f_tlo (each row is independent)
.ft21
 LDA F_TMR,X            \ skip empty rows in a tight loop
 BNE ft2r
.ft29
 CPX f_tlo
 BEQ P%+5
 DEX
 BPL ft21               \ (always)
 LDA f_tany             \ no row is changed for this buffer now; with none
 AND f_obit             \ for the other either, the rows to look at are
 STA f_tany             \ those with characters (none: &FF, 0)
 BNE ft2z
 LDX fz_i
 STX f_tlo
 BMI P%+5               \ (none: f_thi = 0, A)
 LDA f_thn
 STA f_thi
.ft2z
 RTS
.ft2r
 BIT fz_i               \ (the first seen is the topmost)
 BPL P%+5
 STX f_thn
 STX fz_i
 JSR f_rowptr
 LDA F_TCH,X            \ changed for this buffer: the whole row (then it is
 AND f_tbit             \ unchanged)
 BEQ ft2w
 EOR F_TCH,X
 STA F_TCH,X
 STZ f_wl
 LDY #31
 BRA ft27
.ft2w
 LDA #255               \ W = union of R_WL/R_WR and DIRTY over the 8 lines
 STA f_wl
 LDA #0
 STA f_wr
 TXA                    \ X = fz_i (f_rowptr preserves X)
 ASL A
 ASL A
 ASL A
 TAY
 ADC #8                 \ C = 0: row <= 23, so 8*row < 256
 STA fz_n
.ft22
 LDA R_WR,Y
 BEQ ft23
 CMP f_wr
 BCC P%+5
 STA f_wr
 LDA R_WL,Y
 CMP f_wl
 BCS ft23
 STA f_wl
.ft23
.ft_wd2
 LDA R_DIRTYR0,Y        \ patched
 BEQ ft24
 CMP f_wr
 BCC P%+5
 STA f_wr
.ft_wd1
 LDA R_DIRTYL0,Y        \ patched
 CMP f_wl
 BCS ft24
 STA f_wl
.ft24
 INY
 CPY fz_n
 BCC ft22
 LDA f_wr               \ as cell columns: wl DIV 8 .. wr DIV 8 (nothing
 BEQ ft2x               \ written in this row: WR = 0)
 LSR A
 LSR A
 LSR A
 TAY
 LDA f_wl
 LSR A
 LSR A
 LSR A
 STA f_wl
.ft27                   \ columns Y down to f_wl
 LDA (fz_p),Y
 BEQ ft28
 BMI ft28
 STY fz_u
 JSR f_glyph
 LDY fz_u
.ft28
 CPY f_wl
 BEQ ft2x
 DEY
 BRA ft27
.ft2x
 LDX fz_i
 JMP ft29

.f_wl EQUB 0
.f_wr EQUB 0

\ f_glyph: draw character A at column Y, text row fz_i, ink F_TCOL, only on
\ the glyph's pixels and only inside the clip window

.f_glyph
 BIT KMODE              \ K mode: the cell's rows are not kept
 BPL fgk
 PHA
 PHY
 LDA fz_i               \ (rows 8 * row .. + 7)
 ASL A
 ASL A
 ASL A
 PHA
 ADC #7                 \ (C = 0)
 TAX
 PLA
 JSR T_KROWS
 PLY
 PLA
.fgk
 SEC
 SBC #32                 \ glyph address = F_FONT + 8 * (char - 32)
 PHA
 ASL A
 ASL A
 ASL A
 ASSERT LO(F_FONT) = 0
 STA fgl1+1
 STA fglr+1             \ (the second load of the same row, for the low nibble)
 PLA
 LSR A
 LSR A
 LSR A
 LSR A
 LSR A
 CLC
 ADC #HI(F_FONT)
 STA fgl1+2
 STA fglr+2
 TYA                    \ screen: &4000 + row*&200 + 16*col
 ASL A
 ASL A
 ASL A
 ASL A
 STA fz_nm               \ low byte (16*col, may carry)
 ORA #8                  \ fz_v3 = fz_nm + 8, the right byte of the cell (low
 STA fz_v3               \ nibble 0: no carry; ORA keeps C for the ROL)
 LDA fz_i                \ high byte = 2*row + carry + &40 (row <= 23, so
 ROL A                   \ ROL leaves C = 0 and the ADC cannot carry)
 ADC #&40
 STA fz_nm+1
 STA fz_v3+1
 LDA #&FF               \ masks for the border columns (patched into the loop)
 STA fglm+1
 STA fgrm+1
 CPY #0
 BNE P%+7
 LDA #&33               \ pixels 0-1 of column 0 are the border
 STA fglm+1
 CPY #31
 BNE P%+7
 LDA #&CC               \ pixels 254-255 are the border
 STA fgrm+1
 ASSERT F_TCOL = &FF    \ ink is all-ones: (m AND ink) OR (NOT m AND s) = m OR s
 LDA fz_i               \ first line y = 8*row
 ASL A
 ASL A
 ASL A
 STA f_gy               \ (C = 0: row <= 23)
 LDA R_CT               \ the lines inside the clip window vertically:
 SBC f_gy               \ Y from max(0, R_CT - 8*row) (minus 1 here: the
 BCS P%+4               \ loop is entered at its INY)
 LDA #&FF
 TAY
 LDA R_CB               \ to min(7, R_CB - 8*row), none if R_CB < 8*row
 SEC
 SBC f_gy
 CLV                    \ V = 0 on exit, as before
 BCC fgl9
 CMP #7
 BCC P%+4
 LDA #7
 INC A
 STA fgl4+1
 BRA fgl3
.fgl0
.fgl1
 LDA F_FONT,Y           \ patched
 BEQ fgl3
 LSR A
 LSR A
 LSR A
 LSR A
 TAX
 LDA f_nib,X
.fglm
 AND #&FF               \ patched (left border mask)
 ORA (fz_nm),Y
 STA (fz_nm),Y
.fglr
 LDA F_FONT,Y           \ patched (the same address as fgl1)
 AND #15
 TAX
 LDA f_nib,X
.fgrm
 AND #&FF               \ patched (right border mask)
 ORA (fz_v3),Y
 STA (fz_v3),Y
.fgl3
 INY
.fgl4
 CPY #8                 \ patched (last line + 1)
 BCC fgl0
.fgl9
 RTS

.f_gy EQUB 0

.f_nib                  \ 4 font bits (bit 3 = leftmost) -> MODE 1 pixel mask
FOR n, 0, 15
 EQUB n * &11
NEXT

F_FONT = FONT% * 256      \ Master port: Elite's own font in main RAM (the same
ASSERT F_FONT + 768 <= &3000 \ 768 bytes), visible while ACCCON X is set


\ ------------------------------------------------------------------------------
\ Laser sights: four short arms about (128, 96), drawn after everything else
\ and only redrawn when something was written over them (like the text)
\ ------------------------------------------------------------------------------

SGX = 128
SGY = 96
SGIN = 11               \ arms run from SGIN to SGOUT pixels from the centre
SGOUT = 20

.F_SGS EQUB 0, 0        \ per buffer: the sights are drawn in it

\ f_sight1: sights shown in this buffer but no longer wanted: mark them dirty

.f_sight1
 LDX F_BACK
 LDA F_SGS,X
 BEQ fsg9
 LDA GSIGHT
 BNE fsg9
 LDA #0
 STA F_SGS,X
 LDA #SGX-SGOUT
 STA R_XL
 LDA #SGX+SGOUT
 STA R_XR
 LDY #SGY
 JSR T_MARKDIRTY
 LDA #SGX
 STA R_XL
 STA R_XR
 LDY #SGY-SGOUT
.fsg1
 STY fz_i
 JSR T_MARKDIRTY
 LDY fz_i
 INY
 CPY #SGY+SGOUT+1
 BCC fsg1
.fsg9
 RTS

\ f_wcov: does anything written this frame in row Y cover x = A .. X?
\ (R_WL/R_WR, or this buffer's new dirty extent). C set if so. Keeps Y.

.f_wcov
 STA fz_t
 STX fz_u
 LDA R_WR,Y             \ written: WL..WR (WR = 0: none)
 BEQ fwc2
 CMP fz_t
 BCC fwc2
 LDA fz_u
 CMP R_WL,Y
 BCS fwc9
.fwc2
.fsw_d2
 LDA R_DIRTYR0,Y        \ patched
 BEQ fwc8
 CMP fz_t
 BCC fwc8
 LDA fz_u
.fsw_d1
 CMP R_DIRTYL0,Y        \ patched
 BCS fwc9
.fwc8
 CLC
.fwc9
 RTS

.f_sight2
 LDA GSIGHT
 BEQ fsg9
 LDX F_BACK
 LDA F_SGS,X
 BEQ fsg3               \ not drawn yet
 LDY #SGY               \ overwritten anywhere?
 LDA #SGX-SGOUT
 LDX #SGX+SGOUT
 JSR f_wcov
 BCS fsg3
                        \ (f_bufpatch points the R_DIRTYR and R_DIRTYL bases
                        \ below at this buffer's: its high byte, +1 for the
                        \ +SGY-SGOUT(-1) bases; the low bytes are equal)
 ASSERT LO(R_DIRTYR0) = LO(R_DIRTYR1) AND LO(R_DIRTYL0) = LO(R_DIRTYL1)
 ASSERT HI(R_DIRTYR0+SGY-SGOUT-1) = HI(R_DIRTYR0)+1 AND HI(R_DIRTYR1+SGY-SGOUT-1) = HI(R_DIRTYR1)+1
 ASSERT HI(R_DIRTYR0+SGY-SGOUT-1) = HI(R_DIRTYR0+SGY+SGOUT+1)   \ no page crossings in the loop
 ASSERT HI(R_DIRTYL0+SGY-SGOUT-1) = HI(R_DIRTYL0)+1 AND HI(R_DIRTYL1+SGY-SGOUT-1) = HI(R_DIRTYL1)+1
 ASSERT HI(R_DIRTYL0+SGY-SGOUT-1) = HI(R_DIRTYL0+SGY+SGOUT+1)
 LDY #2*SGOUT+1         \ two rows a pass: SGY-SGOUT+Y and SGY-SGOUT-1+Y, Y = 41,
.fsg2                   \ 39 .. 1 (row SGY+SGOUT+1 is read too; fsgs ignores it).
 LDA R_WR+SGY-SGOUT,Y   \ f_wcov with A = X = SGX: WR, DIRTYR >= SGX (= &80,
.fsg_or                 \ so <> 0) <=> bit 7 set; usually neither is
 ORA R_DIRTYR0+SGY-SGOUT,Y \ patched (high byte, above)
 ORA R_WR+SGY-SGOUT-1,Y
.fsg_or2
 ORA R_DIRTYR0+SGY-SGOUT-1,Y \ patched (high byte, above)
 BMI fsgs
.fsg8
 DEY
 DEY
 BPL fsg2
 RTS
.fsgs                   \ bit 7 in one of them: f_wcov with A = X = SGX for
 CPY #2*SGOUT+1         \ each row (covered <=> R >= &80 and L <= SGX), but
 BEQ fsgs2              \ not row SGY+SGOUT+1 (Y = 41), outside the sight
 LDA R_WR+SGY-SGOUT,Y   \ the upper row, SGY-SGOUT+Y: written
 BPL fsgs1
 LDA R_WL+SGY-SGOUT,Y
 CMP #SGX+1
 BCC fsg3
.fsgs1
.fsg_dr1
 LDA R_DIRTYR0+SGY-SGOUT,Y \ dirty (patched: high byte, f_bufpatch)
 BPL fsgs2
.fsg_dl1
 LDA R_DIRTYL0+SGY-SGOUT,Y \ patched
 CMP #SGX+1
 BCC fsg3
.fsgs2
 LDA R_WR+SGY-SGOUT-1,Y \ the lower row, SGY-SGOUT-1+Y: written
 BPL fsgs3
 LDA R_WL+SGY-SGOUT-1,Y
 CMP #SGX+1
 BCC fsg3
.fsgs3
.fsg_dr2
 LDA R_DIRTYR0+SGY-SGOUT-1,Y \ dirty (patched)
 BPL fsg8
.fsg_dl2
 LDA R_DIRTYL0+SGY-SGOUT-1,Y \ patched
 CMP #SGX+1
 BCS fsg8               \ neither row covered: carry on
.fsg3
 LDX F_BACK
 LDA #&FF
 STA F_SGS,X
 LDA F_CPE+FC_SIGHT     \ horizontal arms (row SGY is even)
 STA R_COLE
 STA R_COLO
 LDA #SGX-SGOUT
 STA R_XL
 LDA #SGX-SGIN
 STA R_XR
 LDY #SGY
 JSR T_SPAN
 LDA #SGX+SGIN
 STA R_XL
 LDA #SGX+SGOUT
 STA R_XR
 LDY #SGY
 JSR T_SPAN
 LDA F_CPE+FC_SIGHT     \ vertical arms: pixel 0 of byte column 32
 AND #&88               \ (loop-invariant colour bits)
 STA fz_t
 ASSERT SGY-SGOUT = 76 AND SGY-SGIN = 85   \ byte = &4000 + (y DIV 8)*&200 + &100 + (y MOD 8)
 ASSERT SGY+SGIN = 107 AND SGY+SGOUT = 116
 LDY #3                 \ rows 76..79: &5304..&5307
.fsg4
 LDA &5304,Y
 AND #&77
 ORA fz_t
 STA &5304,Y
 DEY
 BPL fsg4
 LDY #5                 \ rows 80..85: &5500..&5505
.fsg5
 LDA &5500,Y
 AND #&77
 ORA fz_t
 STA &5500,Y
 DEY
 BPL fsg5
 LDY #4                 \ rows 107..111: &5B03..&5B07, rows 112..116: &5D00..&5D04
.fsg6
 LDA &5B03,Y
 AND #&77
 ORA fz_t
 STA &5B03,Y
 LDA &5D00,Y
 AND #&77
 ORA fz_t
 STA &5D00,Y
 DEY
 BPL fsg6
 SEC                    \ C = 1 on exit, as before
 RTS

\ ------------------------------------------------------------------------------
\ Planet surface detail, filled: per-row colour boundaries for the disc layer
\ (R_NDN, R_NDX0-3: the disc alternates between colour A and colour B
\ at each boundary): circles on the planet's sphere, the beach ball's or the
\ craters' (PF_HOOK, gfx-planet7.asm, makes them in game
\ context; PC_ROWS, gfx-merid.asm's circle engine, the rows), both in the
\ meridian window (bank 7).
\ ------------------------------------------------------------------------------

\ f_nobounds: rows R_NDT..R_NDB have no boundaries (plain disc)

.f_nobounds
 STZ R_NDF
 RTS

\ f_bounds: the planet's detail -> R_NDN/R_NDX0-3 for rows R_NDT..R_NDB
\ (which f_plrows has just set), and colour B (f_bcol)

.f_bounds
 JSR f_nobounds
 LDA R_NDT
 CMP R_NDB
 BEQ P%+4
 BCS fnb9
 BIT PF_CLS             \ the detail PF_HOOK made this frame (the beach
 BPL fnb9               \ ball or craters): from the circle engine's
 JSR f_bcol             \ PC_ROWS
 JMP T_CAPS
.fnb9
 RTS

\ The planet's colours, every style's the beach ball's (pairs of bytes, even
\ rows and odd rows): colour A, the disc, its sea (FC_PLANE, FC_PLANO), and
\ colour B, its detail (the beach ball's land, the craters), green

FC_PLLE = &5F : FC_PLLO = &AF

\ f_bcol: R_NDF on and colour B

.f_bcol
 LDA #1
 STA R_NDF
 LDA #FC_PLLE
 STA R_DBE
 LDA #FC_PLLO
 STA R_DBO
 RTS


\ ------------------------------------------------------------------------------
\ f_behind: is ship f_si behind the planet, with the
\ first vertex of its first visible face inside its disc? C set if so (don't
\ draw it)
\ ------------------------------------------------------------------------------

.f_behind
 LDA F_PLON             \ the planet's disc, if any
 BNE fbhg
 CLC
 RTS
.fbhg
 LDX #4
.fbhp
 LDA F_PLX,X            \ (F_PLX, F_PLY, F_PLR)
 STA fb_x,X
 DEX
 BPL fbhp
 LDA F_PLZH
 STA fb_zh
 LDA F_PLZL
 STA fb_zl
 LDA #LO(F_HW)
 LDX #HI(F_HW)          \ (and on into f_bdisc, which follows)

\ f_bdisc: is ship f_si behind the disc fb_x, fb_y, fb_r (half-widths at
\ (A, X)), z fb_zh/fb_zl, with the first vertex of its first visible face
\ inside it? C set if so

.f_bdisc
 STA fbh_hw+1
 STX fbh_hw+2
 LDX f_si               \ further away than the disc?
 LDA fb_zl
 CMP F_SZL,X
 LDA fb_zh
 SBC F_SZH,X
 BCS fbh8               \ disc z >= ship z: in front
 LDY #0                 \ first visible face: its first vertex
 STY f_f
 LDA fz_ft
 STA fz_p
 LDA fz_ft+1
 STA fz_p+1
.fbh1
 LDY f_f
 CPY f_nf
 BCS fbh8
 LDA (fz_dl),Y
 BNE fbh2
 LDY #0                 \ skip this face's list entry (n + 16 * its hue ramp,
 LDA (fz_p),Y           \ its normal, n offsets: n + 4 bytes)
 AND #15
 CLC
 ADC #4
 ADC fz_p
 STA fz_p
 BCC P%+4
 INC fz_p+1
 INC f_f
 JMP fbh1
.fbh2
 LDY #4                 \ XX3 offset of the vertex
 LDA (fz_p),Y
 TAY
 LDA XX3,Y              \ dx = x - the disc's x (16-bit)
 SEC
 SBC fb_x
 STA fz_t
 LDA XX3+1,Y
 SBC fb_x+1
 JSR f_abs16            \ -> A = |dx| if < 256, else C set (Y kept)
 BCS fbh8
 STA f_bdx
 LDA XX3+2,Y            \ dy = y - the disc's y
 SEC
 SBC fb_y
 STA fz_t
 LDA XX3+3,Y
 SBC fb_y+1
 JSR f_abs16
 BCS fbh8
 CMP fb_r               \ |dy| <= r and |dx| <= half-width(|dy|)?
 BEQ fbh3
 BCS fbh8
.fbh3
 TAX
.fbh_hw
 LDA F_HW,X             \ (patched: the half-width table)
 CMP f_bdx
 BCC fbh8
 SEC
 RTS
.fbh8
 CLC
 RTS

.fb_x  EQUW 0           \ the disc: centre, radius (as F_PLX, F_PLY, F_PLR)
.fb_y  EQUW 0
.fb_r  EQUB 0
.fb_zh EQUB 0
.fb_zl EQUB 0
.f_bdx EQUB 0

\ f_abs16: (A fz_t) 16-bit signed -> A = |value| and C clear if < 256, else
\ C set

.f_abs16
 BPL fab1
 EOR #&FF
 STA fz_u
 LDA fz_t
 EOR #&FF
 CLC
 ADC #1
 STA fz_t
 LDA fz_u
 ADC #0
.fab1
 BNE fab9
 LDA fz_t
 CLC
 RTS
.fab9
 SEC
 RTS

\ f_winding: the face just gathered into R_PXL/R_PYL (low bytes; a far ship is
\ small, so differences fit in 8 bits), whose byte in the record's XX2 copy
\ is fz_t: C set if it is front-facing, i.e. clockwise on screen, (x1 - x0) *
\ (y2 - y0) - (y1 - y0) * (x2 - x0) > 0, as the face lists' windings are for
\ a ship with ZINF's handedness; anticlockwise if bit 5 of fz_t is set (the
\ ship has TIDY's handedness, mirrored: GHAND, S_SHIP)

.f_winding
 LDA R_PXL+1
 SEC
 SBC R_PXL
 STA fw_a
 LDA R_PYL+2
 SEC
 SBC R_PYL
 JSR f_smul             \ (x1 - x0) * (y2 - y0)
 STA fw_h
 STX fw_l
 LDA R_PYL+1
 SEC
 SBC R_PYL
 STA fw_a
 LDA R_PXL+2
 SEC
 SBC R_PXL
 JSR f_smul             \ (y1 - y0) * (x2 - x0)
 STA fw_t
 STX fw_t+1
 LDA fw_l               \ first - second, 16-bit signed
 SEC
 SBC fw_t+1
 STA fw_l
 LDA fw_h
 SBC fw_t
 BVC P%+4
 EOR #&80
 STA fw_h               \ (bit 7: the sign)
 ORA fw_l
 BEQ fwn9               \ zero: edge-on
 LDA fz_t               \ bit 5 of the face's byte (bit 7 here): the ship is
 ASL A                  \ mirrored from the face lists' handedness (L_REC)
 ASL A
 EOR fw_h
 BMI fwn9               \ negative (positive if mirrored): back face
 SEC
 RTS
.fwn9
 CLC
 RTS

\ f_smul: A * fw_a, both signed 8-bit -> A (high), X (low), signed 16-bit

.f_smul
 STA fw_b
 STA fw_bo
 LDA #0
 STA fw_t2
 LDX #8
.fsm1                   \ unsigned (fw_a * fw_b), then correct for signs
 LSR fw_b
 BCC fsm2
 CLC
 ADC fw_a
.fsm2
 ROR A
 ROR fw_t2
 DEX
 BNE fsm1
 TAX                    \ A = high byte of the unsigned product
 LDA fw_a               \ if fw_a < 0, high -= original b; if b < 0, high -= a
 BPL fsm3
 TXA
 SEC
 SBC fw_bo
 TAX
.fsm3
 LDA fw_bo
 BPL fsm4
 TXA
 SEC
 SBC fw_a
 TAX
.fsm4
 TXA
 LDX fw_t2
 RTS

.fw_a  EQUB 0
.fw_b  EQUB 0
.fw_bo EQUB 0
.fw_t  EQUW 0
.fw_t2 EQUB 0
.fw_h  EQUB 0
.fw_l  EQUB 0

\ f_proj: LL9's part 6 on (LL42P: each vertex's visibility, and the visible
\ ones' screen coordinates into XX3), run for ship f_si as LL9 would have run
\ it, from its record (F_SHIP): XX2 non-zero for the faces shown (the levels;
\ face 15 always, as part 3 sets it), XX4, INWK 0-8, XX16 and XX0. INWK+31
\ is 0 (LL72: not exploding), and H_EE31 returns at once (GPRJ). The game's
\ zero page is kept round it (f_gkeep); the rasteriser's own, &06-&0F, part 6
\ leaves alone

\ f_proj0: before the wait for the flip (f_sort), project the first ship
\ f_ships draws, unless f_ship would skip it (FC_MINVIS); f_pj notes it,
\ and f_proj leaves its vertices for f_ship (f_pj: &FF, none)

.f_pj   EQUB &FF
.f_proj0
 LDX F_ORD
 LDY F_STYP,X
 LDA F_SX4,X
 CMP FC_MINVIS,Y
 BEQ P%+4
 BCS fpz9
 STX f_si
 LDA F_SPL,X
 STA fz_dl
 LDA F_SPH,X
 STA fz_dl+1
 LDA F_SNF,X
 STA f_nf
 JSR f_proj
 LDA f_si
 STA f_pj
.fpz9
 RTS

.f_proj
 LDA f_si               \ already projected (f_proj0): the vertices are in
 CMP f_pj               \ XX3, and no other ship is
 BNE fpj0
 LDA #&FF
 STA f_pj
 RTS
.fpj0
 JSR f_gkeep
 LDX f_si
 FOR k, 0, 8
  LDA F_RP+k*MAXSH,X
  STA INWK+k
 NEXT
 FOR k, 0, 19
  LDA F_RP+(9+k)*MAXSH,X
  STA XX16+k
 NEXT
 LDA F_SX4,X
 STA XX4
 LDY #0
 LDX f_nf
 BEQ fpj2
.fpj1
 LDA (fz_dl),Y
 STA XX2,Y
 INY
 DEX
 BNE fpj1
.fpj2
 LDA #255
 STA XX2+15
 STZ INWK+31
 LDA #LO(LL42P)
 LDX #HI(LL42P)
 JMP T_GAME

\ f_gkeep: before the frame first runs game code (f_proj, f_dots' clouds),
\ keep the game's zero page that the game reads afterwards and that game
\ code changes (2-build-files/records/live.mjs, the frame's span, all it
\ writes): RAND, Q, XX0, INWK 0-8, INWK+31 and XX19; the frame puts it
\ back at its end (f_gback; f_gz bit 7: kept, until then). The rest it
\ writes, outside the rasteriser's &06-&27 (which F_FRAME keeps), is written
\ again before it is read

FGZ = 4 + 1 + 2 + 9 + 1 + 2
.f_gzs SKIP FGZ
.f_gz   EQUB 0
.f_gkeep
 BIT f_gz
 BMI fgk9
 FOR k, 0, 3 : LDA RAND+k : STA f_gzs+k : NEXT
 LDA Q : STA f_gzs+4
 LDA XX0 : STA f_gzs+5
 LDA XX0+1 : STA f_gzs+6
 FOR k, 0, 8 : LDA INWK+k : STA f_gzs+7+k : NEXT
 LDA INWK+31 : STA f_gzs+16
 LDA XX19 : STA f_gzs+17
 LDA XX19+1 : STA f_gzs+18
 DEC f_gz
.fgk9
 RTS

.f_gback
 STZ f_gz
 FOR k, 0, 3 : LDA f_gzs+k : STA RAND+k : NEXT
 LDA f_gzs+4 : STA Q
 LDA f_gzs+5 : STA XX0
 LDA f_gzs+6 : STA XX0+1
 FOR k, 0, 8 : LDA f_gzs+7+k : STA INWK+k : NEXT
 LDA f_gzs+16 : STA INWK+31
 LDA f_gzs+17 : STA XX19
 LDA f_gzs+18 : STA XX19+1
 RTS

\ F_GUN: the set-up of LL9's part 6 (LL42P) for a ship firing at us, whose
\ gun vertex alone it projects in the game (H_LL42; the frame projects the
\ ship): A = blueprint byte #6, 4 * the vertex's number. XX20 = the offset
\ after the vertex
\ (the loop's end), V = the vertex data (XX0 + 20), CNT = A (its offset in
\ XX3) and Y = its offset in the vertex data, 6 * the number, for part 6's
\ loop at LL48

.F_GUN
 STA CNT
 LSR A
 CLC
 ADC CNT
 PHA
 CLC
 ADC #6
 STA XX20
 LDA XX0
 CLC
 ADC #20
 STA V
 LDA XX0+1
 ADC #0
 STA V+1
 PLA
 TAY
 RTS

\ F_BOMB: BOMBOFF is about to draw the energy bomb's bolt (H_BOMB): its
\ nine lines join the ten points BOMBTBX/BOMBTBY, which BOMBON set; copy
\ them, so the frame draws the last bolt drawn

.F_BOMB
 LDX #9
.fbo1
 LDA BOMBTBX,X          \ (main RAM: G_BOMB runs in game context; bankcheck: ok)
 STA F_BX,X
 LDA BOMBTBY,X          \ (bankcheck: ok)
 STA F_BY,X
 DEX
 BPL fbo1
 STX f_bomb             \ (&FF)
 RTS
.f_bomb  EQUB 0         \ bit 7: a bolt this frame

\ F_LINE: record an enemy laser beam X1,Y1 -> X2,Y2 (8-bit screen coords;
\ at most one per ship recorded: MAXLN)

.F_LINE
 LDX F_NLINE
 CPX #MAXLN
 BCS fli9
 LDA X1
 STA F_LX0,X
 LDA Y1
 STA F_LY0,X
 LDA X2
 STA F_LX1,X
 LDA Y2
 STA F_LY1,X
 INC F_NLINE
.fli9
 RTS

\ F_CLOUD: PTCLS on the explosion cloud at XX19 in record mode, its draw pass
\ (DOEXP falling into it: H_PTCLS, C set) or its erase pass (H_PTCLSE, C
\ clear). The draw pass notes the cloud for the frame: the slot, XSAV, and
\ its data block, INF (f_dots runs PTCLS again on the ship line heap, plotting
\ each particle: T_GAME, F_PDOT). The heap is the cloud's record (bytes 0-2 its size,
\ counter and vertex count, 3-6 its seeds, then the vertices' screen
\ coordinates), and nothing writes it again before the frame: MA15 removes no
\ ship whose cloud was drawn (only those whose explosion has ended, EX2, or
\ that are docked or scooped or far away, none drawn as a cloud), KILLSHP
\ moves only the heaps of the slots above the one it removes, not yet
\ processed in the iteration, and NWSHP takes room below the heaps. Then
\ both passes do what the game keeps of PTCLS (2-build-files/records/live.mjs:
\ nothing else it leaves is read): of the random numbers, only RAND+3 = the
\ planet's z_lo, as PTCLS takes none that last (it keeps RAND+1 itself, and
\ RAND and RAND+2, which its DORND2s step three times a particle, are put
\ back as it found them: the explosion clouds' seed, in the comparison's
\ reference too, MASTER-PLAN.md); and Q, U, TGT, CNT and CNT2 as it leaves
\ them

.F_CLOUD
 BCC fcd1
 LDY F_NDOT
 CPY #MAXDT
 BCS fcd1
 LDA INF                \ (zero page: bankcheck: ok)
 STA F_DX,Y
 LDA INF+1
 STA F_DY,Y
 LDA XSAV
 STA F_DC,Y
 INC F_NDOT
.fcd1
 LDY #0                 \ Q = the cloud's size
 LDA (XX19),Y
 STA Q
 INY                    \ U = the particles per vertex, less one (as PTCLS)
 LDA (XX19),Y
 BPL P%+4
 EOR #&FF
 LSR A
 LSR A
 LSR A
 LSR A
 ORA #1
 STA U
 INY                    \ TGT = the vertex count, 4 * n + 6
 LDA (XX19),Y
 STA TGT
 LDA #10                \ CNT = the last vertex's end: 10, 14, ... up to TGT
.fcd2
 CMP TGT
 BCS fcd3
 ADC #4
 BCC fcd2
.fcd3
 STA CNT
 LDA K%+6               \ RAND+3 = the planet's z_lo, as PTCLS leaves it (it
 STA RAND+3             \ takes no random numbers that last: RAND and RAND+2
                        \ are put back as it found them, the explosion clouds'
                        \ seed, and RAND+1 it puts back itself) (main RAM below
                        \ &3000: bankcheck: ok)
 LDX #&FF               \ CNT2 = &FF
 STX CNT2
 RTS

\ F_SHPPT: record a distant ship as a 2x2 dot at (K3, K4), in its hue

.F_SHPPT
 STY f_ysav
 LDY F_NDOT
 CPY #MAXDT
 BCS fsp9
 LDA K3
 STA F_DX,Y
 LDA K4
 STA F_DY,Y
 LDA TYPE
 ORA #&80               \ bit 7: ship type (bits 0-6), drawn in its dot colour
 STA F_DC,Y
 INC F_NDOT
.fsp9
 LDY f_ysav
 RTS
