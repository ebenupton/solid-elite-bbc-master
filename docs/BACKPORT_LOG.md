# Back-porting the CPC port's findings: the log

The plan is `docs/MASTER_BACKPORT.md` in the CPC port's tree (its candidates' ids are used here). Each change was
made by hand on this port, one per commit, in the plan's order (phase 0, then by phase), measured with
`6-harness/profile.mjs` on its commit (cycles per flight iteration of the gate's run, exact: the emulation is
deterministic), and gated with `make verify`. Bytes are the free space the build reports, by region, before and
after (+ spent, - freed).

**Result:** `make verify` passes on the series' tip (G5, dda87f5; the commits were reworded after the gate, with the same tree): VERIFY PASS, game state identical at all 10,000 iterations and every regression passing, at **110,240 cycles per flight iteration against 120,599 at ac16ec3: 10,359 saved (8.6%)**, 18.14 flight iterations per emulated second against SNG47's 15.43 (1.175 times). (Earlier gates: on F3, 111,131; on S11, 110,717.) The soak below found one bug, in G14; its fix (d47cbcf, two branch targets) leaves the layout and the figure as they were: `make verify` passes on it at 110,239.9 cycles per flight iteration.

Each commit's own figure below is profile.mjs's on that commit (a figure differs from the commit before it by the change and by the page crossings that move with the code). "?" is a commit whose profile is still to run.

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
| b5b955c | G14 | MA15's copy of the ship's energy moves to MA14 (a laser hit on the station broke it: fixed in d47cbcf, below) | 118769 | 36 | 0 |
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
| 9976f20 | grind (HAZEL, for S8) | RUPLA, RUGAL and RUTOK are in the cold pass again | 111139 | -1 | HAZEL -696, bank 7 +696 |
| 235d39f | S8 | STL1's kill tests and screen coordinates from two tables | 111078 | 60 | hot1 -19, HAZEL +512 |
| 06a182f | grind (bank 5 disc window, for D2b/D3) | The kept rows' bank 5 part is in the shared region | 111075 | 3 | b5 window -108, b5 shared +108 |
| 88b4b15 | D2 (its second part) | r_dmb: r_dpe's head in line | 111005 | 71 | b5 window +39 |
| c424df2 | D3 | A row whose right end alone moved: r_dpr | 110777 | 227 | b5 window +61, b5 shared +89 |
| 455787e | S11 | KILL1's three DORNDs in line | 110717 | 61 | hot1 +48 |
| 7499598 | grind (bank 5 shared region, for D4) | R_INIT is in the glue area | 110723 | -6 | b5 shared -70, below CODE% +70 |
| 188ba21 | D4 | Black strips: r_swk, a black copy of r_sw | 110364 | 359 | b5 window +10, b5 shared +103 |
| dda87f5 | G5 | SCAN's deferred erase: an unchanged blip is not drawn twice | 110240 | 124 | hot1 +97, hot2 +67, bank 4 +10 |

## How each change was checked

