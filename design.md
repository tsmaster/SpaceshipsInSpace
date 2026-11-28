# Spaceships in Space (working title) — Design Document

Status: early concept. This captures the design thinking so far. Items marked **[Decided]** came from the designer's direction; items marked **[Proposed]** are suggestions still open to change; **Open Questions** at the end need answers before or during prototyping.

## 1. Vision

A turn-based strategy game about the crew of a small spaceship in a space-piracy setting. It combines:

- **XCOM / Star Wars Zero Company-style** campaign and tactics: a persistent roster of named characters who can be hurt, promoted, or lost.
- **FTL-style** ship interiors: crew move between rooms, man stations, and repair damage.
- **Small hex-based ship-to-ship combat**, with terrain such as asteroid belts.
- **Pirates! (Apple II, 1980s)-style sandbox**: a flexible career, shifting allegiances, short readable encounters, and a retirement-style ending.

Platforms: PC first **[Decided]**, mobile (phones) as a possible later target **[Decided: "maybe"]**. Design choices should keep mobile viable (touch-friendly, short encounters, small ship layouts).

Core fantasy: you captain a ship and a crew you care about, and the story comes from what happens when your orders collide with their personalities.

## 2. Design Pillars

1. **Crew are people.** Named, with stats and personalities that mechanically affect play. **[Decided]**
2. **Crew is the shared resource across every mode.** Someone on an away mission is not at their station in the next ship fight; an injured gunner heals while you fly.
3. **Readable, short encounters.** Each fight should be understandable at a glance and finish in minutes, not hours.
4. **One tactical engine reused wherever possible.** Interiors, boarding, and planet surfaces all share crew-on-grid rules.
5. **Careers emerge from choices.** Reputation, not a class picker, makes you a pirate, privateer, or navy officer.

## 3. Game Layers (all planned **[Decided]**)

| Layer | Description | Engine |
|---|---|---|
| Campaign | Star map, recruiting, ship upgrades, mission selection, resources, time pressure | Strategic layer |
| Ship combat | Hex-based ship vs ship; asteroid belts, nebulae, debris | Hex engine |
| Interior / boarding | FTL-style rooms; crew move, man stations, repair, fight boarders | Crew-on-grid engine |
| Planet surface | Away-team XCOM-style missions flying down from orbit | Crew-on-grid engine |

Two tactical engines in total: the **hex ship engine** and the **crew-on-grid engine** (shared by interiors, boarding, and surface missions). Surface missions are mostly a content and map-generation cost, not a separate game.

### 3.1 Ship Combat (hex layer)

- Decides *where* ships are and *what can hit what*: position, facing, weapon arcs, range, cover.
- **[Decided] Cinematic, not a physics sim.** The feel is Star Blazers and Star
  Wars, and to a lesser degree Star Trek: ships go where their orders say, and a
  ship does not need to fire rocket engines to change course. There is no
  momentum, drift or vector movement (the Asteroids arcade game's inertia is the
  feel to avoid, though its vector *look* is a visual reference). Any limits on
  movement should come from drama and balance (a big ship turns slowly, a
  fighter is nimble), not from simulated physics.
