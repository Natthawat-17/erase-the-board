-- BOSS WEAPONS TURN TO FACE THE BOSS (Claude, 2026-12-05). Worlds 1-3, smooth on every client; the server never moves them.
-- (World 1's Ruler Catapult is turned by BossServer itself.) The front of each model is its LookVector.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local NAMES = { "GiantFan", "W2_GhostVacuumTrap", "W2_ArcaneBallista", "W3_GiantTempleBell", "W3_JadeLightningRod" }
local SPEED = 2.4 -- how fast it follows (1 / seconds)

-- the boss = the model directly in the Workspace that carries a "RexHit" part (minions live in folders)
local function bossPos(): Vector3?
	for _, h in CollectionService:GetTagged("RexHit") do
		local m = h:FindFirstAncestorWhichIsA("Model")
		while m and m.Parent ~= workspace do
			m = m:FindFirstAncestorWhichIsA("Model")
		end
		if m and h:IsA("BasePart") then
			return h.Position
		end
	end
	return nil
end

local home: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local boss: Vector3? = nil
task.spawn(function()
	while true do
		boss = bossPos()
		task.wait(0.1)
	end
end)
RunService.Heartbeat:Connect(function(dt)
	for _, name in NAMES do
		local m = workspace:FindFirstChild(name)
		local root = m and m:FindFirstChild("RootPart") :: BasePart?
		if not root then
			continue
		end
		local h = home[root]
		if not h then
			h = root.CFrame
			home[root] = h
		end
		local want = h
		if boss then
			local flat = Vector3.new(boss.X, h.Position.Y, boss.Z)
			if (flat - h.Position).Magnitude > 4 then
				want = CFrame.lookAt(h.Position, flat)
			end
		end
		if root.CFrame.LookVector:Dot(want.LookVector) < 0.99999 then
			root.CFrame = root.CFrame:Lerp(want, 1 - math.exp(-SPEED * dt))
		end
	end
end)
