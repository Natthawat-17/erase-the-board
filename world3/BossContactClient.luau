-- BOSS CONTACT client (Claude, 2026-12-06, user): bosses and their minions are "solid". Each player checks their own
-- character against the boss / minion bodies AS THIS CLIENT SEES THEM (several bosses are posed only on the client), and
-- on a touch asks the server (Remotes.BossTouch, BossContactServer) for the hit: a little HP + knock-back out of the body.
--   a boss / minion = the top Model (in the Workspace or in a minion folder) that carries a "RexHit" part.
--   body = its visible parts (+ a minion's Hit ball); checked 10x a second, at most one touch a second.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local remote = RS:WaitForChild("Remotes"):WaitForChild("BossTouch", 60) :: RemoteEvent?
if not remote then
	return
end

local COOLDOWN = 1
local PAD_XZ, PAD_Y = 1.4, 2.6 -- the player's half-width / half-height round the root

type Body = { parts: { BasePart }, model: Model }
local bodies: { Body } = {}

local function topModel(part: Instance): Model?
	local best: Model? = nil
	local a = part.Parent
	while a and a ~= workspace do
		if a:IsA("Model") then
			best = a
		end
		a = a.Parent
	end
	return best
end

local function rebuild()
	local seen: { [Model]: boolean } = {}
	local list: { Body } = {}
	for _, hit in CollectionService:GetTagged("RexHit") do
		if not hit:IsDescendantOf(workspace) then
			continue
		end
		local m = topModel(hit)
		if not m or seen[m] then
			continue
		end
		seen[m] = true
		local parts = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and (d.Transparency < 0.9 or d:GetAttribute("MinionId") ~= nil) then
				table.insert(parts, d)
			end
		end
		if #parts > 0 then
			table.insert(list, { parts = parts, model = m })
		end
	end
	bodies = list
end

local function touching(b: Body, pos: Vector3): BasePart?
	for _, p in b.parts do
		if p.Parent then
			local h = p.Size / 2
			local r = h.Magnitude + 4
			if (p.Position - pos).Magnitude <= r then
				local l = p.CFrame:PointToObjectSpace(pos)
				if math.abs(l.X) <= h.X + PAD_XZ and math.abs(l.Z) <= h.Z + PAD_XZ and math.abs(l.Y) <= h.Y + PAD_Y then
					return p
				end
			end
		end
	end
	return nil
end

local acc, rebuildAcc, last = 0, 1, 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	rebuildAcc += dt
	if acc < 0.1 then
		return
	end
	acc = 0
	if RS:GetAttribute("BossActive") ~= true then
		bodies = {}
		return
	end
	if rebuildAcc >= 0.5 then
		rebuildAcc = 0
		rebuild()
	end
	local now = os.clock()
	if #bodies == 0 or now - last < COOLDOWN then
		return
	end
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return
	end
	for _, b in bodies do
		local p = touching(b, root.Position)
		if p then
			last = now
			local away = (root.Position - p.Position) * Vector3.new(1, 0, 1)
			if away.Magnitude < 0.1 then
				away = (root.Position - b.model:GetPivot().Position) * Vector3.new(1, 0, 1)
			end
			away = if away.Magnitude > 0.1 then away.Unit else Vector3.zAxis
			;(remote :: RemoteEvent):FireServer(away)
			return
		end
	end
end)
