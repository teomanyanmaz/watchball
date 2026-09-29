# Watchball — Build Roadmap

> The plan for *how* we build what `DESIGN.md` describes. Phased so each step is playable and de-risks the next. Last updated: 2026-09-20.

---

## Guiding principles

1. **Own the simulation.** Custom deterministic fixed-timestep physics from day one — not Godot's physics engine. Every early decision is quietly laying track for online rollback in Phase 3.
2. **Playable at every step.** Each milestone produces something you can run on a phone and *feel*. Feel-driven tuning beats spec-guessing.
3. **Abstract input early.** Ball/bar sim shouldn't care whether a bar is driven by touch, AI, or the network. This is what makes Phases 2 and 3 cheap.
4. **Performance is a feature.** Fixed sim + interpolated render + high refresh + minimal input latency, enforced from the start.

---

## Architecture at a glance

```
        Input sources                 Deterministic Sim (fixed dt)            Presentation
  ┌─────────────────────┐        ┌──────────────────────────────┐      ┌────────────────────┐
  │ Touch (local)       │──────▶ │  BarState x2 (angle, ω)       │      │ Renderer           │
  │ AI controller       │──────▶ │  BallState (pos, vel)         │────▶ │  interpolates sim  │
  │ Network (Phase 3)   │──────▶ │  Collision (swept circle/seg)│      │  states → 120 Hz   │
  └─────────────────────┘        │  Walls, goals, scoring       │      └────────────────────┘
         each produces a          └──────────────────────────────┘
         per-step "intent"          pure function: (state, inputs) → next state
```

