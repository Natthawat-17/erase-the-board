-- Kitsune preview (made by Claude), STUDIO ONLY: type /kitsune in the chat -> she stands in the courtyard,
-- again -> she walks in a circle, again -> she leaves. Delete this when the real fight (KitsuneServer) exists.
if not game:GetService("RunService"):IsStudio() then
	return
end
local SCALE = 2.8 -- template ~53 studs to the ear tips -> ~150, the same as the Oni Shogun
local CENTRE, RADIUS, SPEED = Vector3.new(0, 2, 20), 85, 28.5 -- SPEED matches the Walk clip, so the feet don't slide
local HOME = CFrame.lookAt(Vector3.new(0, 2, -60), Vector3.new(0, 2, 100))
local model
local step = 0

local function next()
	step = (step + 1) % 3
	if step == 0 then
		if model then
			model:Destroy()
			model = nil
		end
		return
	end
	if step == 1 then
		model = game:GetService("ServerStorage").Kitsune:Clone()
		model.Name = "KitsunePreview"
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		model:ScaleTo(SCALE)
		model:PivotTo(HOME)
		model:SetAttribute("S", SCALE)
		model:SetAttribute("Clip", "Idle")
		model.Parent = workspace
		model:AddTag("KitsuneRig")
		return
	end
	local m, a = model, -math.pi / 2
	m:SetAttribute("Clip", "Walk")
	task.spawn(function()
		while m.Parent and step == 2 do
			a += SPEED / RADIUS * task.wait(0.05)
			local p = CENTRE + Vector3.new(math.cos(a), 0, math.sin(a)) * RADIUS
			m:SetAttribute("Root", CFrame.lookAlong(p, Vector3.new(-math.sin(a), 0, math.cos(a))))
		end
	end)
end

local cmd = Instance.new("TextChatCommand")
cmd.Name = "KitsunePreview"
cmd.PrimaryAlias = "/kitsune"
cmd.Triggered:Connect(next)
cmd.Parent = game:GetService("TextChatService")
local ev = Instance.new("BindableEvent") -- for tests
ev.Name = "Next"
ev.Event:Connect(next)
ev.Parent = script
