-- World portal look for the LOCAL player. Workspace.WorldPortal / WorldPortalW3:
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local player = Players.LocalPlayer

local function refresh(portal: Instance)
	local target = tonumber(portal:GetAttribute("Target"))
	if not target then
		return
	end
	local open = C.worldOpen(player, target)
	local swirl = portal:FindFirstChild("Swirl") :: BasePart?
	local core = portal:FindFirstChild("SwirlCore") :: BasePart?
	local vortex = portal:FindFirstChild("VortexCore") -- lobby warp gate effect (2026-12-03)
	if vortex then
		for _, d in vortex:GetDescendants() do
			if d:IsA("ImageLabel") then
				d.ImageTransparency = if open then 0 else 0.45
			elseif d:IsA("ParticleEmitter") or d:IsA("Light") then
				d.Enabled = open
			end
		end
	end
	if swirl then
		swirl.Transparency = if vortex then 1 elseif open then 0.25 else 0.75
		local sp = swirl:FindFirstChild("Sparkles") :: ParticleEmitter?
		if sp then
			sp.Enabled = open
		end
		local prompt = swirl:FindFirstChildWhichIsA("ProximityPrompt")
		if prompt then
			prompt.ActionText = if open then "Enter" else "Locked"
		end
	end
	if core then
		core.Transparency = if open then 0.1 else 0.8
	end
	local infoText = if target == 1 then "Back to the classroom"
		elseif target == 2 and C.World > 2 then "Back to the haunted library"
		elseif open then "Open! Step in"
		elseif target == 3 then "LOCKED: beat the GHOST LIBRARIAN to open"
		else "LOCKED: beat INKTOPUS to open"
	for _, d in portal:GetDescendants() do
		if d.Name == "Info" and d:IsA("TextLabel") then
			d.Text = infoText
		end
	end
end

local function watch(portal: Instance)
	refresh(portal)
	for _, a in { "World2Unlocked", "World3Unlocked" } do
		player:GetAttributeChangedSignal(a):Connect(function()
			refresh(portal)
		end)
	end
	portal.DescendantAdded:Connect(function()
		refresh(portal)
	end)
end
for _, p in CollectionService:GetTagged("WorldPortal") do
	watch(p)
end
CollectionService:GetInstanceAddedSignal("WorldPortal"):Connect(watch)


-- spin the vortex (same speeds as the lobby warp gates)
game:GetService('RunService').RenderStepped:Connect(function()
	local t = os.clock()
	for _, p in CollectionService:GetTagged('WorldPortal') do
		local v = p:FindFirstChild('VortexCore')
		local g = v and v:FindFirstChild('VortexGui')
		if g then
			local outer, inner = g:FindFirstChild('SwirlOuter'), g:FindFirstChild('SwirlInner')
			if outer then outer.Rotation = (t * 58) % 360 end
			if inner then
				inner.Rotation = (-t * 96) % 360
				local pulse = 0.86 + 0.08 * math.sin(t * 3.2)
				inner.Size = UDim2.fromScale(pulse, pulse)
			end
		end
	end
end)