- **[Decided] Combat rules, first pass** (from the space combat workbook, answered
  2026-11-08; see `docs/space_combat_workbook.pdf`):
  - **Turning:** a flat turn budget per ship class (Knight Hawks style): each ship
    may change facing a limited number of hexsides during its move.
  - **Speed:** a throttle that changes a little each turn (Star Warriors style).
    Speed is a setting the player chooses within a small step of last turn's, not
    momentum; the ship still goes exactly where its orders say.
    A ship can drop to speed 0 (holding its hex), which the hold-and-scan
    missions need. Speed then rises 1 per turn. A stopped ship may turn in place
    to any facing, free (see the turn-in-place note below).
  - **Pushing limits:** crew skill decides how far a ship can exceed its normal
    limits, with a hazard table for the shortfall (Star Warriors style).
  - **Turn structure:** alternate whole sides (XCOM style).
  - **Positional rewards:** tailing, overwatch and initiative are all wanted; the
    order to build and try them is still open. Defender-fires-first is not chosen.
  - **Weapons:** no special charged weapon or power bank in the first version.
  - **Firing:** free fire at anything visible; the player chooses the target.
  - **Fight size:** start with a one-on-one duel, then 2 or 3 ships per side, then
    fleets with command groups.
  - **Battlefield features, in order:** asteroids, then planets (block hexes, can be
    orbited). Debris and dust clouds are interesting but later.
  - **Drifting asteroids (in the prototype, to be tuned by feel):** each rock has
    its own heading, fixed for its life, and moves one hex every 1, 2 or 3 full
    rounds (a random speed per rock; a round is player, enemy, player, enemy). Each
    rock also starts at a random point in its cycle, so they do not all move on the
    same round; rocks that enter later get a random speed and start too. The
    maximum period is a constant. A faint ghost outline shows
    where each rock moving this round will be, and a small arrow shows its
    heading (bright if it moves this round, dim if it rests). The display slides the rock into place (logic stays quantized).
    Rocks pass through each other. Rocks do not wrap: one that leaves the map is
    out of play, and a replacement is chosen to enter from a random edge, heading
    inward, to keep the count up. It is chosen a round ahead, so its ghost shows
    at the edge hex for a full round before it arrives. A rock that drifts into a planet or moon crashes. A rock that
    drifts into a ship hits it for 2 damage and shoves it one hex along the rock's
    heading; if that hex is blocked, the ship stays and the rock shatters. The
    consequences are to be revisited. Constants are in `core/duel/duel_state.gd`.
  - **Playtest note (first duel prototype):** the author enjoyed sweeping around
    the planet and getting onto the enemy's tail to shoot from its "six". Position
    behind a ship felt rewarding even though firing has no arcs yet, so a rear-arc
    bonus (tailing, Q6) is the natural next thing to try.
  - **Tail bonus (in the prototype, to be tuned by feel):** a shot from directly
    behind the target needs 2 less on the d10, and from the quarter either side of
    that, 1 less. The computer pilot tries to get behind you and stay out of your
    tail arc. Constants are in `core/duel/duel_state.gd`.
  - **Gentler distance penalty (2026-11-21, trying it):** the need grows by
    0.75 of a point per hex beyond the first, rounded
    (`5 + round(0.75 * (distance - 1)) - skill - tail bonus`), where it used
    to grow by a full point per hex. Close shots are unchanged; a skill-3
    shooter at range 6 goes from 40% to 50% and at range 8 from 20% to 40%.
    The author's play showed first volleys at range 6 or 7 doing almost nothing
    while the enemy stepped in to range 3 and fired at 50 to 70%, and the
    Starling's range 8 was nearly useless. Computer-vs-computer (300 seeds):
    0.75 keeps balance (2v2 152-146, 1v1 172-128); 0.5 evens 1v1 but tilts 2v2
    back to side 1 (136-162) and shortens battles. The computer pilot hardly
    uses range, so this tells us little about how a person will feel it.
    `DuelState.distance_slope` holds the number; `RULES_VERSION` is 11.
  - **Watch: the hit floor at point-blank range.** The need is
    `4 + distance - skill - tail bonus` (before the change above), clamped to
    2..10 on a d10. At range 1 a
    skill-3 shooter already needs 2 before any tail bonus, so tailing earns
    nothing up close (seen in the first lost 2v2 log, where "tail+1" and
    "tail+2" shots changed nothing), and a natural 1 always misses, so no shot
    is better than 90%. Whether that is wanted is open. If tailing should keep
    paying off at point-blank range, options are a floor of 1, or letting the
    tail bonus add damage instead of hit chance. Wait for playtesting.
  - **Future idea:** let certain crew members try to repair damaged weapons and
    other knocked-out systems (for example after a "guns knocked out" hazard). It
    belongs with the crew and interior layers, a long way off.
  - **Idea, not built:** speed and accuracy (as in the Fleet Battle System and Star
    Warriors). A stopped ship being easier to hit is physically odd, since speeds
    are relative. Cinematic framings that avoid that: a shooter who holds still
    aims steadier, or a target that turned hard this move is harder to hit
    (evasion). Wait for playtesting before adding either.
  - **Turning in place (in the prototype, to be tuned by feel):** a ship at speed
    0 may turn to face any of the six directions, free: no turn budget, no pilot
    check. Ships reach speed 0 by throttling down, so stopping to swing your guns
    around costs a turn of slowing first, and the stopped ship has dropped out of
    the chase. Fleet Battle System, Knight Hawks and Star Warriors all let a
    stopped ship turn freely. Controls: Left/Right or click a side of your ship
    while the speed is 0; the computer pilot does it too. Still to watch for in
    play: whether stopping becomes too strong against a chaser, and whether it
    should limit the turn or end the move.
  - **Playtest note (speed 0 and hiding):** the author tried turning in place and
    then tried hiding among asteroids, and found no reason to drop to speed 0 in
    either. Asteroids only cut a line of fire (everyone can always see everyone),
    the enemy simply repositions, creeping at speed 1 costs nothing, and a stopped
    ship gets no benefit except a free facing change. So speed 0 needs a reward.
  - **Ideas, not built (reasons to stop):**
    - **Steadier aim:** a ship that held still last move gets +1 to hit. One line
      in `hit_need`, and it avoids a stopped target being easier to hit.
    - **Recovery:** stopping clears engine strain, un-jams the guns, or repairs 1
      hull ("all stop, damage control"), so a wounded ship has a reason to break
      off and sit behind a rock.
    - **Overwatch:** a stopped ship gets a reaction shot when an enemy ends its
      move in range. Ties to the tailing, overwatch and initiative question (Q6)
      and makes ambushing from the asteroids work; better once there are 2 or
      more ships per side.
    - **Concealment:** a stopped ship next to a rock cannot be seen from afar.
      Needs a sensor or detection rule we do not have yet; the real "hide in the
      asteroids" idea, and the largest change.
    - The computer pilot now stops about 23% of the time (it parks near its
      preferred range and swings to face you), against about 5% before turning
      in place; a small scoring penalty for stopping is an easy tune if it feels
      passive.
  - **Two-on-two (planned; rules written before building).** The author chose:
    the player commands both ships on one side and the computer commands both on
    the other. Whole sides still alternate; what changes is what happens inside a
    side's turn.
    - **Activations:** on its side's turn every living ship takes exactly one
      activation: it moves, then fires (or holds fire), and only then does the
      next ship go. No interleaving of two ships' moves and shots. A ship
      destroyed before its turn simply does not act. The engine already works
      this way with a queue per side; what is new is that the player picks the
      order instead of it being fixed.
    - **Order matters, so it is a decision:** the ship that goes first can
      vacate a hex its partner wants, or take the exposed position and shoot
      before its partner commits. Friendly ships block hexes like any ship (no passing
      through), and ships still do not block line of sight, so there is no
      friendly fire and no need for a shot-blocking rule.
    - **Choosing who acts:** the first unacted ship is selected at the start of
      the turn; you may switch to another unacted ship until the selected one
      has carried out its move. After its move, that ship's fire step (or
      holding fire) finishes before anyone else can be chosen. With one ship
      left, it is selected automatically. Controls: click or tap one of your
      ships (Tab on a keyboard); ships that have acted are drawn dimmer. The
      HUD names the selected ship and how many have yet to act.
    - **Computer side:** it acts one ship at a time with the same planner as the
      duel (`ai_plan`), choosing the order itself: the ship nearest an enemy
      first, so the exposed ship's shots land before its partner repositions.
      Because activations are sequential, the second ship plans against the
      first one's real new position, so the two never fight over a hex and the
      planner needs no joint search. One small addition: both ships prefer the
      same target (the enemy with the lowest hull, ties by distance) so their
      shots concentrate. Anything beyond that, such as keeping the pair from
      blocking each other's lines, waits until play shows a need.
    - **Rocks and rounds:** unchanged. A round is both sides' full turns; rocks
      drift once the second side has finished. Each ship still checks the
      forecast for its own destination hex.
    - **Winning:** the last side with a living ship. Losing one ship halves
      that side's firepower and leaves the survivor alone, which is the swing
      the mode is about.
    - **Initiative:** side 0 still acts first each round. Whether that is
      worth a rule (Q6) is something this mode will show.
    - **Setup:** two ships per side, **decided:** each side fields one
      Starling and one Corsair (side 0: Starling and "Corsair II"; side 1:
      Corsair and "Starling II"), with distinct names so the log can tell
      them apart. The ships differ in more than hull: the Starling is the
      quick, twisty one (top speed 4, two free turns, skill 3, hull 9) and the
      Corsair the steadier, tougher gun platform (top speed 3, one free turn,
      skill 2, hull 10). Swapping the turn budgets (they used to be the other
      way round) took the computer-vs-computer duel from 43-157 to about
      88-112 in the Corsair's favor over 200 seeds; a person flying the
      Starling's speed should do better than the computer pilot. Hull 9 vs 10
      matters because each hit does 3: a Starling dies in 3 hits and a
      Corsair in 4, so hulls of 10 to 12 behave the same.
      **Guns (2026-11-18):** the Starling reaches farther (gun range 8, the
      Corsair 6) and the Corsair hits harder (damage 4, the Starling 3).
      Computer-vs-computer over 300 seeds: 1v1 went from 137-163 to 149-151
      (Starling side first); 2v2 from 135-165 to 120-178 (the second side, with
      a Corsair and a Starling II, wins more). Range 7 changed nothing, since
      the computer pilot rarely shoots from that far; damage 5 swung 1v1 to
      58-242. Damage 4 barely changes hits to kill (a Starling still dies in 3
      hits), so it mainly shows in how fast hull drains. Worth watching: the
      2v2 lean toward the Corsair side. Not yet used: minimum speed as a way to
      differ further.
      Sides start on opposite edges of the 17 x 11 map (columns 1 and 15, **moved
      out from 2 and 14 on 2026-11-20**: the enemy Corsair's reach on turn 1 is
      speed 3 plus range 6 = 9, so a 12-hex gap gave the second mover a free first
      shot. Computer-vs-computer over 300 seeds: 2v2 went from 120-178 to
      146-152, 1v1 from 149-151 to 171-129 toward the Starling side; columns 0
      and 16 tipped it toward side 0 and leave no room to turn; `RULES_VERSION` is
      10, since the start hexes changed and old logs no longer replay), the
      two ships of a side two rows apart (rows 4 and 6; the duel keeps row 5),
      facing each other, with the same clear zone around each ship that the
      rocks already respect.
    - **Log and replay:** each activation records an `activate` event naming
      the ship, so a replay can reproduce the player's chosen order;
      `RULES_VERSION` stays at 8: a replay re-applies the logged moves and shots,
      so a change to the computer's choices never breaks old logs, and the
      one-on-one setup is unchanged. The replay now rebuilds the setup with as
      many ships a side as the start event lists.
    - **Build order:** (1) the duel state: an `activate` call and its event,
      with tests on a four-ship world; (2) the computer: ship order, shared
      target, tests that complete battles replay exactly; (3) data and setup
      for the second pair; (4) the screen: selection, dimmed ships, HUD, touch
      and keyboard; (5) the log viewer (done: `tools/battle_log.py` prints turn
      headers and a per-ship summary with expected vs actual hits); (6) play it
      and tune.
    - **Keep control per ship, not per team:** each ship carries a "who
      commands it" setting (human or computer) instead of the code assuming
      team 0 is the human. It costs little now, and the wingman idea below
      needs it.
    - **No skipped moves, decided:** every living ship takes its activation each
      turn, for the player and the computer alike (a ship may still choose
      speed 0 or hold fire; that is a move, not a skip).
    - **Focus fire, decided for now: lowest hull first.** The computer's two
      ships should usually shoot the same enemy, since two hits kill a ship that
      one hit only wounds. Each activation, the focus is the visible enemy with
      the least hull left, ties broken by distance. The second ship sees what
      the first one did, so it finishes a wounded ship by itself. At the start
      both enemy ships are at full hull, so the first pick falls to distance.
      - *Where it shows up:* the move plan scores hexes by distance and facing to
        the focus target instead of the nearest enemy; the shot goes to the focus
        target if it is in range and in line of sight, otherwise to whichever
        target has the best chance, so no shot is wasted.
      - *Known weakness, and the fix built:* it could chase a far-off wounded
        ship while a near one sits on our tail. So an enemy that is tailing one
        of our ships (in its gun range, with a tail bonus against us) comes
        first; lowest hull then decides among those. **A wingman peels off only if
        it can help:** a ship goes for the tailer only if it can get a shot at it
        this turn (its top speed plus its gun range, by distance); one too far
        off carries on with its own target. (Reaching it "this turn or next" was
        considered, but on a map this size next turn's reach covers nearly every
        hex, so it would not filter anything.) Later options if it feels too
        mechanical: only when the tailed ship is hurt, a chance per activation,
        or a wingman personality (bold or cautious). The focus is chosen from the
        enemies any ship on the side can shoot (in range and line of sight);
        with none in sight, from all of them, so the ships still close in.
      - **Where we want to go: greatest threat.** The author's rule from
        BattleTech was to "take the most damage off the table": go after the
        enemies that deal the most damage and are the easiest to take down, that
        is, big weapons and weak armor. For us that means a threat score of
        roughly what the enemy can do to us next turn (its gun damage, whether
        we are in its range and line of sight, whether it has us tailed) set
        against how quickly we can remove it (its hull left and our chance to
        hit it). Lowest hull first is the cheap version of the same idea: with
        one gun type and equal ships, hull left is the only number that
        differs. The score becomes worth building once ships differ in weapons
        and armor, and once rooms and crew make "damage it can still deal" more
        than one number.
      - *Other options considered:* nearest enemy (simplest; the duel pilot's
        rule, but the pair may split their fire) and best expected result (the
        most hull removed or the best kill chance this activation; strongest, but
        hard to explain to the player).
    - **Wrecks (2026-11-17):** a destroyed ship stays on the map as a wreck that blocks its hex for movement and for rocks pushing in, and spawns avoid it. It does not block the line of fire. Drawn as dim broken hull lines. `RULES_VERSION` is 9, so older logs no longer replay.
  - **Ideas, not chosen (an AI wingman):** the player flies one ship and the
    computer flies a wingman, as in Wing Commander. The author does not want
    that for now, since it turns squad tactics into a pilot game, but it is
    worth keeping:
    - A wingman would be a named character from the crew system, with their own
      personality (bold, cautious, loyal, greedy) deciding how the computer
      plays them; section 4.2 already says personality is rules.
    - Orders as in Wing Commander: attack my target, cover me, break and
      attack at will, form up. A few buttons, which suits a phone better than
      commanding two ships.
    - It fits whole-side turns: the wingman acts inside the player's side, so
      the player's ship order would be fixed or chosen by the computer.
    - It reuses the computer pilot that the enemy side needs anyway.
    - Reasons to revisit: two-ship input proves too heavy on a phone, or the
      campaign wants an escort or a rival captain beside the player. With a
      per-ship "who commands it" setting, it would be a one-line change.
  - **Open:** dice randomness (Q4), damage and crew link (Q9), capital ships (Q11),
    game ranking (Q13), crew stats (Q14).
  - **To reconcile when building it:** a flat budget is a hard cap, while the hazard
    table lets skilled crews exceed it. The working reading is: the budget is the
    safe amount, and extra turns are allowed only as a risky stunt that rolls on
    the hazard table.
