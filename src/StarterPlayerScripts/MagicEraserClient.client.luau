-- MAGIC ERASER on the client (made by Claude):
--   * while a beam tool (Config tool.beam: Magic Eraser) is held: a BEAM button (bottom centre) + key F fire the
--     ERASE BEAM at the board point under the mouse / screen centre (Remotes.MagicBeam, MagicServer checks it)
--   * the button shows the cooldown from the player attribute BeamReady (server time)
--   * Remotes.MagicFX(player, from, a, b): everyone sees a teal ray from the wand to the board and a glowing line
--     sweeping across the page (neon parts + sparkles, gone after ~0.6 s)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = RS:WaitForChild("Remotes")
local beam = remotes:WaitForChild("MagicBeam", 30) :: RemoteEvent?
local fx = remotes:WaitForChild("MagicFX", 30) :: RemoteEvent?
local player = Players.LocalPlayer
if not beam or not fx then
	return
end

local TEAL = Color3.fromRGB(70, 240, 225)
local WHITE = Color3.new(1, 1, 1)
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")

-- button ------------------------------------------------------------------------------------------------------------
local screen = Instance.new("ScreenGui")
screen.Name = "MagicEraserUI"
screen.ResetOnSpawn = false
screen.Parent = player:WaitForChild("PlayerGui")
local button = Instance.new("TextButton")
button.Name = "Beam"
button.AnchorPoint = Vector2.new(0.5, 1)
button.Position = UDim2.new(0.5, 0, 1, -96)
button.Size = UDim2.fromOffset(150, 48)
button.BackgroundColor3 = Color3.fromRGB(30, 120, 130)
button.TextColor3 = WHITE
button.FontFace = FONT
button.TextScaled = true
button.Text = "BEAM [F]"
button.Visible = false
button.Parent = screen
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = button
local stroke = Instance.new("UIStroke")
stroke.Thickness = 3
stroke.Color = Color3.fromRGB(10, 40, 45)
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Parent = button
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 6)
pad.PaddingBottom = UDim.new(0, 6)
pad.Parent = button

local function beamHeld(): boolean
	local held = C.heldTool(player.Character)
	return held ~= nil and C.toolStats(player:GetAttribute("ToolEquipped")).beam == true
end

-- aim: the board point under the mouse (or the screen centre on touch)
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local function aim(): (number?, Vector2?)
	local list, byBoard = {}, {}
	for _, z in C.Zones do
		local b = C.getBoard(z.id)
		if b then
			table.insert(list, b)
			byBoard[b] = z
		end
	end
	params.FilterDescendantsInstances = list
	local camera = workspace.CurrentCamera
	local pos = if UIS.TouchEnabled and not UIS.MouseEnabled then camera.ViewportSize / 2 else UIS:GetMouseLocation()
	local ray = camera:ViewportPointToRay(pos.X, pos.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	local board = hit and hit.Instance :: BasePart
	local zone = board and byBoard[board]
	if not zone then
		return nil, nil
	end
	local px = C.toPixel(zone, board, hit.Position)
	return zone.id, Vector2.new(math.clamp(px.X / zone.width, 0, 1), math.clamp(px.Y / zone.height, 0, 1))
end

local function fire()
	if not beamHeld() then
		return
	end
	if workspace:GetServerTimeNow() < (player:GetAttribute("BeamReady") or 0) then
		return
	end
	local zoneId, uv = aim()
	if not zoneId then
		RS.Remotes.LocalNotify:Fire("Aim the beam at a page first!", "warn")
		return
	end
	beam:FireServer(zoneId, uv)
end
button.Activated:Connect(fire)
UIS.InputBegan:Connect(function(io, processed)
	if not processed and io.KeyCode == Enum.KeyCode.F then
		fire()
	end
end)

RunService.Heartbeat:Connect(function()
	local show = beamHeld()
	button.Visible = show
	if not show then
		return
	end
	local left = (player:GetAttribute("BeamReady") or 0) - workspace:GetServerTimeNow()
	if left > 0 then
		button.Text = string.format("BEAM %.0fs", math.ceil(left))
		button.BackgroundColor3 = Color3.fromRGB(70, 80, 90)
	else
		button.Text = "BEAM [F]"
		button.BackgroundColor3 = Color3.fromRGB(30, 150, 160)
	end
end)

-- beam effect -------------------------------------------------------------------------------------------------------
local function neon(size: Vector3, cf: CFrame, colour: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = colour
	p.Transparency = transparency
	p.Shape = Enum.PartType.Cylinder
	p.Size = size
	p.CFrame = cf
	p.Parent = workspace
	return p
end
local function rod(a: Vector3, b: Vector3, thick: number, colour: Color3, transparency: number): Part
	local len = (b - a).Magnitude
	-- a cylinder's length runs along its X axis
	return neon(Vector3.new(len, thick, thick), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), colour, transparency)
end

fx.OnClientEvent:Connect(function(_who: Player, from: Vector3, a: Vector3, b: Vector3)
	if typeof(from) ~= "Vector3" or typeof(a) ~= "Vector3" or typeof(b) ~= "Vector3" then
		return
	end
	local mid = (a + b) / 2
	local ray = rod(from, mid, 0.6, TEAL, 0.15)
	local line = rod(a, b, C.BeamRadius * 2, TEAL, 0.35)
	local core = rod(a, b, C.BeamRadius * 0.8, WHITE, 0.1)
	-- sparkles along the line
	local att = Instance.new("Attachment")
	att.Parent = line
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(TEAL, WHITE)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Speed = NumberRange.new(4, 10)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Rate = 0
	e.Parent = line
	e:Emit(40)
	local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, p in { ray, line, core } do
		TweenService:Create(p, info, { Transparency = 1 }):Play()
		Debris:AddItem(p, 1.2)
	end
	TweenService:Create(ray, info, { Size = Vector3.new(ray.Size.X, 0.05, 0.05) }):Play()
end)
