-- Gold stickers (rare finds). BoardServer hides them under the ink and fires
-- BoardServer.StickerRevealed when one is wiped clear. Then the sticker (ETBAssets.GoldSticker):
--   1. pops off the board,
--   2. glides down to the ground in front of the board,
--   3. spins and sparkles there until someone touches it (or it fades after LIFETIME seconds).
-- The player who touches it gets the zone's stickerCents (Config.Zones) and +1 "Stickers".
-- Players who have not unlocked that zone cannot pick it up.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local LIFETIME = 120 -- seconds a revealed sticker waits on the ground
local GROUND_HEIGHT = 3.2 -- studs above the floor it hovers at
local OUT_FROM_BOARD = 7 -- how far in front of the board it lands
local SPIN_SPEED = 2 -- radians per second
local GOLD = Color3.fromRGB(255, 205, 60)

local revealed = script.Parent:WaitForChild("BoardServer"):WaitForChild("StickerRevealed") :: BindableEvent
local folder = Instance.new("Folder")
folder.Name = "Stickers"
folder.Parent = workspace

local function sparkle(parent: Instance)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Rate = 14
	e.Lifetime = NumberRange.new(0.6, 1.1)
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Color = ColorSequence.new(GOLD)
	e.Parent = parent
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 12
	light.Brightness = 2
	light.Parent = parent
	return e
end

local function spawnSticker(zoneId: number, at: Vector3, finder: Player?)
	local zone = C.Zones[zoneId]
	local board = C.getBoard(zoneId)
	local assets = ServerStorage:FindFirstChild("ETBAssets")
	local source = assets and assets:FindFirstChild("GoldSticker")
	if not zone or not board or not source then
		return
	end
	local look = board.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z).Unit

	local mesh = source:FindFirstChildWhichIsA("BasePart", true):Clone() :: BasePart
	mesh.Name = "GoldSticker"
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.CanTouch = false
	mesh.Material = Enum.Material.SmoothPlastic
	mesh.Reflectance = 0.15
	-- gold face is the mesh's -Z side: point it out of the board
	local start = CFrame.lookAt(at, at + look)
	mesh.CFrame = start
	mesh.Parent = folder
	local emitter = sparkle(mesh)

	local label = Instance.new("BillboardGui")
	label.Size = UDim2.fromOffset(160, 36)
	label.StudsOffset = Vector3.new(0, 3, 0)
	label.AlwaysOnTop = true
	label.MaxDistance = 140
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Text = "GOLD STICKER!"
	text.TextScaled = true
	text.TextColor3 = GOLD
	text.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	local st = Instance.new("UIStroke") st.Thickness = 2.5 st.Parent = text
	text.Parent = label
	label.Parent = mesh

	Data.notifyAll((if finder then finder.DisplayName .. " uncovered" else "Someone uncovered") .. " a GOLD STICKER in " .. zone.name .. "!", "quest")

	-- 1. pop off the board
	local popped = start + look * 2.5
	local pop = TweenService:Create(mesh, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = popped })
	pop:Play()
	pop.Completed:Wait()

	-- 2. glide down in front of the board
	local landPos = Vector3.new(at.X, GROUND_HEIGHT, at.Z) + flat * OUT_FROM_BOARD
	local time = math.clamp((landPos - popped.Position).Magnitude / 14, 0.6, 3)
	local glide = TweenService:Create(mesh, TweenInfo.new(time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
		CFrame = CFrame.lookAt(landPos, landPos + flat),
	})
	glide:Play()
	glide.Completed:Wait()

	-- 3. hover + spin, collect on touch
	local hitbox = Instance.new("Part")
	hitbox.Name = "StickerHitbox"
	hitbox.Anchored = true
	hitbox.CanCollide = false
	hitbox.CanQuery = false
	hitbox.Transparency = 1
	hitbox.Size = Vector3.new(5, 7, 5)
	hitbox.Position = landPos
	hitbox.Parent = mesh

	local taken = false
	local born = os.clock()
	local spin = RunService.Heartbeat:Connect(function()
		local t = os.clock() - born
		local bob = math.sin(t * 2.5) * 0.35
		mesh.CFrame = CFrame.new(landPos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, t * SPIN_SPEED, 0)
	end)

	local function finish()
		spin:Disconnect()
		emitter.Enabled = false
		TweenService:Create(mesh, TweenInfo.new(0.4), { Transparency = 1, Size = mesh.Size * 0.2 }):Play()
		task.delay(1.2, function()
			mesh:Destroy()
		end)
	end

	local warned: { [Player]: boolean } = {}
	hitbox.Touched:Connect(function(hit)
		if taken then
			return
		end
		local player = Players:GetPlayerFromCharacter(hit.Parent)
		if not player then
			return
		end
		if zone.unlock and Data.level(player, zone.unlock) < 1 then
			if not warned[player] then
				warned[player] = true
				Data.notify(player, "Unlock " .. zone.name .. " to keep its stickers!", "warn")
			end
			return
		end
		taken = true
		-- 2026-12-09 (Claude, user's choice): stickers pay 2-3 gems instead of cash (Sticker Hunter + gem passes still multiply)
		local gems = math.floor(math.random(2, 3) * Data.stat(player, "StickerHunter") * C.gemMultiplier(player) + 0.5)
		player:SetAttribute("Gems", (player:GetAttribute("Gems") or 0) + gems)
		player:SetAttribute("Stickers", (player:GetAttribute("Stickers") or 0) + 1)
		Data.quest(player, "sticker", 1) -- quest "Find a gold sticker" (2026-12-09)
		RS.Remotes.Notify:FireClient(player, "+" .. gems .. " gems", "cash")
		Data.notifyAll(player.DisplayName .. " grabbed a GOLD STICKER (+" .. gems .. " gems)!", "quest")
		finish()
	end)

	task.delay(LIFETIME, function()
		if not taken then
			taken = true
			finish()
		end
	end)
end

revealed.Event:Connect(function(zoneId, at, finder)
	task.spawn(spawnSticker, zoneId, at, finder)
end)
