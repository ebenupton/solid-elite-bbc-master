# The speed-ups

The port's second part makes the game logic faster, one idea per commit,
without changing what it computes. Each commit keeps the game state byte
for byte the original's at every one of the gate's 10,000 iterations. The
original's wireframe drawing is still in place, and the screen is checked
too: it is the original's at every iteration. Most of the ideas come from
the port's development tree, where a long series of small, measured
speed-ups (the "grind") was made against the filled renderer. Some came from
the Demonstration Disc port. Here they are grouped by routine and idea, in
their final form, and measured afresh on this series.

## How a speed-up is measured

The gate's run is deterministic. The same build gives the same cycles to
the cycle, and the emulated Master runs at 2 MHz. So the cycles per flight
iteration that the gate prints (2,000,000 divided by the flight iterations
per emulated second) are an exact measure. Because the game state is
identical, both builds run the same flight iterations. Each figure below is
the cycles per flight iteration after the commit, and the saving against
the commit before it.

Page crossings move with the code. A commit that moves later code changes
which branches and indexed reads cross a page, by a few cycles either way,
and that is included in its figure. `6-harness/profile.mjs --pagex` counts
the crossing cycles apart. Alignment is left for a final pass, so none of
these commits pads code to keep it in place.

## What the gate checks in this part

The first four commits pass the strict comparison: every recorded byte,
the drawing temporaries included, with the screen. From ADD's MU8 on, the
port's arithmetic leaves some of the temporaries that the drawing code
shares with it (`U`, for example) differently. Nothing reads them before
writing them again. So the gate compares the game state without the drawing
temporaries and line heaps (loose mode), and with the screen: the
wireframe drawn is still the original's, pixel for pixel, at every
iteration.

## The commits

| Commit | Cycles per flight iteration | Saved | Flight it/s |
|---|---:|---:|---:|
| (the end of part 1) | 143,347 | | 13.95 |
| Multiply in MU11 by quarter squares | 141,231 | 2117 | 14.16 |
| Multiply in MULT1 by quarter squares | 140,410 | 821 | 14.24 |
| Multiply in MULTS by quarter squares | 138,286 | 2124 | 14.46 |
| Multiply in MLTU2 and MULT3 by quarter squares | 135,916 | 2370 | 14.71 |
| Subtract the common way round in ADD's MU8, and skip MULT1 for Q = 0 | 133,704 | 2212 | 14.96 |
| Take DVID4's common quotient of 0 without dividing | 131,444 | 2260 | 15.22 |
| Shorten DVID3B2's normalisation | 129,620 | 1824 | 15.43 |
| Take LL5's square root in four-step halves | 129,373 | 247 | 15.46 |
| Negate LL38's underflowed sum without the stack | 129,356 | 17 | 15.46 |
| Patch the coordinates' logs into LL51's dot products | 128,271 | 1085 | 15.59 |
| Unroll TIS2's division | 127,927 | 344 | 15.63 |
| Project only the visible vertices' coordinates in LL9 | 127,717 | 210 | 15.66 |
| Keep XX13 in X in LL145 | 127,692 | 25 | 15.66 |
| Skip MVS4's multiply when the roll or pitch is zero | 127,083 | 610 | 15.74 |
| Scan only the keyboard columns that have a key pressed in FILLKL | 124,134 | 2948 | 16.11 |
| Inline both of MVS5's ADDs | 123,478 | 656 | 16.20 |
| Specialise the stardust loop's arithmetic | 117,558 | 5919 | 17.01 |
| Unroll the main loop's copies of the ship data blocks | 116,186 | 1372 | 17.21 |
| Inline MAS4 in the main flight loop | 116,159 | 27 | 17.22 |
| Copy BLINE's points once | 115,240 | 919 | 17.36 |
| Patch the curve's multipliers into the planet's PLL4 | 113,131 | 2109 | 17.68 |
| Keep FMLTU's argument in an operand | 113,005 | 126 | 17.70 |
| Start ex's token search at the nearest sixteenth token | 112,248 | 758 | 17.82 |
| Inline ADDK in PIX1, and tighten PIXEL2 | 111,970 | 277 | 17.86 |

