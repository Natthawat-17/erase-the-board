-- Kitsune animator (made by Claude). Plays the clip named in the "Clip" attribute of every model tagged "KitsuneRig"
-- by setting Motor6D.Transform (client only). Same attributes as the Oni Shogun: Clip, ClipT0, ClipSpeed, S (scale) and
-- Root (CFrame the server wants the model at, smoothed here).
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Clips = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("KitsuneClips"))
local rad = math.rad
local rigs = {}

local function add(model)
	if rigs[model] or not model:IsDescendantOf(workspace) then
		return
	end
	local bones = model:WaitForChild("Bones", 10)
	local root = bones and bones:WaitForChild("root", 10)
	if not root then
		return
	end
	local r = { root = root, joints = {}, smooth = nil }
	for _, j in bones:GetDescendants() do
		if j:IsA("Motor6D") then
			r.joints[j.Name] = j
		end
	end
	rigs[model] = r
end
for _, m in CollectionService:GetTagged("KitsuneRig") do
	task.spawn(add, m)
end
CollectionService:GetInstanceAddedSignal("KitsuneRig"):Connect(add)
CollectionService:GetInstanceRemovedSignal("KitsuneRig"):Connect(function(m)
	rigs[m] = nil
end)

RunService.RenderStepped:Connect(function(dt)
	local now = workspace:GetServerTimeNow()
	for model, r in rigs do
		local target = model:GetAttribute("Root")
		if typeof(target) == "CFrame" then
			r.smooth = if r.smooth then r.smooth:Lerp(target, 1 - math.exp(-dt * 10)) else target
			r.root.CFrame = r.smooth
		end
		local name = model:GetAttribute("Clip") or "Idle"
		local fn = Clips[name]
		if typeof(fn) ~= "function" then
			continue
		end
		local s = model:GetAttribute("S") or 1
		local t = (now - (model:GetAttribute("ClipT0") or 0)) * (model:GetAttribute("ClipSpeed") or 1)
		local len = Clips.Length[name]
		t = if Clips.Loop[name] then t % len else math.clamp(t, 0, len)
		local pose = fn(t)
		for bone, j in r.joints do
			local v = pose[bone]
			j.Transform = if v
				then CFrame.new((v[4] or 0) * s, (v[5] or 0) * s, (v[6] or 0) * s) * CFrame.Angles(rad(v[1] or 0), rad(v[2] or 0), rad(v[3] or 0))
				else CFrame.identity
		end
	end
end)
