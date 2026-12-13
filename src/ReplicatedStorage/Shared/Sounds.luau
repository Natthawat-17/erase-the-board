-- Sound library (client side). All sounds are free, licensed Roblox library audio:
--   music by APM Music (APMOfficial), effects by Pro Sound Effects (ProSoundEffects), UI click by AmbientSorcery.
-- Sounds.play(name, { volume?, pitch?, at? (BasePart/Attachment for 3D) }) -> Sound   (one-shot, cleaned up after)
-- Sounds.loop(name, parent?, volume?) -> Sound   (looped, you stop/destroy it)
-- To swap a sound: change its id below.

local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local Sounds = {}

Sounds.IDS = {
	-- music (APM Music)
	MusicLobby = { id = 9044717069, volume = 0.22 }, -- "Higher Ground (b)": sunny, glossy dance pop
	MusicGame = { id = 1841134029, volume = 0.18 }, -- "Out To Play": playful, light (classroom)
	-- UI
	Click = { id = 88442833509532, volume = 0.45 }, -- ui-simple-button-click
	-- gameplay (Pro Sound Effects)
	Erase = { id = 9117187117, volume = 0.35 }, -- Paint Canvas dry brush strokes (looped while erasing)
	Coins = { id = 9113849492, volume = 0.35 }, -- coins jingle (cash in)
	Whoosh = { id = 9120718279, volume = 0.5 }, -- fast whoosh (skills, windows)
	Zap = { id = 9116275998, volume = 0.45 }, -- quick electrical burst (Overclock)
	Thunder = { id = 9116277954, volume = 0.7 }, -- big electrical burst (Black Hole implosion)
	Rumble = { id = 9112795583, volume = 0.6 }, -- deep hollow rumble (Black Hole)
	Jet = { id = 9119386571, volume = 0.3 }, -- spacecraft engine (jetpack, looped)
	-- stings (APM Music)
	Fanfare = { id = 1840076509, volume = 0.6 }, -- "Through the Roof (sting)": board clean / spin reveal
	Upgrade = { id = 115475565309914, volume = 0.5 }, -- "Roll With The Punches (Sting)": upgrade bought / equipped
	-- World 3 boss ONI SHOGUN (picked by Claude with the roblox-sfx skill, measured in Studio 2026-11-26)
	MusicShogun = { id = 9046674761, volume = 0.3 }, -- APM "Taiko Thunderstorm--Underscore" (147 s, boss fight music)
	ShogunSlash = { id = 87270439466820, volume = 0.7 }, -- "JAGO_sword_fastswing_03" by AceWolf720 (0.8 s)
	ShogunBoom = { id = 1837830248, volume = 0.8 }, -- APM "BOOM-Deep Boom 09" (3.8 s): sword lands, landing
	ShogunStomp = { id = 9125404796, volume = 0.7 }, -- PSE "Boomy Footsteps Giant Thumpy Dinosaur" (9 s): charge run
	InkSplash = { id = 9125703162, volume = 0.6 }, -- PSE "Mud Puddle Splash Shallow Water Impacts" (0.8 s)
	OniRoar = { id = 9113980319, volume = 0.7 }, -- PSE "Creature Mix Giant Crab Monster Roar Growl 1" (3.1 s)
	Gong = { id = 9114630316, volume = 0.7 }, -- PSE "Gong Hit Resonant Trail 1" (7 s): defeat
	Earthquake = { id = 9114224721, volume = 0.6 }, -- PSE "Earthquake Explosion 1" (6.1 s): phase change
	FanWind = { id = 137418155440140, volume = 0.6 }, -- "WX_Wind_Gust_Strong_02" by MSDLF (6.7 s): GIANT FAN blow
	FanMotor = { id = 7577997753, volume = 0.3 }, -- "Fan Loop" by Wayyllon (5.5 s, looped): GIANT FAN motor
}

local function make(name: string): Sound?
	local def = Sounds.IDS[name]
	if not def then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = "rbxassetid://" .. def.id
	s.Volume = def.volume
	return s
end

function Sounds.play(name: string, opts: { volume: number?, pitch: number?, at: Instance? }?): Sound?
	local s = make(name)
	if not s then
		return nil
	end
	local o = opts or {}
	if o.volume then
		s.Volume *= o.volume
	end
	if o.pitch then
		s.PlaybackSpeed = o.pitch
	end
	if o.at then
		s.RollOffMaxDistance = 160
		s.RollOffMinDistance = 12
		s.Parent = o.at
	else
		s.Parent = SoundService
	end
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	Debris:AddItem(s, 30)
	return s
end

function Sounds.loop(name: string, parent: Instance?, volume: number?): Sound?
	local s = make(name)
	if not s then
		return nil
	end
	s.Looped = true
	if volume then
		s.Volume = volume
	end
	if parent and not parent:IsA("SoundService") then
		s.RollOffMaxDistance = 120
		s.RollOffMinDistance = 10
	end
	s.Parent = parent or SoundService
	return s
end

return Sounds