In all, the speed-ups save 31,377 cycles per flight iteration, 22% of the
game's time in flight: 17.86 flight iterations per emulated second, against
SNG47's 13.97 (1.278 times), with the original's wireframe drawn pixel for
pixel. Each commit's message explains its idea, and the source carries
"Port:" comments at each change.

## Where the cycles went

The biggest wins are the multiplications. Quarter-square tables (1K, `QSL` and
`QSH` at main `&7000`, `elite-qs.asm`) replaces the shift-and-add loops of MU11, MULT1, MULTS,
MLTU2 and MULT3, which every rotation, projection and stardust step uses.
After them come the stardust loop (STL1), where the multipliers are fixed
for a whole pass or particle and are patched into the code, and LL51's dot
products and the planet's curves, where the logs of fixed arguments are
patched in once. Then come divisions that take their common case first
(DVID4, DVID3B2), the unrolled copies of the ship blocks, and the keyboard
scan, which tests 13 columns instead of 112 keys.

## The CPC port's findings

The Amstrad CPC port of Solid Elite, written from this one, sent back the
ideas it had found for the BBC. Those that paid were made on the filled
port one per commit, each measured with `6-harness/profile.mjs` on its
commit and its parent: the cycles per flight iteration of the gate's run,
the bytes, and the rate (cycles saved per byte spent).

| Change | Cycles per iteration | Bytes | Rate |
|---|---:|---:|---:|
| LINSCN calls SOINT only when a channel has a sound | -127 | +11 (low pass: CODE% 11 lower, the shared workspace's gap) | 11.5 |
| stl_pat patches the stardust's multipliers only when ALP1 or BET1 has changed | -43 | +5 (main) | 8.6 |
| MLSA returns (S R) when ALP1 = 0 (stl_pat patches a BRA over its first instruction): the stardust's roll products skipped | -268 | +43 (main) | 6.2 |
| COMPAS removes the old compass dot only when the new one differs (cpdot), else sets what DOT leaves from a copy | -348 | +139 (bank 4) | 2.5 |
| MLTU2 returns 0 at once when Q = 0 (MVEIT's position rotation with a zero roll or pitch) | -71 | +12 (main) | 5.9 |
| f_discspans' slow path: the rows about cy in pairs, clipped by thresholds on the half-width (fcs) | -1182 | +327 (bank 6) | 3.6 |
| R_POLY's phase A without its edge count (r_cc): the walk from the top vertex meets ymax within n - 1 edges | -17 | -22 (ANDY; r_cc's byte in bank 5 goes to the padding after it) | - |
| DIL takes each bar's cache index from DIALS (a fixed slot per bar) rather than working it out from SC | -144 | +4 (bank 4, from the log tables' alignment padding: no free byte lost) | 36 |
| MLSB, the stardust's pitch product, skipped when BET1 = 0 (stl_pat patches a BRA to mlbkj over its first instruction) | -92 | +29 (main and bank 4: the flow moved FEED..BELL from the first container on) | 3.2 |
| PF_HOOK without its copy of the planet's centre into pf_cx and pf_cy, which only the planet's ring read | -71 | -14 (bank 7) | - |
| f_discspans keeps the disc rows it made when the disc, its centre, its radius and the window are as last time and no polygon has been drawn since (F_DROK, which R_POLY clears); a moving disc notes only cy, cx and r | -507 | +167 (bank 6 163, ANDY 3, the shared workspace 1) | 3.0 |

Over the CPC port's findings the gate's run went from 131,505 to 128,635
cycles per flight iteration (15.21 to 15.55 it/s; SNG47 15.93), for 696
bytes. Free bytes before and after:

| Region | Before | After |
|---|---:|---:|
| main RAM, the hot pass's first container (to `&4000`) | 66 | 201 |
| main RAM, the hot pass's second container (from `&7400`) | 72 | 16 |
| bank 4 | 382 | 75 |
| HAZEL | 1,223 | 1,223 |
| shared workspace (its gaps, and below `CODE%`) | 337 | 325 |
| bank 5 | 124 | 124 |
| bank 7 (after the meridian window) | 2,148 | 2,163 |
| ANDY | 37 | 56 |
| bank 6 | 1,428 | 938 |
| total | 5,817 | 5,121 |

## The CPC port's findings, back-ported