- **[Proposed]** Start with 1 ship = 1 hex with a facing. Multi-hex ships add depth but cost screen space and rules complexity, especially on phones.
- **XCOM concepts mapped over:**
  - Overwatch becomes a held-fire weapon arc that shoots anything entering it.
  - Cover becomes asteroids, debris, and nebulae that block line of sight or reduce accuracy.
- **Asteroid belts** are a key terrain type and a mission setting (see Section 7).
- **[Proposed]** Damage targets *rooms* (FTL-style), which is more deterministic and readable than per-shot percentage rolls. Keep randomness for fewer, higher-stakes moments, since two layers of decisions can compound variance into frustration.

### 3.2 Interior Layer (FTL-style)

- Ship interior is a room grid. Crew move between rooms and act.
- **[Proposed]** Turn-based with **action points**: each crew member gets N points per turn to move rooms and act (man station, repair, fight). This replaces FTL's real-time-with-pause.
- Stations: weapons, shields, engines, bridge, plus supporting rooms. A crew member at the matching station gives a bonus based on their stat.
- Damage flows inward: a hit becomes a room hit, which can cause fires, breaches, and injuries that crew must handle while still manning stations.
- **[Proposed]** Reuse the same grid pathfinding and UI code as the surface and boarding layers.
- **[Proposed]** Keep ships to roughly 6-10 rooms and 4-6 crew so it fits on a phone and players can remember everyone.
- **[Proposed]** Phone UI: tap crew member, tap destination room, show an action-point preview.

