local ids = {9125404796, 9125703162, 1837830639, 1837830248, 9114224721, 9113980319, 9114630316, 9046674761, 9046674561, 87270439466820}
local f = game:GetService("SoundService"):FindFirstChild("SfxProbe2") or Instance.new("Folder")
f.Name = "SfxProbe2"; f.Parent = game:GetService("SoundService")
for _, id in ids do
  if not f:FindFirstChild(tostring(id)) then
    local s = Instance.new("Sound"); s.Name = tostring(id); s.SoundId = "rbxassetid://" .. id; s.Volume = 0; s.Parent = f
  end
end
return "created " .. #f:GetChildren()
