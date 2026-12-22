\ ============================================================================
\ raster_reset.asm -- R_RESETBUF (T_RESETBUF, R_INIT) and r7_reset1, in the
\ shared region for room (in the room below the per-x tables, after
\ gfx-raster_lcold.asm: elite-gfx.asm); they use nothing of either window.
\ ============================================================================
\ ============================================================================
\ R_RESETBUF: the current buffer's state, not the screen
\ ============================================================================
.R_RESETBUF
{
  LDX R_PRBUF             \ (this buffer's arrays: their high bytes, as R_SETBUF
  LDA r_sbh_dl,X          \ patches them; a loop over both buffers' copies made
  STA d1+2                \ smaller, as it runs only on a reset: R_DIRTYR,
  INC A                   \ R_DISCR and R_DISCL's bases are in the next three
  STA d3+2                \ pages, asserted below)
  INC A
  STA d4+2
  INC A
  STA d2+2
  LDA r_sbh_bdn,X
  STA d5+2
  LDY #191
.lp
  LDA #&FF
.d1
  STA R_DIRTYL0,Y
.d2
  STA R_DISCL0,Y
  LDA #0
.d3
  STA R_DIRTYR0,Y
.d4
  STA R_DISCR0,Y
.d5
  STA R_BDN0,Y            \ (no span, no boundaries: r_dpe)
  DEY
  CPY #&FF
  BNE lp
}
ASSERT HI(R_DIRTYR0) = HI(R_DIRTYL0) + 1 AND HI(R_DISCR0) = HI(R_DIRTYL0) + 2 AND HI(R_DISCL0) = HI(R_DIRTYL0) + 3
ASSERT HI(R_DIRTYR1) = HI(R_DIRTYL1) + 1 AND HI(R_DISCR1) = HI(R_DIRTYL1) + 2 AND HI(R_DISCL1) = HI(R_DIRTYL1) + 3
                          \ (on into r7_reset1, which follows, X = R_PRBUF)
.r7_reset1
  LDA #&FF
  STA R_PRDYT,X
  STA R_PRDST,X
  STA R_S2T,X             \ (the second disc's rows: none, and no colour, so
  STZ R_S2B,X             \ that R_DISC2 draws its next rows whole and never
  STZ R_S2C,X             \ reads its spans as they were: gfx-raster_disc2.asm)
  STZ R_PRDYB,X
  STZ R_PRDSB,X
  STZ R_PRSCNT,X
  STZ R_PRECNT,X
  STZ R_PRBMODE,X
  RTS

\ r_dpr: r_dp2 for a row whose left end is the same and whose right end has
\ moved (X = RZ_Y = row; both spans are then not empty, as an empty span is
\ 255, 0 at both ends): only the right end's strip, oR+1 .. nR in the disc
\ colour (grown) or nR+1 .. oR black (shrunk), with R_WL/R_WR and
\ R_PRWT/R_PRWB as r_dp2 sets them for it (its requal path), without its
\ general set-up.  Returns X = RZ_Y.  (Here, below the per-x tables, as the
\ disc window, whose r_dmb and r_dla call it, has no room for it.)
.r_dpr
{
  TXA                     \ row pointers
  AND #7
  STA RZ_PA
  STA RZ_PB
  LDA r_ypg,X
  STA RZ_PA+1
  INC A
  STA RZ_PB+1
  LDA R_NDISCR,X
.^r_pt163 LDY r_sr,X
.^r_pt164 STA r_sr,X
  STY RZ_T1               \ oR
  CMP RZ_T1
  BCC shr
  TAY                     \ grown: oR+1 .. nR in the disc colour (Y = nR);
  ORA #3                  \ R_WR = nR OR 3, R_WL = (oR+1) AND &FC
  STA R_WR,X
  LDA RZ_T1
  INC A
  AND #&FC
  STA r_wmin
  TXA                     \ the row's disc colour (R_DCE / R_DCO by parity)
  AND #1
  TAX
  LDA R_DCE,X
  LDX RZ_T1
  INX
  JSR r_sw
.j
  JMP r_dpfin             \ (r_dp2's end: R_WL = r_wmin, R_PRWT/R_PRWB, X = RZ_Y)
.shr
  INC A                   \ shrunk: nR+1 .. oR black; R_WL = (nR+1) AND &FC,
  TAY                     \ R_WR = oR OR 3
  AND #&FC
  STA r_wmin
  LDA RZ_T1
  ORA #3
  STA R_WR,X
  TYA
  TAX
  LDY RZ_T1
  STZ RZ_COL
  JSR r_sw+2              \ (past r_sw's STA RZ_COL: black)
  BRA j
}

