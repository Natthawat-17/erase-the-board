-- Music and general sound effects (LOBBY and GAME, ★ wired by Claude; the audio itself is licensed Roblox library audio,
-- see Shared/Sounds). Skill sounds live in ClassFXClient, class-window sounds in LobbyClassClient.
--   music      : lobby track or classroom track, looped, quiet
--   UI         : a click on every button in the player's screen
--   erasing    : a soft brush loop while your bucket is filling (Dust going up)
--   cash       : coins when money comes in ("+$" notices), a low click on warnings
--   board clean: a fanfare on the BOARD CLEAN results
--   jetpack    : an engine loop on every flying jetpack (3D)
--   upgrades   : a sting when one of your upgrade levels goes up

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local player = Players.LocalPlayer
local remotes = RS:WaitForChild("Remotes")
local isLobby = workspace:FindFirstChild("Lobby") ~= nil

-- music ------------------------------------------------------------------------------------------------------------
local music = Sounds.loop(if isLobby then "MusicLobby" else "MusicGame", SoundService)
if music then
	local target = music.Volume
	music.Volume = 0
	music:Play()
	TweenService:Create(music, TweenInfo.new(3), { Volume = target }):Play()
end

-- boss music: while a boss fight runs and the boss sets ReplicatedStorage attribute "BossMusic" (a Sounds name, e.g.
-- the Oni Shogun's taiko track), the world music fades out and the boss track plays; it fades back after the fight
do
	local bossTrack: Sound? = nil
	local function refresh()
		local name = RS:GetAttribute("BossActive") == true and RS:GetAttribute("BossMusic") or nil
		if name == "" then
			name = nil
		end
		if name and not bossTrack then
			bossTrack = Sounds.loop(name, SoundService)
			if bossTrack then
				local v = bossTrack.Volume
				bossTrack.Volume = 0
				bossTrack:Play()
				TweenService:Create(bossTrack, TweenInfo.new(2), { Volume = v }):Play()
			end
			if music then
				TweenService:Create(music, TweenInfo.new(1.5), { Volume = 0 }):Play()
			end
		elseif not name and bossTrack then
			local t = bossTrack
			bossTrack = nil
			TweenService:Create(t, TweenInfo.new(2.5), { Volume = 0 }):Play()
			task.delay(2.6, function()
				t:Destroy()
			end)
			if music then
				local def = Sounds.IDS[if isLobby then "MusicLobby" else "MusicGame"]
				TweenService:Create(music, TweenInfo.new(3), { Volume = def and def.volume or 0.18 }):Play()
			end
		end
	end
	RS:GetAttributeChangedSignal("BossActive"):Connect(refresh)
	RS:GetAttributeChangedSignal("BossMusic"):Connect(refresh)
	refresh()
end

-- UI clicks ----------------------------------------------------------------------------------------------------------
local lastClick = 0
local function hook(b: Instance)
	if b:IsA("GuiButton") then
		b.Activated:Connect(function()
			local now = os.clock()
			if now - lastClick > 0.05 then
				lastClick = now
				Sounds.play("Click", { pitch = 0.95 + math.random() * 0.1 })
			end
		end)
	end
end
local playerGui = player:WaitForChild("PlayerGui")
for _, d in playerGui:GetDescendants() do
	hook(d)
end
playerGui.DescendantAdded:Connect(hook)

if not isLobby then
	-- erasing: brush loop, louder while the bucket is filling ---------------------------------------------------------
	local brush = Sounds.loop("Erase", SoundService)
	local brushVolume = brush and brush.Volume or 0
	local lastDust = player:GetAttribute("Dust") or 0
	local lastErase = 0
	player:GetAttributeChangedSignal("Dust"):Connect(function()
		local d = player:GetAttribute("Dust") or 0
		if d > lastDust then
			lastErase = os.clock()
		end
		lastDust = d
	end)
	if brush then
		brush.Volume = 0
		brush:Play()
		RunService.Heartbeat:Connect(function(dt)
			local want = if os.clock() - lastErase < 0.25 then brushVolume else 0
			brush.Volume += (want - brush.Volume) * math.min(1, dt * 12)
		end)
	end

	-- board clean fanfare
	local clean = remotes:FindFirstChild("BoardClean")
	if clean then
		(clean :: RemoteEvent).OnClientEvent:Connect(function()
			Sounds.play("Fanfare")
		end)
	end

	-- upgrades: a level went up (not while the save is loading)
	local C = require(RS.Shared.Config)
	local ready = false
	task.delay(8, function()
		ready = true
	end)
	for _, u in C.Upgrades do
		local last = player:GetAttribute(u.id) or 0
		player:GetAttributeChangedSignal(u.id):Connect(function()
			local v = player:GetAttribute(u.id) or 0
			if ready and v > last then
				Sounds.play("Upgrade")
			end
			last = v
		end)
	end

	-- jetpacks: an engine loop on each flame nozzle while it burns (everyone's, 3D)
	local function watchFlame(e: Instance)
		if not e:IsA("ParticleEmitter") or e.Name ~= "Flame" or not e.Parent then
			return
		end
		local s = Sounds.loop("Jet", e.Parent, 0.18)
		if not s then
			return
		end
		s.PlaybackSpeed = 1.35
		local function update()
			if e.Enabled then
				s:Play()
			else
				s:Stop()
			end
		end
		e:GetPropertyChangedSignal("Enabled"):Connect(update)
		update()
	end
	local function watchCharacter(ch: Model)
		for _, d in ch:GetDescendants() do
			watchFlame(d)
		end
		ch.DescendantAdded:Connect(watchFlame)
	end
	local function watchPlayer(p: Player)
		if p.Character then
			watchCharacter(p.Character)
		end
		p.CharacterAdded:Connect(watchCharacter)
	end
	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end
	Players.PlayerAdded:Connect(watchPlayer)
end

-- notices: coins for cash, a low click for warnings ----------------------------------------------------------------------
local lastCoins = 0
local function onNotice(_text: any, kind: any)
	if kind == "cash" then
		local now = os.clock()
		if now - lastCoins > 0.15 then
			lastCoins = now
			Sounds.play("Coins", { pitch = 0.95 + math.random() * 0.15 })
		end
	elseif kind == "warn" then
		Sounds.play("Click", { pitch = 0.55, volume = 1.3 })
	end
end
local notify = remotes:FindFirstChild("Notify")
if notify then
	(notify :: RemoteEvent).OnClientEvent:Connect(onNotice)
end
