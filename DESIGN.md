# Watchball — Game Design Document

> Source of truth for how Watchball works. If code and this doc disagree, we fix one of them on purpose — not by accident. Last updated: 2026-09-20.

---

## 1. Concept

Watchball is a fast, physics-driven 1v1 duel for mobile (iOS + Android). Two players face
off across a vertical arena. Instead of sliding paddles (air hockey) or fixed paddles (Pong),
each player commands a **straight bar that rotates around a fixed pivot**. You swing the bar to
strike a free-moving ball, using its momentum to blast the ball into the opponent's goal while
defending your own.

The signature feel is **momentum transfer from a swinging bar**: *where* on the bar you hit the
ball and *how fast* the bar is swinging at contact decide the shot. Master the swing, master the game.

**One-line pitch:** Air-hockey scoring meets a spinning-bar paddle — a momentum duel you play with one thumb.

---

## 2. The Arena

- **Orientation:** Portrait (vertical). Designed for one-handed / thumb play.
- **Layout:** The field is split into two halves by a center line.
  - **Bottom half = local player.**
  - **Top half = opponent (AI, or a second player / remote player later).**
- **Goals:** A **pink goal** centered on the top edge (opponent's) and the bottom edge (player's).
  The goal is an opening of a set width; the ball entering it scores.
- **Walls:** All four screen edges are solid walls. The ball **bounces** off them.
  - Left and right edges: full solid walls.
  - Top and bottom edges: solid walls **except** the goal opening.

```
        [====  pink goal  ====]        <- opponent scores here (top edge)
  |                              |
  |            (o) top pivot     |      <- opponent's bar rotates around this
  |             \                |
  |              \  (bar)        |
  |                              |
  | - - - - - center line - - - -|
  |                              |
  |              ●  ball         |
  |             /                |
  |            /  (bar)          |
  |          (o) bottom pivot    |      <- player's bar rotates around this
  |                              |
        [====  pink goal  ====]        <- player defends here (bottom edge)
```

---

## 3. Entities

| Entity | Description |
|---|---|
| **Ball** | A circle. Free-moving. Bounces off walls and bars. Scoring object. Has a speed cap and drag. |
| **Bar (paddle)** | A straight line segment (has length + thickness). One end/region anchored at a pivot; rotates around it. One per half. |
| **Pivot** | A fixed point (the red circle) each bar rotates around. Does not move. |
| **Goal** | An opening in the top and bottom wall. Ball fully entering it = a goal for the attacking side. |
| **Wall** | The four screen edges. Reflective (elastic) boundaries. |

**Open geometry decisions (to tune, not blockers):**
- Bar length relative to field width; is the pivot at the bar's end or somewhere along it (e.g. 1/4 in)?
- Pivot position: on the center line? Offset toward each player's own goal? Reference art shows it roughly mid-half.
- Goal width relative to field width.
- Ball radius.

---

## 4. Physics Rules

Physics is **custom and deterministic** (see Technical Design). We do NOT use Godot's built-in
physics engine. This is deliberate: it gives us exact control of feel, reliable fast-collision
handling, and a deterministic sim we can later run under rollback netcode.

### 4.1 Ball motion
- The ball moves by velocity integrated at a **fixed timestep**.
- **Speed cap:** ball speed is clamped to a maximum. It can never exceed it, no matter how hard it's hit.
- **Drag / friction:** each step, ball speed decays slightly toward zero. If nothing touches the ball,
  it gradually slows and (optionally) comes to rest. Drag is light — enough to feel "settling," not sluggish.

### 4.2 Wall bounces
- Reflect the ball's velocity component perpendicular to the wall (elastic bounce).
- Bounces preserve speed (minus normal drag). No energy added by walls.

### 4.3 Bar collision — the core mechanic
- Collision is **circle vs. moving line segment**, resolved with **continuous / swept detection** so a
  fast ball can never tunnel through a thin, fast-swinging bar.
- On contact, the ball's new velocity is the reflection off the bar's surface **plus the bar's surface
  velocity at the contact point**. Because the bar rotates, points farther from the pivot move faster —
  so hitting with the fast-moving tip imparts more momentum than hitting near the pivot.
- Net effect: **swing speed + contact distance from pivot → shot power and direction.** This is the
  heart of the game and gets tuned heavily.
- After adding momentum, re-apply the **speed cap**.

### 4.4 Determinism requirements
- Fixed timestep (e.g. 60 Hz sim, possibly 120 Hz — TBD by feel/perf).
- No per-frame random unless seeded and part of the synced state.
- Deterministic math (avoid platform-divergent float behavior where it matters; fixed-point if needed for online).

---

## 5. Controls

- The local player controls the **bottom bar's angle** with touch.
- **Angle-based, not tip-drag:** the bar points toward the finger — i.e., the bar's angle tracks the
  angle from the pivot to the finger position. The player does NOT have to grab and drag the bar's tip.
- **Smooth follow, not teleport:** the bar rotates *toward* the target angle at a limited angular speed;
  it must NOT snap/"blink" instantly to the finger. This smoothing is also what produces the bar's swing
  speed — which feeds directly into shot momentum (4.3).
