# Grapple Vine and Glasswing Cloak

**Status 2026-12-04 (batch 4):** these two crafted mobility pieces have been in the game since the wearables pass. This document is the design of record for the batch 4 comfort rule: the camera follow stays slow at high speeds, with no zoom or shake, and the cloak's glide stays capped. Original names; no Terraria vocabulary. Colours cap 246. Old saves already load the items through the existing gear slots (empty if unknown).

## Grapple Vine

A bench-crafted trinket (`grapple_vine`: 10 wood, 2 ember ore, 8 Gulth; requires the Updraft Charm recipe). While worn, tap a solid tile within 8 tiles (X, or the aimed cell) to be pulled to it in a straight line at **220 px/s** (`Player.GRAPPLE_SPEED`). Jump or dodge cancels the pull. The line is a still hook, not a swinging pendulum.

## Glasswing Cloak

An anvil-crafted body piece (`glasswing_cloak`: 4 rime shard, 6 wood, 20 Gulth). While worn, hold Jump as you fall to **glide**. Fall speed is capped at one third of the usual max (`Player.GLIDE_FALL = MAX_FALL / 3`). There is no flare, pulse, or screen effect. Releasing Jump returns to a normal fall.

## Camera comfort (batch 4)

The camera already uses a slow exponential follow (`Settings.camera_follow_speed` 2.4), a long look-ahead blend, a vertical dead zone while airborne, `zoom = (1, 1)` always, and shake only if the player raises the slider (default 0).

Batch 4 adds a hard ceiling: the follow may not travel faster than a run (**150 px/s**, `CameraRig.MAX_FOLLOW_SPEED`). A Vine pull (220 px/s) or a dodge (270 px/s) therefore lags behind smoothly instead of yanking the frame to catch up. The ceiling is speed-independent — a faster hero never makes a faster camera.
