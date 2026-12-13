# Task for agy: MEME UNDER THE INK event (World 1)

Project: D:\roblox\CLEANTHEBOARD (Roblox game "CLEAN THE BOARD", Luau, typed, tabs).
Create ONE new file `src/ServerScriptService/MemeInkServer.server.luau`, plus the tiny scheduler edits at the end.
Never open Roblox Studio and never run shell commands. Use only your file read / search / write tools.

## Copy the structure of (read fully first)
`src/ServerScriptService/GoldInkServer.server.luau` and `src/ServerScriptService/InkBombServer.server.luau`:
disc(), sparkles(), pickSpot() (bottom band, 6-11 studs above the board bottom, near a player), popText() (anchor look*3.5 out,
AlwaysOnTop = true), segDist(), BoardServer.Rubbed, scheduler loop, Spawn BindableFunction, Studio-only TextChatCommand,
PlayerRemoving. Every Part Anchored, CanCollide/CanQuery/CanTouch false, CastShadow false.
A BillboardGui must sit on its own invisible anchored part (a BillboardGui on a thin rotated disc did not draw).

## The pictures (already uploaded, use exactly these)
```lua
local MEMES = {
	{ id = "rbxassetid://140614742908128", w = 282, h = 498, caption = "me after cleaning 1% of the board" },
	{ id = "rbxassetid://114450253935246", w = 250, h = 242, caption = "when the bucket is full again" },
	{ id = "rbxassetid://124450607031769", w = 300, h = 300, caption = "me buying Brush Size at 3am" },
	{ id = "rbxassetid://101888716849510", w = 250, h = 174, caption = "the Scribbler watching you clean" },
	{ id = "rbxassetid://87777306203115", w = 288, h = 512, caption = "HUH? who drew this??" },
	{ id = "rbxassetid://75611742369777", w = 250, h = 238, caption = "Doodle Rex is coming at 10%" },
	{ id = "rbxassetid://127127849533243", w = 300, h = 169, caption = "teacher walking in" },
}
```
Pick a random one each time, never the same as last time.

## What it does
- About every 170-230 s (first one 210 s after a player first stands at the board) a MYSTERY INK splat appears on the zone 1 board
  (pickSpot rules). Never while BossActive, while this event is out, or while `workspace:FindFirstChild("GoldInk")`,
  `"InkBomb"` or `"RunawayInk"` exists. Retry 10 s later if it cannot spawn. Lifetime 40 s if nobody rubs it.
- Model `workspace.MemeInk`:
  1. The picture: a thin Part (Size = Vector3.new(W, H, 0.1), H = 6 studs, W = H * w / h), Transparency 1, placed flat on the board
     face: `CFrame.lookAt(at, at + look)` so its Front face points out of the board; a SurfaceGui (Face = Front, LightInfluence 0,
     PixelsPerStud 50, SizingMode PixelsPerStud) with an ImageLabel filling it (BackgroundTransparency 1, ScaleType Fit, Image = id),
     plus a 0.15-stud white frame look: a UIStroke on the ImageLabel is fine. ImageTransparency starts at 1.
  2. The ink cover in front of it (offset look * 0.06): a dark purple-black "ink" made of overlapping discs that covers the whole
     picture: one big disc (diameter max(W, H) + 1) colour (35, 25, 55) SmoothPlastic, plus 8 blob discs around its edge
     (colours (35, 25, 55) and (60, 40, 95)), and a faint purple neon glow disc behind everything (diameter max(W,H)+4, transparency 0.85).
  3. A tag on its own anchor (look*3.5 out, above the cover): "RUB THE MYSTERY INK!" colour (200, 160, 255), AlwaysOnTop, Size fromScale(12, 1.8).
- Rubbing: a stroke counts when segDist(wa, wb, centre) <= max(W, H)/2 + 1. HITS = 5. Each rub fades the cover parts a step
  (Transparency = total / HITS) and fades the picture in (ImageTransparency = 1 - total / HITS). Small purple sparkles on each rub.
- Revealed (5 rubs): cover parts fully transparent, picture fully shown, a caption BillboardGui on its own anchor under the
  picture (look*3.5 out) showing the meme's caption in white FredokaOne with a black stroke, AlwaysOnTop, Size fromScale(14, 1.6).
  popText "MEME FOUND!" in (200, 160, 255). Every player who rubbed it gets cash
  `math.max(200, math.floor(Data.stat(p, "Capacity") * 0.5 * (C.Zones[1].value or 1) * Data.sellMultiplier(p)))`
  with Data.addCents and `Data.notify(p, "MEME FOUND! +" .. C.money(amount), "cash")`, and `Data.quest(p, "meme", 1)`.
  Keep the picture on the board 8 s after the reveal, then fade the picture and caption out over 1 s and destroy the model.
- Spawn notification: `Data.notifyAll("MYSTERY INK appeared on the board! Rub it to see what's under it!", "quest")`.
- Studio test hooks: BindableFunction "Spawn" (returns ok, message), Studio-only TextChatCommand "/meme".
- Header: what it is and "-- MEME UNDER THE INK (agy, 2026-12-09; reviewed by Claude). Pictures: user's animal memes, uploaded by Claude."

## One event at a time
In GoldInkServer, InkBombServer and RunawayInkServer, add `and not workspace:FindFirstChild("MemeInk")` to the scheduler
`elseif now >= nextAt and ...` condition (RunawayInk's is a multi-line `elseif ... then`), and in the spawn functions of InkBombServer
and RunawayInkServer add a guard like the existing ones (return false, "Mystery ink is out"). Change nothing else in those files.

## Report
Print the file paths and a 6-line summary. Do not print whole files.