The CPC port's plan for the Master (its tree's `docs/MASTER_BACKPORT.md`: about 55 ideas from its speed campaign
and its later size work, with the Master bugs it found) was applied here by hand, one idea per commit, in the
plan's order; `docs/BACKPORT_LOG.md` is the log (each candidate's outcome, how it was checked, the bytes found for
it, and what was left and why). Each figure is `6-harness/profile.mjs`'s on the commit: the cycles per flight
iteration of the gate's run after it, and the saving against the commit before it (page crossings that move with
the code included). Bytes: + spent, - freed, by region; the rate is cycles saved per byte spent.

| Change | Cycles per iteration | Saved | Bytes | Rate |
|---|---:|---:|---|---:|
| B1: F_DROK cleared where a frame empties the disc rows it keeps | 120589 | 10 | +4 bank 6 | 2.5 |
| M1: ARCTAN is Area: none, and its table ACT is gone | 120564 | 25 | -69 bank 4, -32 HAZEL | - |
| M2: LASLI2's drawing of the laser lines is gone | 120564 | 0 | -66 bank 4 | - |
| M4: SIGHT's tail is gone: H_SIGHT's work is in SIGHT | 120559 | 4 | -29 bank 4, -40 below CODE% | - |
| M3: ylookup worked out, not looked up | 120555 | 5 | -256 bank 4 | - |
| M5: BOMBOFF's loop of nine lines is gone | 120519 | 36 | -38 main RAM to &4000, -11 below CODE% | - |
| M6: DOVDU19 and VNT3 are gone | 120483 | 36 | -3 bank 4, -25 bank 7, -6 below CODE% | - |
| M7: TT224's repeated gnum set-up is gone | 120461 | 22 | -8 bank 7 | - |
| Q policy (plan 5.5): Q = 0 at the altitude check | 120460 | 1 | +2 main RAM to &4000 | 0.7 |
| D1: The disc rows' window clamps are gone (r_dp2, r_drg) | 120097 | 362 | -24 bank 5 disc window | - |
| F1: f_sight2 settles a bit-7 hit in line | 119654 | 443 | +24 bank 6 | 18.5 |
| G7: MALW copies back only what MVEIT can have changed, for the planet and the sun | 119532 | 122 | +26 main RAM to &4000 | 4.7 |
| S7: STL1's dead non-record-mode machinery is gone | 119303 | 228 | -28 main RAM to &4000 | - |
| G3: lv_mul by quarter squares | 119155 | 149 | +28 bank 4 | 5.3 |
| D5: R_SETBUF patches the plain rows' and R_DISC2's operands lazily | 119071 | 84 | +8 bank 5 disc window, +33 bank 5 shared | 2.1 |
| G9: ZEKTRAN unrolled | 118973 | 97 | +29 bank 4 | 3.4 |
| G10: MA26: one test of QQ11 OR VIEW, and HITCH's z_sign exit in line | 118895 | 78 | +12 main RAM to &4000 | 6.5 |
| F5: F_FRAME skips the calls with nothing to do | 118830 | 66 | +20 bank 6 | 3.3 |
| G13: MALC sets INF from malct for slots 0-5 | 118805 | 25 | +6 main RAM to &4000 | 4.1 |
| G14: MA15's copy of the ship's energy moves to MA14 | 118769 | 36 | 0 | - |
| F2: f_text2's fast path for one unchanged row | 118618 | 150 | +151 bank 6 | 1.0 |
| S4: MU8 in line for MLSA and MLS2A | 118453 | 166 | +86 main RAM to &4000 | 1.9 |
| C9: PF_HOOK keeps XC, COL, YC and QQ17 only when it makes records | 118414 | 38 | 0 | - |
| C10: pc_a9 zeroed only when d = 0 | 118389 | 25 | +1 bank 7 | 25.3 |
| G1: Dashboard: an indicator is drawn only when its source has changed | 117078 | 1311 | 0 | - |
| G2: MVS4: MAD with alpha and beta patched in (mv4ma, mv4mb) | 116387 | 690 | +196 bank 4 | 3.5 |
| G4: NORM's square root by table | 116055 | 332 | +126 bank 4, +192 HAZEL | 1.0 |
| G6: SPS2's A / 10 by a 64-byte table | 115828 | 227 | -6 bank 4, +64 HAZEL | 3.9 |
| C2: PC_ROWS: one pass over the thresholds | 115266 | 562 | +82 bank 7 | 6.9 |
| G8: MV45: z -= DELTA in line | 115131 | 136 | +31 bank 4 | 4.4 |
| grind (hot pass): T1SYNC is in the cold pass | 115048 | 83 | -35 main RAM to &4000, +35 bank 7, +9 below CODE% | 9.2 |
| S3: STL1's y - beta * 256 with -beta patched in per pass | 114449 | 598 | +50 main RAM to &4000 | 12.0 |
| S1: STL1's multiplies through an offset quarter-square table | 113551 | 899 | +1 main RAM to &4000, +512 HAZEL | 1.8 |
| grind (hot pass): TKN2 and QQ16 are in HAZEL | 113556 | -6 | -90 main RAM to &4000, +90 HAZEL | - |
| S2: MLSB skipped when |y_hi| * b < 256 | 113190 | 367 | +41 main RAM to &4000, +32 HAZEL | 5.0 |
| C1: PC_ROWS moves the last call's rows when pf_hold kept the records | 111744 | 1445 | +387 bank 7 | 3.7 |
| S6: R_STARPLOT: no clip tests for records inside the window | 111518 | 226 | +1 main RAM to &4000, -67 main RAM from &7400, +153 bank 4, -4 bank 5 shared | 2.7 |
| G18: IRQ1 reads the ADC only when the joystick or the Bitstik is configured | 111436 | 82 | +8 below CODE% | 10.2 |
| grind (hot pass): shpcol, scacol and UNIV are in HAZEL | 111414 | 22 | -98 main RAM to &4000, +98 HAZEL | - |
| D2: r_dmb's row loop ends on a sentinel | 111350 | 64 | +25 bank 5 disc window | 2.5 |
| F3: F_FRAME keeps 14 fewer zero-page bytes | 111137 | 213 | -140 bank 6 | - |
| grind (HAZEL, for S8): RUPLA, RUGAL and RUTOK are in the cold pass again | 111139 | -1 | -696 HAZEL, +696 bank 7 | - |
| S8: STL1's kill tests and screen coordinates from two tables | 111078 | 60 | -19 main RAM to &4000, +512 HAZEL | 0.1 |
| grind (bank 5 disc window, for D2b/D3): The kept rows' bank 5 part is in the shared region | 111075 | 3 | -108 bank 5 disc window, +108 bank 5 shared | - |
| D2 (its second part): r_dmb: r_dpe's head in line | 111005 | 71 | +39 bank 5 disc window | 1.8 |
| D3: A row whose right end alone moved: r_dpr | 110777 | 227 | +61 bank 5 disc window, +89 bank 5 shared | 1.5 |
| S11: KILL1's three DORNDs in line | 110717 | 61 | +48 main RAM to &4000 | 1.3 |
| grind (bank 5 shared region, for D4): R_INIT is in the glue area | 110723 | -6 | -70 bank 5 shared, +70 below CODE% | - |
| D4: Black strips: r_swk, a black copy of r_sw | 110364 | 359 | +10 bank 5 disc window, +103 bank 5 shared | 3.2 |
| G5: SCAN's deferred erase: an unchanged blip is not drawn twice | 110240 | 124 | +97 main RAM to &4000, +67 main RAM from &7400, +10 bank 4 | 0.7 |

Over the back-port the gate's run went from 120,599 to 110,240 cycles per flight iteration (16.58 to 18.14 it/s;
SNG47 15.43), the gate passing on the series' tip. Free bytes before and after:

| Region | Before | After |
|---|---:|---:|
| main RAM, the hot pass's first container (to `&4000`) | 86 | 24 |
| main RAM, the hot pass's second container (from `&7400`) | 3 | 3 |
| bank 4 | 156 | 12 |
| HAZEL | 1,223 | 451 |
| below `CODE%` (to the shared workspace's last variable) | 30 | 0 |
| bank 5, the disc window | 14 | 3 |
| bank 5, the shared region (its end, and its two gaps) | 266 | 10 |
| bank 7 (after the meridian window) | 1,251 | 83 |
| ANDY | 30 | 30 |
| bank 6 | 937 | 878 |

