# Mission Ideas — 2026-11-08

Companion to `design.md` for "Spaceships in Space" (working title). This captures the mission brainstorming from 2026-11-08, drawing on Wing Commander and X-Wing.

Status: a 1 vs 1 desktop duel prototype exists and is already fun. Next step is exploring mission variety on top of it.

Tags: **[Decided]** = the designer's direction. **[Proposed]** = suggestion, open to change.

## 1. Lessons from Wing Commander and X-Wing

- **Wing Commander** had few mission types: mostly patrol, with a dogfight sometimes developing, and occasionally escorting a capital ship. Its variety came from *context and consequences*: story around the missions, and who survived. Survivors, damage, and lost wingmen carrying forward is the part that stuck.
- **X-Wing** had a wider menu: inspect cargo, disable and capture, defend a station, strike a capital ship.

Takeaway **[Proposed]**: a handful of base objective types goes a long way if variety comes from setup, hidden state, and persistent consequences rather than from many bespoke mission types.

## 2. Base Mission Types

- **Nav-point patrol:** visit points on the map, with encounters developing as you arrive. The map itself is the mission.
- **Escort:** protect a capital ship or convoy. Hex positioning becomes a bodyguard puzzle.
- **Developing encounters:** the mission starts quiet and something shows up (hidden belt ambushes, overwatch, reinforcements, a changed objective). In a turn-based game these are scripted triggers on turn counts or conditions.
- **Intercept / disable-and-capture:** ties into the prize-taking and boarding ideas in `design.md`.
- **Consequences carry forward:** damage, injuries, lost crew, and reputation persist into the campaign layer.
- **Briefing and debrief:** a cheap way to deliver story, rumors, and stakes.
- **Named wingmen** (Wing Commander) are the fleet-scale version of the named-crew system.
- **Branching campaign** (Wing Commander's win/lose tree) fits the Pirates!-style sandbox.

## 3. Inspection Missions **[Decided: liked X-Wing's inspections]**

Why they work: the player's actions are simple (fly close, wait for the scan), but the situation is loaded. Not fighting means the player notices things. Tension comes from not knowing whether it turns into a fight.

### 3.1 Cargo model **[Decided]**

- Cargo is **pre-determined** (authored, testable).
- The **player decides how to react**.

### 3.2 Mechanics **[Proposed]**

- **Scan mechanic:** close to scan range and hold position for N turns while staying out of the target's weapon arcs. The target may comply, run, or fire.
- **Clues before the reveal:** tells such as an overly tidy manifest, a stalling captain, engine readings suggesting a heavy load, or a crew member recognizing the ship. Some tells should mislead (a nervous captain is sometimes just nervous), so reading them stays an actual judgment.
- **Reaction menu:**
  - Wave them through
  - Scan deeper (costs turns; target may run)
  - Board and search
  - Seize cargo or ship
  - Take a bribe
  - Fire first
- **Costs for each reaction**, landing on existing systems: faction reputation, crew morale and shares, and the risk of a fight. Example: a bribe pays but honest crew object; seizing legal cargo as navy costs standing.
- **Cargo archetypes:** clean, contraband, refugees, stolen goods, disguised warship, a known face (e.g. a rival captain). Each can have several tells.

### 3.3 Fit with the rest of the design

- **Mirrored roles:** as navy or privateer you inspect; as a smuggler you are the one being inspected. Same cargo data works from both sides.
- **Crew personalities matter:** a hothead gunner wants to shoot a suspicious ship; a nervous crew member might leak that your own cargo is hot. The inspection tests your orders against their temperaments.
- **Boarding as escalation:** a routine scan finds contraband, and the player chooses between seizing the prize, taking a bribe, or letting them go.
- **Cheap to build:** a scan mechanic, a hidden cargo state, and a few branching outcomes. No new combat systems.

## 4. Deep Space Relay Pylon Missions **[Proposed; floated by the designer]**

Same approach-hold-scan loop, but the subject is infrastructure. A pylon cannot run, argue, or lie, so tension shifts from reading a person to reading a situation.

- **Inspect:** hold in scan range for N turns to find out what is wrong. Pre-determined state: damaged, sabotaged, tampered with, hijacked as a trap, or fine.
- **Repair:** send an engineer out (EVA or docking arm) using the crew-on-grid engine while the ship holds position and covers them. The best engineer is away from their station, which is the shared-crew tension again.
- **Clues:** flickering telemetry, scorch marks, a signal that doesn't match the schedule, debris that shouldn't be there.
- **Tension without a target:** something may be watching. Developing encounters fit well: pirates waiting for whoever shows up, or a navy patrol arriving to ask what you are doing there.
- **Career flavor:** navy repairs it, a pirate sabotages or hijacks it, a smuggler uses it to slip past scanners.
- **Campaign stakes:** a repaired pylon could restore comms or fast travel on a route; a sabotaged one cuts a faction's supply line. This gives the campaign layer a persistent, visible effect.
- **Risk:** repair can degrade into a "wait N turns" chore. Keep it interesting by making crew stats and traits change the outcome, and by making the player weigh how long to stay exposed.

## 5. Derelict Ship Missions **[Proposed; floated by the designer]**

Derelicts make the most of the interior layer: instead of a scan from outside, a crew team goes inside using the crew-on-grid engine already planned for boarding.

- **Exploration with unknowns:** unlit rooms, sealed doors, and a layout revealed room by room, with pre-determined contents (cargo, logs, survivors, hazards) revealed gradually.
- **Environmental storytelling:** ship logs, a barricaded door, or a missing lifeboat say what happened before the team finds out whether it is still happening.
- **Risk versus reward:** each room explored costs turns and exposes the team; the best salvage sits deepest. A coward on the team may bail at the first strange noise.
- **Story templates:** abandoned, plague ship, mutiny, ambushed by pirates, bait for a trap. A few templates plus the clue system could cover a lot of variety.
- **Salvage economy:** a derelict can be towed, stripped for parts, or claimed, feeding the prize and salvage systems.
- **Caution:** if every derelict is a trap, players stop trusting clues. Mix honest wrecks with dangerous ones.

## 6. Shared Design Principles Across These Missions

- **Authored hidden state, free player reaction.** Content is pre-determined and testable; drama comes from the player's choice.
- **Clues over coin flips.** Tells let the player reason about what is going on. Include some misleading tells.
- **Every choice has a cost** on existing systems: reputation, crew morale and shares, time and exposure, risk of combat.
- **Mirrored missions:** the same maps, objects, and hidden states serve different careers with roles swapped.
- **Crew personalities as the complicating factor:** orders collide with temperament.
- **Reuse the engines:** hex ship engine for approach and positioning; crew-on-grid engine for boarding, EVA, and derelict exploration.

## 7. Open Questions

- Derelicts: mostly salvage and story, or should some involve real fights with whatever is still aboard?
- How many cargo archetypes and derelict story templates are needed for a first playable campaign?
- Pylon repair: how to keep it from being a "wait N turns" chore (crew stat checks, exposure risk, interruptions)?
- Scan mechanic details: scan range, number of turns, how the target reacts to being scanned.
- Escort missions: how is hostile-AI targeting of the escortee handled in the hex engine?
- Which of these mission types go into the next prototype after the 1 vs 1 duel?
- Should the first campaign slice include one inspection mission plus one derelict, to test the hidden-state and clue system?

## 8. Suggested Next Prototype Steps **[Proposed]**

1. **Inspection mission:** hold-and-scan on the hex map, one hidden-cargo state, a three-option reaction menu (wave through, board, fire).
2. **Developing encounter trigger:** a mission that starts quiet and spawns a second ship on a turn count.
3. **Escort:** a friendly capital ship with a simple movement path and a bodyguard objective.
4. **Derelict:** once the crew-on-grid engine exists, a small procedurally revealed ship with 6-8 rooms and a pre-determined contents table.
5. Keep mission data (cargo, clues, outcomes, triggers) in data files so missions can be added without code changes.
