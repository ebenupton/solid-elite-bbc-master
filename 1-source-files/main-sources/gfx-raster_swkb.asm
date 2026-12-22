\ ============================================================================
\ raster_swkb.asm -- r_swk's right half (gfx-raster_swk.asm): both ends in
\ columns 32..63, in bank 5's gap between the second disc's left ends
\ (elite-gfx.asm); one byte is r_swkob, in the disc window.
\ ============================================================================
.r_swkh
{
  EOR RZ_SA
  CMP #4
  BCS mb
  JMP r_swkob             \ one byte, columns 32..63
.mb
  LDY r_xo,X              \ both in columns 32..63: the first byte
  LDA r_lm,X
  EOR #&FF
  AND (RZ_PB),Y
  STA (RZ_PB),Y
  LDA r_jm,X              \ (C = 1) 253 - 3n, C = 0
  LDX RZ_SA               \ X = the last pixel from here
  SBC r_jm,X
  ADC #192                \ H's store of column cl + n: 189 - 3n (C = 1)
  CMP #186
  BCS P%+5
  JMP r_swkr              \ n >= 2
  BNE lb                  \ n = 0
  TYA                     \ n = 1: in line
  ADC #7                  \ (C = 1: + 8)
  TAY
  LDA #0
  STA (RZ_PB),Y
.lb
  LDY r_xo,X              \ the last byte
  LDA r_rm,X
  EOR #&FF
  AND (RZ_PB),Y
  STA (RZ_PB),Y
  RTS
}
