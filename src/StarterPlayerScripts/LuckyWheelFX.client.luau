-- LuckyWheelFX (made by Claude 2026-12-02): blinks the bulbs on the Lucky Wheel v2.
-- Rim bulbs (on the spinning disc) and sign bulbs (on the stand) take turns, like a carnival marquee.
local lw = workspace:WaitForChild("Lobby"):WaitForChild("LuckyWheel", 30)
if not lw then return end
local frame = lw:WaitForChild("WheelFrame", 15)
local disc = lw:WaitForChild("WheelDisc", 15)
local ON, OFF = Color3.fromHex("fff3a0"), Color3.fromHex("c9a94a")
local groups = { {}, {} }
local function scan()
	groups = { {}, {} }
	for gi, m in { disc, frame } do
		for _, p in m:GetChildren() do
			if p:IsA("MeshPart") and (p.Name == "P__fff9b3" or p.Name == "P__f6edaa" or p.Name == "P__ffffba") then
				local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa:Destroy() end
				table.insert(groups[gi], p)
			end
		end
	end
end
scan()
local t = 0
while true do
	t += 1
	local a = t % 2 == 0
	for gi, g in groups do
		local lit = (gi == 1) == a
		for _, p in g do
			if p.Parent then
				p.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
				p.Color = if lit then ON else OFF
			end
		end
	end
	task.wait(0.45)
end