### 3.3 Boarding

- Enemy crew enter your interior (or yours enter theirs) via boarding pods or teleporters, producing small squad skirmishes on the interior grid.
- Boarding has a real payoff through prizes (see Section 6).

### 3.4 Planet Surface

- Away-team XCOM-style missions using the crew-on-grid engine.
- Away-team members are unavailable to man ship stations during the next ship encounter.
- Rely on procedural map generation for variety.

### 3.5 Campaign Layer

- Zero Company / XCOM-style: recruit and manage crew, upgrade the ship, choose missions on a star map, manage resources.
- Between missions crew heal, level up, gain scars, and specialize.
- **[Proposed]** Pirates!-style information: rumors and tips about convoys, treasure fleets, and targets feed mission generation and drive choices.
- **[Proposed]** Mission structure after Wing Commander I/II and X-Wing/TIE Fighter (the author enjoys them; see `docs/references.md`): each mission is a loop of lounge or briefing, launch, fight, debrief. Missions have tiered objectives (primary, secondary, bonus) so results have degrees, and outcomes branch the story rather than ending it (a loss leads to a harder path, not game over). Named crew can be lost for good. How this combines with Pirates!-style generated missions is open.
- **[Proposed]** Payoff scenes: after a successful run of missions, show the consequence (for example, a nearby planet freed from an occupation, in the Wing Commander style). A run of wins changes the state of the world on the star map, and a short scene in the game's vector style shows it. Missed objectives show the cost instead. This ties mission results to a place and to people, not just a score.
- **[Proposed]** Crew in the story: named crew appear in the payoff scenes and story beats (after Star Wars: Zero Company), so the player's own characters are part of the narrative. Scenes pick who appears from what happened: who flew the mission, who was hurt or lost, who has a relationship with whom. This needs a log of notable crew events (see section 4).
- Mission brainstorm (inspections, relay pylons, derelicts, escort, developing encounters): see `docs/mission_ideas_2026_11_08.md`.
- **[Proposed]** Fleet size: one ship first. A small fleet of 2-3 ships adds tactical depth but multiplies interior management, which hurts on mobile.

### 3.6 Relay Inspection Mission (the first mission)

A lone ship on the hex map has to inspect a series of relay stations, after
X-Wing's cargo inspections (the author's pick from `docs/mission_ideas_2026_11_08.md`
sections 3 and 4). The player flies and fires as in the duel; the new parts are
the stations, the scan, and a computer side that starts with no ships.
**[Decided]** from the author's answers: the scan is a hold in range, the
threats are an ambush, station guns and a patrol on a timer, and a station has
a hidden state but no choices (no reaction menu, no clues yet).

- **Setup:** the 17 x 11 map, the player's Starling on the west edge, a moon
  and a few drifting asteroids, and four relay stations spread across the map.
  The computer's side has no ships at the start. Stations are bodies: they block
  movement and line of fire like a rock. Data is in `data/missions/`.
- **Scan:** a station is scanned by ending your move within **2 hexes** of it
  (no line of sight needed), two turns running (the scan takes **2 turns**). Leave
  the range and the count starts over. You may circle, you need not hold still.
  When the count is reached the station is **inspected** and its state is
  revealed.
