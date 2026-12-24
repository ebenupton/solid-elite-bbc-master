# The determinism harness and the gate

This folder holds the tools that check a change to BBC Master Elite against
the released game. They run the original SNG47 disc and the new build side by
side on an emulated BBC Master, fly both with the same deterministic pilot,
and compare the game state at every iteration of the main loop.

Every commit of the port passes the gate, `6-harness/verify.sh`.

## Requirements

* Node.js 20 or later.
* jsbeeb 1.6.0, the emulator, which the harness runs headless (it never
  opens a window). Run `npm install` in this folder, or point `JSBEEB` at a
  jsbeeb checkout or package directory.
* Python 3 and BeebAsm 1.11 for the build, as for the rest of the
  repository, and py65 (`pip install py65`) for the rasteriser's test.

## The gate

    make verify                 (or: sh 6-harness/verify.sh [iterations])

The gate builds the game with `make`. It then compares the released disc
(`4-reference-binaries/sng47/elite-master-sng47.ssd`, with the symbols of
the original source's build) against the new disc
(`5-compiled-game-discs/elite-master-sng47.ssd`, with its own symbols) for
10,000 main-loop iterations. Then it runs the regression checks: dock,
launch and dock again; save, load, fail to load and catalogue through the
game's disc menu; save the same commander on SNG47 and on the build and
compare the files byte for byte; change view in flight; pose the ships the ship audit
flagged in flight (`mshippose.mjs`); and prove the reference's patch
(`msunref.mjs`, below). It prints `VERIFY PASS` with
the speed of both builds in flight-loop iterations per emulated second,
their ratio, and the new build's cycles per flight iteration. A run takes
about 10 minutes, or 5 once the reference run is cached in `work/`.

`MODE` sets how much the comparison covers:

* `strict` compares every byte of the recorded game state, the drawing
  temporaries and line heaps included.
* `loose` leaves out the drawing temporaries and the line heaps. This is
  for a build whose drawing code differs from the original's.
* `screen` also compares the screen (shadow RAM `&4000-&7DFF`) at every
  iteration. This is for a build that draws exactly as the original does.

`verify.sh` sets the mode the port's current state must meet.

## How the comparison works

* **Input injection** (`mlib.mjs`). The keyboard is never pressed. At
  `RDKEY+5`, just after the game scans the keyboard, the harness writes
  the key logger exactly as `FILLKL` would have for the pilot's keys, and
  `DKS5`'s single-key tests are answered the same way. Both builds see the
  same keys at the same main-loop iteration, or at the same poll of a key
  wait, however fast they run.
* **The pilot** (`mpilot.mjs`). The pilot's keys are a function of the game
  state at the start of the iteration only, so equal states give equal
  keys. It launches, fights, docks with the docking computer, trades and
  equips, and makes hyperspace and galactic jumps. It also patches the
  commander identically at `BAY` in both runs.
* **The state** (`mlib.mjs`, `regionsFor`). This is zero page, the ship
  slots `K%` and the ship line heap, the workspace `WP`, the configuration
  `UP`, the saved commander `NA%` and the sound buffers. Each region is found
  by symbol, wherever a build puts it. The state is recorded at every
  `MLOOP`.
* **What is left out.** The bytes that the interrupt handler writes in real
  time (`DL`, `JOPOS`, the sound buffers) are left out. So are the
  temporaries that hold the addresses of code or data that the port moves
  (`P`, `V`). The station's line heap pointer `LSO` is compared as the
  original's.
* **Sound.** `NOISE` would let real time leak into the game state, through
  its choice of sound channel and the carry it returns into `DORND`. So
  `SOPR` is cleared at every `NOISE` entry in both runs.
* **The altitude.** The altitude check (main flight loop part 15) takes
  `SQRT(R Q)` with `Q` whatever the last routine to use it left there, which a
  build that draws differently leaves differently; at that call (`LL5`
  returning to `LDA Q : STA ALTIT`) `Q` is set to 0 in both runs.
* **The planet's half spin.** The port turns the planet by its own pitch and
  roll (`MVEIT` part 8) by half the original's angle, 1/32 radian a step in
  place of 1/16, on every iteration, so that it spins smoothly at half the
  original's rate (`MVS5`, which part 8 calls for each pair of coordinates,
  takes the half step for `TYPE` 128 or more: `x' = x (1 - 1/2048) + d y /
  32`, `y' = y (1 - 1/2048) - d x / 32`, worked out as it works out its full
  step). In a build without the half steps (SNG47; the port's `MVS5` has the
  label `mvs5hf`) the harness does the same: at part 8's first instruction,
  for the planet (`TYPE` 128 or more; the sun never reaches part 8),
  `halfPart8` (`mlib.mjs`) works out the half steps from the planet's
  vectors exactly as the port's `MVS5` does, `ADD`'s sums included, and at
  `MV5`, once SNG47's own part 8 has run (so its counters, `RAT2` and `Q` are
  as the port leaves them, and it spends the cycles of a turn), the vectors
  are replaced by them. The whole game state, the planet's vectors included,
  is then compared with nothing left out.