- **The gate**, `make verify`, on the series' tip (F3's first, then S11's, then G5's) (each commit's game state is the original's at every one of the
  10,000 iterations, and the regressions pass; the tip is where every change is in at once). Changes that move
  no game state were also checked where they act:
  - **Renderer:** `mfbcmp.mjs --frames` over the gate's 10,000 iterations: ac16ec3, B1 and S2 (every renderer
    change up to it: D1, F1, D5, F5, F2, C9, C10, C2) and C1 hash identically, all 9,939 frames. B1 also on the
    views run (`mfbdump.mjs --views`, identical) and on a posed scene that shows the fix. `test_raster.py` in full
    (merid, caps, pmath, the disc and second-disc scenes, kept rows, stars) on the tip, and mfbcmp on D3's tree
    (S8, X5, D2b and D3 in): all 9,939 frames as ac16ec3's.
  - **Stardust** (S7, S4, S3, S1, S2, S6, S8, S11): `test_stars.py` against ac16ec3, 3,000 calls each (stl_dvs 907 times).
  - **Maths** (exhaustive or wide, on py65): G3's lv_mul (every a, 51,200 v), G2's patched MADs (every A, every
    rate, 196,608 (S R): A, X, P, T, T1, N, Z, C as MAD), G4's nrsq (all 65,536 N: Q, X, Y, S, T, N, Z as LL5).
  - **F3:** a poison build (FPOISON: the bytes not kept get &A5 EOR MCNT at each frame's end) passes the gate's
    compare (10,000 iterations), its views run (1,500) and msunslot.
- **D4** (black strips): `test_raster.py` in full on the tip, and `mfbcmp.mjs --frames` on D4's tree: all 9,939
  frames as D3's.
- **G5** (the scanner's deferred erase): before it was made, the share of unchanged blips was measured on the
  gate's run (`mcompare.mjs --trace` of SCAN with the ship's coordinates, the blips worked out offline): 0.89
  MVEIT pairs an iteration, 0.40 with the same blip, 0.14 with a moved one, 0.35 with none. After: the gate
  (deadregs: SCANS's registers), and `mfbcmp.mjs --frames --dash` (new: the dashboard, shadow RAM's
  `&7000-&7FFF`, which the 3D view's hashes leave out) on D4's and G5's trees: all 9,939 frames' dashboards
  identical (2,935 different dashboards among them), and the 3D view's frames as D4's. A first version failed the
  gate (a planet's MV5 found a ship's stale note, and SCANS's first branch was a byte off): MV3 clears pV for the
  planet and sun, which reach MV5 without MV30.
- **Tooling changed with the code**, where a change altered a contract the tools assumed: `test_stars.py` (GFORCE
  may move; S6's clip bit), `raster_model.py`/`test_raster.py` (S6: records outside the window carry bit 7),
  `msavetest.mjs` (S1: HAZEL's data now starts at &C000 with SQTL, not at XX21), `mfbcmp.mjs`/`mfbdump.mjs`
  (`--views`), `test_raster.py`'s wrapper (X5: the kept rows' part in the shared region), `test_stars.py` (S8: V
  not compared), `msunslot.mjs` (SUNUP's watch ended at an instruction outside it at its own depth: an interrupt at
  its RTS had kept it open through NWSPS, a false failure on S11's tip with the game state identical); `test_raster.py`'s wrapper (D4: r_swk's two files), `mfbcmp.mjs` (`--dash`).

## The soak

`make verify` flies one scripted pilot. To find what it misses, the series' tip was played by Dom Pajak's
elite-agent (its `cplayer`, at 4114559) on SNG47 while the port replayed every keyboard and joystick read in
lockstep (agentplay, from the development tree's `master/tools/agentplay`, set up in scratch with this build's
disc and symbols, SNG47 with the build's `sunref.json` patch, and `--deadregs` throughout: the registers each
routine claims dead are scrambled at its return). The game state was compared at every iteration, and the
dashboards as drawn; crashes, hangs, BRKs, page `&0D` writes and the save files on the two discs were checked
too. A short session on ac16ec3 replayed clean first, proving the set-up.

**One bug, in G14.** On 552ed1c, a curious-mode career as the `deadly` commander (seed 1005) diverged at
iteration 23,619 in slot 1's energy (SNG47 240, the port 2), as the agent fired on the space station. G14 had put
`LDY #35 : STA (INF),Y` after `MA14`'s `STA INWK+35`, and two branches still went to the original's `MA14+2`:
a hit on the station, and a hit on a Constrictor or Cougar by a laser other than military. `MA14+2` was now the
store, so those hits wrote `A` as the ship's energy (`SST`, 2, for the station; the laser power for the
super-ships, which a beam laser could then kill). `replay.mjs` reproduced it on 552ed1c and on b5b955c, and
ac16ec3 and b5b955c^ replayed clean. d47cbcf sends both branches to `ma14k`, the original's `MA14+2`, past both
stores; only BCODE changes (two branch offsets), `make verify` passes, and the session played again on the fixed
build passed that iteration. `6-harness/repro/ma14-station-energy.jsonl` is a 95-iteration repro (launch as
`deadly`, look back, fire at the station): it diverges on b5b955c and 552ed1c, and replays clean on b5b955c^,
ac16ec3 and d47cbcf. Every other `label+N` jump or branch target in the source was then checked against ac16ec3's
listing: each is the same instruction as before.

**On the fixed build** (d47cbcf's disc): 52 complete sessions, every one clean: 825,616 iterations compared
(733,729 in flight), 1,048 game minutes, 393 save-file checks with the two discs identical. Modes: curious 19,
fair 8, keyboard 7, efficient (elite-agent's default) 6, nomission 1, nosave 1, and 10 sessions that loaded a
commander saved by an earlier session (careers continued across sessions: 6 efficient, 3 curious, 1 fair).
Commanders: Jameson, trader, rich, equipped, deadly, wanted, and the missions' stages (orarra, debrief1,
mission2, galaxy3, debrief2), with the chaos overlay's extra keys and pokes (E.C.M., energy bombs, missiles,
views, charts, the docking computer, in-system and galactic jumps with the hyperdrive refilled, the sun put
ahead and parked, scooping, heat, damage, the disc menu and the docked screens). They reached all eight
galaxies and docked 195 times, with 326 system changes, 40 galactic jumps, 24 witchspace arrivals, 145 missiles,
42 energy bombs, the docking computer 58 times, fuel scooped 47 times and cargo 26, 39 deaths, Thargoids,
Thargons, the police and the Constrictor, and every mission stage (`TP` 0, 1, 2, 3, 6 and 10 and the
debriefings). Before the campaign that ran these was started, a first campaign on the same build (stopped
when the machine was needed) compared another 148,862 iterations in six unfinished sessions, also clean. On
552ed1c before the fix: 89,453 iterations in four sessions, the one divergence above and nothing else.

**The picture.** fbreplay hashed both screen buffers and the dashboard after every frame, on ac16ec3 and on the
fixed tip, for the first 8,000 iterations of five of those sessions (a fight with missiles, E.C.M., bombs and
views; the sun's parking; scooping; the docked screens; galaxy 3's missions). Each iteration's last frame and
dashboard are identical but in one session, where after a change back to the front view ac16ec3 leaves out the
planet ahead for 5 to 22 iterations and the tip draws it (six times in 8,000 iterations). That is B1, the
series' deliberate fix: bisected over the series, the frame changes at 65ed251 (the later commits tried, eight
of them, draw it as the tip does), and B1's build and the tip give the same last frame and dashboard at every
one of those 8,000 iterations. Only the
number of frames drawn in a few iterations differs, which moves with the speed.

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
| HAZEL | 696 | 0 | X4: RUPLA, RUGAL, RUTOK into the cold pass (bank 7 -696), for S8's 512 |
| bank 5 disc window | 108 | 0 | X5: the kept rows' bank 5 part into the shared region, for D2b and D3 |
| bank 5 below the per-x tables | 13 | 0 (R_RESETBUF runs only on a reset) | D3: R_RESETBUF patched rather than written twice, for r_dpr |
| bank 5 shared region | 70 | 0 (run once; below CODE% -70) | X6: R_INIT into the glue area, for D4 |
| bank 5 (the gap between R_S2L0's and R_S2L1's rows) | 61 of 64 | 0 | D4: r_swk's right half placed there |
| main RAM (hot1, hot2) | 97 + 67 | 0 | G5: SCANP placed in hot1's tail; RDKEY, SFRMIS, EXNO2, EXNO3 moved in the source into hot2's tail, for MVEIT's growth in bank 4 |

Every byte freed cost no cycles in flight, so no trade was made at a rate worse than the candidates funded (the
cheapest of which spends about 1 cycle per byte).

## Not done, and why

Rates are the plan's estimate over the bytes the change needs, in cycles per iteration per byte.

| Id | Est. (plan) | Bytes | Why not |
|---|---:|---:|---|
| C3 | 290 | +35 (bank 7) | Made and measured: 81 cycles per iteration slower than its parent (a key of V, compared a byte at a time, then the cached shift; the misses' compares and the key's stores, and the meridian window's crossings moved by its bytes, outweigh the reuses). Dropped. |
| F4 | 170-520 | ~50 + 6 moved | (i) skips only the R_WR half of f_sight2's ORs, and only while R_PRWB < 72, whose frequency is unmeasured; (ii) needs section 5.2's stale-extent guard. Not reached. |
| F6 | 50-60 | -10 | Dropping tback's A restore needs every trampoline's callers (and the tail callers' callers) shown not to read A or N/Z; most were checked, five tail-call sites were not. Left at about 50 cycles. |
| C4 | 400 | 0 | After C1 the full builds are about 0.6 an iteration; reading a field in place saves 13 cycles of the copy but costs the patching of its operand: about 150 net. Not reached. |
| C5-C8 | 25-250 | small | Not reached (C5's share of records with \|a\| < 1 is unmeasured). |
| D6, D7, D9 | 57-150 | small | Not reached. |
| D8 | 50-100 | 0 | The shared workspace's arrays are placed by measurement (elite-gfx.asm); moving R_DIRTYL to a low byte of &00/&40 moves R_DISCR's crossings to rows 64 and up, and f_sight2's page rule would need reworking. |
| S5, S9 | 120-400 | 45-300 | Not reached. |
| S10, G11, G12, G15-G17, G19 | 30-80 each | 20-40 | Not reached: each under 80 cycles. |
| F7, M8, M9 | size only | - | Not needed. |
| M10, M11 | (size) | - | Design changes, not back-ports. |
| Bugs 5.2-5.4 | - | - | 5.2 is transient and unconfirmed; 5.3 and 5.4 would diverge from SNG47 and need reference patches. |

