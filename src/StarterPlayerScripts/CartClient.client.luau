-- Sitting pose while riding the Cleaner Cart (CartServer welds a model named "RidingCart" into the
-- character). Uses the sit animation from the character's default Animate script.

local Players = game:GetService("Players")
local player = Players.LocalPlayer

local function watch(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local animator = humanoid:WaitForChild("Animator") :: Animator
	local track: AnimationTrack? = nil

	local function sitAnimation(): Animation?
		local animate = character:FindFirstChild("Animate")
		local sit = animate and animate:FindFirstChild("sit")
		return sit and sit:FindFirstChildOfClass("Animation")
	end

	character.ChildAdded:Connect(function(c)
		if c.Name == "RidingCart" then
			local anim = sitAnimation()
			if anim then
				track = animator:LoadAnimation(anim)
				track.Priority = Enum.AnimationPriority.Action
				track.Looped = true
				track:Play()
			end
		end
	end)
	character.ChildRemoved:Connect(function(c)
		if c.Name == "RidingCart" and track then
			track:Stop()
			track = nil
		end
	end)
end

player.CharacterAdded:Connect(watch)
if player.Character then
	task.spawn(watch, player.Character)
end