- **Hidden states** (authored as a set of four, then dealt to the four
  stations by the battle's seed, one of each every game, so which relay is the
  trap changes from game to game; the deal uses its own RNG and is written to
  the start event of the log): *clean* (nothing),
  *damaged* (nothing more than the report; room for repair and story later),
  *hijacked* (the station has guns and wakes when your scan starts), *ambush*
  (hidden raiders appear when the scan finishes).
- **Station guns:** a hijacked station wakes on the first turn of its scan and
  fires like a computer ship that cannot move (range 3, damage 2, skill 2, hull 6).
  You can finish the scan under fire, leave, or shoot it. Destroying it counts as
  inspecting it.
- **Ambush:** one Corsair ("Raider") appears 3 hexes from the station, on the
  side away from you, facing you. It is **delayed**: it appears at the start
  of the next round, so you get one move before it can fire.
- **Patrol:** a lone Corsair enters from the east edge at the start of turn 9,
  whatever you are doing, and hunts you. The HUD warns a turn ahead.
- **Computer play:** raiders, the patrol and station guns use the duel's
  computer pilot unchanged. A side with no living ships is skipped, so a round
  is your turn, then the computer's if it has anyone.
- **End:** the mission is won when every station is inspected, lost when the
  player's ship is destroyed. Shooting down the raiders or the patrol does not
  end it. No turn limit; the patrol is the pressure.
- **Log and replay:** every scan step, wake, ambush and arrival is an event, and
  the start event names the mission, so a replay rebuilds it. `RULES_VERSION`
  stays 8.
- **Build order:** (1) these rules; (2) the core: engine hooks, the mission
  state, data, events, replay, tests; (3) the screen: stations drawn with scan
  rings, a HUD line for scan progress and the patrol warning, a menu entry;
  (4) play it and see.
- **First playtest (2026-11-13), logs `duel_20261113_08*`:** the author called
  it challenging; the patrol wiped them out twice.
  - *Death 1 (turn 9):* three stations done by turn 5, then the patrol arrived
    on turn 7 as the last scan (the ambush station) began. The patrol's hit
    plus the two raiders put three enemy ships on one Starling.
  - *Death 2 (turn 8):* the hijacked station's guns hit twice during its scan
    (hull 9 to 3), so a single patrol hit finished it.
  - *Cause:* damage never heals in a mission, and a Starling dies in 3 hits.
    The station guns, the patrol and the raiders all draw on one 9 hull, and
    the patrol arrives just as a good run reaches the last stations.
  - *Options, not yet tried:* (1) patrol on turn 9 instead of 7; (2) station
    guns at damage 2; (3) a weaker patrol (skill 1 or hull 7); (4) more hull
    for the mission ship (say 12); (5) a way out, such as leaving by a map
    edge. Suggested first try: 1 and 2 together, both only data edits in
    `data/missions/relay_inspection.json`. Left as is until the author says
    whether the difficulty is wanted.
- **Bot test (2026-11-14, not a human):** a simple scripted pilot (flies to the
  nearest station, keeps clear of enemies, shoots when it can) wins about 7.5%
  of 200 seeds with the settings above. Deaths: ambush raiders 115, station
  guns 37, patrol 33, survived 15. So the **ambush raiders are the main
  killer, more than the patrol**: they appear 3 hexes from the station while
  the player is still within 2 of it, and act that same turn. Easing the
  other threats (patrol on turn 9, station guns damage 2) raised bot wins to
  about 18% but raider deaths went up (132), because the bot lives to reach
  the ambush; adding hull 12 took it to about 33% (earlier run, 67 of 200).
  - *Idea, not built:* give the player one move before the raiders act, so
    they appear at the end of the round (not mid-round), then the player can
    flee, shoot first or reposition. Try it on the bot first, together with
    patrol on turn 9 and guns at damage 2. Tuning is for later.
  - A bot is only a guide: a person can read the board and retreat.
- **Tuned (2026-11-16):** delayed ambush, one raider, patrol on turn 9, guns
  at damage 2. Bot results over 200 seeds (delay, patrol 9 and guns 2 in all
  rows except the first): two raiders 23% wins; one raider 45%; one raider at
  distance 5 57%; one raider with hull 12 67%. Delay alone took the old
  settings from 7.5% to 13.5%. The author won 1 of 2 plays on the tuned
  settings, so this is kept. Two raiders (at distance 5) and more hull are
  the levers to make it harder or easier. The delay is `"delayed": true` on the
  ambush entry in the mission data. Mission logs
  made before this change replay with the new numbers and will not match.
- **Later:** clues before the reveal, a reaction menu (wave through, board,
  fire first), repair with the crew engine, the same stations from the
  smuggler's side, campaign stakes.

### 3.7 Convoy Escort Mission (the second mission)

A slow freighter flies itself across the map and the player's Starling has to
keep raiders off it, after the escort missions of Wing Commander and X-Wing
(`docs/mission_ideas_2026_11_08.md` sections 2 and 8). **[Proposed]**: the
author asked for an escort mission; the numbers below are first guesses to be
tuned by playing.

- **Setup:** the 17 x 11 map, a moon and a few drifting asteroids. The
  Starling and the Freighter start on the west edge; the exit is the east
  edge column, outlined in green. Data is `data/missions/escort.json`.
- **The freighter:** on the player's side but flown by the game, not the
  player (an *autopilot* ship). It acts after the Starling each turn, heads for
  the exit, moves up to **2 hexes** a turn, turns at most once, avoids rocks,
  holds if it is boxed in, and never fires. Hull **22**. Wrecks and other ships
  block it like anyone else, so a wreck in its lane can cost it a turn.
- **Raiders:** Corsairs drop in at the start of a round (so the player moves
  first), in three waves (turns 4, 6 and 7, one Corsair each). Each wave's
  edge (north or south) is dealt by the seed, with its own RNG, and written to
  the log's start event.
- **Targeting:** raiders go after the freighter first (`Ship.vip`): they close
  on it and shoot it whenever they can, and they only fire at the Starling when
  it is the one target in range. The Starling's job is to shoot them down, get
  in their way, and draw their tails.