* **The sun's parking.** The original has one slot, `FRIN+1`, for the sun
  and the space station: near the planet it removes the sun (`WPLS`), when
  the station goes out of range it makes a new sun overhead (`KS4`), and
  after a launch there is no sun. The port keeps the sun, parked in `SUNPK`
  while the station holds the slot, and the original gets the same change as
  a patch of assembled code (`2-build-files/sunref/sunref.py`, which the
  Makefile runs, writes `3-assembled-output/sunref.json`): the port's own
  routines `SUNUP`, `SUNSC`, `SUNBK` and `SUNLAU`, assembled from the same
  source blocks against SNG47's symbols, in SNG47's unused memory at
  `&0B9D`, with the parked sun after them and the station's own line heap
  at `&0C92`, and seven sites in SNG47's code, each the same length and
  checked against SNG47's bytes at `TT170` before anything is written
  (`mlib.mjs`'s `applyRefPatch`). The parked sun is compared as a region of
  both machines. `msunref.mjs` proves at every gate that the patch changes
  SNG47's memory only at its code and its sites, and that its passive
  variant (part 14 and `TT110` calling `WPLS` and `NWSPS`) leaves SNG47's
  game state identical over the gate's run and the views run.
* **The sun's edge.** The original's `SUN` takes a random number for each
  row of the sun it draws (its fringe). The port draws no rows, and the
  sun's edge takes no random numbers in either machine: the reference's
  patch turns `SUN`'s one `JSR DORND` into `LDA #0 : NOP` (found once in
  `SUN` at `TT170`). `msunref.mjs` proves it changes nothing but the random
  numbers: with the site alone and `randAt`, at which the harness advances
  `RAND` exactly as the replaced `DORND` would, SNG47 against SNG47 with it
  is identical over the gate's run and the views run.
* **The explosion clouds' seed.** The original's `PTCLS` seeds `RAND` and
  `RAND+2` from a cloud's heap and steps them three times a particle, so
  each cloud drawn decides the game's next random numbers. The port draws
  clouds in its frame, and in both machines `RAND` and `RAND+2` are put back
  as `PTCLS` found them when it returns (the patch's `keepRand`, a harness
  hook, as SNG47 has no room left for the code: noted at `PTCLS`'s entry and
  put back at its return address, read from the stack). The gate's run never
  explodes a ship; `msunslot.mjs`'s full scene does (60 clouds with the sun
  parked), and requires `keepRand`'s restores in the reference; as a
  control, the reference without `keepRand` must differ from the build.
* **`MV40`'s `K2`.** `MV40` adds `K2`'s low byte into the low byte of the
  next object's y without setting it, so the carry came from whatever last
  left `K2` (often the planet's drawing). In both machines `ADC K2` is
  `ADC #0` and `SBC K2` is `SBC #0` (two sites in SNG47, each found once in
  `MV40` at `TT170`): the planets' and suns' y rounds without the stray
  carry, at most one unit in y_lo.
* **The proofs run their sites.** Each run counts its patch's sites as they
  run (`mcompare.mjs` prints them), and the proofs require them to have
  run. The gate's pilot rarely faces a large sun, so `msunref.mjs` also
  poses one (`mcompare.mjs --pose sunahead`: slot 1's sun held ahead and
  large in the first 300 of every 600 iterations, in both machines): there
  the sun's edge alone with `randAt` leaves SNG47 identical (`edge-ahead`)
  while the same without `randAt` must differ (`edge-ahead-control`), and
  the build against SNG47 with the whole patch is identical (`full-ahead`,
  with `--deadregs`) while the patch without `MV40`'s two sites must differ
  (`k2-control`).
* **Dead registers.** Some port routines return with registers or flags
  other than the original's and claim them dead there (`DIALS`, `SUN`,
  `PLANET`, `PTCLS`, `BOMBOFF`, `PIXEL2`, `WPLS`: `DEAD_AFTER` in
  `mlib.mjs`). With `--deadregs` (the gate's compare and views runs, and
  `msunslot.mjs` in every scene) those registers and flags are scrambled at
  each return in the build, so a read of any of them shows as a divergence.
