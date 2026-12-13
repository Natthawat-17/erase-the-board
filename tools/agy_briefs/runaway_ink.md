# Task for agy: RUNAWAY INK event (World 1)

Project: D:\roblox\CLEANTHEBOARD (Roblox game "CLEAN THE BOARD", Luau, typed, tabs).
Create ONE new file: `src/ServerScriptService/RunawayInkServer.server.luau`, and make the 2 tiny edits listed at the end.
Never open Roblox Studio and never run shell commands. Use only your file read / search / write tools.

## Copy the structure of these two files (read both fully first)
- `src/ServerScriptService/GoldInkServer.server.luau`
- `src/ServerScriptService/InkBombServer.server.luau`
Same helpers and rules: disc(), sparkles(), popText() (anchor look*3.5 out, AlwaysOnTop = true), segDist(), BoardServer.Rubbed,
scheduler loop, Spawn BindableFunction, Studio-only TextChatCommand, PlayerRemoving, all Parts Anchored with
CanCollide/CanQuery/CanTouch false and CastShadow false. A BillboardGui must sit on its own invisible anchored part
(a BillboardGui on a thin rotated disc did not draw).

## What it does
- About every 160-220 s (first one 150 s after a player first stands at the board) a group of 3 RUNAWAY INK blobs appears on the
  zone 1 board near a player standing in front of it (pick the centre like pickSpot does).
- Never while `RS:GetAttribute("BossActive")`, while this event is already running, or while `workspace:FindFirstChild("GoldInk")`
  or `workspace:FindFirstChild("InkBomb")` exists. Retry 10 s later if it cannot spawn.
- The event lasts 35 s. Blobs not caught by then shrink away (fail quietly, small "They got away!" notify to nearby players is fine).
- Each blob = a small model in a folder `workspace.RunawayInk`:
  dark ink body disc (diameter 2.4 studs, colour (30, 30, 45), SmoothPlastic), 4 small "leg" discs (0.6) under it, 2 white eye discs
  (0.7) with black pupils (0.35), a faint purple neon glow disc behind (diameter 4, transparency 0.8), a few dark drip particles.
  All discs are flat cylinders on the board face, like GoldInk (face CFrame, cylinder X axis out of the board).
  Build each blob as parts welded to nothing: just move every part by the same offset each step (keep a list of {part, offsetCFrame from the blob centre}).
- Movement (server, in one RunService.Heartbeat loop for all blobs):
  - each blob wanders in the bottom band: Y between bottom+5 and bottom+13 studs, X within +-35 studs of the spawn centre and inside the board
    (bottom = board.Position.Y - board.Size.Y/2, same as pickSpot).
  - normal speed 5 studs/s toward a random target point in that area; pick a new target when it gets within 1 stud or every 2-3 s.
  - when a rub hits it: it gets stunned 0.25 s, then DASHES away from the rub point at 16 studs/s for 0.8 s (that is the "running away").
  - bob it slightly (sin wave 0.15 studs) so it looks alive; flip the pupils a bit toward the move direction.
  - only update CFrames every other Heartbeat is fine.
- Catching: a stroke (BoardServer.Rubbed, zone 1) counts as a hit on a blob when segDist(wa, wb, blobCentre) <= 1.2 + 1.2.
  3 hits catch a blob. On catch: small purple sparkle burst, popText "GOT IT!" in (190, 120, 255), the blob shrinks away, and each player
  who hit that blob gets cash `math.max(300, math.floor(Data.stat(p, "Capacity") * 0.6 * (C.Zones[1].value or 1) * Data.sellMultiplier(p)))`
  with `Data.addCents` and `Data.notify(p, "RUNAWAY INK! +" .. C.money(amount), "cash")`.
- Catching ALL 3 blobs: everyone who caught at least one gets +2 gems x `C.gemMultiplier(p)` (math.max(1, math.floor(...)))
  added to the "Gems" attribute, `Data.notify(p, "ALL RUNAWAY INK CAUGHT! +" .. gems .. " gems", "quest")`, and `Data.quest(p, "runaway", 1)`.
- Spawn notification: `Data.notifyAll("RUNAWAY INK is escaping on the board! Catch all 3!", "warn")`.
- One tag above the group, on its own invisible anchor part that follows the first living blob: "CATCH THE RUNAWAY INK!" in (190, 120, 255),
  AlwaysOnTop = true, LightInfluence 0, MaxDistance 120, Size fromScale(12, 1.8), anchor at blob + look*3.5 + (0, 3, 0).
- Studio test hooks: BindableFunction child "Spawn" (returns ok, message) and Studio-only TextChatCommand "/runaway".
- Header comment: what it is and "-- RUNAWAY INK (agy, 2026-12-09; reviewed by Claude)".

## Two tiny edits (one event at a time)
- In GoldInkServer.server.luau and InkBombServer.server.luau, in the scheduler condition (the `elseif now >= nextAt and ...` line),
  also require `not workspace:FindFirstChild("RunawayInk")`. In InkBombServer also add it to the checks at the top of spawnBomb
  (return false, "Runaway ink is out"). Change nothing else in those files.

## Report
Print the file paths and a 6-line summary. Do not print whole files.