- **End:** won when the freighter reaches the exit column; lost when it is
  destroyed or the Starling is. No turn limit; the raiders are the pressure.
- **Mission list:** the main menu has a *Missions* submenu (`MissionCatalog`),
  so a new mission is a class, a data file and one catalog line.
- **Log and replay:** the start event names the mission. The freighter's moves
  are logged like any ship's, but a replay skips them and lets the game fly it
  again, so the replay matches. `RULES_VERSION` stays 11.
- **Bot test (2026-11-24):** the duel's computer pilot flying the Starling wins
  about **63%** of 300 seeds with these numbers (hull 22, waves 4 / 6 / 7). Hull
  20 gives about 33% and 24 about 63%; with raiders on turns 3 / 5 / 6 it fell
  to about 3% at hull 14. The bot does not body-block, so a person should do
  better. Not yet played by the author.
- **Ideas, not built:** the freighter's route bending around the moon, a
  second freighter, raiders that split between the freighter and the escort,
  an unarmed raider that tries to board.

### 3.8 Salvage Run Mission (the third mission)

The player's Starling strips cargo from old wrecks and gets away while raiders
close in. **[Proposed]**: the author asked for a salvage run; the rules and
numbers below are first guesses to be tuned by playing.

- **Setup:** the 17 x 11 map, the Starling on the west side, a moon, a few
  drifting asteroids and **five wrecks**. A wreck blocks movement but not the
  line of fire, like any destroyed ship. Data is `data/missions/salvage.json`.
- **Salvage:** end a turn **next to** a wreck at **speed 1 or less** to take its
  cargo. It is immediate, once per wreck, and works on every wreck alongside.
  Speed changes by one a turn, so slowing down and getting away both take
  planning.
- **Hidden cargo:** the five wrecks hold 0, 1, 1, 2 and 3 units, dealt by the
  seed (its own RNG) and written to the log's start event. Which is which shows
  only when salvaged.
- **Getting away:** with **3 cargo** aboard, end a turn in the west edge column
  to win. The edge is outlined once you have enough. You may keep salvaging
  first; extra cargo is only a score for now.
- **Raiders:** one Corsair arrives from the east at the start of turns 6, 10 and
  14 (the north or south spot dealt by the seed), and hunts the Starling.
- **End:** won by getting away with the quota, lost when the Starling is
  destroyed. No turn limit.
- **Shared code:** waves of raiders now live in the `Mission` base class, used
  by this mission and the escort.
- **Bot test (2026-11-25):** a simple scripted pilot (heads for the nearest
  wreck, slows to take it, then runs for the edge) wins about **53%** of 300
  seeds. Quota 4, wrecks farther east, or raiders on turns 5 / 8 / 11 all gave
  under 30%. Not yet played by the author.
- **Ideas, not built:** cargo slows the ship; scan to learn a wreck's cargo
  before committing; a trapped wreck; pay by the haul in a campaign.

### 3.9 Boarding Mission (the first crew-on-grid mission)

The player's boarding party fights through an enemy ship's rooms to take the
bridge. This is the first use of the crew-on-grid engine (3.2, 3.3).
**[Decided]** from the author's answers (2026-11-26): the first version is the
**interior fight only** (the party starts at the airlock; no approach or
docking yet), the **player attacks**, turns use **action points** with a whole
side acting at once, and combat is **shooting and hand to hand**. The numbers
and details below are **[Proposed]** first guesses.

- **Ship:** a raider with seven rooms (airlock, hold, corridor, quarters,
  engines, weapons, bridge) on square tiles, with two ways to the bridge. Data
  is `data/ships/raider_interior.json` and `data/missions/boarding.json`.
- **Crew:** three boarders (hull 8, skill 2) against five defenders: four
  raiders (hull 6, skill 1) and a captain (hull 8, skill 2) who guards the
  bridge and never leaves it. Names are placeholders.
- **Action points:** each crew member has **4** a turn, spent in any order
  across the side: move a cell **1**, open or close a door **1**, shoot **2**,
  hand-to-hand **2**. No diagonal moves; crew block the way, the fallen do not.
- **Doors** start closed and block movement and sight. A door is worked from
  either of its two cells. Opening one rouses the enemies in both rooms.
- **Shooting:** range 6 cells (counted along the grid), straight line of sight
  between cell centers (crew do not block it). d10 needed: 5 + half the extra
  cells - skill, from 2 to 10. Damage 2.
- **Hand to hand:** neighbors with nothing between them. d10 needed: 4 +
  defender's skill - attacker's skill. Damage 3.
- **Defenders** do nothing until alerted (they see a boarder, share a room with
  one, are attacked, or hear their door open). Alerted ones strike if adjacent,
  else shoot, else come toward the nearest boarder, opening doors.
- **End:** won by ending your turn with a boarder on the bridge and no defender
  on it, or by dropping every defender; lost if the party falls or **14 turns**
  pass.
- **Alarm and falling back (2026-11-27):** a console on the bridge calls the
  whole ship. A defender at 2 health or less **falls back**: it stops closing
  in, runs for the console, and shuts doors behind it. Standing on or beside the
  console, it spends **1** action point to sound the alarm, which wakes every
  defender; those it wakes act from their next turn. It works once. After the
  alarm, runners head for the bridge. A cornered runner fights where it stands.
  The captain never leaves the bridge but sounds the alarm if hurt and beside
  it. The screen marks runners **FLEE** and the console **!**.
- **Not in this version:** cover, overwatch, fog of war (the whole ship is
  visible), stuns or prisoners, crew stats and traits (4.1, 4.2), healing.
- **Code:** `core/crew/` is separate from the hex engine: `Skirmish` is the
  general crew-on-grid fight, `BoardingAction` the mission. All dice come from
  one `GameRng` and everything is recorded as events.
- **Bot test (2026-11-26):** with the computer playing both sides the boarders
  win about **55%** of 500 seeds (four defenders: 78%). The bot opens doors and
  charges, so a person should do better.
