-- Cursed-ink effects (World 2), made by Claude. BoardServer fires Remotes.CurseFX(kind, worldPosition):
--   "done"    : a cursed stroke was erased completely -> burst of gold sparkles
--   "rewrite" : a half-erased stroke wrote itself again -> purple puff
-- Effects only (an invisible anchored part with a ParticleEmitter burst), nothing to do with gameplay.
local RS = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local remotes = RS:WaitForChild("Remotes")
local fx = remotes:WaitForChild("CurseFX", 30)
if not fx then
	return
end

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

local function burst(pos: Vector3, colour: ColorSequence, count: number, speed: number, size: number, life: number)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(pos)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARKLE
	e.Color = colour
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 3
	e.Rate = 0
	e.Parent = p
	p.Parent = workspace
	e:Emit(count)
	Debris:AddItem(p, life + 0.5)
end

fx.OnClientEvent:Connect(function(kind: string, pos: Vector3)
	if typeof(pos) ~= "Vector3" then
		return
	end
	if kind == "done" then
		burst(pos, ColorSequence.new(Color3.fromRGB(255, 225, 90), Color3.fromRGB(255, 170, 40)), 26, 14, 1.6, 1.2)
	elseif kind == "rewrite" then
		burst(pos, ColorSequence.new(Color3.fromRGB(200, 120, 255), Color3.fromRGB(110, 30, 190)), 18, 8, 2.2, 1)
	end
end)
