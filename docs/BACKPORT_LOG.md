# Back-porting the CPC port's findings: the log

The plan is `docs/MASTER_BACKPORT.md` in the CPC port's tree (its candidates' ids are used here). Each change was
made by hand on this port, one per commit, in the plan's order (phase 0, then by phase), measured with
`6-harness/profile.mjs` on its commit (cycles per flight iteration of the gate's run, exact: the emulation is
deterministic), and gated with `make verify`. Bytes are the free space the build reports, by region, before and
after (+ spent, - freed).

**Result:** `make verify` passes on the series' tip (F3, b72ab53; the series was reworded after the gate, with the same tree): VERIFY PASS, game state identical at all 10,000 iterations and every regression passing, at **111,131 cycles per flight iteration against 120,599 at ac16ec3: 9,468 saved (7.9%)**, 18.00 flight iterations per emulated second against SNG47's 15.43 (1.166 times).

Applied: B1, M1-M7, the Q policy (5.5), D1, D2 (its sentinel part), D5, F1, F2, F3, F5, G1-G4, G6-G10, G13, G14,
G18, S1-S4, S6, S7, C1 (the fast path), C2, C9, C10, and three byte-grind commits for the hot pass. None measured
as a loss; X2 (a pure move) costs 6 cycles of page crossings. Not done: see the last section.

Each commit's own figure below is profile.mjs's on that commit (a figure differs from the commit before it by the change and by the page crossings that move with the code).

## Commits

