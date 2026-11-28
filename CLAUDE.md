# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

"Spaceships in Space" (working title): a turn-based sci-fi space-piracy game in
Godot 4.7 (GDScript). Crew-driven tactics (XCOM / FTL / Pirates! influences).
The design is in `design.md`; items marked **[Decided]** are settled, **[Proposed]**
are open to change. Treat it as a design document, not a spec. Current focus is
the Section 10 step 1 prototype: two ships, ~6 rooms each, 3 crew per side,
one weapon type, alternating turns.

Loose tasks and experiments (such as an Android build) are in `TODO.md`.

Reference games and media are recorded in `docs/references.md`; add new ones
there when the author mentions them.

PC first, mobile possible later, so keep UI touch-friendly and logic separate
from UI.

## Decisions made in conversation (not all in design.md)

- Language: GDScript (not C#).
- Ship combat turns: alternating (not simultaneous planning).
- **Ship exterior grid: hex, pointy-top, axial coordinates** (`addons/bdg_hex/hex.gd`),
  following Red Blob Games (<https://www.redblobgames.com/grids/hexagons/>).
  Facing is 0..5, counterclockwise on screen from East like a polar graph
  (E, NE, NW, W, SW, SE; facing * 60 degrees; `Hex.facing_angle()` gives the
  screen angle since y points down). This
  ordering differs from the Red Blob page's neighbor order, which is fine, but
  do not copy its direction-indexed snippets without checking.
- **Cinematic movement, not Newtonian.** The author's feel is Star Blazers and
  Star Wars, less so Star Trek. A ship moves and turns by its orders; do not
  model inertia, drift, thrust or velocity vectors (avoid the Asteroids arcade
  feel; its vector *look* is fine). Movement limits are for drama and balance
  (turn rate by ship size, speed by class), not physics. See `design.md` 3.1.
- **Combat rules first pass** (workbook answers, 2026-11-08; details in
  `design.md` 3.1): flat turn budget per class, throttle that changes a little
  per turn, crew skill plus hazard table for pushing limits, alternate whole
  sides, free fire at any target, no special power-bank weapon yet, duel first,
  asteroids then planets first. Tailing/overwatch/initiative to be explored.
- **Ship interior grid: square tiles** (`core/grid/ship_layout.gd`). Two
  different grid representations is intentional.

## Art direction

Vector-display look: thin bright lines on black, each with a wide faint glow
under it, simple geometric silhouettes, no filled shapes. Touchstones the author
named: Asteroids and Tempest (vector arcade), laser dome shows (Pacific Science
Center), and the BBC *Hitchhiker's Guide to the Galaxy* TV series' schematic
graphics. Colors so far: blue hex grid, green and red-orange ships, blue-green
planet, gray moon, green title. Keep new visuals (interiors, HUD, readouts)
in this style. `SandboxView._glow()` and `VectorShapes` are the starting points.

## Architecture rules

- Hex combat engine and crew-on-grid engine are separate modules with a clean
  interface (ship state in, room damage out, crew assignments in).
- The crew-on-grid engine must stay reusable for interiors, boarding and
  surface missions.
- Core logic is plain `RefCounted` classes with no scene-tree dependency, so it
  is testable headless. UI lives in scenes/`ui/` and only reads/drives core.
- Rules are data-driven (JSON in `data/`): stats, traits, ships, weapons.
- All randomness goes through `GameRng` (`core/rng.gd`), never global
  `randi()`/`randf()`, so battles are reproducible.
- Game layers are `Context`s (see below); dependencies are passed explicitly,
  with no autoloads.

## Layout

```
core/       pure logic (grid/: ship interiors;
            sandbox/: SandboxState; duel/: DuelState rules, battle logs;
            mission/: Mission base, MissionCatalog, RelayMission, EscortMission,
            SalvageMission, SmugglingMission;
            crew/: Skirmish, the crew-on-grid fight, and BoardingAction; rng.gd)
contexts/   Context subclasses: GameRoot, and one per screen/game layer
assets/     fonts etc.; each folder has a README with credits and licenses
data/       JSON game data (ships/, missions/ ...)
scenes/     main.tscn (just a Node running GameRoot)
test/       gdUnit4 suites
ui/         drawing: SandboxView (vector-style map), InteriorView (deck plan),
            VectorShapes (ship line art)
addons/     bdg_context, bdg_retro_menu, bdg_hex (Hex, HexMap, HexLayout), gdUnit4 (copied from ../MeatEngine)
```

## Addons

`addons/bdg_context`, `bdg_retro_menu`, `bdg_hex` and `gdUnit4` are **copies** from the
author's `../MeatEngine` repo (the same addons CWG2026 uses). Do not edit them
here; fix them upstream in MeatEngine, then run `./sync_addons.sh` (rsync
`--delete`, compares by checksum; `--check` is a dry run) and commit. Read
MeatEngine's `CLAUDE.md` and each addon's README for their APIs.

- `Context` (`Node`): virtual `build()`, `setup()` (may `await`), `tear_down()`;
  `replace_child(ctx, bind)` mounts a child. Each subclass declares its own typed
  `bind_dependencies(...)`; there is no service registry.
- **Gotcha:** `build()` runs *before* `bind_dependencies()`. Create any UI that
  uses a bound value in `setup()`, not `build()`.
- Screens extend `ScreenContext` (`contexts/screen_context.gd`), which owns a
  full-rect `screen` Control. "Any press" screens listen in `_input`, not
  `_unhandled_input`, because a full-screen Control swallows mouse clicks first.
- "Any press" screens ignore presses for `input_delay_seconds` (0.5 s) after they
  appear, so a held key cannot skip them; tests set it to 0 on the screen.
  Use `accepts_press(event)`.
- Flow so far: `GameRoot` mounts `TitleContext`, then `MainMenuContext`; menu
  entries without a feature yet open `ComingSoonContext`, and Credits opens
  `CreditsContext` (a `RetroTextPanel`; add new credits and licenses there).
- The sandbox (`SandboxContext`) shows a `SandboxState` (logic: map, ships,
  bodies) through a `SandboxView` (drawing only). `HexLayout.fit()` sizes the
  map to the window and converts hexes to pixels and back (use it for clicks).
  `HexMap` is a rectangular odd-r patch; offset (col, row) converts to axial.
- Don't name a Context subclass member `state`: `Context` already has one.
- The boarding mission (`BoardingContext`) shows a `Skirmish` through an
  `InteriorView`. Bump `Skirmish.RULES_VERSION` when a rules change would make
  old boarding logs replay differently.
- `RetroMenu`: pixel-style panel menus driven by a `RetroMenuItem` tree.

## Commands

The Godot binary is not on `PATH`:

```
export GODOT_BIN=../GodotEngine/4.7/Godot_v4.7.2-stable_linux.x86_64
$GODOT_BIN --headless --path . --import      # once on a fresh checkout (registers class_name globals)
bash addons/gdUnit4/runtest.sh -a res://test # all tests; exit 0 = pass, 100 = failures
bash addons/gdUnit4/runtest.sh -a res://test/test_hex.gd   # one suite
./run_sis.sh                                # run the game (extra args go to Godot, e.g. --editor)
$GODOT_BIN --editor --path .                 # open the editor
```

Without the `--import` step a fresh checkout fails with "Could not find type".
Test reports go to `reports/` (git-ignored). Lint/format with gdtoolkit
(`gdformat --line-length 80`, `gdlint`) on our own folders only, never on
`addons/`.

## Battle logs

`DuelState` records every move, dice roll and shot as structured events
(`events`, also the `event_logged` signal). `SandboxContext` writes them as
JSON Lines to `user://battle_logs/duel_<date>_<time>_seed<N>.jsonl` (on Linux
`~/.local/share/godot/app_userdata/Spaceships in Space/battle_logs/`; the path is
printed when a battle starts). Files are flushed per line, so a crash still
leaves the story, and unfinished battles end with a `battle_abandoned` event.
`BattleReplay.run(events)` rebuilds a battle from a log (same seed, same moves,
same dice); the tests check the replay matches. `tools/battle_log.py` prints a
readable timeline. Bump `DuelState.RULES_VERSION` when a rules change would make
old logs replay differently. New rules should log their rolls as events.

## Conventions

- Tests: gdUnit4 suites in `test/`, one `test_<module>.gd` per module. Add tests
  with every core logic change.
- Fonts: Lazenby (`TitleContext.TITLE_FONT`) is for big titles only; functional
  text (hints, menus, labels) uses the default font for now.
- Fonts: only bundle fonts whose license allows it (the title font is CC BY-SA,
  see `assets/fonts/README.md`). Westminster itself and Typodermic's Minicomputer
  are not redistributable in a game.
- `reference_materials/` holds the author's copyrighted rulebook PDFs. Git ignores
  everything in it except its README and `.gdignore`; never commit those files
  or copy their text into the repo. Put notes in our own words in
  `docs/references.md`.
- Keep `.uid` files in git (Godot 4.4+ convention).
- Commit only when asked.
