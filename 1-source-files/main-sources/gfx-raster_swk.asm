\ ============================================================================
\ raster_swk.asm -- r_swk: r_sw (gfx-raster_disc.asm) in black, for the strips
\ that black out what a disc or a strip left behind: each end byte is the old
\ byte AND NOT the pixels' mask, where r_sw's is (RZ_COL EOR old) AND mask EOR
\ old, and RZ_COL is set (to 0) only on the paths that read it (a span across
\ the halves, r_spc; the row's run, whose exit writes the last byte).  Its
\ left half's cases are here, in the shared region; the right half's in the
\ gap between the second disc's left ends (gfx-raster_swkb.asm) and, for one
\ byte, in the disc window (r_swkob, after r_sw).
\ Pixels X .. Y (X <= Y) of the row (RZ_PA/RZ_PB set); clobbers as r_sw.
\ ============================================================================
.rs_putk                  \ rs_put in black (gfx-raster_disc.asm, strips)
  CPX r_wmin
  BCS P%+5
  STX r_wmin
  STY r_wmax
.r_swk
{
  STY RZ_SA
  TXA
  BMI hx                  \ X >= &80, so Y >= &80 too (X <= Y)
  EOR RZ_SA
  BMI cross               \ X in columns 0..31, Y in 32..63
  CMP #4
  BCC oa                  \ one byte, columns 0..31
  LDY r_xo,X              \ both in columns 0..31: the first byte
  LDA r_lm,X
  EOR #&FF
  AND (RZ_PA),Y
  STA (RZ_PA),Y
  LDA r_j,X               \ n whole bytes between: 255 - 3n, C = 0
  LDX RZ_SA               \ X = the last pixel from here
  CLC
  SBC r_jm,X
  ADC #97                 \ L's store of column cl + n: 96 - 3n (C = 1)
  CMP #93
  BCC run                 \ n >= 2
  BNE la                  \ n = 0
  TYA                     \ n = 1: in line
  ADC #7                  \ (C = 1: + 8)
  TAY
  LDA #0
  STA (RZ_PA),Y
.la
  LDY r_xo,X              \ the last byte
  LDA r_rm,X
  EOR #&FF
  AND (RZ_PA),Y
  STA (RZ_PA),Y
  RTS
.oa
  LDY r_xo,X              \ one byte, columns 0..31
  LDA r_lm,X
  LDX RZ_SA
  AND r_rm,X
  EOR #&FF
  AND (RZ_PA),Y
  STA (RZ_PA),Y
  RTS
.hx
  JMP r_swkh              \ (gfx-raster_swkb.asm)
.cross
  STZ RZ_COL
  JMP r_swx
.run                      \ the row's run, with RZ_COL = 0 for its exit
.^r_swkr
  STZ RZ_COL
  JMP r_swr
}