- **Screen** (`BoardingContext`, `InteriorView`; in the Missions menu): a
  vector deck plan with the objective room outlined green, amber doors,
  boarders as circles and defenders as diamonds. Click a boarder (or Tab),
  then a green cell to move (the number is the cost), a circled door to work
  it, or a ringed enemy to attack (hand to hand if adjacent, else a shot; the
  hit chance is shown). Enter ends the turn. Touch has Next crew, End turn and
  Back buttons; no zoom or pan yet. Battle logs are `boarding_*.jsonl`, can be
  replayed (`BoardingAction.replay`), and `tools/battle_log.py` prints them.
- **Build order:** (1) design and rules engine with tests (done); (2) the
  screen (done); (3) play it and tune.
- **First playtest (2026-11-26), log `boarding_20261126_090427_*`:** the
  author won on turn 6 of 14 by holding the bridge, so the objective mattered.
  Two of the five raiders (quarters and weapons) never woke, though they were
  one door from the fight: a raider reacts only to what it sees, to being
  attacked, or to its own room's door opening. The author noted that **raiders
  neither summon help nor flee**.
- **Second playtest (2026-11-27), log `boarding_20261127_081345_*`:** the
  author won on turn 6 and lost Okafor, shot twice by the captain after going
  onto the bridge first. The first runner shut a door behind it but was killed
  before it reached the console, so the alarm never sounded.
- **Open: the alarm helps the boarders.** In 1000 bot battles they win 52.5%
  with no falling back, 51.9% when runners have no alarm to sound, and
  **67.3%** with both. A likely cause (not confirmed) is that woken raiders
  arrive one at a time into the party's fire. Trials: runners shoot before
  running, 57%; that plus raiders who only step into view with a shot left, 55%
  (against 49-52% without the alarm). Neither is built.
- **Ideas, not built:** a shout that rouses neighboring rooms, reinforcements
  after the alarm, a nerve check with surrender (4.1 Nerve, 4.3).

### 3.10 Smuggling Run Mission

Cross a belt of rocks without being scanned by the patrols (see section 7 and
3.5). **[Decided]** (2026-11-28): the scan is a **forward cone**, a completed
scan starts a **chase** you can survive, and there are no other tools (no
running dark) in this version. The details are **[Proposed]**.

- **Setup:** the 17 x 11 map, a Starling on the west edge, three patrols
  (Corsairs) on fixed loops, and 18 rocks that **do not drift**, so cover stays
  where you plan around it. The loaded hold handles worse: top speed **3**,
  start speed 2, turn budget **1**. Data is `data/missions/smuggling.json`.
- **Routes:** the seed picks one of three route layouts, where each patrol is
  on its loop and where the rocks lie (never on a route). No patrol sees the
  start on the first turn.
- **Patrols:** while quiet each moves 2 hexes along its loop after your turn,
  and stops short of a ship in the way. They take no other action.
- **Watching:** a patrol sees hexes up to **5** away, within **60 degrees**
  either side of its nose, unless a rock is in the line.
- **Scan:** checked after the patrols move. Ending **two rounds running** in
  view completes it; one round out of view starts the count over.
- **Chase:** after a completed scan you get one move, then the patrols fly and
  fire like ordinary computer ships. **Firing** at a patrol turns them at once.
- **End:** won by ending a turn on the east edge column, seen or not (the log
  says which); lost if your ship is destroyed.
- **Screen:** while you plan, the hexes the patrols will watch after your move
  are outlined red, faint ships show where they will be, and dots mark where
  your move can end unseen (amber if that takes a stunt). The HUD says whether
  the planned move ends in view. Gun range is hidden while sneaking.
- **Search test (2026-11-28):** a search of every move without stunts finds a
  way across with no sighting at all in 90 of 90 seeds (median 6 turns).
  Flying straight east without looking is scanned in about 55% of 200. With
  the Starling's usual top speed of 4 it was crossable in 5 turns and flying
  blind was scanned only 35%.
- **Not in this version:** running dark, cargo choices, clues, patrols that
  investigate, and a difference in payoff for a clean run.

## 4. Crew System **[Decided: named crew with personalities and stats]**

### 4.1 Stats (proposed set of 4-5)

- **Piloting:** engines, evasion, movement.
- **Gunnery:** weapon accuracy or rate of fire.
- **Engineering:** repairs, power, shields.
- **Combat:** boarding and surface fights.
- **Nerve:** morale under fire, panic resistance.

Each stat gives a bonus when the crew member mans the matching station, making "who goes where" the core decision.

### 4.2 Personality as rules

Give each crew member 1-2 traits that change behavior or bonuses, not just flavor text. Examples:

- **Hothead:** bonus damage in boarding fights, but may refuse a retreat order.
- **Coward:** may flee a breach, but excels in a quiet engine room.
- **Loyal to [crewmate]:** bonus when adjacent, big morale hit if that person dies.
- **Rivals:** perform worse when in the same room.
- **Superstitious, optimist, loner**, etc.

Traits that sometimes **override player orders** produce the best emergent stories.

### 4.3 Crew decision layer

- A light morale/fear/relationship check decides "will they follow the order?"
- Enemy crews use the same system, so a battered enemy ship's crew can panic mid-fight.

### 4.4 Progression and stakes

- **Experience:** crew improve by doing (a gunner who fires a lot improves at gunnery).
- **Injuries and scars:** lasting stat penalties or quirks from near-death experiences.
- **Permadeath:** optional mode, where attachment is strongest.
- **Aging / turnover:** veterans retire, settle down, or die, so the roster keeps turning over (see Section 8).

### 4.5 Managing bookkeeping

- Generate crew procedurally from name pools, stat templates, and trait pairs; hand-write a small number of special named characters.
- Cap the roster at about 4-6 crew per ship.
- Surface only the essentials on screen: portrait, name, one-line trait, stat icons. Put full detail in a tap-to-open card.

### 4.6 Relationships (open scope)

Friendships, rivalries, and romances between crew produce the most emergent drama but are a larger system. See Open Questions.

## 5. Careers and Factions

**[Decided]** The player can choose piracy *or* more official careers. **[Proposed]** Careers emerge from reputation with factions rather than from a starting class choice:

