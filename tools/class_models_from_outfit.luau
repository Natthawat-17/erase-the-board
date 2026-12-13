-- LOBBY (Edit): rebuild the class-window preview model of the classes listed below from the WORN outfit pieces
-- (ServerStorage.ETBAssets.ClassOutfit), so the preview matches what players wear (Void Eraser: staff in the left hand).
-- ReplicatedStorage.ClassModels convention: feet at y 0, front = -Z (the same frame as the pieces' Offset attribute).
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local CLASSES = { "VoidEraser" }
local source = SS.ETBAssets.ClassOutfit
local models = RS:FindFirstChild("ClassModels")
assert(models, "ClassModels missing (build_lobby.luau)")
local done = {}
for _, id in CLASSES do
	local old = models:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = id
	local prefix = "Out_" .. id .. "_"
	for _, piece in source:GetChildren() do
		if piece:IsA("MeshPart") and piece.Name:sub(1, #prefix) == prefix then
			local c = piece:Clone()
			c.CFrame = piece:GetAttribute("Offset")
			c.Anchored = true
			c.CanCollide = false
			c.CanQuery = false
			c.CanTouch = false
			c.Material = if piece.Name:sub(-5) == "_Glow" then Enum.Material.Neon else Enum.Material.SmoothPlastic
			c.Parent = m
			if piece.Name == prefix .. "Torso" then
				m.PrimaryPart = c
			end
		end
	end
	m.Parent = models
	table.insert(done, id .. " (" .. #m:GetChildren() .. " pieces)")
end
return "preview models: " .. table.concat(done, ", ")