* **Boot leftovers.** At `TT170`, any byte of the compared state that the
  new build has not yet written is seeded from the reference (`--seed
  boot`). Such a byte was left by the loader, not by the game.
* **Page `&0D`.** Once the game has started, a write to page `&0D` by any
  code in RAM fails the run. The one exception is `DOSNMI`'s minimal NMI
  handler at `&0D00-&0D05` (see `docs/master-memory.md`).

## The tools

| File | What it does |
|---|---|
| `mlib.mjs` | Boots a disc on the emulated Master and runs the game under the pilot. Handles input injection, state snapshots and the screen hash, and sees through the stubs between the passes to the code that called them. |
| `mpilot.mjs` | The deterministic pilot and its commander patch. |
| `mcompare.mjs` | Compares the reference against a candidate and reports the first divergence, the speed per window and by pilot phase, and the cycles per flight iteration. `--crater` starts both runs in a crater planet's system. |
| `mredock.mjs` | The regression check for docking, launching and docking again, with real key presses. |
| `msavetest.mjs` | Exercises the disc menu: save, load, a failed load, a catalogue and a launch. It junks the parts of HAZEL that DFS and the MOS may write at each disc command, then checks that the game data and the NMI handler survive. |
| `msavebytes.mjs` | Saves byte-identical: makes the same commander on the released SNG47 disc and on the build (a new game docked at Lave, with the cash, fuel, cargo and legal status poked by each disc's own symbols), saves it through the game's disc menu with real key presses, and compares the saved file, read from the emulated drive's image, and its catalogue entry byte for byte. |
| `mstation.mjs` | The regression check for the depth test: puts a docking scene (the planet at z = &10636, just over 65536, the station dead ahead in front of it) into a freshly launched game and checks that every frame recording the station draws it. F_PLANET once kept 16 bits of the planet's z, so the station was hidden behind the planet. |
| `mdockview.mjs` | The last seconds of a docking run, posed: the station dead ahead with its slot level, the sun parked beyond it and the stardust, flown in until we dock, with screenshots; with `--at` and `--out2`, a station we sit inside (z between 128 and the slot's face) and then leave. Inside the station the frame draws no stars, no sun and no flare (docs/renderer.md, "Inside the station"). |
| `mshippose.mjs` | The regression check for the ships the ship audit flagged: poses the Missile, the Splinter, the Cargo canister, the Boulder, the Cobra Mk III and the Cougar in a flight slot at the audit's orientations, in both of the game's handednesses (as `ZINF` spawns a ship and as `TIDY` leaves it), with `LL9`'s `XX3` poisoned, and checks each screen: nothing lit outside the ship's projected hull, its body covered, exactly its front faces filled, and the Cougar's wings covered and the notches between its nose and wings empty. |
| `mdotgap.mjs` | A ship coming in from far away, frame by frame: on the title screen (`--title`, with `--sheet` for a contact sheet) and posed in flight (`--pose`, each type in two poses, z_hi 64 down to 2), the pixels the ship draws; fails if any frame draws none (the band where the faces were slivers the rasteriser drew as nothing, before the distant dot was drawn under them). |
| `mboot.mjs` | Boots a build to the title screen and checks every image that the loader installs. |
| `mtrace.mjs` | Traces chosen routines and variables over chosen iterations (`mcompare.mjs --trace`). |
| `profile.mjs` | Profiles cycles by PC over exactly the gate's run, with `--pagex` for page-crossing cycles and `--scenes` (an `mscenes.mjs` run) for the front-view flight iterations by scene. |
| `mbench.mjs` | A speed benchmark that does not move when the game's random numbers do: it boots and launches the build, then for each of seven frozen scenes (flight, combat, beachball, sun, docking, zone, rear) puts the scene's state in, snapshots it after 8 iterations and runs 128 in windows of 32 from the snapshot, with `RAND` put back and no ship spawned within a window; it prints the cycles from one `MLOOP` to the next per scene (docs/renderer.md, "Speed"). `--pin` also puts in the stardust and `RAND` at the pose, and poses with buffer 1 on show, so that what the boot and launch left (which moves with the build's speed) does not carry into the scenes; with one scene a run (`--scene`) a figure depends on nothing before it. |
| `mscenes.mjs`, `scenes.py` | The speed by scene: each iteration of the gate's run (seeded with the gate's `seeded.json`) with its time, its scene's inputs (the view, the planet's and slot 1's distances, the ships about) and each call of the planet's detail (`PF_HOOK`: the radius, the records, its cycles split into the divides, multiplies, square roots, the rest and the interrupts, and hashes of its inputs and records). `scenes.py A.json [B.json]` gives the cycles per flight iteration by scene (open space, ships about, planet close, big planet, sun close, station close) for one build or two, the detail's cycles per call by radius band and by scene, its share of each scene's iterations, and how often a call's inputs or records are bitwise the previous call's (what exact memoisation could save). |
| `test_raster.py`, `raster_model.py` | The filled renderer's rasteriser (banks 5 and ANDY) and the meridian window (bank 7) on py65, against a pixel-exact model of every primitive: polygons, lines, discs, stars, the dirty-row repair, the planet's surface detail (`merid`, `pfhook`, `caps`, `beachball`, `capball`) and the circle engine's arithmetic against exact models (`pmath`: `pm_isqrt` for every 16-bit input, `pm_fdiv` and `pm_mul16` for random operands of every bit length), the second disc (`disc2`), the kept solid rows (`kept`). It also checks that nothing outside the screen, the rasteriser's own memory and its zero page is written. `--quick` runs in the gate; the full run takes longer. |
| `planet_caps.py` | The reference model of the planet's surface detail (the circle engine, `gfx-merid.asm`, and its styles, `gfx-planet7.asm`): the rows of a disc coloured by circles on the sphere, bit for bit as the 6502 code makes them. `test_raster.py`'s `merid` and `caps` tests check the meridian window against it. |
| `planet_analytic.py` | The reference model of the beach ball's boundaries, from the Demonstration Disc port: per row, where each great circle's projected ellipse crosses it, in floating point or exactly as the 6502 code's integer arithmetic. `test_raster.py` checks the meridian window against it. |
| `mlight.mjs` | Records what the lighting (`L_REC`) was given and wrote for every ship drawn, for `2-build-files/lightcheck.py` to check against the model. |
| `test_lrec.py` | The lighting's `L_REC` on py65, one build against another (`python3 6-harness/test_lrec.py REFDIR`, REFDIR a trusted build's tree or `3-assembled-output` with its `symbols.txt`): random ships of every type with faces, orientations, lights, handednesses and faces' visibilities; the levels written into the record's `XX2` copy must be the same byte for byte. |
| `mhangar.mjs` | Screenshots of the hangar in chosen configurations, for `2-build-files/hangarinks.py`. |
| `mdocktime.mjs` | The docked screens' drawing times: boots the build as the gate does and, from the Status screen, presses each docked-screen key in turn (f8, f1 ... f7, f9), giving each screen's cycles from the key's scan to the next, and its busy cycles (less the wait for the vertical sync). The emulation is deterministic, so a build gives the same figures every run. |
| `mflarevis.mjs` | The lens flare's occlusion probes: flies the gate's pilot to an iteration, then puts the sun (and optionally a ship in front of it) on a path, and dumps each frame's back buffer with the probes in sight and their cycles, for `2-build-files/flarevis.py` to render; `--view` poses it in the rear or a side view, and `--switch` changes view on the way. |
| `mplanet.mjs` | Planet scenes: flies the gate's pilot to an iteration, then poses the planet (its place, radius, type, the system's seed and its orientation, or the game's own spin) and dumps each frame's back buffer with the cycles in the planet's routines (`MPWATCH=name,...` adds routines), for `2-build-files/planetvis.py` to render. |
| `msunnear.mjs` | The sun near the planet: a posed scene (a big planet, the parked sun rising from behind its limb, the station crossing it; `--spawn`: the station appearing in the game's own way), each frame's back buffer dumped with the probes in sight and the cycles of the sun's routines, for `2-build-files/sunnear.py` to render (frames, a sheet and a movie). `--pose`/`--spin` put the planet's orientation, the stars, `MCNT` and the seeds, so two builds' frames compare byte for byte; `--sz1`/`--sx1` move the sun over the script (the second disc grows, crosses the window's side or becomes the bigger disc); `--watch` gives named routines' cycles per frame. |
| `discmem/bench.sh`, `discmem/cmp.py`, `discmem/perframe.py`, `discmem/gatecmp.py`, `discmem/gatespeed.py` | The disc layer's bench: its scenes on a build (posed planets, including above the screen and by the window's side, and the sun near the planet, across the edge, growing and swapping; the gate's frames; a replayed session with `RUN1`, its speed windows taking in the beach balls), and two builds compared: pixels byte for byte, cycles by routine, frame by frame, and the gate's windows (`gatespeed.py`: two gates' speed tables side by side, and the windows that got slower). |
| `discmem/mdprof.mjs`, `discmem/pagex.py` | The disc layer profiled over windows of a replayed session: each routine's cycles on and at the top of the call stack, its calls, and each call of the strip encoders (`r_dpe`, `r_dq`): what it was given (no old span, the same count and colour, one more or fewer boundary, the colour flipped, the old count unknown), how it ended and its cycles before its first write, in the pixels and in the repaints. `pagex.py` lists a listing's branches whose taken path crosses a page (by default the disc window's). |
| `msunprof.mjs` | Profiles a stretch of the gate's run frame by frame: the game's `SUN` (slot 1's sun or the parked one), the disc layer, the second disc, the lens flare and the whole frame. |
| `msunslot.mjs` | The sun's parking in scenes the gate's run never reaches, in the gate: the patched reference and the build compared at every `MLOOP` in four scenes (`zone`: the safe zone left and entered again and again, with fights, docking, launches and jumps; `full`: the sun parked below every other slot filled; `handback`: flying at the sun as the station goes; `events`: the escape pod, a mis-jump, a crash into the station, a jump, the energy bomb, the E.C.M. and the galactic hyperdrive from the zone with the sun parked), with checks on both machines that `SUNPF` is `&80` whenever the station is present in flight, that `MVEIT` moves the sun exactly once an iteration with a sun, and that only the patch writes its code. |
| `msunref.mjs` | The reference's patch, in the gate: its bytes (SNG47's main RAM before and after it is written differs only at its code and its sites), its passive variant (SNG47 against SNG47 with it, game state identical over the gate's run and the views run), and the sun's edge alone with `randAt` (likewise identical). |
| `mstarocc.mjs` | Stars behind fills: puts a grid of stars over a scene (the planet's sea, dark ship faces, a station's docking slot, the sun beside the planet) and screenshots it, to see that none shows through a fill, as `2-build-files/starocc.py` proves. |
| `mplanetshot.mjs` | Planet stills for the README: poses a planet (and optionally its sun) as `mplanet.mjs` does and saves the screen, optionally cropped; its header gives the arguments of each README image. |
| `mfbcmp.mjs` | The renderer's regression check: hashes both screen buffers at the end of every K-th iteration's frame over the gate's run, or with `--frames` at every frame the frame layer finishes (keyed iteration.n), for comparing two builds whose game state is identical, which must draw the same pixels; `--cmp` compares two runs, and `--dump N` writes an iteration's buffers. `--mask row,col0,col1` adds to each frame's hash one with those text cells blanked, so that `--cmp` fails only on frames that differ outside them. |
| `mspin.mjs` | The planet's turn over the gate's run: from one iteration to the next with the player still (its own pitch and roll, by half steps), by `MCNT`'s parity; from one fresh frame (the records made) to the next; the player's own roll and pitch; the lengths of the planet's vectors and how far they are from right angles; the calls that make records and those that keep them, close up and in deep space, by `MCNT`'s parity; and the turn a kept frame lacks. |
| `mfbdump.mjs`, `fbdiff.py` | For a change meant to alter the picture: `mfbdump.mjs` writes every frame of the gate's run whole (the buffer each frame drew, at `f_reset` as `mfbcmp.mjs --frames` keys them, with the planet's place and radius), and `fbdiff.py A B [--png DIR] [--scenes S]` compares two builds' dumps pixel by pixel: the frames that differ, their rows and pixels (by the planet's radius and by scene), the worst frame, and crops of the worst frames before and after with the differing pixels. |
| `records/order.mjs` | Whether every frame draws each ship it recorded exactly once, over the gate's piloted run (the ships `f_ships` hands to `f_ship` against `0 .. F_NSHIP - 1`, and how many it projects and draws; an emulator slice's first instruction, which jsbeeb calls no hook for, is counted from the second). |
| `records/live.mjs` | Liveness: every zero page and workspace byte a routine writes (`PTCLS`, or `LL9`'s part 6 on), watched from its return to the game's next access over the gate's run, so that only what the game reads afterwards need be kept. |
| `records/particles.mjs` | Every explosion particle the build plots over the gate's run against those SNG47's `PTCLS` draw passes plot, iteration by iteration. |
| `records/stack.mjs` | The lowest S while the frame projects ships into `XX3` (page 1, under the stack), interrupts included, over the gate's run by the pilot's phase, and the highest `XX3` byte written. |
| `records/combat.mjs` | A combat scene (up to seven hostile ships, one set exploding every 12 iterations): each frame's game state and screen hashes, and `--cmp` compares two builds frame by frame. |
| `mshipshow.mjs` | The ship gallery: each ship type on the title screen as the renderer draws it, and a montage. `STACKWATCH=1` prints the lowest S while the frame projects and the highest `XX3` byte. |
| `mbrief.mjs` | The missions' briefings and debriefings, forced with pokes and recorded frame by frame. `STACKWATCH=1` prints the lowest S while the frame projects. |
| `mcountsheet.mjs` | Puts the hyperspace countdown's cells side by side, from the original and two builds' screenshots of a replayed session (the development tree's agentplay replay); it made `images/countdown/sheet.png`. |
| `mflips.mjs` | The flip-interval distribution: how many fields each frame of the space view is shown for, over the gate's run (or the title screen, `--title SECS`), per pilot phase. With the 25 fps cap the shortest is 2. |
| `verify.sh` | The gate. |

### Replay tools

The tools in `beachball/` and `solidspan/` replay a session that
[elite-agent](https://github.com/8bitkick/elite-agent) played, read for
read, on a build, headless. They import the development tree's agentplay
library (`agentplay/lib.mjs`, `session.mjs` and `styles.mjs`, which drive
elite-agent's sessions), which is not part of this repository: copy it
into `6-harness/agentplay` to run them.

| File | What it does |
|---|---|
| `beachball/beachshot.mjs` | Finds the frames that draw a beach ball planet in a replayed session, records the meridian window's inputs, and screenshots chosen frames (`--dump` writes each frame's inputs and the disc layer's rows, to check against `planet_analytic.py`). |
| `solidspan/common.mjs` | Replays a session on a build (it needs `banks.txt` beside the symbols, or the banked hooks are dropped and the game never starts); the other `solidspan` tools use it. |
| `solidspan/mspeed.mjs`, `solidspan/itcyc.mjs` | The speed over windows of iterations, and the cycles of every iteration with whether it ran in K mode (the kept solid rows). |
| `solidspan/fbhash.mjs`, `solidspan/fbcmp.mjs` | Hashes of both screen buffers after every frame, and their comparison between two builds: the pixel check of the kept solid rows. |
| `solidspan/srec.mjs`, `solidspan/sdump.mjs`, `solidspan/sbound.py`, `solidspan/ssim.py` | Records the spans and buffers of each frame, bounds what keeping uniform spans could save, and replays the records through the kept rows' rules. |
| `solidspan/kprof.mjs`, `solidspan/kpc.mjs`, `solidspan/szprobe.mjs` | Cycles by label between exact iteration boundaries, cycles by PC in a range, and the recorded ships' z. |

`repro/` holds the input logs of port bugs that elite-agent's sessions found,
cut short after the divergence. Each replays with the agentplay library's
`replay.mjs --log repro/<name>.jsonl --out DIR --ref
4-reference-binaries/sng47/elite-master-sng47.ssd --rsyms
4-reference-binaries/sng47/symbols.txt --cand DISC --csyms SYMS` (its header
names the build it was recorded on, which has since changed):

* `ma14-station-energy.jsonl` (95 iterations, `--deadregs`): launch as the
  `deadly` commander, look back and fire the beam laser at the station. G14
  of the CPC port's back-port (b5b955c) stored the hit ship's energy into
  its block at `MA14`, two bytes past the original's `MA14+2`, where a hit
  on the station (and on a Constrictor or Cougar by a laser other than
  military) joins: those hits wrote `A` (the type, or the laser power) as
  the ship's energy, and the station's energy became 2. Found by the
  back-port's soak (a curious `deadly` career, at iteration 23,619); fixed
  by `ma14k`, the original's `MA14+2`, past both stores.
