# TODO

Loose tasks and experiments, not tied to a design decision. Design questions go
in `design.md`; references go in `docs/references.md`.

## Interface

- [ ] **Mouseover help on the map.** Point at a hex and see what the icons and
  outlines there mean. The author finds there is a lot of information on screen
  that is hard to interpret (after the smuggling run, 2026-11-28).
  - Cover everything a hex can show: ships (and the faint ghost of where a patrol
    will be), wrecks and cargo pips, rocks, their heading arrows and ghosts,
    moons, planets, relays and scan rings, move outlines (safe or stunt),
    targets, gun range, exit column, red watched hexes and unseen dots, and
    trails. A hex with several should list them all.
  - Touch has no mouseover, so it needs its own gesture (a long press, perhaps).
  - The boarding deck plan could use the same help.

## Experiments

- [ ] **Try an Android build.** This might be a game worth playing on a phone.
  First pass works on the author's Pixel 7, the target phone (debug APK, arm64,
  landscape).
  Also checked on the author's Samsung Galaxy Tab S8+ (SM-X800, 2800x1752):
  works. **Test on the tablet now and then**, as its larger, squarer screen can
  show layout problems the phone hides.
  - Done:
    - Export preset (`export_presets.cfg`): installs with
      `adb install -r Build/Android/spaceships_in_space.apk`; build with
      `$GODOT_BIN --headless --path . --export-debug Android Build/Android/spaceships_in_space.apk`.
    - Bigger retro menus (`ui/touch_theme.gd`, set per screen; a local
      experiment, not yet in the `bdg_retro_menu` addon).
    - Duel touch controls: a button column (speed, turn in place, undo,
      go / hold fire / again, back), touch wording in the HUD.
    - Pinch-to-zoom and pan on the hex map (`ui/map_camera.gd`); a tap counts on
      release, a moving press is a drag.
    - Desktop preview of the touch layout: `./run_sis.sh -- --touch-ui`.
  - Still to try:
    - **Frame rate** on the phone (not measured; an fps readout now shows in debug builds, or with `-- --fps` on desktop), and battery or heat over a
      long duel.
    - Maybe double-tap to zoom. (Zoom reset is done: Home or a middle click on
      desktop, a Fit map button on touch while zoomed.)
    - Portrait layout (the game is locked to landscape).
    - Small-screen polish: HUD and battle log size, tap targets for the
      smallest map items, the pre-start title and credits screens on wide phones.
    - Decide whether the bigger-menu theme belongs upstream in MeatEngine.
    - A **release build**: a release keystore, a project icon (the export warns
      that none is set), and a name and version scheme.
