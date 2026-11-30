# Beta checklist (Grok Bot, 2026-11-30)

SLICE_GAPS.md has no beta list of its own, and its §1–§7 gaps are live now (wall breaching, pack-up, clock, trader
HP / bolt / downed, Relentless weather, bench, Peddler shop, Downbeat grant). This list covers what a tester needs from
a playable beta that doesn't need new art or a design call. Status: done / open (owner).

## Saves
- [x] Atomic writes (.tmp, then rename); the .tmp is checked to parse back and to be the full length before it replaces anything.
- [x] The previous good save is kept as `<file>.bak`. A corrupt or truncated save loads from it, and character select says "Recovered N save(s) from backup".
- [x] A save whose main file is gone still lists from its .bak; garbage files in the save folders are skipped.
- [x] Autosave every 120 s of play, only at a calm moment (no raid, sealed nave, live spell ice, or downed player; retried after 5 s).
- [x] Saves when the window closes (desktop), when the app is backgrounded (Android), and when the browser tab is hidden (web).
- [x] Web: the guarded publish smoke hides the tab, reloads the page and checks that the character and world are still there.

## Comfort (unchanged rules)
- [x] Slow camera, no shake or zoom, no flashing. The autosave note is a steady corner "Saved", with no floating text or blink.

## Touch
- [x] The HUD always shows the selected pack item, including back walls picked with BLK.
- [ ] World Creation sliders are 12 px tall (below the 40 px touch-target rule). They need a layout pass: two columns or steppers (open, Grok Bot; needs no art).

## QA / tooling
- [x] `tools/check.sh` boots both the game and the title screen and fails on any engine error or leak at quit.
- [x] Title-screen shot runs (`--shot=title|select|worlds`) stay silent, so they no longer report "2 resources still in use".
- [x] The title shows the project version (`application/config/version`) for bug reports.
- [ ] Version label: still `0.1.0-proto` (open: Chaz / user, whether to call it a beta).

## Waiting on Chaz (not touched)
- Cave background: natural cobble backdrop vs Squid's stone_32 bricks.
- Frozen pools 2 rows deep (the mock) vs 3.
- Light pool brightness (softer than Squid's mock under the 2.0 cap).