| Commit | Id | Change | Cycles/iter after | Saved | Bytes (+ spent, - freed) |
|---|---|---|---:|---:|---|
| 65ed251 | B1 | F_DROK cleared where a frame empties the disc rows it keeps | 120589 | 10 | bank 6 +4 |
| fb46d28 | M1 | ARCTAN is Area: none, and its table ACT is gone | 120564 | 25 | bank 4 -69, HAZEL -32 |
| 85987e4 | M2 | LASLI2's drawing of the laser lines is gone | 120564 | 0 | bank 4 -66 |
| ee067d7 | M4 | SIGHT's tail is gone: H_SIGHT's work is in SIGHT | 120559 | 4 | bank 4 -29, below CODE% -40 |
| 1eded4b | M3 | ylookup worked out, not looked up | 120555 | 5 | bank 4 -256 |
| ee9ef31 | M5 | BOMBOFF's loop of nine lines is gone | 120519 | 36 | hot1 -38, below CODE% -11 |
| 10d98c3 | M6 | DOVDU19 and VNT3 are gone | 120483 | 36 | bank 4 -3, bank 7 -25, below CODE% -6 |
| 78fa20b | M7 | TT224's repeated gnum set-up is gone | 120461 | 22 | bank 7 -8 |
| 382e457 | Q policy (plan 5.5) | Q = 0 at the altitude check | 120460 | 1 | hot1 +2 |
| fca56fd | D1 | The disc rows' window clamps are gone (r_dp2, r_drg) | 120097 | 362 | b5 window -24 |
| fe476d6 | F1 | f_sight2 settles a bit-7 hit in line | 119654 | 443 | bank 6 +24 |
| 06393b9 | G7 | MALW copies back only what MVEIT can have changed, for the planet and the sun | 119532 | 122 | hot1 +26 |
| 18080f5 | S7 | STL1's dead non-record-mode machinery is gone | 119303 | 228 | hot1 -28 |
| 84c3c81 | G3 | lv_mul by quarter squares | 119155 | 149 | bank 4 +28 |
| 3b169af | D5 | R_SETBUF patches the plain rows' and R_DISC2's operands lazily | 119071 | 84 | b5 window +8, b5 shared +33 |
| bd20628 | G9 | ZEKTRAN unrolled | 118973 | 97 | bank 4 +29 |
| 658d588 | G10 | MA26: one test of QQ11 OR VIEW, and HITCH's z_sign exit in line | 118895 | 78 | hot1 +12 |
| 4818d77 | F5 | F_FRAME skips the calls with nothing to do | 118830 | 66 | bank 6 +20 |
| bc73db5 | G13 | MALC sets INF from malct for slots 0-5 | 118805 | 25 | hot1 +6 |
| b5b955c | G14 | MA15's copy of the ship's energy moves to MA14 | 118769 | 36 | 0 |
| 0eba103 | F2 | f_text2's fast path for one unchanged row | 118618 | 150 | bank 6 +151 |
| 8f067e4 | S4 | MU8 in line for MLSA and MLS2A | 118453 | 166 | hot1 +86 |
| b89fd8a | C9 | PF_HOOK keeps XC, COL, YC and QQ17 only when it makes records | 118414 | 38 | 0 |
| 17f14f9 | C10 | pc_a9 zeroed only when d = 0 | 118389 | 25 | bank 7 +1 |
| 323e145 | G1 | Dashboard: an indicator is drawn only when its source has changed | 117078 | 1311 | 0 |
| eae4b29 | G2 | MVS4: MAD with alpha and beta patched in (mv4ma, mv4mb) | 116387 | 690 | bank 4 +196 |
| 81c12b6 | G4 | NORM's square root by table | 116055 | 332 | bank 4 +126, HAZEL +192 |
| d70a40e | G6 | SPS2's A / 10 by a 64-byte table | 115828 | 227 | bank 4 -6, HAZEL +64 |
| 192f29d | C2 | PC_ROWS: one pass over the thresholds | 115266 | 562 | bank 7 +82 |
| 1f0f961 | G8 | MV45: z -= DELTA in line | 115131 | 136 | bank 4 +31 |
| dcb92e3 | grind (hot pass) | T1SYNC is in the cold pass | 115048 | 83 | hot1 -35, bank 7 +35, below CODE% +9 |
| f369b86 | S3 | STL1's y - beta * 256 with -beta patched in per pass | 114449 | 598 | hot1 +50 |
| d88bef8 | S1 | STL1's multiplies through an offset quarter-square table | 113551 | 899 | hot1 +1, HAZEL +512 |
| 7978aa7 | grind (hot pass) | TKN2 and QQ16 are in HAZEL | 113556 | -6 | hot1 -90, HAZEL +90 |
| 7d848a7 | S2 | MLSB skipped when |y_hi| * b < 256 | 113190 | 367 | hot1 +41, HAZEL +32 |
| b6df593 | C1 | PC_ROWS moves the last call's rows when pf_hold kept the records | 111744 | 1445 | bank 7 +387 |
| 701f976 | S6 | R_STARPLOT: no clip tests for records inside the window | 111518 | 226 | hot1 +1, hot2 -67, bank 4 +153, b5 shared -4 |
| b998a06 | G18 | IRQ1 reads the ADC only when the joystick or the Bitstik is configured | 111436 | 82 | below CODE% +8 |
| e1a708a | grind (hot pass) | shpcol, scacol and UNIV are in HAZEL | 111414 | 22 | hot1 -98, HAZEL +98 |
| cedbfdb | D2 | r_dmb's row loop ends on a sentinel | 111350 | 64 | b5 window +25 |
| b72ab53 | F3 | F_FRAME keeps 14 fewer zero-page bytes | 111137 | 213 | bank 6 -140 |

## How each change was checked

