-- Character motion on top of the Roblox animations (made by Claude, no animation assets). Every client animates every
-- player (R15), so everyone sees it:
--   SCRUB  : while a player rubs the board or the boss (server attribute ScrubT, Data.scrub) the right arm lifts toward the
--            board and scrubs in small circles.
--   TOOL ARM (class outfit only): Roblox lifts the tool arm straight forward while a tool is held, which swung the outfit
--            arm piece up onto the shoulder. With an outfit the right arm is put back down (with a small walk swing).
--            Only the right arm is touched, the walk / idle clips keep playing for the rest of the body.
--   CAPE   : outfit pieces with the Sway attribute (Void Eraser cape) swing around their top edge: they fly back when
--            running or falling, settle with a spring and flutter a little.
-- Joints are changed after the Animator has posed the frame (PreSimulation), on Transform (works for Motor6D and the newer
-- AnimationConstraint joints). Capes turn their weld C0 from the BaseC0 attribute Outfit stored.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

type Rig = {
	character: Model,
	root: BasePart?,
	shoulder: any,
	elbow: any?,
	scrubW: number,
	capes: { { weld: Weld, base: CFrame, pivot: CFrame, angle: number, speed: number } },
}
local rigs: { [Player]: Rig } = {}

local function findCapes(r: Rig)
	r.capes = {}
	local outfit = r.character:FindFirstChild("ClassOutfit")
	if not outfit then
		return
	end
	for _, piece in outfit:GetChildren() do
		if piece:GetAttribute("Sway") and piece:IsA("BasePart") then
			local weld = piece:FindFirstChild("SwayWeld") :: Weld?
			local base = piece:GetAttribute("BaseC0")
			if weld and typeof(base) == "CFrame" then
				-- hinge = the top edge of the piece, in the torso's space
				local shared = piece:GetAttribute("SwayPivot")
				local top = if typeof(shared) == "Vector3" then shared else (base * CFrame.new(0, piece.Size.Y / 2, 0)).Position
				table.insert(r.capes, { weld = weld, base = base, pivot = CFrame.new(top), angle = 0, speed = 0 })
			end
		end
	end
	r.character:SetAttribute("SwayPieces", #r.capes) -- local only (debug / tests)
end

local function setup(p: Player, ch: Model)
	local upper = ch:WaitForChild("RightUpperArm", 10)
	local lower = ch:WaitForChild("RightLowerArm", 10)
	local shoulder = upper and upper:WaitForChild("RightShoulder", 5)
	if not shoulder or ch ~= p.Character then
		return
	end
	local r: Rig = {
		character = ch, root = ch:FindFirstChild("HumanoidRootPart") :: BasePart?, shoulder = shoulder,
		elbow = lower and lower:FindFirstChild("RightElbow"), scrubW = 0, capes = {},
	}
	rigs[p] = r
	findCapes(r)
	ch.ChildAdded:Connect(function(c)
		if c.Name == "ClassOutfit" then
			task.wait(0.1)
			findCapes(r)
		end
	end)
	ch.ChildRemoved:Connect(function(c)
		if c.Name == "ClassOutfit" then
			findCapes(r)
		end
	end)
end

local function watch(p: Player)
	p.CharacterAdded:Connect(function(ch)
		rigs[p] = nil
		setup(p, ch)
	end)
	if p.Character then
		task.spawn(setup, p, p.Character)
	end
end
for _, p in Players:GetPlayers() do
	watch(p)
end
Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(function(p)
	rigs[p] = nil
end)

RunService.PreSimulation:Connect(function(dt) -- after the animation step
	local now = workspace:GetServerTimeNow()
	local t = os.clock()
	for p, r in rigs do
		local ch = r.character
		if not r.shoulder.Parent or ch.Parent == nil then
			rigs[p] = nil
			continue
		end
		local outfit = ch:FindFirstChild("ClassOutfit") ~= nil
		local holding = ch:FindFirstChildOfClass("Tool") ~= nil
		local root = r.root
		local vel = if root then root.AssemblyLinearVelocity else Vector3.zero
		local flat = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local phase = t * 15 + p.UserId % 7

		-- right arm -------------------------------------------------------------------------------------------------
		local scrubbing = now - (p:GetAttribute("ScrubT") or 0) < 0.4
		r.scrubW += ((if scrubbing then 1 else 0) - r.scrubW) * math.min(1, dt * 10)
		local w = r.scrubW
		if outfit and holding then
			-- put the tool arm down (walk swing), then lift it while scrubbing
			local walk = math.sin(t * 9) * math.rad(18) * math.clamp(flat / 16, 0, 1)
			local raise = math.rad(80) + math.sin(phase) * math.rad(12)
			local sweep = math.cos(phase) * math.rad(16)
			r.shoulder.Transform = CFrame.Angles(walk * (1 - w) + raise * w, sweep * w, 0)
			if r.elbow and r.elbow.Parent then
				r.elbow.Transform = CFrame.Angles(math.rad(10) + (math.rad(12) + math.sin(phase + 1.2) * math.rad(14)) * w, 0, 0)
			end
		elseif w > 0.002 then
			-- no outfit: Roblox already holds the arm forward, only add the scrubbing on top
			r.shoulder.Transform = CFrame.Angles(math.sin(phase) * math.rad(12) * w, math.cos(phase) * math.rad(16) * w, 0) * r.shoulder.Transform
			if r.elbow and r.elbow.Parent then
				r.elbow.Transform = CFrame.Angles((math.rad(20) + math.sin(phase + 1.2) * math.rad(14)) * w, 0, 0) * r.elbow.Transform
			end
		end

		-- capes -----------------------------------------------------------------------------------------------------------
		if #r.capes > 0 and root then
			local localVel = root.CFrame:VectorToObjectSpace(vel)
			local forward = math.max(0, -localVel.Z) -- running forward lifts the cape back
			local target = math.clamp(forward / 22, 0, 1) * math.rad(50) + math.clamp(vel.Y / 40, -0.6, 0.6) * math.rad(25)
			target += math.sin(t * 5.5 + p.UserId % 5) * math.rad(2 + 4 * math.clamp(flat / 16, 0, 1))
			for _, c in r.capes do
				if not c.weld.Parent then
					continue
				end
				-- spring toward the target angle
				c.speed += ((target - c.angle) * 60 - c.speed * 9) * dt
				c.angle = math.clamp(c.angle + c.speed * dt, math.rad(-10), math.rad(75))
				c.weld.C0 = c.pivot * CFrame.Angles(-c.angle, 0, 0) * c.pivot:Inverse() * c.base
			end
		end
	end
end)
