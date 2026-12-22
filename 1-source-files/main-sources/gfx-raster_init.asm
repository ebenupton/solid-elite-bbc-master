\ ============================================================================
\ raster_init.asm -- R_INIT, the rasteriser's set-up, run once (T_INIT, from
\ F_INIT, with the rasteriser's bank paged in), in the glue area (elite-glue.asm,
\ after the trampolines: main RAM below &3000, seen with any bank paged), so
\ that bank 5 keeps its room.
\ ============================================================================
.R_INIT
{
  LDA #1                  \ (the clip window's zero page addresses as numbers:
  STA &0A                 \ assembled before gfx-raster.asm defines R_CL .. R_CB,
  STA &0C                 \ asserted in elite-gfx.asm)
  LDA #254
  STA &0B
  LDA #191
  STA &0D
  LDA #&FF
  STA R_SCOL
  STA R_NDT
  STA R_PRWT
  STZ R_NDB
  STZ R_NDF
  STZ R_SN
  STZ R_PN
  STZ R_PRWB
  LDA #1                  \ buffer 1's state, then buffer 0's (each R_SETBUF
.ib                       \ patching, as R_PRBUF starts as 0), ending with 0
  PHA
  JSR R_SETBUF            \ bankcheck: ok (T_INIT pages bank 5 in)
  JSR R_RESETBUF          \ bankcheck: ok
  PLA
  DEC A
  BPL ib
  JSR k_clear             \ no kept rows (T_INIT pages the disc window: bankcheck: ok)
  LDX #192
.il
  LDA #&FF
  STA R_WL-1,X
  STZ R_WR-1,X
  DEX
  BNE il
  RTS
}
