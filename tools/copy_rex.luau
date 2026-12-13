-- GAME place: build ServerStorage.ETBAssets.DoodleRex (the boss model: 14 sculpted mesh pieces from the T-rex rig made by the user).
-- Pieces only; the joints live in Shared/RexRig (the boss is animated from code, no animation asset needed).
local AS = game:GetService("AssetService")
local assets = game.ServerStorage:FindFirstChild("ETBAssets")
assert(assets, "ETBAssets missing")
local old = assets:FindFirstChild("DoodleRex")
if old then old:Destroy() end
local model = Instance.new("Model")
model.Name = "DoodleRex"
local P = {
{'Body','rbxassetid://134013993599075',Vector3.new(3.8880,5.8005,5.0966),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'Neck','rbxassetid://107034712182789',Vector3.new(3.0515,3.5533,3.3441),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'Head','rbxassetid://135686218194082',Vector3.new(4.6476,5.8313,5.2011),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'Jaw','rbxassetid://138567885462238',Vector3.new(3.7282,2.2911,4.1302),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'WeakPoint','rbxassetid://122470260461955',Vector3.new(4.3488,0.9076,0.9076),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'LeftArm','rbxassetid://94384385285623',Vector3.new(1.7379,2.8887,2.8911),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'RightArm','rbxassetid://102420734827172',Vector3.new(1.7379,2.8887,2.8911),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'LeftLeg','rbxassetid://125052538310096',Vector3.new(2.8142,5.3786,4.1728),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'RightLeg','rbxassetid://70991654398804',Vector3.new(2.8142,5.3786,4.1728),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'Tail_01','rbxassetid://76122203903631',Vector3.new(2.9187,3.5459,3.6942),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'Tail_02','rbxassetid://100952233845649',Vector3.new(2.0775,2.4775,2.6614),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'Tail_03','rbxassetid://115284730843483',Vector3.new(1.3643,1.7758,3.3771),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'TailWeakPoint','rbxassetid://92457221124527',Vector3.new(2.1816,0.9076,0.9076),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
{'BackWeakPoint','rbxassetid://119946878447884',Vector3.new(4.0284,0.9076,0.9076),Color3.new(0.6392,0.6353,0.6471),0,'rbxassetid://86622051003314'},
}
local n, bad = 0, {}
for _, d in P do
	local ok, mp = pcall(function()
		return AS:CreateMeshPartAsync(d[2])
	end)
	if ok then
		mp.Name = d[1]
		mp.Size = d[3]
		mp.Color = d[4]
		mp.Transparency = d[5]
		mp.TextureID = d[6]
		mp.Anchored = true
		mp.CanCollide = false
		mp.CanQuery = false
		mp.CanTouch = false
		mp.CastShadow = true
		mp.Parent = model
		n += 1
	else
		table.insert(bad, d[1] .. ":" .. tostring(mp))
	end
end
local root = Instance.new("Part")
root.Name = "RootPart"
root.Size = Vector3.new(1, 1, 1)
root.Transparency = 1
root.Anchored = true
root.CanCollide = false
root.CanQuery = false
root.CanTouch = false
root.Parent = model
model.PrimaryPart = root
model.Parent = assets
return n .. " pieces " .. table.concat(bad, "; ")