- **The gate**, `make verify`, on the series' tip (each commit's game state is the original's at every one of the
  10,000 iterations, and the regressions pass; the tip is where every change is in at once). Changes that move
  no game state were also checked where they act:
  - **Renderer:** `mfbcmp.mjs --frames` over the gate's 10,000 iterations: ac16ec3, B1 and S2 (every renderer
    change up to it: D1, F1, D5, F5, F2, C9, C10, C2) and C1 hash identically, all 9,939 frames. B1 also on the
    views run (`mfbdump.mjs --views`, identical) and on a posed scene that shows the fix. `test_raster.py` in full
    (merid, caps, pmath, the disc and second-disc scenes, stars) on the tip.
  - **Stardust** (S7, S4, S3, S1, S2, S6): `test_stars.py` against ac16ec3, 3,000 calls each (stl_dvs 907 times).
  - **Maths** (exhaustive or wide, on py65): G3's lv_mul (every a, 51,200 v), G2's patched MADs (every A, every
    rate, 196,608 (S R): A, X, P, T, T1, N, Z, C as MAD), G4's nrsq (all 65,536 N: Q, X, Y, S, T, N, Z as LL5).
  - **F3:** a poison build (FPOISON: the bytes not kept get &A5 EOR MCNT at each frame's end) passes the gate's
    compare (10,000 iterations), its views run (1,500) and msunslot.
- **Tooling changed with the code**, where a change altered a contract the tools assumed: `test_stars.py` (GFORCE
  may move; S6's clip bit), `raster_model.py`/`test_raster.py` (S6: records outside the window carry bit 7),
  `msavetest.mjs` (S1: HAZEL's data now starts at &C000 with SQTL, not at XX21), `mfbcmp.mjs`/`mfbdump.mjs`
  (`--views`).

## The byte grind

Bytes were found as the candidates needed them, cheapest first:

| Where | Bytes freed | Cycles/iter it costs | How |
|---|---:|---:|---|
| bank 4 | 69 + 66 + 29 + 256 + 3 | 0 | M1-M4, M6: dead code and the ylookup table (M3 adds about 6 cycles a docked-screen line, none in flight) |
| main RAM (hot1) | 38 | 0 | M5 |
| main RAM (hot1) | 35 | 0 (9 bytes of stub below CODE%) | X1: T1SYNC, run once, into the cold pass |
| main RAM (hot1) | 90 | 0 | X2: TKN2 and QQ16 into HAZEL (HAZEL -90) |
| main RAM (hot1) | 98 | 0 | X3: shpcol, scacol, UNIV into HAZEL (HAZEL -98) |
| bank 4 (ACCCON X) | 15 | 0 | G1: ADDK's head, dead once DIALS stopped calling it |
| below CODE% | 40 + 11 + 6 | 0 | M4, M5, M6 (H_SIGHT, H_LLINE, DOVDU19 and VNT3) |
| bank 6 | 140 | -196 (a saving) | F3 |
| bank 5 disc window | 24 | -362 (a saving) | D1 |

Every byte freed cost no cycles in flight, so no trade was made at a rate worse than the candidates funded (the
cheapest of which spends about 1 cycle per byte).

## Not done, and why

| Id | Est. (plan) | Why not |
|---|---:|---|
| C3 | 290 | pm_fdiv's divisor reuse: a key compare on every call costs most of what the reuse saves (about 100 net); left. |
| C4-C8 | 25-400 each | Not reached. C1 now serves the keep frames without PC_ROWS' full build, which shrinks C4's and C5's share. |
| D3 | 800-1,400 | r_dp2 already reaches the left-ends-equal case (requal) directly, and D1 took 12 cycles off every row; a short path from r_dmb needs a count and colour test as well, and the disc window had 5 bytes left after D2. |
| D4 | 300 | Competes with D3 for the shared region; not reached. |
| D6, D7, D9 | 57-150 | Not reached. |
| D8 | 50-100 | The shared workspace's arrays are placed by measurement (elite-gfx.asm's note); putting R_DIRTYL at a low byte of &00/&40 moves R_DISCR's crossings to rows 64 and up, and f_sight2's page rule (its scan's rows in one page of R_DIRTYR) would need reworking. Left for a measured layout pass. |
| F4 | 170-520 | Needs R_PRWT..R_PRDYB moved where bank 6 sees them, and the guard against section 5.2's stale extents. Not reached. |
| F6 | 50-60 | Every trampoline's callers (and tail-callers' callers) must be shown not to read A or N/Z; not reached. |
| F7, M8, M9 | size only | Not needed: ANDY and bank 6 had room for every change made. |
| G5 | 300-450 | SCAN is ACCCON X code in bank 4 before the page-aligned log tables, which have 8 bytes of slack left: its 60 bytes would move them a page. Its gain also rests on an unmeasured share of unchanged blips, and every MVEIT exit must pair the deferred erase. Left. |
| G11, G12, G15-G17, G19, S10, S11 | 30-80 each | Not reached (each under 100 cycles). |
| S5, S9 | 120-400 | Not reached. |
| S8 | 300 | Its two 256-byte tables do not fit HAZEL (267 bytes left after S1, G4, G6, S2 and the grind's moves). |
| M10, M11 | (size) | Design changes (plan section 2.6), not back-ports: not attempted. |
| Bugs 5.2-5.4 | - | 5.2 is transient and unconfirmed; 5.3 and 5.4 would diverge from SNG47 and need reference patches. Not changed. |

