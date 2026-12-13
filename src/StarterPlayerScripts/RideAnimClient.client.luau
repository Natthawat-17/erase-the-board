-- RIDE ANIM (made by Claude, 2026-12-02): makes the Dino ride skins (CartServer: a character's "RidingCart" with a
-- RideSkin attribute) WALK on every client. The pet models have no walk clip and no joints, so it is done in code on
-- the welds CartServer made (Part0 = HumanoidRootPart): legs / arms / flippers swing from their top (left vs right
-- opposite, quadrupeds trot in diagonal pairs), the body bobs, the tail sways from its base, the head nods and the jaw
-- chomps. Faster when you run, a slow breathing idle when you stand still. Only weld C0 changes, locally.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

type Joint = { weld: Weld, base: CFrame, pivot: Vector3, kind: string, side: number, front: boolean }
type Rig = { model: Model, root: BasePart, joints: { Joint }, phase: number, amt: number }
local rigs: { [Model]: Rig } = {}

local function kindOf(name: string): string
	if name:match("^Leg") or name:match("^Arm") or name:match("^Flipper") or name:match("^Sickle") then
		return "limb"
	elseif name:match("^Tail") then
		return "tail"
	elseif name == "Jaw" then
		return "jaw"
	elseif name == "Head" or name == "Neck" or name == "Eyes" or name == "Crest" or name == "Magma" or name == "Throat" or name == "Runes" then
		return "head"
	end
	return "body"
end

local function build(model: Model, root: BasePart): Rig?
	local joints: { Joint } = {}
	local parts: { [string]: { weld: Weld, part: BasePart } } = {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local w = p:FindFirstChildOfClass("Weld")
			if w and w.Part0 == root then
				parts[p.Name] = { weld = w, part = p }
			end
		end
	end
	local function topOf(name: string): Vector3?
		local e = parts[name]
		if not e then
			return nil
		end
		return (e.weld.C0 * CFrame.new(0, e.part.Size.Y / 2 - 0.15, 0)).Position
	end
	local tail1 = parts.Tail1
	local tailPivot = if tail1 then (tail1.weld.C0 * CFrame.new(0, 0, -tail1.part.Size.Z / 2)).Position else nil
	local headE = parts.Neck or parts.Head
	local headPivot = if headE then (headE.weld.C0 * CFrame.new(0, -headE.part.Size.Y / 3, headE.part.Size.Z / 3)).Position else nil
	local jawE = parts.Jaw
	local jawPivot = if jawE then (jawE.weld.C0 * CFrame.new(0, jawE.part.Size.Y / 2, jawE.part.Size.Z / 2)).Position else nil
	for name, e in parts do
		local kind = kindOf(name)
		local base = e.weld.C0
		local side = if name:match("L$") then 1 elseif name:match("R$") then -1 else 0
		local front = name:match("F[LR]$") ~= nil or name:match("^Arm") ~= nil
		local pivot = base.Position
		if kind == "limb" then
			-- a sickle claw turns with the leg of its side
			local legName = if name:match("^Sickle") then ("Leg" .. name:sub(-1)) else name
			pivot = topOf(legName) or topOf(name) or base.Position
		elseif kind == "tail" then
			pivot = tailPivot or base.Position
		elseif kind == "head" then
			pivot = headPivot or base.Position
		elseif kind == "jaw" then
			pivot = jawPivot or base.Position
		end
		table.insert(joints, { weld = e.weld, base = base, pivot = pivot, kind = kind, side = side, front = front })
	end
	if #joints == 0 then
		return nil
	end
	return { model = model, root = root, joints = joints, phase = 0, amt = 0 }
end

local function scan()
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local m = char and char:FindFirstChild("RidingCart")
		if m and m:IsA("Model") and m:GetAttribute("RideSkin") and not rigs[m] then
			local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local r = build(m, root)
				if r then
					rigs[m] = r
				end
			end
		end
	end
	for m in rigs do
		if not m.Parent then
			rigs[m] = nil
		end
	end
end

task.spawn(function()
	while true do
		scan()
		task.wait(0.5)
	end
end)

local function about(pivot: Vector3, rot: CFrame): CFrame
	return CFrame.new(pivot) * rot * CFrame.new(-pivot)
end

RunService.RenderStepped:Connect(function(dt: number)
	dt = math.min(dt, 0.1)
	local now = os.clock()
	for m, r in rigs do
		if not m.Parent or not r.root.Parent then
			rigs[m] = nil
			continue
		end
		local v = r.root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local target = math.clamp(speed / 20, 0, 1)
		r.amt += (target - r.amt) * math.min(1, dt * 6)
		r.phase += dt * (2.2 + 9 * r.amt)
		local ph, a = r.phase, r.amt
		local bob = math.abs(math.sin(ph)) * 0.35 * a + math.sin(now * 2) * 0.05 * (1 - a)
		for _, j in r.joints do
			local off: CFrame
			if j.kind == "limb" then
				-- biped: left/right opposite; quadruped trot: front-left with back-right
				local sgn = if j.side == 0 then 1 else j.side
				if j.front and j.side ~= 0 then
					sgn = -sgn
				end
				local swing = math.sin(ph) * sgn * 0.55 * a
				off = about(j.pivot, CFrame.Angles(swing, 0, 0))
			elseif j.kind == "tail" then
				off = about(j.pivot, CFrame.Angles(0, math.sin(ph * 0.5 + 1) * (0.12 + 0.2 * a), 0))
			elseif j.kind == "head" then
				off = about(j.pivot, CFrame.Angles(math.sin(ph * 2) * 0.06 * a + math.sin(now * 1.6) * 0.03, 0, 0))
			elseif j.kind == "jaw" then
				local chomp = math.max(0, math.sin(now * 3)) * 0.18
				off = about(j.pivot, CFrame.Angles(-chomp, 0, 0))
				off = about(j.pivot, CFrame.Angles(math.sin(ph * 2) * 0.06 * a, 0, 0)) * off
			else
				off = CFrame.new()
			end
			j.weld.C0 = CFrame.new(0, bob, 0) * off * j.base
		end
	end
end)
