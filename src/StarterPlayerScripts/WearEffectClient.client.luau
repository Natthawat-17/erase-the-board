-- Wearable AURAS (Eq_Effect) and puff TRAILS (Eq_Trail), drawn on every client for every player (Claude, 2026-12-05).
--   aura  = { outer, inner } colours in Config: a flame around the body, plus circling stars (stars = true) or puffs (orbit = colour); rainbow = true cycles the colours
--   puffs = true on a Trail in Config (Rainbow Chalk Dust): rainbow chalk puffs left behind while moving
-- Pictures in BillboardGuis, not ParticleEmitters: Roblox drops most particles on low graphics, so phones saw nothing.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local C = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config")) :: any

local STAR = "rbxassetid://125773435082495"
local FLAME = "rbxassetid://116764818460870" -- 8 looping frames, 256 x 512 each (ui_work/effects/aura.py)
local FPS = 11
local PUFF = "rbxassetid://109297248128404"
local COLORS = {
	Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 200, 60), Color3.fromRGB(90, 230, 120),
	Color3.fromRGB(80, 170, 255), Color3.fromRGB(200, 110, 255),
}
local STARS = 6
local RANGE = 140 -- studs from the camera
local PUFF_LIFE, PUFF_STEP = 1.1, 1.3 -- seconds, studs between puffs

local me = Players.LocalPlayer
local folder = Instance.new("Folder")
folder.Name = "ETBWearFX"
folder.Parent = workspace

local function picture(image: string, adornee: Instance): (BillboardGui, ImageLabel)
	local b = Instance.new("BillboardGui")
	b.LightInfluence = 0
	b.MaxDistance = RANGE
	b.Size = UDim2.fromScale(0, 0)
	b.Adornee = adornee :: any
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency = 1
	i.Size = UDim2.fromScale(1, 1)
	i.Image = image
	i.Parent = b
	b.Parent = folder
	return b, i
end

type Star = { gui: BillboardGui, img: ImageLabel }
type Worn = { id: string, root: BasePart, stars: { Star }, flame: BillboardGui, outer: ImageLabel, inner: ImageLabel }
local worn: { [Player]: Worn } = {}
local lastPuff: { [Player]: Vector3 } = {}
local function drop(p: Player)
	local w = worn[p]
	if w then
		for _, s in w.stars do
			s.gui:Destroy()
		end
		w.flame:Destroy()
		worn[p] = nil
	end
end
Players.PlayerRemoving:Connect(function(p)
	drop(p)
	lastPuff[p] = nil
end)

type Puff = { at: Attachment, gui: BillboardGui, img: ImageLabel, born: number, from: Vector3, drift: Vector3, size: number }
local puffs: { Puff } = {}
local spare: { Puff } = {}
local colorI = 0
local function addPuff(pos: Vector3, now: number)
	local f = table.remove(spare)
	if not f then
		local at = Instance.new("Attachment")
		at.Name = "ChalkPuff"
		at.Parent = workspace.Terrain
		local gui, img = picture(PUFF, at)
		f = { at = at, gui = gui, img = img, born = 0, from = pos, drift = Vector3.zero, size = 1 }
	end
	local q = f :: Puff
	colorI = colorI % #COLORS + 1
	q.img.ImageColor3 = COLORS[colorI]
	q.img.Rotation = math.random(-30, 30)
	q.born, q.from, q.size = now, pos, 1.5 + math.random() * 0.8
	q.drift = Vector3.new(math.random() - 0.5, 1 + math.random(), math.random() - 0.5)
	q.gui.Enabled = true
	table.insert(puffs, q)
