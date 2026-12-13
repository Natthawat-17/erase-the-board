-- Lighting for the LOBBY (Workspace.Lobby) or WORLD 1 (Workspace.Classroom), whichever this place has. Run in Edit mode,
-- after build_lobby / build_classroom. Safe to run again: Workspace.ETBLights is rebuilt, effects are set by name.
-- ★ made by Claude. Cinematic looks:
--   LOBBY  : the lighting it had at the start (normal Roblox light + 8 soft fill lights), Brightness a touch lower.
--   WORLD 1: the normal lighting it had at the start (asked for); ceiling lamps without light.
-- (Lighting.Technology cannot be set from a plugin: set it to Future in the Lighting properties for the best shadows.)

local L = game:GetService("Lighting")
local isLobby = workspace:FindFirstChild("Lobby") ~= nil
local isWorld1 = workspace:FindFirstChild("Classroom") ~= nil
assert(isLobby or isWorld1, "no Lobby or Classroom in this place")

local function effect(class: string, name: string): any
	local e = L:FindFirstChild(name)
	if e and e.ClassName ~= class then
		e:Destroy()
		e = nil
	end
	if not e then
		e = L:FindFirstChildOfClass(class) or Instance.new(class)
		e.Name = name
		e.Parent = L
	end
	return e
end
local function set(o: Instance, props: { [string]: any })
	for k, v in props do
		(o :: any)[k] = v
	end
end
local rgb = Color3.fromRGB

local old = workspace:FindFirstChild("ETBLights")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "ETBLights"

-- an invisible holder with a light in it
local function lamp(name: string, cf: CFrame, class: string, props: { [string]: any }): Instance
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(0.5, 0.5, 0.5)
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Parent = folder
	local l = Instance.new(class)
	set(l, props)
	l.Parent = p
	return l
end
local function point(name: string, pos: Vector3, range: number, brightness: number, color: Color3, shadows: boolean?)
	lamp(name, CFrame.new(pos), "PointLight", { Range = range, Brightness = brightness, Color = color, Shadows = shadows == true })
end

local count = 0
if isLobby then
	-- LOBBY: the lighting the place had at the start (normal Roblox light + its 8 soft fill lights), a touch dimmer
	set(L, {
		Brightness = 2.8, ClockTime = 14.5, Ambient = rgb(70, 70, 70), OutdoorAmbient = rgb(70, 70, 70), -- 3 at the start, a touch lower (asked)
		ColorShift_Top = rgb(0, 0, 0), ColorShift_Bottom = rgb(0, 0, 0), EnvironmentDiffuseScale = 0.45,
		EnvironmentSpecularScale = 0.3, ExposureCompensation = 0, GlobalShadows = true, ShadowSoftness = 0.2,
	})
	local grade = L:FindFirstChild("ETBGrade")
	if grade then
		grade:Destroy()
	end
	set(effect("BloomEffect", "Bloom"), { Enabled = true, Intensity = 1, Size = 24, Threshold = 2 })
	set(effect("Atmosphere", "Atmosphere"), { Density = 0.3, Offset = 0.25, Color = rgb(199, 199, 199), Decay = rgb(106, 112, 125), Glare = 0, Haze = 0 })
	set(effect("SunRaysEffect", "SunRays"), { Enabled = true, Intensity = 0.01, Spread = 0.1 })
	set(effect("DepthOfFieldEffect", "DepthOfField"), { Enabled = false })
	for _, d in workspace.Lobby:GetDescendants() do
		if d.Name == "FillLight" and d:IsA("BasePart") then
			d:Destroy()
		elseif d:IsA("BasePart") and typeof(d:GetAttribute("NeonBase")) == "Color3" then
			d.Color = d:GetAttribute("NeonBase") -- neon back to its own colour
			d:SetAttribute("NeonBase", nil)
		end
	end
	-- the soft warm fill lights the lobby had from the start (same as the old build_lobby ones)
	point("FillLight", Vector3.new(0, 24, -6), 60, 0.7, rgb(255, 248, 235))
	for _, v in { Vector3.new(-40, 22, -28), Vector3.new(40, 22, -28), Vector3.new(-42, 22, 6), Vector3.new(42, 22, 6), Vector3.new(-30, 20, 36), Vector3.new(30, 20, 36), Vector3.new(0, 20, 40) } do
		point("FillLight", v, 46, 0.3, rgb(255, 248, 235))
	end
else
	-- WORLD 1: the normal lighting it had before any changes (as asked); the ceiling lamps stay without light
	set(L, {
		Brightness = 2.2, ClockTime = 14, GeographicLatitude = 41.73, Ambient = rgb(120, 118, 124), OutdoorAmbient = rgb(120, 120, 130),
		ColorShift_Top = rgb(0, 0, 0), ColorShift_Bottom = rgb(0, 0, 0), EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1, ExposureCompensation = 0, GlobalShadows = true, ShadowSoftness = 0.2,
	})
	local grade = L:FindFirstChild("ETBGrade")
	if grade then
		grade:Destroy()
	end
	set(effect("BloomEffect", "Bloom"), { Enabled = true, Intensity = 1, Size = 24, Threshold = 2 })
	set(effect("Atmosphere", "Atmosphere"), { Density = 0.3, Offset = 0.25, Color = rgb(199, 199, 199), Decay = rgb(106, 112, 125), Glare = 0, Haze = 0 })
	set(effect("SunRaysEffect", "SunRays"), { Enabled = true, Intensity = 0.01, Spread = 0.1 })
	set(effect("DepthOfFieldEffect", "DepthOfField"), { Enabled = false })
	for _, d in workspace.Classroom:GetDescendants() do
		if d:IsA("Light") and d.Parent and d.Parent.Name == "Lamp" then
			d:Destroy()
		end
	end
end
for _, d in folder:GetDescendants() do
	if d:IsA("Light") then
		count += 1
	end
end
if count > 0 then
	folder.Parent = workspace
else
	folder:Destroy()
end
return (if isLobby then "Lobby" else "World 1") .. " lighting set, " .. count .. " lights in Workspace.ETBLights"