- **Pirate:** high payouts and prizes, but no safe ports, bounty hunters, and crew shares to manage.
- **Privateer:** legal piracy against one faction's enemies. Steady income and port access, but can be disowned when politics shift.
- **Navy:** supplies, repairs, and promotions, but orders cannot be refused and crew may object.
- **Smuggler / trader:** stealth and evasion over firepower; scanner gameplay.

Career transitions are story beats: take a letter of marque and become a privateer; betray a patron and become a pirate; accept a pardon and return to the navy. The crew can debate allegiance switches, and their backgrounds (ex-navy vs lifelong pirate) cause disagreement about orders.

Factions **[Proposed]**: a navy, rival pirate crews, and merchant guilds with letters of marque.

**Mirrored missions** keep scope affordable: ambush a convoy as a pirate, escort the same convoy as navy. Reuse the maps, ship types, and AI with roles swapped; careers mostly change framing, pay, and consequences.

**[Proposed] Scope control:** start with two careers (pirate plus one official path), prove the mirrored-mission structure, then add more.

## 6. Piracy Theme and Mechanics (golden-age-of-pirates feel)

- **Prizes:** a captured ship joins the fleet or is sold; its crew can be recruited or ransomed. Gives boarding a real payoff.
- **Disabling over destroying:** weapons and tactics for crippling a ship so it can be boarded.
- **Shares and morale:** crew expect a cut of each haul. Underpaying causes trouble, up to mutiny via the personality system.
- **Reputation / infamy:** some targets surrender without a fight; bounty hunters start pursuing you.
- **Chase and escape:** fleeing into a belt to shake pursuers gives combat a second goal besides killing.

## 7. Asteroid Belt Missions

Asteroid belts are both combat terrain and a mission setting **[Decided: some missions fit belts]**:

- **Ambush:** hide in the rocks and wait for a convoy to enter overwatch arcs.
- **Salvage / mining:** grab cargo from wrecks while a patrol closes in.
- **Hideout raids:** find or defend a hidden asteroid base (could use the crew-on-grid engine).
- **Smuggling runs:** thread a patrolled belt without being scanned; rewards stealth.
- **Prize taking:** disable a ship and board it.

## 8. Campaign Structure and Pirates! Influences

The designer played *Pirates!* (Apple II). Ideas to carry over:

- **Clock as pressure:** a campaign clock where aging forces turnover. Open whether it applies to the captain, the crew, or both.
- **Retirement as the ending:** score or outcome based on wealth, holdings, and rank; "how did your life turn out?" rather than "defeat the final boss."
- **Short, readable encounters:** a couple of minutes each; the target for mobile.
- **Flexible allegiances:** switch sides when it pays; reputation follows you.
- **Multiple tactical modes in one sandbox:** ship combat, personal fights, and land raids wrapped in one campaign.

**[Open, to think about]** Open world versus linear missions. *Pirates!* was an open world before the term existed: the player chose where to sail, which ships to attack and which ports to visit. *Wing Commander* and *X-Wing* / *TIE Fighter* are much more linear, with the story pulling the player from mission to mission. The campaign layer has to decide where between these it sits (for example, a linear story spine with open, generated jobs between story missions, or a pure sandbox). Not decided; the author wants time to think.

What this game adds over Pirates!: crew with names and minds of their own, rather than the captain being the only real character.

## 9. Risks

- **Mobile UI:** four modes is a lot to teach and fit on a small screen; interiors and surface missions are the fiddliest.
- **Content volume:** surface maps, ship layouts, events, and missions all need variety. Lean on procedural generation.
- **Balance:** injuries on the ground affect ship combat. Great design, hard to tune.
- **Variance:** stacked dice rolls across two layers. Prefer deterministic room damage with sparse high-stakes rolls.
- **Scope:** careers, factions, and crew relationships each multiply content and systems.

## 10. Suggested Build Order

1. **Core loop prototype:** hex ship combat plus a simple interior.
   - 2 ships, 1 hex each, with facing.
   - ~6 rooms per ship: bridge, weapons, shields, engines, plus two others.
   - 3 crew per side, 2-3 action points each.
   - One weapon type with a firing arc and range, hitting a random room.
   - Goal: confirm the core loop is fun before adding anything else.
2. **Campaign layer:** star map, recruitment, persistent crew, between-mission healing and progression.
3. **Boarding actions**, reusing the interior grid.
4. **Planet surface missions**, once the crew-on-grid engine is solid.
5. **Careers, factions, prizes, and the campaign clock**, starting with two careers.

## 11. Open Questions

- Individual named crew with skills (XCOM-style) is decided; how deep should **crew relationships** (friendships, rivalries, romances) go versus individual quirks only?
- One ship per player, or a small fleet?
- Ship scale on the hex map: 1 hex per ship, or multi-hex ships with facing?
- Turn structure for ship combat: alternating turns, or simultaneous planning then resolution (Frozen Synapse-style)? Simultaneous suits async mobile play but is harder to balance and to AI.
- Ship customization: modular systems (power, shields, weapon arcs, crew) vs simple class roles.
- Multiplayer: single-player vs AI only, or async PvP at some point? This affects architecture early.
- Square or hex rooms for interiors?
- Career flexibility: largely a one-time decision, or shifting through the campaign? (Leaning toward shifting, Pirates!-style.)
- Hard campaign clock with retirement ending, or an open-ended sandbox?
- Should the clock apply to the captain only, or to all crew?
- Engine and tech stack: not yet chosen.

## 12. Notes for Claude Code

- This is a design document, not a spec. When implementing, start with the Section 10 step 1 prototype and keep the rules data-driven (stats, traits, ship layouts, weapons in data files) so they can be tuned without code changes.
- Keep the hex combat engine and the crew-on-grid engine as separate modules with a clean interface between them (ship state in, room damage out, crew assignments in).
- Design the crew-on-grid engine to be reusable for interiors, boarding, and surface missions from the start.
- Use a seeded random number generator so battles are reproducible for testing.
- Prefer an architecture that keeps UI separate from game logic, to keep a mobile port possible.
