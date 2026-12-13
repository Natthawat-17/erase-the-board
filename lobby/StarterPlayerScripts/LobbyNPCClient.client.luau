-- LOBBY client: animates the Shopkeeper (SHOP) and Mechanic (GARAGE) NPCs in Workspace.Lobby.Room.NPCs.
-- Supports both AnimationConstraint (modern R15) and Motor6D (legacy R15), and handles StreamingEnabled.
-- Procedural idle breathing, welcoming wave / wrench idle, smooth player head-tracking,
-- and gentle floating rotation for the Shop counter gem.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local localPlayer = Players.LocalPlayer

local lobby = workspace:WaitForChild("Lobby")
local room = lobby:WaitForChild("Room")
local npcsFolder = room:WaitForChild("NPCs")

type JointRecord = {
	inst: Instance,
	isConstraint: boolean,
	baseC0: CFrame?,
}

type NPCState = {
	model: Model,
	role: string,
	hrp: BasePart?,
	head: BasePart?,
	joints: { [string]: JointRecord },
	yaw: number,
	pitch: number,
	greetBlend: number,
	phase: number,
}

local TRACKED_JOINTS: { [string]: boolean } = {
	Waist = true,
	Neck = true,
	RightShoulder = true,
	RightElbow = true,
	RightWrist = true,
	LeftShoulder = true,
	LeftElbow = true,
}

local tracked: { [Model]: NPCState } = {}
local npcCount = 0

local floatingGem: BasePart? = nil
local gemBasePos: Vector3? = nil
local patrolDrone: Model? = nil
local droneRotors: { { part: BasePart, offset: CFrame, dir: number } } = {}

local function watchDrone(m: Model)
	patrolDrone = m
	table.clear(droneRotors)
	local baseCF = m:GetPivot()
	local idx = 0
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Name:sub(1, 5) == "Rotor" then
			idx += 1
			table.insert(droneRotors, {
				part = d,
				offset = baseCF:ToObjectSpace(d.CFrame),
				dir = if idx % 2 == 0 then 1 else -1,
			})
		end
	end
end

local function capturePartOrJoint(state: NPCState, d: Instance)
	if d:IsA("BasePart") then
		if d.Name == "HumanoidRootPart" then
			state.hrp = d
		elseif d.Name == "Head" then
			state.head = d
		end
	elseif TRACKED_JOINTS[d.Name] then
		if d:IsA("AnimationConstraint") then
			state.joints[d.Name] = { inst = d, isConstraint = true }
		elseif d:IsA("Motor6D") then
			state.joints[d.Name] = { inst = d, isConstraint = false, baseC0 = d.C0 }
		end
	end
end

local function watchGemModel(m: Model)
	local function hook(d: Instance)
		if d:IsA("BasePart") and d.Name == "FloatingGem" then
			floatingGem = d
			gemBasePos = d.Position
		end
	end
	for _, d in ipairs(m:GetDescendants()) do
		hook(d)
	end
	m.DescendantAdded:Connect(hook)
end

local function registerChild(child: Instance)
	if not child:IsA("Model") then
		return
	end
	if child.Name == "ShopCounterGem" then
		watchGemModel(child)
		return
	elseif child.Name == "PatrolDrone" then
		watchDrone(child)
		return
	end
	if tracked[child] then
		return
	end
	local role = child:GetAttribute("NPCRole")
	if typeof(role) ~= "string" then
		return
	end

	npcCount += 1
	local state: NPCState = {
		model = child,
		role = role,
		hrp = nil,
		head = nil,
		joints = {},
		yaw = 0,
		pitch = 0,
		greetBlend = 0,
		phase = npcCount * 1.7,
	}
	tracked[child] = state

	for _, d in ipairs(child:GetDescendants()) do
		capturePartOrJoint(state, d)
	end
	child.DescendantAdded:Connect(function(d)
		capturePartOrJoint(state, d)
	end)
end

for _, child in ipairs(npcsFolder:GetChildren()) do
	registerChild(child)
end
npcsFolder.ChildAdded:Connect(registerChild)
npcsFolder.ChildRemoved:Connect(function(child)
	if child:IsA("Model") then
		tracked[child] = nil
	end
end)

local function setJoint(npc: NPCState, name: string, offset: CFrame)
	local rec = npc.joints[name]
	if not rec or not rec.inst.Parent then
		return
	end
	if rec.isConstraint then
		(rec.inst :: AnimationConstraint).Transform = offset
	elseif rec.baseC0 then
		(rec.inst :: Motor6D).C0 = rec.baseC0 * offset
	end