end

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	local cam = workspace.CurrentCamera
	local eye = if cam then cam.CFrame.Position else Vector3.zero
	local on = me:GetAttribute("Set_Effects") ~= false
	for _, p in Players:GetPlayers() do
		local item = if on then C.CosmeticById[p:GetAttribute("Eq_Effect") or ""] else nil
		local trail = if on then C.CosmeticById[p:GetAttribute("Eq_Trail") or ""] else nil
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local away = if root then (root.Position - eye).Magnitude else math.huge
		local show = item ~= nil and item.aura ~= nil and away < RANGE and away > 2.5 -- hidden in first person
		local w = worn[p]
		if w and (not show or w.root ~= root or w.id ~= item.id) then
			drop(p)
			w = nil
		end
		if show and root then
			if not w then
				local fl, outer = picture(FLAME, root)
				fl.Size = UDim2.fromScale(7.4, 9.6)
				fl.StudsOffsetWorldSpace = Vector3.new(0, 0.7, 0)
				fl.Brightness = 1.5
				fl.StudsOffset = Vector3.new(0, 0, -1.6) -- behind the body
				outer.ImageColor3 = Color3.fromHex(item.aura[1])
				local inner = outer:Clone()
				inner.AnchorPoint = Vector2.new(0.5, 1)
				inner.Position = UDim2.fromScale(0.5, 0.95)
				inner.Size = UDim2.fromScale(0.8, 0.8)
				inner.ImageColor3 = Color3.fromHex(item.aura[2])
				inner.Parent = fl
				for _, l in { outer, inner } do
					l.ImageRectSize = Vector2.new(256, 512)
				end
				w = { id = item.id, root = root, stars = {}, flame = fl, outer = outer, inner = inner }
				for i = 1, if item.stars or item.orbit then STARS else 0 do
					local g, img = picture(if item.stars then STAR else PUFF, root)
					if item.orbit then
						img.ImageColor3 = Color3.fromHex(item.orbit)
					end
					w.stars[i] = { gui = g, img = img }
				end
				worn[p] = w
			end
			local v = w :: Worn
			local k = math.floor(now * FPS)
			v.outer.ImageRectOffset = Vector2.new(k % 4 * 256, k // 4 % 2 * 512)
			k += 3
			v.inner.ImageRectOffset = Vector2.new(k % 4 * 256, k // 4 % 2 * 512)
			if item.rainbow then
				v.outer.ImageColor3 = Color3.fromHSV(now * 0.25 % 1, 0.85, 1)
				v.inner.ImageColor3 = Color3.fromHSV((now * 0.25 + 0.2) % 1, 0.45, 1)
			end
			for i, s in v.stars do
				local a = now * 1.3 + i * math.pi * 2 / STARS
				local y = ((i * 2) % STARS) / STARS * 4 - 1.8 + math.sin(now * 2 + i * 1.7) * 0.35
				local size = 0.75 + 0.25 * math.sin(now * 3.1 + i * 2.3)
				s.gui.StudsOffsetWorldSpace = Vector3.new(math.cos(a) * 2.7, y, math.sin(a) * 2.7)
				s.gui.Size = UDim2.fromScale(size, size)
				s.img.Rotation = math.sin(now * 2 + i) * 25
			end
		end
		if root and trail and trail.puffs and away < RANGE then
			local from = lastPuff[p] or root.Position
			local step = root.Position - from
			if step.Magnitude > 25 then -- teleported
				lastPuff[p] = root.Position
			elseif step.Magnitude >= PUFF_STEP then
				local n = math.floor(step.Magnitude / PUFF_STEP)
				for j = 1, n do
					local side = Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5) * 1.3
					addPuff(from + step * (j - 0.5) / n - Vector3.new(0, 2.2, 0) + side, now - (n - j) * 0.03)
				end
				lastPuff[p] = root.Position
			elseif not lastPuff[p] then
				lastPuff[p] = root.Position
			end
		else
			lastPuff[p] = nil
		end
	end
	for i = #puffs, 1, -1 do
		local f = puffs[i]
		local t = (now - f.born) / PUFF_LIFE
		if t >= 1 then
			f.gui.Enabled = false
			table.insert(spare, f)
			puffs[i] = puffs[#puffs]
			puffs[#puffs] = nil
		else
			local s = f.size * (if t < 0.25 then 0.4 + t * 2.4 else 1 - ((t - 0.25) / 0.75) ^ 2)
			f.at.WorldPosition = f.from + f.drift * t
			f.gui.Size = UDim2.fromScale(s, s)
		end
	end
end)
