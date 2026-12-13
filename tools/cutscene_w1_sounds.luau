-- World 1 entry cutscene sounds (picked by the user 2026-11-26 from sfx/cutscene_w1/AUDITION.md)
local SS = game:GetService("SoundService")
if SS:FindFirstChild("CutsceneAudition") then SS.CutsceneAudition:Destroy() end
if SS:FindFirstChild("SFXProbe") then SS.SFXProbe:Destroy() end
local f = SS:FindFirstChild("CutsceneW1") or Instance.new("Folder")
f.Name = "CutsceneW1" f.Parent = SS f:ClearAllChildren()
local L = {
 {"Chalk", 9113781587, .7, false},
 {"ClockTick", 128707491647978, .8, false},
 {"Flicker", 116266785932124, .7, false},
 {"Growl", 129162115855106, .8, false},
 {"Boom", 9043340893, .8, false},
 {"Whoosh", 9126228631, .7, false},
 {"Sting", 137977737906734, .6, false},
 {"Music", 90676381101819, .4, true},
}
for _, e in ipairs(L) do
 local s = Instance.new("Sound") s.Name = e[1] s.SoundId = "rbxassetid://"..e[2] s.Volume = e[3] s.Looped = e[4] s.Parent = f
end
return #f:GetChildren()
