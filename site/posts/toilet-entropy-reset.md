Title: Toilet Entropy Reset — XDG Conventions for Physical Home State
Date: 2026-07-31
Published: false
Tags: entropy, robotics, xdg, home-automation, control-loops, state-management, hardware, ai-agents
Description: How cleaning your home directory led to an XDG-style specification for toilet hygiene — and why every robot should consume a canonical state schema.

---


```mermaid
flowchart TD
  n0["Human"]
  n1["Entropy<br/><small>(shoes, dishes, clothes on floor)</small>"]
  n2["Perception<br/><small>Agent</small>"]
  n3["Planner<br/><small>Agent</small>"]
  n4["Executor<br/><small>Agent</small>"]
  n5["Robots /<br/><small>Actuators</small>"]
  n6["Pristine<br/><small>Target State</small>"]
  n7["Home State<br/><small>Schema</small>"]
  n8["Policies<br/><small>(cron, events)</small>"]
```

**Three diagrams, one idea:** the **loop** above, the **deviation flow** in the Deviations section, and the **full home state map** below.

I spent three hours cleaning my home directory. Forty-five cluttered entries. Duplicate folders. Three separate npm directories. A Go workspace sitting in the wrong place like a shoe on the kitchen counter.

By the end, my digital home was pristine. Every file in its canonical location. Enforcement hooks warning me when I tried to create things in the wrong place. A cron job auditing compliance on schedule.

Then I looked at my bathroom and thought: **why doesn't my toilet work like this?**

---

## From Dotfiles to Dirt

The **XDG Base Directory Specification** solved a real problem in 2003. Linux desktops were chaos:

```
~/
  .mozilla/
  .opera/
  .gnome/
  .kde/
  .adobe/
  ...entropy
```

XDG gave us three canonical locations:

| Location | Purpose |
|----------|----------|
| `~/.config` | Configuration files |
| `~/.local/share` | Application data |
| `~/.cache` | Temporary cache |

Suddenly, tools could find things. Users could manage configs. The chaos became order.

In July 2026, I applied the same principle to my own home directory. The pattern emerged:

**Define canonical state → detect drift → enforce compliance → repeat.**

That pattern works for files. It works for toilets too.

---

## The Leap

A home directory is just a collection of state. Files in wrong places = clutter.

A physical home is the same: shoes on the floor, dishes in the sink, clothes on the chair.

**Cleaning is entropy reset.**

Humans increase entropy by living. Machines can run cron-like jobs to project the home back onto a low-entropy target manifold.

The difference between a messy house and a clean one is not effort. It's a **control loop**.

---

## Why Toilets First?

Most people talk vague "smart home" nonsense. General humanoid maids. Full-room tidying. Ambiguous definitions of "clean."

I wanted something **bounded, measurable, and economically defensible**.

**Measured and defensible:**

| Property | Toilets | General Tidying |
|----------|---------|----------------|
| Surfaces | 5-6 | 50+ |
| Object classes | 10 | 200+ |
| Deviations | Measurable (stain score, wetness) | Subjective ("messy") |

**Practical for adoption:**

| Property | Toilets | General Tidying |
|----------|---------|----------------|
| Safety | Low risk | Breakables, kids, pets |
| Utility | High (hygiene) | Variable |
| Repetition | Daily | Variable |
| Ambiguity | Low (clean = clean) | High ("tidy" varies) |

A **toilet reset loop** is a much better first milestone than "general humanoid maid."

---

## The Control Loop

Every toilet reset follows the same cycle:

1. **Observe** current state
2. **Compare** against target state
3. **Generate** deviation list
4. **Plan** minimal corrective actions
5. **Execute**
6. **Verify**
7. **Log** result
8. **Sleep** until next trigger

This is not metaphor. This is a literal **control system** with sensors, actuators, and a policy engine.

---

## Target State Schema

The toilet is considered **pristine** when:

**Surface cleanliness:**

| Metric | Threshold |
|--------|-----------|
| Bowl stain score | < 0.10 |
| Seat wetness | < 0.05 |
| Rim residue | < 0.05 |
| Floor wetness | < 0.05 |
| Visible debris | < 0.02 |

**Consumables and odor:**

| Metric | Threshold |
|--------|-----------|
| Toilet paper roll | > 20% full |
| Soap level | > 20% full |
| Bin fill | < 80% full |
| Odor index | < 0.25 |

These are **hard thresholds**, not vibes. A robot can measure them. A human can verify them.

---

## Deviations


