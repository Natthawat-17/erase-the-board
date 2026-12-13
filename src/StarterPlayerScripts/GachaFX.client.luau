-- PET GACHA machine FX (Claude, 2026-12-02): marquee bulbs chase in warm/pink/cyan, the display eggs (DisplayPets.Egg_*)
-- hop and spin. Knob turning is in LobbyPetGachaClient's hatch sequence. Re-reads children (they replicate late).
local RunService = game:GetService("RunService")
local sc = workspace:WaitForChild("Lobby"):WaitForChild("Room"):WaitForChild("VoxelShowcases"):WaitForChild("PetGachaShowcase")
local fx = sc:WaitForChild("GachaFX")
local bulbsF = fx:WaitForChild("Bulbs")
local dp = sc:WaitForChild("DisplayPets")

local bulbs: { BasePart } = {}
local function readBulbs()
	table.clear(bulbs)
	for _, b in bulbsF:GetChildren() do if b:IsA("BasePart") then table.insert(bulbs, b) end end
	table.sort(bulbs, function(a, b) return (tonumber(a.Name:match("%d+")) or 0) < (tonumber(b.Name:match("%d+")) or 0) end)
end
readBulbs(); bulbsF.ChildAdded:Connect(readBulbs)

local eggs: { { m: Model, base: CFrame, ph: number } } = {}
local function readEggs()
	table.clear(eggs)
	local i = 0
	for _, m in dp:GetChildren() do
		if m:IsA("Model") and m.Name:sub(1, 4) == "Egg_" then
			i += 1
			table.insert(eggs, { m = m, base = m:GetPivot(), ph = i * 0.9 })
		end
	end
end
readEggs(); dp.ChildAdded:Connect(function() task.wait(); readEggs() end)

local ON = { Color3.fromHex("fff3a0"), Color3.fromHex("ff9cd0"), Color3.fromHex("9fe8ff") }
local OFF = Color3.fromHex("8a6a3a")
local t = 0
RunService.RenderStepped:Connect(function(dt)
	t += math.min(dt, 0.05)
	local step = math.floor(t * 6)
	for i, b in bulbs do
		if b.Parent then
			local lit = (i + step) % 3 ~= 0
			b.Color = if lit then ON[(math.floor(t * 0.5) + i) % 3 + 1] else OFF
			b.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
	end
	for _, e in eggs do
		if e.m.Parent then
			local c = (t * 1.1 + e.ph) % 2.2                   -- hop every 2.2 s
			local hop = if c < 0.5 then math.sin(c / 0.5 * math.pi) * 0.7 else 0
			local squash = if c >= 0.5 and c < 0.65 then math.sin((c - 0.5) / 0.15 * math.pi) * 0.12 else 0
			e.m:PivotTo(e.base * CFrame.new(0, hop - squash, 0) * CFrame.Angles(0, t * 1.4 + e.ph, 0))
		end
	end
end)
