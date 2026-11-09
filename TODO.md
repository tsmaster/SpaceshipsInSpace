# TODO

Loose tasks and experiments, not tied to a design decision. Design questions go
in `design.md`; references go in `docs/references.md`.

## Experiments

- [ ] **Try an Android build.** This might be a game worth playing on a phone.
  Things to find out and try:
  - Godot's Android export setup (export templates, SDK, a debug keystore) and
    whether the duel runs at a decent frame rate on a real phone.
  - **Pinch-to-zoom and panning on the hex map**, so hexes can be zoomed to a
    size that is easy to tap. Today `HexLayout.fit()` sizes the whole map to the
    window, which makes hexes small on a phone screen. Likely a zoom and pan
    state on the view (a camera offset and scale), with clicks still converted
    through the layout.
  - **Touch input for the duel:** tap a hex to add a step, tap the ship to fire,
    and on-screen buttons for speed up/down, undo, confirm and hold fire (the
    duel is keyboard-driven today: Up/Down, Backspace, Enter, R).
  - Large enough tap targets and readable text at phone sizes; portrait and
    landscape; the HUD and battle log layout on a small screen.
  - Touch-friendly menus (check `bdg_retro_menu` with touch).
