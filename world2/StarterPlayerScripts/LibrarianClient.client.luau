-- GHOST LIBRARIAN on the client (made by Claude): the server only sends her root CFrame (model attribute "Root", ~12 a
-- second) and a mood; this script glides a smoothed root toward it and places every part each frame with
-- Shared/LibrarianRig: floating bob, swaying ghost tail, the magic book in front of her, the spell book orbiting her.
-- It also keeps the invisible weak-point ball (Hit_Book) on the book so BossClient's eraser ray finds it.
-- The boss bar, warnings, hits and knock-back are BossClient's (shared with Doodle Rex).

local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Rig = require(RS:WaitForChild("Shared"):WaitForChild("LibrarianRig"))

local model: Model? = nil
local parts: { [string]: BasePart } = {}
local hitBook: BasePart? = nil
local smooth: CFrame? = nil

local function attach(m: Instance)
	-- only the live boss (LibrarianServer sets "S"); a loose copy of the model in Workspace is ignored
	if m.Name ~= "GhostLibrarian" or not m:IsA("Model") or m:GetAttribute("S") == nil then
		return
	end
	local found: { [string]: BasePart } = {}
	for _, n in { "Ghost_Body", "Ghost_Wisp", "Ghost_Glow", "Ghost_Book", "Ghost_BookGlow", "Ghost_BookOpen" } do
		local p = m:WaitForChild(n, 10)
		if p and p:IsA("BasePart") then
			found[n] = p
		end
	end
	local hb = m:WaitForChild("Hit_Book", 10) :: BasePart?
	if not m.Parent then
		return
	end
	model, parts, hitBook, smooth = m, found, hb, nil
end

for _, c in workspace:GetChildren() do
	task.spawn(attach, c)
end
workspace.ChildAdded:Connect(function(c)
	task.spawn(attach, c)
end)
workspace.ChildRemoved:Connect(function(c)
	if c == model then
		model = nil
		parts = {}
		hitBook = nil
	end
end)

RunService.RenderStepped:Connect(function(dt)
	local m = model
	if not m or not m.Parent then
		return
	end
	local target = m:GetAttribute("Root")
	if typeof(target) ~= "CFrame" then
		return
	end
	-- glide toward the latest root from the server (it arrives in steps)
	smooth = if smooth then smooth:Lerp(target, 1 - math.exp(-dt * 9)) else target
	local cfs = Rig.place(smooth :: CFrame, workspace:GetServerTimeNow(), m:GetAttribute("Mood"))
	for name, cf in cfs do
		local p = parts[name]
		if p then
			p.CFrame = cf
		end
	end
	if hitBook and cfs.Ghost_BookOpen then
		hitBook.CFrame = CFrame.new(cfs.Ghost_BookOpen.Position)
	end
end)