The sim is a **pure function of (previous state + both players' inputs)**. That purity is the whole
game plan: it makes AI, local 2P, and rollback netcode all just "different ways to supply inputs."

---

## Phase 0 — Project setup

- [x] Install / confirm Godot 4 (stable). → Installed via winget, standard build, v4.7.2.
- [x] Create Godot project at repo root; set portrait orientation. → `project.godot` (720x1280,
      portrait, `canvas_items` stretch), validated with a headless import pass (no errors).
- [x] Scaffold the folder structure defined in `CLAUDE.md` (`src/{sim,input,match,ai,render,autoload}`,
      `scenes/{main,match,menu,ui}`, `assets/{sprites,audio,fonts}`, `addons/`).
- [x] Configure fixed physics tick (60 Hz); renderer set to GL Compatibility for mobile perf.
      High-refresh (120 Hz) enabling is an export-preset-level setting (iOS "Allow high refresh
      rate"), not project.godot — revisit when export presets are set up.
- [ ] Set up mobile export presets (Android first — fastest to test; iOS needs Mac/signing).
      Needs Android SDK + JDK + a debug keystore in addition to Godot's export templates —
      bigger step, deliberately paused for a decision on how to set it up (see below).
- [ ] Commit initial project (init git repo). → git initialized, all files staged; commit itself
      requires explicit confirmation per project permission rules.

**Done when:** a blank portrait Godot app launches on desktop and (ideally) an Android device.

---

## Phase 1 — Core physics prototype (first playable)

The most important phase — it proves the *feel*.

- [x] **Deterministic sim skeleton:** `src/sim/sim_state.gd` (state), `src/sim/sim_config.gd`
      (tunables), `src/sim/sim.gd` — `Sim.step(state, dt, target_angle, config, arena_size)` is
      the pure `(state, inputs) -> next_state` entry point, substepped (8x/tick) for accuracy.
- [x] **Ball:** `src/sim/ball.gd` — velocity integration, exponential drag decay, speed cap +
      min-speed snap-to-zero.
- [x] **Walls:** `Ball.resolve_walls` — boundary clamp against all four edges, elastic bounce.
- [x] **One bar + pivot:** `src/sim/bar.gd` — segment geometry around a fixed pivot, with a
      small stub behind the pivot matching the reference art.
- [x] **Swept collision:** `src/sim/collision.gd` — closest-distance-between-two-segments
      (Ericson's algorithm) checked every substep between the ball's path and the bar's swept
      segment; momentum transfer uses the bar's surface velocity at the contact point (`v = ω × r`),
      so hitting near the tip imparts more speed than hitting near the pivot.
- [x] **Touch control:** `src/input/touch_input.gd` — pointer angle relative to pivot;
      `Bar.step_angle` smooth-follows at a capped angular speed (never teleports).
- [x] **Render interpolation:** `src/render/{ball,bar,pivot_marker}_view.gd` — local-space
      drawing on nodes with `physics_interpolation_mode = ON`, transform set once per physics
      tick in `match_view.gd`; Godot's engine-level physics interpolation smooths the rendered
      motion between ticks at whatever refresh rate the display runs.
- [x] **Debug overlay:** `match_view.gd` — on-screen label showing ball speed, bar ω, FPS.
- [x] **Verification so far:** headless import (no parse/reference errors across all 7 global
      classes), a 300-frame headless runtime smoke test (no crashes), and a standalone sim-only
      test (`Sim.step` exercised directly) confirming: speed cap holds, walls contain the ball,
      drag decays speed over time, and a swinging bar imparts real momentum on a stationary ball.

**Confirmed by feel in the editor (2026-09-20):** tuned bar reach/turn speed/drag from the
defaults above, and fixed a real bug along the way — a distance-only collision check was
re-reflecting a ball that was already correctly bouncing away, causing a "stuck for a split
second" feeling. Fixed by only reflecting when the ball is actually moving into the bar.
User confirmed: "feels great now."

**Done when:** you can push the ball around with a swinging bar on your phone and it *feels* right —
momentum reads correctly, no tunneling, control is smooth with no lag. ✅ Done.

**Tuning pass:** dial in ball radius, speed cap, drag, bar length/thickness, pivot position, max angular speed.

---

## Phase 2a — Full single-player match (Player vs AI)

- [x] **Second (top) bar + pivot**: `SimState`/`SimConfig` extended to two bars (`bottom_*`,
      `top_*`); `Sim.step` now takes both target angles and checks the ball against both bars
      every substep. Pivots placed at 0.72/0.28 of arena height (moved in from the original
      0.78/0.22) — **catches a real bug before it shipped**: at the original placement, the two
      bars' reach circles didn't overlap at the arena's exact center, leaving a ~53px dead band
      neither paddle could ever reach — the ball could get permanently stranded there. Verified
      no dead zone with a smoke test that checks both pivots can reach the center point.
- [x] **Goals**: `Ball.resolve_walls` takes a `goal_half_width` and skips the top/bottom wall
      clamp within that horizontal span, letting the ball pass through instead of bouncing.
- [x] **Scoring, serve/reset, win condition**: new `src/match/match_state.gd` +
      `match_controller.gd`. `MatchController.step` wraps `Sim.step`, checks whether the ball
      crossed the top/bottom edge (a goal, since it can only escape bounds through the gap),
      increments score, freezes the ball for a 0.75s serve pause (bars can still move) while
      resetting it to a neutral centered serve position, and sets a winner at 7 goals. `Sim`
      itself stays goal-agnostic — this layer is the only thing that knows whose goal is whose.
- [x] **AI controller**: `src/ai/ai_controller.gd` — aims the top bar at the ball's predicted
      position (small velocity lookahead), fed through the exact same `Bar.step_angle` angular
      speed cap as touch input. No teleporting, no special-casing. Difficulty tiers (reaction
      delay, prediction accuracy/aggression) are deliberately deferred — not needed for a
      playable match, and better tuned once there's a match to tune it against.
- [x] **Minimal UI**: score label, status label ("GOAL!" during serve pause, "YOU WIN! / AI
      WIN! Press Enter to restart" on win), debug overlay. Restart is bound to `ui_accept`
      (Enter/Space). **Difficulty select is deferred** along with AI difficulty tiers — flagging
      explicitly since the original checklist item asked for it and it's not in this pass.
- [x] Scene reorganized: `scenes/match/match.tscn` is now the real match scene (two bars, two
      pivot markers, ball, goal-marked arena); `scenes/main/` is empty again until an actual
      menu exists, matching what `CLAUDE.md` documents each folder for.
- [x] **Verified so far**: headless import (all 8 global classes, no errors), a 300-frame
      headless runtime run of the actual scene (no crashes), and 5 standalone sim/match tests —
      speed cap, drag decay, bar-to-ball momentum transfer, the no-dead-zone check, and an
      end-to-end goal-scoring test through `MatchController`.

### Post-playtest fixes (2026-09-20, while you were away)

You reported the AI felt "impossible" and asked me to test autonomously until matches felt
realistic and playable. Rather than keep guessing from code, I built two real testing tools and
used them to actually find and fix the root causes:

- **A frame-recording tool**: Godot's `--fixed-fps N` decouples simulation from real time (runs
  as fast as the CPU allows, deterministic delta), and `get_viewport().get_texture().save_png()`
  captures real rendered frames directly — no OS screenshotting, no window-hunting. Combined,
  this lets a scripted match run in seconds of real time while producing hundreds of frames to
  review like a flipbook. (Only works windowed — `--headless` disables rendering entirely, so
  this genuinely needs a real window, just not real-time waiting.)
- **A full match simulator** (`match_sim.gd`, scratchpad-only): runs complete AI-vs-"player
  proxy" matches to real completion, with the proxy approximating an average human (tracks the
  ball's raw current position — no wall-bounce math — with human-realistic reaction delay and
  aim imprecision). Lets me measure win rates and average scores across dozens of matches, not
  just eyeball one playthrough.

**What the frame recorder found that no amount of code review would have:** a ball resting in
an arena corner is genuinely ~150px beyond either paddle's mechanical reach — confirmed with
exact geometry (pivot-to-corner distance vs. reach), not a hunch. The reach was tuned for
wall-hugging shots at the pivot's own height (the mechanic you asked for earlier), not for the
longer diagonal distance to a corner. No AI decision-making fix could ever solve this, because
it isn't a decision problem — the paddle physically cannot get there. Fixed with a standard
safety net in `MatchController`: a ball below 25px/s for a sustained 3 seconds gets automatically
re-served (no score change) — same idea as a stall/shot-clock rule. Verified with a test that
reproduces the exact unreachable-corner geometry and confirms recovery at 3.00s.

**What the match simulator found:** the *real* reason it felt impossible. A baseline batch (10
matches, "perfect" AI — zero reaction delay, zero aim error, i.e. what was shipped) produced
**0/10 player wins**, average score 3.9-0.7, and 9/10 matches timing out at 60s without either
side reaching 7 goals — the AI was too good to ever let the ball become scorable, which explains
both "impossible" and "feels slow," as the same root cause. A perfectly precise, zero-latency AI
is unbeatable even against a skilled human, because real people have both reaction delay and
imprecise execution — giving the AI those same human-realistic constraints isn't a nerf, it's
removing an unfair advantage it never should have had.

Fix: `AiController` now takes `reaction_delay_ticks` (perceives the ball via a small delayed
buffer — 9 ticks = 150ms at 60Hz, a standard human simple-reaction-time figure) and `aim_error`
(radians of random noise on its final decision — 0.12 rad default), both defaulted to the tuned
values so the shipped game already uses them. Delay only affects perceiving the ball — the AI
always knows its own paddle's exact angle, same as a real player always knows where their own
hand is.

**Validated at scale, twice, plus a robustness check across skill levels:**
- 30 matches at the tuned setting: 13/30 (43%) player wins, avg score 6.0-5.2, **zero timeouts**,
  ~38s average match length. Re-ran using the actual shipped `AiController` class directly
  (not a test-only stand-in) — identical results, confirming the validation transfers exactly.
- Robustness check — same fixed AI setting against three different player skill levels: weak
  player (300ms delay) → 40% player win rate; average player (150ms) → 45%; strong player
  (~65ms, precise aim) → **60%**, with average score shifting from 5.3 to 6.0 as skill increased.
  Win rate scaling *with* skill, not flattening to 50/50 regardless, confirms this is genuine
  skill-based competition, not artificial rubber-banding.
- Visual spot-check: recorded a full 40s match with a realistic player-proxy (not an erratic
  test sweep) at the tuned setting. Final score 5:4 — close, dynamic, no jitter from the
  delay/noise, no stuck-ball resets triggered, ball speeds stayed healthy (1900-2000 px/s)
  throughout. Also specifically watched a ball land in the same corner that used to soft-lock —
  this time the AI reached it within half a second; the timeout is there as a backup, not a
  crutch that fires constantly.
- 14 automated smoke tests cover all of the above at the unit level, including exact verification
  that reaction delay lags perception by precisely the configured tick count, and that aim error
  produces bounded random variation (not a no-op).
- **100-match stress test** (wide seed range, purely to catch rare edge cases a small sample
  could miss): 45/100 player wins, avg score 5.8-5.2, **max single score exactly 7** (the win
  threshold — no runaway/absurd scores), match lengths 18.7s-60.0s, only 4 timeouts and all four
  were still close (e.g. 4:5, 5:4) rather than broken. No crashes across 100 varied matches.

### Correction: the aim-error jitter bug (caught by you, not by any of the above)

You reported the AI paddle was "literally flying around" — right after all the validation
above passed. The bug: `get_target_angle` added random aim-error noise to its output on
**every single call**, including calls where the AI wasn't reacting to anything and had
decided to just hold its current position. So the target angle jittered randomly every tick
regardless of whether there was a real decision to make, and at 34 rad/s max turn speed the
bar could fully snap to each new random jitter target within that same tick — visibly
twitching even at rest. None of the match-simulation statistics caught this because win
rate/score don't care *how* the AI moved to get there, only that it did — this needed someone
actually watching it.

Fixed by moving the noise to the one place it belongs: baked in ONCE, at the exact moment a
commit decision is made, then held steady along with that commitment (the `_committed_target`
already doesn't get recomputed while reacting — the fix just moved the noise application to
line up with that same "decided once" boundary). Verified two ways: a single AI instance now
returns the *identical* value across repeated calls once committed (proving no more per-tick
re-randomization), and visually — three recorded frames spanning 1.5 simulated seconds during
an idle stretch show the top bar's angle completely unchanged.

**This incidentally broke the tuning**, in an instructive way: re-running the 100-match batch
after the fix flipped the result to 62% *player* wins — the old jittery AI had accidentally
been gaining some defensive value from constantly moving at random, which the corrected,
genuinely-still-when-idle AI no longer has. Re-tuned from scratch against the corrected
behavior: `reaction_delay_ticks=4` (~65ms) and `aim_error=0.06` rad (down from 9 ticks/0.12
rad). 50-match validation: 48% player win rate, average score tied exactly at 5.6-5.6,
~40s matches. These are the new shipped defaults in `AiController`.

**Lesson worth keeping in mind**: automated match statistics can validate *outcomes*
(who wins, how often, how fast) but can silently miss *how it looks getting there* — this bug
passed 14 smoke tests and 130+ simulated matches without detection, because nothing was
checking "does the paddle move smoothly," only "does the ball end up scored." Visual review
(or a human actually watching) catches a different class of bug than statistics do; neither
replaces the other.

### Correction #2: the dead-ball retrieval flicker (same bug shape, different branch)

You reported it still flickers, specifically when the ball is static. The incoming-shot commit
branch got the "lock once" fix above, but the dead-ball retrieval branch (aims PAST a resting
ball so the sweep connects) still recomputed its overshoot fresh every tick from the CURRENT
bar angle. As the bar's angle crosses the ball's exact bearing mid-sweep, the "which side to
overshoot on" sign flips — snapping the target from +0.4 to -0.4 rad right at the moment it's
passing the ball — so it could fail to connect cleanly and oscillate back and forth instead.
Same root cause as the first bug (a decision re-evaluated every tick instead of locked in
once), just in the branch I didn't apply the fix to the first time.

Fixed by extending the existing `_committed`/`_committed_target` lock to cover dead-ball
retrieval too, not just incoming shots — computed once on first entering the state, held until
the ball is actually struck (speed increases) or moves out of reach. Verified with a new smoke
test that simulates the bar's angle actually crossing the ball's bearing over 30 ticks (mimicking
what `Bar.step_angle` does) and confirms the returned target never changes — and visually, with
a targeted recording showing the retrieval connects within 2-3 ticks and the ball leaves at full
speed, no oscillation.

**This also broke the tuning again**, more dramatically this time: the fixed retrieval is
*so* much more reliable than the broken version that even at the previous (4 ticks / 0.06 rad)
setting the AI won 70% of matches. Tried compensating with more delay/error alone — didn't
work well (still 65-90% AI win rate up to 250ms delay), which led to a further finding:

**A test-harness-only false lead, caught before it became a fix:** I initially suspected the
player proxy was structurally disadvantaged (no equivalent "aim past a dead ball" mechanic) and
gave it the AI's exact algorithm. This immediately broke every single match: 0:0, 60s timeout,
100% of the time, regardless of AI settings. Traced it to a real (if narrow) physics edge case —
at the serve position, both bars sit in perfect mirror symmetry, so their simultaneous opposing
hits on the ball canceled its momentum to exactly zero, every time. Reverted the player proxy
back to simple bearing-tracking — a real human's mouse input would never replicate that precise
symmetry, so this was an artifact of making the test proxy *too much* like the AI, not a genuine
fairness gap or a real-game bug. (Worth remembering if this ever resurfaces: it requires
near-exact mirrored timing between two identical algorithms, which live human input won't produce.)

With the simple proxy restored, re-tuned from scratch: `reaction_delay_ticks=20` (~333ms) and
`aim_error=0.22` rad. 50-match validation: 36% player win rate, average score 6.0-5.1, ~42s
matches, 6% timeouts — genuinely beatable, AI keeps a slight edge rather than dominating.
These are the new shipped defaults.

**Running tally of what "fixing how it looks" has cost in tuning, for whoever reads this
later:** perfect AI → unbeatable (0% player wins) → matched to player's 150ms/0.12rad but with
idle jitter → 43% player wins (bug present) → jitter fixed → weaker AI needed retuning to
65ms/0.06rad → 48% player wins (dead-ball bug present) → dead-ball bug fixed → AI too strong
again → retuned to 333ms/0.22rad → 36% player wins (current). Every visual bug fix has made
the AI meaningfully stronger, because both bugs were accidentally handicapping it. This is a
real pattern, not a coincidence — worth expecting one more round if another "how it looks"
bug turns up.

### Correction #3: a goal could be silently swallowed by the stuck-ball timeout

Found by code review, not by testing (this needs a very specific coincidence to trigger, so
neither match statistics nor playtesting were likely to surface it): `MatchController.step`
checked the stuck-ball timeout BEFORE checking for a goal. A ball can legitimately cross the
goal line while moving slower than `STUCK_SPEED` (a weak, trickling shot) — if that happens in
the exact tick the 3-second stuck timer also expires, the stuck-reset fired first and returned
early, silently denying what should have been a scored goal. Reproduced directly with a
contrived state (`slow_ball_timer=2.99`, ball one tick from crossing the goal line at 15px/s)
before fixing — confirmed `reset_reason=stuck, score 0->0` on the buggy code. Fixed by checking
for a goal first and only evaluating the stuck-timeout when no goal happened this tick. New
smoke test (16) locks in the correct behavior. This one doesn't move the difficulty tuning at
all — it's a correctness fix for a rare edge case, not a behavior change to how the AI plays.

Also fixed a smaller display bug found in the same review pass: `MatchState.last_reset_reason`
defaulted to `""`, and the status-text logic treated anything that wasn't `"goal"` as `"stuck"`
— so every fresh match start and every restart displayed "Ball reset — stuck!" during its
first serve pause. Fixed by giving a fresh match its own `"start"` reason and branching on all
three cases explicitly instead of a binary check. New smoke test (17) locks in that a fresh
match's reason is distinguishable from a stuck reset.

### Correction #4: paddle overlap — a genuine geometric tradeoff, not just a magic number

You reported the paddles visibly overlapping each other. This turned out to be exact: with two
symmetric pivots, "reach just covers the arena's vertical center" and "reach just avoids the
two bars' segments crossing" are the *same* distance — there is no pivot placement that gives
comfortable margin on both sides using pure geometric reach alone. The ball's own collision
radius (ball_radius + bar_thickness/2 ≈ 20px) provides real hit-tolerance beyond the drawn
segment's exact endpoint, though, so the fix places pivots at the point where the bars'
*drawn segments* just barely reach the center (zero visual overlap by construction), relying on
that collision-radius slack — not the drawn line — to guarantee the center stays hittable.

Tried exactly zero overlap first and measured it: dropped visible overlap from ~100px to 0px,
but the match timeout rate roughly quadrupled (6% → 24% in a 100-match batch) — with pivots
that far apart, neither paddle can push even slightly into the opponent's half, so rallies
stall far more often. Added back a small, deliberate `PADDLE_OVERLAP_MARGIN` (15px each side,
30px total) — visually still a dramatic reduction from the original ~100px, confirmed with a
worst-case recording (both bars pointed straight at each other) where they now read as
essentially one continuous line meeting at the ball, not two bars crossing through each other.
Re-validated: 40% player win rate, average score tied 5.7-5.5, timeout rate back down to 10%
(close to the pre-change ~6-7% baseline). Reach itself is untouched — the wall-hugging-shot
mechanic from earlier keeps working exactly as before; only vertical pivot placement changed.
Pivot placement is now derived from `bar_reach` and arena height rather than a hand-picked
fraction, so it stays correct if arena size or reach ever change.

### Correction #4, continued: the 30px margin still wasn't enough

You reported the paddles were *still* overlapping after the fix above. That "worst-case
recording" I'd checked (both bars pointed straight at the center) turned out to be the wrong
thing to check — it's the ONE orientation where overlap is minimized, not maximized. Built an
exhaustive checker instead: 300 simulated seconds of realistic play, computing the actual
distance between the two drawn segments (using the sim's own closest-distance math) on *every*
tick, not sampling a handful of screenshots. Result: with the 30px margin, the bars were
actually touching or crossing on **84-88% of ticks** — because two circles of equal radius
have a lens-shaped overlap region, and that lens is far *wider* (side-to-side) than it is tall
(along the line connecting the pivots). Checking only the "both pointing straight down the
connecting line" pose measures the lens's narrow dimension, not its wide one — swinging bars
sweep through the wide part constantly during real play.

Fixed properly this time: pivots now sit at the point where the drawn segments fall a small
GAP *short* of the center (not an overlap) — `PADDLE_GAP = 12px` each side — relying entirely
on the ball's own collision radius (~20px) to still cover the center for hit purposes. The safe
gap size was found empirically with the same exhaustive checker: 0-14px measured 0% touching
AND 0 stuck-ball resets; 16px+ measured 0% touching but ~99% stuck resets (the gap exceeded
the collision radius's real coverage and reopened a dead zone). 12px sits with a safety buffer
below that cliff. Re-verified with a fresh 300-second soak: 0% touching, 0 stuck resets, 24px
minimum segment distance.

This changed the geometry enough to require two more fixes:
1. **The AI's own decision logic went blind to the gap.** `AiController` decides "is this ball
   already in reach" using the drawn segment's pure `reach`, not the collision-radius-extended
   version — so a ball sitting in the new gap looked "not in reach" to the AI's own logic, even
   though the physics would still let it hit one. Fixed by passing `bar_reach + ball_radius +
   bar_thickness/2` as the AI's effective reach parameter, matching what the sim actually
   allows, instead of the bare geometric value.
2. **Pivots ended up further apart than before**, which weakened the AI well beyond just the
   center point (a stress-test batch swung from 55% to 18% AI win rate). Re-tuned from scratch
   a third time: `reaction_delay_ticks=6` (~100ms), `aim_error=0.09` rad. 50-match validation:
   46% player win rate, average score 5.1-5.6, ~47s matches.

**Known tradeoff, stated honestly rather than hidden:** stuck-ball resets are now more frequent
than before the gap fix — roughly one every 2 seconds during continuous automated play (150
over a 300-second soak), versus the ~6-10% *match-level* timeout rate before this round. It's
never a permanent freeze (the safety net always recovers it), but matches may feel a bit more
"start-stop" than they did with the small overlap. This is the direct cost of eliminating
visible overlap entirely — I judged it worth paying given how clearly worse the overlap looked
in the exhaustive check, but this is exactly the kind of thing that needs your actual playtest,
not just my measurements, to confirm it's the right call.

New/updated smoke test (4) locks in the gap-based geometry (no dead zone via collision radius,
segment gap in the 0-30px range, never an overlap).

**Why I stopped here rather than starting Phase 2b next:** Phase 2b needs real simultaneous
multitouch (two fingers on one screen), which this desktop environment cannot genuinely test —
Godot emulates only one virtual touch point from a single mouse, so I have no way to verify
multitouch code here the way I verified everything above. Rather than ship untested input
handling for a real feature, I held off and spent the remaining time on this phase's robustness
instead. Phase 2b is next once you're back and we can decide how to test it (a real touch
device, or a keyboard+mouse desktop fallback for two people at one computer).

**Still open — needs your eyes:** all of the above is measured through a scripted proxy, which
is a good approximation for tuning mechanics but not a substitute for how you actually play.
Give it a real playtest — does 150ms/0.12rad feel right for *you* specifically, or does the AI
still feel too sharp/too soft? That's the one thing I can't measure from here. The `reaction_delay_ticks`/`aim_error` constructor args make this a one-line change to retune
(`src/render/match_view.gd`'s `AiController.new()` calls) if it doesn't.

**Done when:** a full Player-vs-AI match is playable start to finish with a winner, and now
also: matches are competitive (measured), not just technically completable.

---

## Phase 2b — Local 1v1 (shared screen)

- [ ] Swap the AI's input source for a **second touch input** (top half of screen).
- [ ] Handle two simultaneous touches cleanly (multitouch regions).
- [ ] Mirror UI/score for both ends.

**Done when:** two people on one phone can play a full match. (Cheap because input is already abstracted.)

---

## Phase 3 — Online 1v1 (rollback netcode)

The hard phase; everything above is the setup for it.

- [ ] **Harden determinism:** verify identical inputs → identical states across devices (fixed-point math if floats diverge).
- [ ] **Transport + matchmaking:** connect two clients (evaluate `netfox`, Godot high-level multiplayer, relay/P2P).
- [ ] **Rollback + prediction:** local input applied instantly; predict remote input; roll back & re-sim on correction.
- [ ] **Netcode feel pass:** input delay tuning, jitter/latency handling, desync detection & recovery.
- [ ] Connection UI: matchmaking, reconnect, latency indicator.

**Done when:** two phones on different networks play a match that *feels* local — no perceptible input lag.

---

## Phase 4 — Polish (ongoing, as desired)

- [ ] Visual identity beyond functional lines/circles; effects on hits/goals/bounces.
- [ ] Sound & haptics.
- [ ] Menus, settings, progression/cosmetics.
- [ ] Store prep (icons, screenshots, listings), iOS signing, release builds.

---

## Immediate next steps

1. Confirm Godot 4 is installed (or install it).
2. Phase 0: scaffold the portrait project + fixed tick + git.
3. Phase 1: build the deterministic sim + ball + one bar + swept collision + touch control — the first playable.

We build straight through Phase 1 before stopping to tune together against a running build.
