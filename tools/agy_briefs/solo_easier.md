# Task for agy: make SOLO play easier (World 1 bosses + clearing the board)

Project: D:\roblox\CLEANTHEBOARD (Roblox game "CLEAN THE BOARD", Luau).
You edit ONLY these repo files. Never open or touch Roblox Studio, never run anything that talks to Roblox:
- src/ReplicatedStorage/Shared/Config.luau
- src/ServerScriptService/BossServer.server.luau
- tools/pace_sim.py

Keep the file style: tabs, typed Luau, short comments. Every comment you add ends with "(2026-12-09, agy)".
Do not rename anything. Do not reformat unrelated code.

## 1. Bosses: less HP when few players
In BossServer.server.luau, `local BASE_HP, HP_PER_EXTRA = 1000, 400` (line ~38) and the maxHp line in spawnBoss (~2117):
`local maxHp = math.floor((BASE_HP + HP_PER_EXTRA * math.max(0, math.min(#list, 4) - 1)) * (def.hpMult or 1) + 0.5)`
Change it so a SOLO fight has 60% of the current HP and a DUO fight 85%. 3+ players stay as they are.
- Add near BASE_HP: `local FEW_PLAYER_HP = { 0.6, 0.85 } -- HP x for 1 / 2 players`.
- Multiply maxHp by `FEW_PLAYER_HP[#list] or 1`. `#list` is already the player list used there; if it can be 0, treat it as 1.
Nothing else in the boss changes.

## 2. Board: bigger eraser when few players
In Config.luau there is
```
function C.brushRadius(brushSize: number, toolId: string?, classMul: number?, zone: Zone?): number
	local t = C.toolStats(toolId)
	local curse = if zone and (zone.curse or zone.style == "cursed") then t.curse or 1 else 1
	return math.clamp(brushSize * t.power * (classMul or 1) * curse * C.EraseScale, 1, C.MaxBrushPx)
end
```
Add a small-server bonus that both client and server see:
- `C.FewPlayerBrush = { 1.5, 1.25 } -- brush x when 1 / 2 players are in the server`
- `function C.fewPlayerMul(): number` returns `C.FewPlayerBrush[#game:GetService("Players"):GetPlayers()] or 1` (0 players -> 1.5).
- Multiply inside C.brushRadius by `C.fewPlayerMul()` (before the clamp).
Search the whole src/ folder for every other place the erase radius is computed without C.brushRadius (grep "EraseScale"). List those places in your report but do NOT change them.

## 3. pace_sim
tools/pace_sim.py simulates a FREE SOLO player. Multiply its brush radius by 1.5 the same way (solo). Run it:
`py tools/pace_sim.py` and report the old and new total time and the time to 10% / 25% / 100% of the World 1 board, if it prints them.

## Report
At the end print: each file changed, the exact new lines, the grep list from step 2, and the pace_sim numbers before/after.