end

local function clamp(x: number, lo: number, hi: number): number
	if x < lo then
		return lo
	elseif x > hi then
		return hi
	end
	return x
end

local elapsed = 0
local padsFolder = lobby:WaitForChild("Pads")
-- Collect Pet Gacha showcase pets so they bob & sway gently inside the glass dome!
local gachaPets: { { model: Model, basePivot: CFrame, phase: number, amp: number } } = {}
local function scanGachaPets()
	table.clear(gachaPets)
	local sc = room:FindFirstChild("VoxelShowcases")
	local pg = sc and sc:FindFirstChild("PetGachaShowcase")
	local dp = pg and pg:FindFirstChild("DisplayPets")
	if dp then
		local idx = 0
		for _, m in ipairs(dp:GetChildren()) do
			if m:IsA("Model") and m.Name:sub(1, 4) == "Pet_" then
				idx += 1
				table.insert(gachaPets, {
					model = m,
					basePivot = m:GetPivot(),
					phase = idx * 1.25,
					amp = if m.Name == "Pet_Starlit" then 0.32 else 0.24,
				})
			end
		end
	end
end
scanGachaPets()

RunService.RenderStepped:Connect(function(dt: number)
	dt = math.min(dt, 0.05)
	elapsed += dt

	-- Gently bob & sway the cute pets inside the Pet Gacha showcase!
	for _, gp in ipairs(gachaPets) do
		if gp.model.Parent then
			local bob = math.sin(elapsed * 2.4 + gp.phase) * gp.amp
			local sway = math.sin(elapsed * 1.35 + gp.phase) * math.rad(14)
			gp.model:PivotTo(gp.basePivot * CFrame.new(0, bob, 0) * CFrame.Angles(0, sway, 0))
		end
	end

	-- Smoothly spin dual counter-rotating Stargate Vortex VFX layers inside all 4 Lobby Warp Gates!
	for _, pad in ipairs(padsFolder:GetChildren()) do
		local vis = pad:FindFirstChild("WarpGateVisual")
		local core = vis and vis:FindFirstChild("VortexCore")
		if core then
			local sg = core:FindFirstChild("VortexGui")
			if sg then
				local outer = sg:FindFirstChild("SwirlOuter") :: ImageLabel?
				local inner = sg:FindFirstChild("SwirlInner") :: ImageLabel?
				if outer then
					outer.Rotation = (elapsed * 58) % 360
				end
				if inner then
					inner.Rotation = (-elapsed * 96) % 360
					local pulse = 0.86 + 0.08 * math.sin(elapsed * 3.2)
					inner.Size = UDim2.fromScale(pulse, pulse)
				end
			end
		end
	end

	local char = localPlayer.Character
	local playerHead = char and char:FindFirstChild("Head") :: BasePart?
	local playerPos = playerHead and playerHead.Position or nil

	-- Animate the Shop counter floating gem
	if floatingGem and floatingGem.Parent and gemBasePos then
		local bob = math.sin(elapsed * 2.4) * 0.14
		floatingGem.CFrame = CFrame.new(gemBasePos + Vector3.new(0, bob, 0))
			* CFrame.Angles(math.rad(45), elapsed * 1.3, math.rad(35))
	end

	-- Animate the ERASE HQ Patrolling Mini-Drone orbiting gracefully inside the circular dome with spinning rotors!
	if patrolDrone and patrolDrone.Parent then
		local ang = elapsed * 0.45
		local rad = 23 + math.sin(elapsed * 0.9) * 3.5
		local cy = 22.8 + math.sin(elapsed * 2.1) * 0.65
		local x = math.cos(ang) * rad
		local z = math.sin(ang) * rad
		local vx = -math.sin(ang) * rad
		local vz = math.cos(ang) * rad
		local pos = Vector3.new(x, cy, z)
		local look = pos + Vector3.new(vx, 0, vz)
		local bank = math.rad(12)
		local pitch = math.rad(-6 + math.sin(elapsed * 2.1) * 2.5)
		local droneCF = CFrame.lookAt(pos, look) * CFrame.Angles(pitch, 0, bank)
		patrolDrone:PivotTo(droneCF)
		for _, r in ipairs(droneRotors) do
			if r.part.Parent then
				r.part.CFrame = droneCF * r.offset * CFrame.Angles(0, elapsed * 24 * r.dir, 0)
			end
		end
	end

	for _, npc in pairs(tracked) do
		local hrp = npc.hrp
		local head = npc.head
		if not npc.model.Parent or not hrp or not head then
			continue
		end

		local t = elapsed + npc.phase
		local breath = math.sin(t * 2.1)
		local sway = math.sin(t * 1.15)

		-- Compute look-at target and proximity greeting
		local targetYaw, targetPitch = 0, 0
		local isNear = false
		if playerPos then
			local rel = hrp.CFrame:PointToObjectSpace(playerPos)
			local dist = rel.Magnitude
			-- Only look when player is within 24 studs and roughly in front (-Z in HRP space)
			if dist < 24 and rel.Z < 2 then
				local forward = math.max(-rel.Z, 0.5)
				targetYaw = clamp(math.atan2(-rel.X, forward), math.rad(-42), math.rad(42))
				local dy = playerPos.Y - head.Position.Y
				targetPitch = clamp(math.atan2(dy, math.max(dist, 2)), math.rad(-16), math.rad(20))
			end
			isNear = dist < 17 and rel.Z < 3
		end

		-- Smoothly damp head rotation
		local lookAlpha = 1 - math.exp(-dt * 6)
		npc.yaw += (targetYaw - npc.yaw) * lookAlpha
		npc.pitch += (targetPitch - npc.pitch) * lookAlpha

		-- Periodic wave/greeting even when alone, or active greeting when player approaches
		local periodicGreet = (math.sin(t * 0.55) > 0.72)
		local wantGreet = isNear or periodicGreet
		local greetAlpha = 1 - math.exp(-dt * 5)
		npc.greetBlend += ((if wantGreet then 1 else 0) - npc.greetBlend) * greetAlpha

		-- Gentle breathing torso sway
		setJoint(
			npc,
			"Waist",
			CFrame.new(0, breath * 0.03, 0) * CFrame.Angles(math.rad(breath * 1.8), math.rad(sway * 2.2), 0)
		)

		-- Head tracking + subtle friendly nod when near
		local nod = if isNear then math.sin(t * 3.2) * math.rad(3.5) else breath * math.rad(1.5)
		setJoint(npc, "Neck", CFrame.Angles(npc.pitch + nod, npc.yaw, math.rad(sway * 1.8)))

		if npc.role == "Shopkeeper" then
			-- Left arm rests comfortably near the counter
			setJoint(npc, "LeftShoulder", CFrame.Angles(math.rad(18 + breath * 2), 0, math.rad(-8)))
			setJoint(npc, "LeftElbow", CFrame.Angles(math.rad(36 + breath * 2), 0, 0))

			-- Right arm: relaxed idle -> cheerful wave when greeting!
			local g = npc.greetBlend
			local waveSwing = math.sin(elapsed * 7.2) * math.rad(18) * g
			local rPitch = math.rad(16) * (1 - g) + math.rad(122) * g
			local rRoll = math.rad(8) * (1 - g) + (math.rad(26) + waveSwing) * g
			local rElbow = math.rad(32) * (1 - g) + (math.rad(42) + waveSwing * 0.6) * g
			setJoint(npc, "RightShoulder", CFrame.Angles(rPitch, 0, rRoll))
			setJoint(npc, "RightElbow", CFrame.Angles(rElbow, 0, 0))
			setJoint(npc, "RightWrist", CFrame.Angles(0, 0, waveSwing * 0.4))
		elseif npc.role == "Mechanic" then
			-- Left arm casually perched near hip
			setJoint(npc, "LeftShoulder", CFrame.Angles(math.rad(-8 + breath * 1.5), math.rad(-10), math.rad(-22)))
			setJoint(npc, "LeftElbow", CFrame.Angles(math.rad(48), 0, math.rad(18)))

			-- Right arm holds wrench confidently, lifting slightly in greeting when player approaches
			local g = npc.greetBlend
			local wrenchTap = math.sin(t * 3.4) * math.rad(6 + 5 * g)
			local rPitch = math.rad(32) + math.rad(28) * g + wrenchTap * 0.4
			local rRoll = math.rad(10) + math.rad(8) * g
			local rElbow = math.rad(56) + math.rad(18) * g + wrenchTap
			setJoint(npc, "RightShoulder", CFrame.Angles(rPitch, 0, rRoll))
			setJoint(npc, "RightElbow", CFrame.Angles(rElbow, 0, 0))
			setJoint(npc, "RightWrist", CFrame.Angles(wrenchTap * 0.5, 0, 0))
		end
	end
end)
