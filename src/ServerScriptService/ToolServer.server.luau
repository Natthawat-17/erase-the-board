-- Gives each player the cleaning tool named by their "ToolEquipped" attribute
-- (Eraser / Sponge / Squeegee / GiantEraser / InkVacuum) and swaps it when they equip another.
-- Models come from ReplicatedStorage.ToolModels (copied there by tools/build_world.luau).
-- GRIPS: where the hand holds each model and which way it points. Edit these if a tool looks wrong:
--   position = point on the model the hand holds (model studs, from the model's centre)
--   the tool's working face points along the arm, toward the board.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)

local FELT_FORWARD = CFrame.Angles(math.rad(-90), 0, 0) -- model bottom (-Y) points forward
local TOP_FORWARD = CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, Vector3.zAxis, -Vector3.yAxis) -- model top (+Y) points forward

local GRIPS: { [string]: CFrame } = {
	Eraser = CFrame.new(0, 0.62, 0) * FELT_FORWARD, -- top bar
	Sponge = CFrame.new(0, 0.55, 0) * FELT_FORWARD, -- top of the block
	GiantEraser = CFrame.new(0, 1.0, 0) * FELT_FORWARD, -- arch handle
	Squeegee = CFrame.new(0, -1.8, 0) * TOP_FORWARD, -- low on the pole, blade out front
	InkVacuum = CFrame.new(0, -0.58, 1.56), -- pistol grip, nozzle (-Z) forward
	MagicEraser = CFrame.new(0, -0.9, 0) * TOP_FORWARD, -- lower wand (purple wrap), eraser + crystal out front
}

-- ERASER SKINS (2026-12-01): an equipped Eraser cosmetic (Eq_Eraser: Comet Eraser, Sakura Brush) replaces the LOOK of
-- whatever cleaning tool is held; the power stays the real tool's (skills: SkinSkillServer). Sized to the real tool,
-- held a little below its middle with its bottom (-Y) pointing at the board.
local function skinModel(player: Player?, real: Model): (Model?, CFrame?)
	if not player then
		return nil
	end
	local item = C.CosmeticById[player:GetAttribute("Eq_Eraser") or ""]
	local cos = RS:FindFirstChild("Cosmetics")
	local src = item and item.slot == "Eraser" and item.model and cos and cos:FindFirstChild(item.model)
	if not src or not src:IsA("Model") then
		return nil
	end
	local m = src:Clone()
	local _, rs = real:GetBoundingBox()
	local _, ss = m:GetBoundingBox()
	m:ScaleTo(m:GetScale() * math.max(rs.X, rs.Y, rs.Z) * 1.6 / math.max(ss.X, ss.Y, ss.Z))
	local cf, size = m:GetBoundingBox()
	return m, cf * CFrame.new(0, size.Y * 0.18, 0)
end

local function makeTool(id: string, player: Player?): Tool?
	local folder = RS:FindFirstChild("ToolModels")
	local source = folder and folder:FindFirstChild(id)
	if not source then
		warn("ToolServer: ReplicatedStorage.ToolModels." .. id .. " is missing")
		return nil
	end
	local u = C.UpgradeById[id]
	local tool = Instance.new("Tool")
	tool.Name = u.name
	tool.ToolTip = "Hold on the board to erase"
	tool.CanBeDropped = false
	tool:SetAttribute("ETBTool", id)
	local model = source:Clone()
	local skin, holdCF = skinModel(player, model)
	if skin then
		model:Destroy()
		model = skin
	end
	local parts = {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			table.insert(parts, p)
		end
	end
	-- the biggest part is the Handle, the rest are welded to it
	table.sort(parts, function(a, b)
		return a.Size.Magnitude > b.Size.Magnitude
	end)
	local handle = parts[1]
	if not handle then
		return nil
	end
	for i, p in parts do
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		if i > 1 then
			local w = Instance.new("WeldConstraint")
			w.Part0 = handle
			w.Part1 = p
			w.Parent = p
		end
		p.Parent = tool
	end
	handle.Name = "Handle"
	model:Destroy()
	tool.Grip = GRIPS[id] or CFrame.new()
	if skin and holdCF then
		tool.Grip = CFrame.new(handle.CFrame:PointToObjectSpace(holdCF.Position)) * FELT_FORWARD
	end
	return tool
end

local function removeTools(player: Player): boolean
	local wasHeld = false
	for _, container in { player:FindFirstChildOfClass("Backpack"), player.Character } do
		if container then
			for _, t in container:GetChildren() do
				if t:IsA("Tool") and t:GetAttribute("ETBTool") then
					wasHeld = wasHeld or t.Parent == player.Character
					t:Destroy()
				end
			end
		end
	end
	return wasHeld
end

local function giveTool(player: Player)
	local character = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not character or not backpack then
		return
	end
	local id = player:GetAttribute("ToolEquipped")
	if typeof(id) ~= "string" or not C.UpgradeById[id] or not C.UpgradeById[id].tool or (player:GetAttribute(id) or 0) < 1 then
		id = "Eraser"
	end
	local wasHeld = removeTools(player)
	local tool = makeTool(id, player)
	if not tool then
		return
	end
	tool.Parent = backpack
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if wasHeld and humanoid then
		humanoid:EquipTool(tool)
	end
end

local function setup(player: Player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid")
		player:WaitForChild("Backpack")
		giveTool(player)
	end)
	player:GetAttributeChangedSignal("ToolEquipped"):Connect(function()
		giveTool(player)
	end)
	player:GetAttributeChangedSignal("Eq_Eraser"):Connect(function()
		giveTool(player)
	end)
	if player.Character then
		task.spawn(giveTool, player)
	end
end

Players.PlayerAdded:Connect(setup)
for _, p in Players:GetPlayers() do
	setup(p)
end