```mermaid
flowchart TD
  n0["Toilet state<br/><small>(current)</small>"]
  n1["Sensors"]
  n2["Vision<br/><small>(stain score)</small>"]
  n3["Moisture<br/><small>(floor, seat)</small>"]
  n4["Capacity<br/><small>(paper, soap, bin)</small>"]
  n5["Odor<br/><small>(VOC)</small>"]
  n6["Target schema<br/><small>(spec)</small>"]
  n7["Comparator"]
  n8["Clean<br/><small>deviations</small>"]
  n9["Consumable<br/><small>deviations</small>"]
  n10["Robot action<br/><small>scrub, wipe, vent, flush</small>"]
  n11["Human alert<br/><small>refill, empty</small>"]
```

When the toilet drifts from pristine state, we detect:

- `bowl_stained`
- `seat_wet`
- `rim_dirty`
- `floor_wet`
- `paper_low`
- `soap_low`
- `bin_full`
- `odor_high`

Each deviation maps to a **reset action**:

**The robot can fix:**

| Deviation | Action |
|-----------|--------|
| `bowl_stained` | scrub_bowl |
| `seat_wet` | wipe_seat |
| `rim_dirty` | wipe_rim |
| `floor_wet` | spot_dry_floor |
| `odor_high` | run_ventilation + flush |

**Humans are alerted:**

| Deviation | Action |
|-----------|--------|
| `paper_low` | alert_human |
| `soap_low` | alert_human |
| `bin_full` | alert_human |

Some actions the robot can do. Some require a human. The schema captures both.

---

## Triggers

The loop runs on:

- **Cron**: every 4 hours (`0 */4 * * *`)
- **Event**: post-use detection
- **Event**: odor spike above threshold
- **Manual**: guest mode

This is identical to how `crontab` works for digital systems. Same concept, physical world.

---

## The Full Home Schema


```mermaid
flowchart TD
  n0["Home"]
  n1["Entry"]
  n2["XDG_HOME_KEYS"]
  n3["XDG_HOME_SHOES"]
  n4["XDG_HOME_MAIL"]
  n5["Bathroom"]
  n6["Target schema<br/><small>(toilet-state.yaml)</small>"]
  n7["Kitchen"]
  n8["XDG_HOME_DISHES_DIRTY"]
  n9["XDG_HOME_DISHES_CLEAN"]
  n10["Laundry"]
  n11["XDG_HOME_LAUNDRY_DIRTY"]
```

The toilet is just the first room. The schema extends to any room:

**Personal and household:**

| XDG Name | Canonical Location | Object Classes |
|----------|-------------------|----------------|
| `XDG_HOME_KEYS` | Entry table | keys, wallet, id_cards |
| `XDG_HOME_SHOES` | Shoe rack | shoes, slippers |
| `XDG_HOME_MAIL` | Mail slot | mail, packages |
| `XDG_HOME_TOYS` | Toy bin | toys |

**Textiles and kitchen:**

| XDG Name | Canonical Location | Object Classes |
|----------|-------------------|----------------|
| `XDG_HOME_LAUNDRY_DIRTY` | Hamper | clothes_dirty |
| `XDG_HOME_LAUNDRY_CLEAN` | Closet | clothes_clean |
| `XDG_HOME_DISHES_DIRTY` | Sink | dishes_dirty |
| `XDG_HOME_DISHES_CLEAN` | Cupboard | dishes_clean |

Every object has a **canonical location**. Deviations trigger reset actions. The robot learns your home's state schema and enforces it.

---

## What Exists Now

- **1X NEO**: humanoid that does chores on schedule. One step from schema enforcement.
- **Helix 02**: whole-room tidy with tool use. Real-time decisions.
- **Xiaomi vacuums**: single-dimension cleaners. Floor only. No semantic understanding.
- **Home Assistant**: can approximate simple rules. DIY integration.

The gap is the **software layer**. Hardware exists. Perception exists. What's missing is the **canonical state schema** that all robots can consume.

---

## The Repo

I published the full spec at [**toilet-entropy-reset**](https://nurazhar.com/):

- `spec/toilet-state.yaml` — target state schema
- `spec/home-state.schema.json` — JSON schema for any room
- `policies/default.yaml` — cron and event triggers
- `agents/` — perception, planner, executor specs
- `reference/xdg_mapping.md` — XDG_HOME_* conventions

The schema is the contract. Future robots can consume whatever spec is there.

---

## Why This Matters

Cleaning is not bullshit work. It is **physical state management**.

Every time you pick up shoes and put them in the rack, you are running a control loop. You observe deviation. You execute a reset. You verify the state.

Robots should do the same thing. But first, we need to **define the state**.

That's what XDG did for Linux desktops. That's what this project does for physical homes.

**The schema is the contract. The robot is the executor. The loop is forever.**
