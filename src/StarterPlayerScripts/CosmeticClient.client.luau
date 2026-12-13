-- COSMETICS on the client (★ made by Claude): flapping jetpack wings (the Paper Crane skin, see Config C.Cosmetics).
-- PlayerServer hangs each wing on a Motor6D named "WingFlap" (Part1 = the wing's hinge, its local X points along the wing).
-- Every client flaps every player's wings: slow and small while standing, fast and big while the jetpack flames burn.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local motors: { [Motor6D]: { pack: Instance, phase: number } } = {}

local function scan(character: Model)
	for _, d in character:GetDescendants() do
		if d:IsA("Motor6D") and d.Name == "WingFlap" and not motors[d] then
			local pack = d:FindFirstAncestor("Jetpack") or character
			motors[d] = { pack = pack, phase = 0 }
		end
	end
end
local function watch(p: Player)
	local function onChar(c: Model)
		scan(c)
		c.DescendantAdded:Connect(function(d)
			if d:IsA("Motor6D") and d.Name == "WingFlap" then
				task.defer(scan, c)
			end
		end)
	end
	if p.Character then
		onChar(p.Character)
	end
	p.CharacterAdded:Connect(onChar)
end
for _, p in Players:GetPlayers() do
	watch(p)
end
Players.PlayerAdded:Connect(watch)

local function flying(pack: Instance): boolean
	for _, d in pack:GetDescendants() do
		if d:IsA("ParticleEmitter") and d.Enabled then
			return true
		end
	end
	return false
end

local t = 0
RunService.RenderStepped:Connect(function(dt)
	t += dt
	for m, s in motors do
		if not m.Parent then
			motors[m] = nil
			continue
		end
		local fly = flying(s.pack)
		s.phase += dt * (if fly then 11 else 2.2)
		local amp = if fly then 38 else 7
		m.Transform = CFrame.Angles(0, 0, math.rad(amp * math.sin(s.phase) + (if fly then 8 else 0)))
	end
end)