- **Max angular speed** is a key tuning value: too slow = unresponsive; too fast = no momentum skill,
  and risks input feeling "teleporty." No input lag: input is sampled and applied every sim step.

---

## 6. Scoring & Match Flow

- A **goal** is scored when the ball fully enters the opponent's goal opening.
- On a goal: award a point, reset ball to center (**decided**: always center, no bias toward
  the conceding player), 0.75s pause (bars can still move, ball stays parked), resume.
- **Win condition:** first to 7 goals (**decided** for Phase 2a; validated via automated match
  simulation to produce ~40s matches at a good pace — see ROADMAP.md Phase 2a).
- Center line is visual/organizational; the ball crosses it freely.
- **Safety net (added during Phase 2a):** if the ball sits below 25px/s for a sustained 3
  seconds, it's re-served with no score change — a "this point is dead, restart it" rule, same
  idea as a stall/shot-clock. Needed because paddle reach is deliberately short of the arena
  corners (see the wall-gap design in section 4.3); without this, a ball resting in a corner
  could be permanently unreachable by both players.

---

## 7. Opponent AI (Phase 2a)

- Controls the top bar using the same rules the player does (angle + max angular speed) — no cheating
  by teleporting the bar. The AI must obey the same angular speed limit for fairness and feel.
- Behavior: waits idle until the ball is genuinely closing in with enough time to react, then
  commits to a single predicted intercept (wall-bounce-aware) and swings — doesn't continuously
  re-aim while idle or while executing a decision. Retrieves a resting ball already in reach via
  a deliberate overshoot sweep rather than staring at it. Full reasoning and the two bugs found
  in this behavior (idle jitter, retrieval-sweep oscillation) are in ROADMAP.md Phase 2a.
- Difficulty is real, not cosmetic: a "perfect" AI (zero reaction delay, zero aim error) is
  unbeatable even against a skilled human, since real people have both. **Decided (current
  tuning)**: `reaction_delay_ticks=20` (~333ms) and `aim_error=0.22` rad, validated via 50-match
  automated simulation at 36% player win rate — genuinely beatable, AI keeps a slight edge.
  Difficulty tiers (easy/medium/hard) would vary these same two numbers; no architecture change
  needed.

---

## 8. Game Modes (build order)

1. **Player vs AI** — single player, local. (Phase 1 — first playable.)
2. **Local 1v1 (shared screen)** — two players, two touch inputs, same device. Bottom player + top player.
   (Phase 2 — small addition once inputs are abstracted.)
3. **Online 1v1** — remote real-time match with **rollback netcode** for a lag-free feel. Requires the
   deterministic sim + prediction/correction. (Phase 3 — the hardest phase; the whole stack is chosen to enable it.)

---

## 9. Technical Design (summary — full detail in ROADMAP.md)

- **Engine:** Godot 4 (free/open-source, lightweight, one codebase → iOS + Android, low overhead for min input lag).
- **Physics:** Custom, deterministic, fixed-timestep. Engine physics NOT used.
- **Render/sim split:** Simulation runs at a fixed rate; rendering interpolates between sim states.
  High refresh rate enabled (ProMotion / Android 120 Hz) where available.
- **Input:** Sampled and applied every sim step; no buffering that adds latency.
- **Online (later):** Rollback netcode (e.g. the open-source `netfox` addon or a GGPO-style approach),
  built on the deterministic sim. Own physics = determinism = rollback is feasible.
- **Non-negotiables:** No input lag. No ball tunneling through bars. Consistent feel across devices.

---

## 10. Open Questions / To Decide By Feel

**Resolved during Phase 2a's testing and tuning** (values in `SimConfig`/`AiController`
defaults; full reasoning and validation numbers in ROADMAP.md):
- Pivot placement (0.72/0.28 of arena height — moved in from an initial guess after finding it
  left a dead zone neither paddle could reach), bar length/thickness (derived from arena width,
  not hand-picked, so the wall-hugging-shot gap stays correct if arena size changes).
- Ball radius (14), speed cap (2000 px/s), drag (0.12/sec), bar max angular speed (34 rad/s).
- Serve behavior after a goal: always center, no bias toward the conceding player.
- Win condition for Phase 2a: first-to-7. Other modes (local 1v1, online) may want their own.
- The ball fully rests when untouched (snaps to zero below a small minimum speed) rather than
  drifting forever — this is *why* the corner soft-lock and stuck-ball safety net exist at all.

**Still open:**
- Visual style beyond the functional reference (lines/circles) — polish phase, not started.
- Difficulty tiers (easy/medium/hard) as an actual player-facing choice — the AI's two
  parameters support this already; only the tier presets and a UI to pick them are missing.
- Win condition for modes beyond Phase 2a (local 1v1, online) — first-to-N vs. timed, TBD.

*Resolved items came from feel-testing against a running prototype and automated match
simulation, exactly as originally planned — just later than "Phase 1" implied, since the real
prototype worthy of tuning against didn't exist until Phase 2a.*
