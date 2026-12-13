-- roblox-sfx: create every candidate Sound. Generated, do not hand-edit.
local SoundService = game:GetService("SoundService")

local root = SoundService:FindFirstChild("SFXProbe")
if not root then
	root = Instance.new("Folder")
	root.Name = "SFXProbe"
	root.Parent = SoundService
end
root:ClearAllChildren()

local SPEC = {
	{ role = "ShogunSlash", ids = { 114127459807033, 93117037999803, 86260983935758, 87270439466820, 138425614669450, 73153901018858 } },
	{ role = "ShogunImpact", ids = { 109675024264804, 112202125509911, 93864237211566, 7130144078, 111838067323986, 85347293874931 } },
	{ role = "Taiko", ids = { 125318004836003, 1846877059, 99905648915147, 137586366522483, 92245187249918, 9043803809 } },
	{ role = "InkSplash", ids = { 18643948042, 9126173160, 9126173489, 9126173406, 9126173487, 9114190884 } },
	{ role = "Stomp", ids = { 103446626057429, 75950291784893, 129644772431600, 87982215308673, 90434158637533, 100495090995872 } },
	{ role = "OniRoar", ids = { 133651202885353, 116576934219692, 110716346002611, 135109687089247, 9113980319, 130316465772004 } },
	{ role = "Gong", ids = { 9114630316, 134674159296168, 9114630613, 98572480937443, 9114630421, 92089247804481 } },
}

local made = 0
for _, role in ipairs(SPEC) do
	local folder = Instance.new("Folder")
	folder.Name = role.role
	folder.Parent = root
	for _, id in ipairs(role.ids) do
		local s = Instance.new("Sound")
		s.Name = tostring(id)
		s.SoundId = "rbxassetid://" .. tostring(id)
		s.Volume = 0
		s.Parent = folder
		made += 1
	end
end

return string.format("created %d sounds across %d roles", made, #SPEC)
