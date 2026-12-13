-- ONI SHOGUN on the client (made by Claude; the model is Claude's stud-voxel Oni Shogun from the place MODEL).
-- Every model tagged "ShogunRig" (the boss and his ink ashigaru) gets:
--   * its root glided toward the server's model attribute "Root" (sent ~12 a second). The server never moves the parts.
--   * its clip played: attribute "Clip" (Shared/ShogunClips) from server time "ClipT0", by setting Motor6D.Transform.
--     The clip positions are scaled by attribute "S".
--   * the left arm solved onto the sword grip (2-bone IK, same as the MODEL place's OniShogunAnimator).
--   * Hit_Mask (the boss's weak point, tagged RexHit) kept on the mask, so BossClient's eraser ray finds it.
-- The boss bar, warnings, hits and knock-back are BossClient's.
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Clips = require(RS:WaitForChild("Shared"):WaitForChild("ShogunClips"))
local rad = math.rad
local DOWN = Vector3.new(0, -1, 0)
local rigs = {}

local function cf(v, s: number)
	return CFrame.new((v[4] or 0) * s, (v[5] or 0) * s, (v[6] or 0) * s) * CFrame.Angles(rad(v[1] or 0), rad(v[2] or 0), rad(v[3] or 0))
end

local function rotBetween(u: Vector3, v: Vector3): CFrame
	u, v = u.Unit, v.Unit
	local ax = u:Cross(v)
	if ax.Magnitude < 1e-6 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(ax.Unit, math.atan2(ax.Magnitude, u:Dot(v)))
end

local function world(r, bone: string): CFrame
	local j = r.joints[bone]
	if not j then
		return CFrame.identity
	end
	return world(r, j.Part0.Name) * j.C0 * j.Transform
end

local function leftIK(r)
	local J = r.joints
	local uL, fL, hL = J.upperarmL, J.forearmL, J.handL
	if not (uL and fL and hL and J.handR) then
		return
	end
	local chest = world(r, "chest")
	local handR = world(r, "handR")
	local S = (chest * uL.C0).Position
	local target = handR * r.gripOffset
	local u0, f0 = fL.C0.Position, hL.C0.Position
	local L1, L2 = u0.Magnitude, f0.Magnitude
	local t = target.Position - S
	local D = math.clamp(t.Magnitude, math.abs(L1 - L2) + 1e-3, L1 + L2 - 1e-3)
	local nn = t.Unit
	local pole = chest:VectorToWorldSpace(r.pole0)
	pole = (pole - nn * pole:Dot(nn)).Unit
	local a = (L1 * L1 - L2 * L2 + D * D) / (2 * D)
	local E = S + nn * a + pole * math.sqrt(math.max(L1 * L1 - a * a, 0))
	local cr = chest.Rotation
	local Ru = rotBetween(cr:VectorToWorldSpace(u0), E - S) * cr
	local Rf = rotBetween(Ru:VectorToWorldSpace(f0), S + nn * D - E) * Ru
	uL.Transform = cr:Inverse() * Ru
	fL.Transform = Ru:Inverse() * Rf
	hL.Transform = Rf:Inverse() * handR.Rotation
end

local function add(model: Instance)
	if rigs[model] or not model:IsA("Model") then
		return
	end
	local bones = model:WaitForChild("Bones", 10)
	local root = bones and bones:WaitForChild("root", 10) :: BasePart?
	if not root then
		return
	end
	-- the root bone is not lined up with the model pivot (the server's Root = the pivot): keep that offset
	local r = { model = model, root = root, joints = {}, skirts = {}, smooth = nil, hit = nil, head = nil,
		offset = model:GetPivot():ToObjectSpace(root.CFrame) }
	for _, m in bones:GetDescendants() do
		if m:IsA("Motor6D") then
			r.joints[m.Name] = m
			local o = m:GetAttribute("Out")
			if o then
				r.skirts[m.Name] = o
			end
		end
	end
	r.head = bones:FindFirstChild("head")
	r.hit = model:FindFirstChild("Hit_Mask")
	-- the mask centre = the glowing eye strip of the oni mask
	local mesh = model:FindFirstChild("Mesh")
	r.mask = mesh and (mesh:FindFirstChild("head__glow_39ddff") or mesh:FindFirstChild("head__d23b2c"))
	local J = r.joints
	if J.upperarmL and J.forearmL and J.handL and J.handR and J.forearmR and J.upperarmR then
		local pUL = J.upperarmL.C0.Position
		local pFL = pUL + J.forearmL.C0.Position
		local pHL = pFL + J.handL.C0.Position
		local pUR = J.upperarmR.C0.Position
		local pHR = pUR + J.forearmR.C0.Position + J.handR.C0.Position
		r.gripOffset = CFrame.new(pHL - pHR)
		local u0, w0 = pFL - pUL, pHL - pUL
		r.pole0 = (u0 - w0 * (u0:Dot(w0) / w0:Dot(w0))).Unit
	end
	rigs[model] = r
end
for _, m in CollectionService:GetTagged("ShogunRig") do
	task.spawn(add, m)
end
CollectionService:GetInstanceAddedSignal("ShogunRig"):Connect(add)
CollectionService:GetInstanceRemovedSignal("ShogunRig"):Connect(function(m)
	rigs[m] = nil
end)

RunService.RenderStepped:Connect(function(dt)
	local now = workspace:GetServerTimeNow()
	for model, r in rigs do
		if not model.Parent then
			rigs[model] = nil
			continue
		end
		local target = model:GetAttribute("Root")
		if typeof(target) == "CFrame" then
			r.smooth = if r.smooth then r.smooth:Lerp(target, 1 - math.exp(-dt * 10)) else target
			r.root.CFrame = r.smooth * r.offset
		end
		local s = model:GetAttribute("S") or 1
		local name = model:GetAttribute("Clip") or "Idle"
		local fn = Clips[name]
		if typeof(fn) == "function" then
			local t = (now - (model:GetAttribute("ClipT0") or now)) * (model:GetAttribute("ClipSpeed") or 1)
			local len = Clips.Length[name] or 1
			t = if Clips.Loop[name] then t % len else math.clamp(t, 0, len)
			local pose = fn(t)
			local J = r.joints
			for bone, j in J do
				if not r.skirts[bone] and bone ~= "sodeL" and bone ~= "sodeR" then
					local v = pose[bone]
					j.Transform = if v then cf(v, s) else CFrame.identity
				end
			end
			for _, sd in { "L", "R" } do
				local a, j = pose["upperarm" .. sd], J["sode" .. sd]
				if j then
					j.Transform = if a then CFrame.Angles(rad(math.clamp((a[1] or 0) * 0.25, -25, 25)), 0, rad(math.clamp((a[3] or 0) * 0.3, -30, 30))) else CFrame.identity
				end
			end
			if r.gripOffset then
				leftIK(r)
			end
			local hl = pose.thighL and pose.thighL[1] or 0
			local hr = pose.thighR and pose.thighR[1] or 0
			for bone, o in r.skirts do
				local wl = math.clamp(0.5 - 0.8 * o.X, 0, 1)
				local wr = math.clamp(0.5 + 0.8 * o.X, 0, 1)
				local flare = math.max(0, hl * (-o.Z) * wl, hr * (-o.Z) * wr) * 0.9
				J[bone].Transform = if flare > 0.01 then CFrame.fromAxisAngle(DOWN:Cross(o).Unit, rad(math.min(flare, 60))) else CFrame.identity
			end
		end
		if r.hit and r.hit.Parent then
			if r.mask then
				r.hit.CFrame = CFrame.new(r.mask.Position)
			elseif r.head then
				r.hit.CFrame = CFrame.new((r.head.CFrame * CFrame.new(Clips.HEAD_TO_MASK * s)).Position)
			end
		end
	end
end)
