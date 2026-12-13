# Task for agy: INK BOMB event (World 1)

Project: D:\roblox\CLEANTHEBOARD (Roblox game "CLEAN THE BOARD", Luau, typed, tabs).
Create ONE new file: `src/ServerScriptService/InkBombServer.server.luau`. Edit nothing else.
Never open Roblox Studio and never run shell commands. Use only your file read / search / write tools.

## Copy this file's structure
`src/ServerScriptService/GoldInkServer.server.luau` is the model: read it fully first and copy its structure
(Splat type, disc(), sparkles(), pickSpot(), popText(), remove(), segDist(), Rubbed handler, scheduler loop,
Spawn BindableFunction, Studio-only TextChatCommand, PlayerRemoving). Keep the same style and safety rules:
- the "RUB THE INK BOMB!" BillboardGui goes on its own invisible anchored "TagAnchor" part 3.5 studs out from
  the board (look * 3.5), AlwaysOnTop = true, LightInfluence 0, MaxDistance 120, Size fromScale(11, 1.8)
  (a BillboardGui on the thin rotated disc did not draw);
- popText anchor also look * 3.5 out from the board, AlwaysOnTop = true;
- skip TagAnchor in every transparency / size tween loop.

## What it does
- About every 150-210 s (first one 90 s after a player first stands at the board) an INK BOMB appears on the zone 1 board,
  6-11 studs above the board bottom, near a player standing in front of the board (same pickSpot rules as GoldInk).
- Never while `RS:GetAttribute("BossActive")`, never while a bomb is already out, never while `workspace:FindFirstChild("GoldInk")`
  exists (one event at a time). If spawning fails, retry 10 s later.
- Lifetime 40 s, then it fades (remove(s, false)).
- Look (all from Parts, no assets): a dark red ink splat (core disc RADIUS 2.6 studs, colour (170, 20, 30), SmoothPlastic)
  with 6 darker red blobs around the edge (95, 10, 20 and 170, 20, 30 alternating), a black round "bomb" disc in the middle
  (diameter RADIUS*1.1, colour (25, 25, 30)), a white shine dot, a pulsing red neon glow disc behind it (RADIUS*3.4,
  transparency 0.8 <-> 0.55), an orange "fuse" spark: ParticleEmitter with sparkles texture, colour (255, 150, 40), Rate 25,
  on a small invisible part at the top edge of the black disc, and a red PointLight (Range 14, Brightness 2).
  Tag text "RUB THE INK BOMB!" in colour (255, 80, 70) with a dark stroke.
- HITS = 6 eraser strokes through it (same Rubbed + segDist rule as GoldInk, RADIUS + 1.2 slack) make it explode.
  Each rub shrinks it a little like GoldInk does.
- On explode (all visual, never a real Explosion instance, nothing may hurt players):
  1. Erase a big circle of ink: get `local api = script.Parent:WaitForChild("BoardServer"):WaitForChild("DroneApi") :: BindableFunction`.
     Convert the centre to board pixels with `C.toPixel(C.Zones[ZONE_ID], board, s.center)` (returns Vector2).
     Radius BLAST_STUDS = 20 studs -> pixels = BLAST_STUDS * (zone.width / board.Size.X).
     Call `api:Invoke("stamp", ZONE_ID, { px, py, px, py, radiusPx, 1e9, C.InkLayers }, topPlayer)` which returns `layers, cents`
     (nil when the board is resetting: treat as 0). topPlayer = the player with the most hits.
  2. Pay the cash: split `cents` between the players who rubbed it by their share of hits;
     each gets `math.floor(share * cents * Data.sellMultiplier(p))` with `Data.addCents(p, amount)` and
     `Data.notify(p, "INK BOMB! +" .. C.money(amount), "cash")`. Also call `Data.quest(p, "inkbomb", 1)` (no quest uses it yet).
  3. Effects: a neon red-orange sphere Part (CanCollide/CanQuery/CanTouch false, Anchored) at the centre growing from 2 to
     BLAST_STUDS*2 studs while fading to transparent over 0.5 s, then destroyed; a burst of ~80 sparkles + ~40 dark red
     ink drops (ParticleEmitter Emit, Acceleration (0,-30,0)); popText "BOOM!" in (255, 90, 60).
- Spawn notification: `Data.notifyAll("An INK BOMB appeared on the board! Rub it to blow up the ink!", "warn")`.
- Studio test hooks: BindableFunction child named "Spawn" (returns ok, message) and Studio-only TextChatCommand "/inkbomb".

## Header comment
First lines: what it is, "-- INK BOMB (agy, 2026-12-09; reviewed by Claude)", that it uses BoardServer.Rubbed and BoardServer.DroneApi "stamp".

## Report
Print the full file path and a 5-line summary. Do not print the whole file.
