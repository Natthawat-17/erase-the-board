-- ONI SHOGUN effects: the user's samurai VFX kit (ReplicatedStorage.SamuraiVFX, from roblox-samurai-vfx.zip, scaled up by
-- Claude) played on the World 3 boss. It follows the boss's own clips (attributes Clip / ClipT0 / ClipSpeed, set by
-- ShogunServer), so the fight itself is unchanged. The small ink ashigaru get no effects.
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local VFX = require(RS:WaitForChild("SamuraiVFX"))
local HIT = 0.72 -- seconds into Slash when the blade lands (ShogunClips.SLASH_HIT)

local function slam(model: Model, at: Vector3, look: Vector3)
	VFX.Slam(at, { model }, look)
	VFX.V7Impact(at, look, { model })
	VFX.ImpactFrame(model, at)
	VFX.ImpactSfx(at)
end

local function watch(inst: Instance)
	if not inst:IsA("Model") or (inst:GetAttribute("S") or 1) < 2 then return end
	local model = inst :: Model
	local root = model:WaitForChild("Bones", 10) and (model :: any).Bones:WaitForChild("root", 10) :: BasePart
	if not root then return end
	local last, play = "", 0
	local function tip(): Attachment? return model:FindFirstChild("VFX_BladeTip", true) :: Attachment? end

	model:GetAttributeChangedSignal("ClipT0"):Connect(function()
		play += 1
		local id = play
		local clip, speed = model:GetAttribute("Clip"), model:GetAttribute("ClipSpeed") or 1
		local before = last
		last = clip
		VFX.Attach(model)
		VFX.SetTrail(model, false)
		local function at(sec: number, fn: () -> ())
			task.delay(sec / speed, function()
				if id == play and model.Parent then fn() end
			end)
		end
		if clip == "Slash" then
			VFX.Charge(model)
			VFX.Riser(model, HIT / speed)
			at(0.1, function() VFX.Absorb(model) end)
			at(0.42, function()
				VFX.SetTrail(model, true)
				VFX.Sfx("Whoosh", root.Position, 0.5)
			end)
			-- remember the blade tip through the swing: three points give the circle the crescent is drawn on
			local tips: { Vector3 } = {}
			for _, t in { 0.5, 0.6, 0.69 } do
				at(t, function()
					local a = tip()
					if a then table.insert(tips, root.CFrame:PointToObjectSpace(a.WorldPosition)) end
				end)
			end
			at(HIT, function()
				local a = tip()
				local p = if a then a.WorldPosition else root.Position
				if #tips == 3 and (tips[1] - tips[2]):Cross(tips[2] - tips[3]).Magnitude > 50 then
					VFX.SlashArc(model, tips)
					VFX.EdgeLine(model, tips)
				end
				slam(model, p, root.CFrame.LookVector)
			end)
			at(0.95, function() VFX.SetTrail(model, false) end)
		elseif clip == "Raise" then
			VFX.Charge(model)
			VFX.Absorb(model)
			at(0.4, function() VFX.Absorb(model) VFX.Charge(model) end)
		elseif clip == "Charge" then
			VFX.SetTrail(model, true)
			VFX.Sfx("WhooshBig", root.Position)
		elseif clip == "Idle" and before == "Charge" then
			slam(model, root.Position + root.CFrame.LookVector * 30, root.CFrame.LookVector) -- the run ends in a crash
		end
	end)
end
CollectionService:GetInstanceAddedSignal("ShogunRig"):Connect(watch)
for _, m in CollectionService:GetTagged("ShogunRig") do task.spawn(watch, m) end

-- textures and sounds load early, so the first slash already looks right
task.delay(6, function()
	local list = {}
	for _, id in VFX.Config.Tex do
		local d = Instance.new("Decal")
		d.Texture = id
		table.insert(list, d)
	end
	for _, d in VFX.Config.Sfx do
		local s = Instance.new("Sound")
		s.SoundId = "rbxassetid://" .. d.Id
		table.insert(list, s)
	end
	pcall(function() game:GetService("ContentProvider"):PreloadAsync(list) end)
end)
