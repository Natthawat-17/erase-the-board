-- Run in Edit mode in the LOBBY (after importing models/fbx/ClassOutfits.fbx; it lands in Workspace as "ClassOutfits").
-- Turns the import into ServerStorage.ETBAssets.ClassOutfit: every piece gets an Offset attribute (its place relative to the FBX
-- origin = the class-local origin: feet at 0, facing -Z), a clean pivot, the class palette texture and no collision.
-- The game place gets the same pieces from tools/copy_outfits.luau (same mesh ids).
local SS = game:GetService("ServerStorage")
local assets = SS:FindFirstChild("ETBAssets")
assert(assets, "ETBAssets missing")
local fresh = workspace:FindFirstChild("ClassOutfits")
assert(fresh, "import models/fbx/ClassOutfits.fbx first")
local old = assets:FindFirstChild("ClassOutfit")
if old then
	old:Destroy()
end
local PALETTE = "rbxassetid://115088728318740"
local folder = Instance.new("Model")
folder.Name = "ClassOutfit"
local n = 0
for _, piece in fresh:GetChildren() do
	if piece:IsA("MeshPart") then
		-- piece relative to the FBX origin. The import's origin frame is turned (FBX Z-up: rotation -90 about X); the meshes
		-- themselves are upright, so undo that turn: keep only the position, expressed in an upright frame
		local o = piece.PivotOffset:Inverse()
		piece:SetAttribute("Offset", CFrame.new(o.Rotation:Inverse() * o.Position))
		piece.PivotOffset = CFrame.new()
		piece.Anchored = true
		piece.CanCollide = false
		piece.CanQuery = false
		piece.CanTouch = false
		piece.TextureID = PALETTE
		piece.Parent = folder
		n += 1
	end
end
folder.Parent = assets
fresh:Destroy()
return "ClassOutfit built with " .. n .. " pieces"
