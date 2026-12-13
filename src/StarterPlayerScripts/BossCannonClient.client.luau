-- GIANT FAN (2026-12-01, Claude): when INKTOPUS comes the server swaps the cannon for workspace.GiantFan. The bar + sign
-- follow it (RS WeaponName), the BLADES spin here (RS FanSpin rev/s, smoothed), its motor hums faster with the spin, and
-- while RS FanBlow is on, wind streaks + white puffs shoot out of the fan toward the boss.
-- ERASER CANNON HUD (made by Claude, 2026-12-01). See BossServer "ERASER CANNON FIGHT" (bosses with cannon = true).
-- While such a boss is up (RS attribute CannonFight):
--   * the player's own HP bar right under the boss bar (Roblox's own health bar is hidden then)
--   * the cannon charge bar under it ("ERASER CANNON 45%", RS attribute CannonCharge 0..1), glowing when full
--   * a sign over the cannon: "POUR INK HERE" + charge %, and a hint when your bucket has ink in it

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold)
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.fromRGB(20, 22, 32)

local PHONE = false
do
	local cam = workspace.CurrentCamera
	local t0 = os.clock()
	while (not cam or cam.ViewportSize.Y < 100) and os.clock() - t0 < 3 do
		task.wait(0.1)
		cam = workspace.CurrentCamera
	end
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	PHONE = vp.Y < 540 or vp.X < 900
end

local gui = Instance.new("ScreenGui")
gui.Name = "BossCannon"
gui.ResetOnSpawn = false
gui.DisplayOrder = 14
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(o: Instance)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = o
end
local function stroke(o: Instance, t: number, col: Color3): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = t
	s.Color = col
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = o
	return s
end
local function textL(parent: Instance, size: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.TextSize = size
	l.TextColor3 = WHITE
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.5)
	l.Size = UDim2.fromScale(1, 1)
	l.ZIndex = 3
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.Color = BLACK
	s.Parent = l
	l.Parent = parent
	return l
end
local function bar(name: string, w: number, h: number, a: Color3, b: Color3): (Frame, Frame, UIGradient, TextLabel, UIStroke)
	local back = Instance.new("Frame")
	back.Name = name
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.Size = UDim2.fromOffset(w, h)
	back.BackgroundColor3 = Color3.fromRGB(28, 22, 40)
	back.Parent = gui
	corner(back)
	local st = stroke(back, 3, BLACK)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = WHITE
	fill.Parent = back
	corner(fill)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(a, b)
	g.Parent = fill
	return back, fill, g, textL(back, if PHONE then 13 else 15), st
end

local W = if PHONE then 210 else 280
local H = if PHONE then 16 else 20
local hpBack, hpFill, hpGrad, hpL = bar("MyHp", W, H, Color3.fromRGB(140, 255, 120), Color3.fromRGB(40, 190, 70))
local cBack, cFill, _, cL, cStroke = bar("Cannon", W, H, Color3.fromRGB(255, 150, 200), Color3.fromRGB(150, 60, 220))

-- sign over the cannon
local cannon = workspace:WaitForChild("EraserCannon", 20)
local hit = cannon and cannon:WaitForChild("Hit", 20) :: BasePart?
local sign: BillboardGui? = nil
local signTop: TextLabel, signSub: TextLabel
if hit then
	sign = Instance.new("BillboardGui")
	sign.Name = "CannonSign"
	sign.Adornee = hit
	sign.Size = UDim2.fromOffset(260, 90)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 13, 0)
	sign.MaxDistance = 160
	sign.LightInfluence = 0
	sign.Enabled = false
	sign.Parent = gui
	signTop = textL(sign, 26)
	signTop.Size = UDim2.fromScale(1, 0.55)
	signTop.Position = UDim2.fromScale(0.5, 0.3)
	signTop.TextColor3 = Color3.fromRGB(255, 170, 210)
	signTop.Text = "ERASER CANNON"
	signSub = textL(sign, 20)
	signSub.Size = UDim2.fromScale(1, 0.45)
	signSub.Position = UDim2.fromScale(0.5, 0.78)
end

-- GIANT FAN: spinning blades, motor hum, wind
local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local fanSeen: Model? = nil
local bladeHome: CFrame? = nil
local spin, angle = 0, 0
local motor: Sound? = nil
local windPart: Part? = nil
local streaks: ParticleEmitter? = nil
local puffs: ParticleEmitter? = nil
local function makeWind(): Part
	local p = Instance.new("Part")
	p.Name = "FanWindFX"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(24, 24, 1)
	p.Parent = workspace
	local kp = NumberSequenceKeypoint.new
	local s = Instance.new("ParticleEmitter")
	s.Name = "Streaks"
	s.EmissionDirection = Enum.NormalId.Front
	s.Orientation = Enum.ParticleOrientation.VelocityParallel
	s.Color = ColorSequence.new(Color3.fromRGB(235, 250, 255))
	s.LightEmission = 1
	s.Size = NumberSequence.new({ kp(0, 1.3), kp(1, 0.7) })
	s.Squash = NumberSequence.new(-4.5)
	s.Transparency = NumberSequence.new({ kp(0, 1), kp(0.12, 0.05), kp(0.8, 0.25), kp(1, 1) })
	s.Lifetime = NumberRange.new(0.9, 1.2)
	s.Speed = NumberRange.new(120, 170)
	s.SpreadAngle = Vector2.new(6, 6)
	s.Rate = 220
	s.Enabled = false
	s.Parent = p
	local f = Instance.new("ParticleEmitter")
	f.Name = "Puffs"
	f.EmissionDirection = Enum.NormalId.Front
	f.Texture = "rbxasset://textures/particles/smoke_main.dds"
	f.Color = ColorSequence.new(Color3.fromRGB(240, 248, 255))
	f.Size = NumberSequence.new({ kp(0, 7), kp(1, 22) })
	f.Transparency = NumberSequence.new({ kp(0, 1), kp(0.2, 0.45), kp(1, 1) })
	f.Lifetime = NumberRange.new(1, 1.4)
	f.Speed = NumberRange.new(90, 130)
	f.SpreadAngle = Vector2.new(10, 10)
	f.RotSpeed = NumberRange.new(-90, 90)
	f.Rate = 45
	f.Enabled = false
	f.Parent = p
	streaks, puffs = s, f
	return p
end
local function fanStep(dt: number)
	local fan = workspace:FindFirstChild("GiantFan") :: Model?
	local blades = fan and fan:FindFirstChild("Blades") :: Model?
	if fan ~= fanSeen then
		fanSeen = fan
		bladeHome = blades and blades:GetPivot()
		angle = 0
		if motor then
			motor:Destroy()
			motor = nil
		end
		if blades and Sounds.IDS.FanMotor then
			local s = Instance.new("Sound")
			s.SoundId = "rbxassetid://" .. Sounds.IDS.FanMotor.id
			s.Looped = true
			s.Volume = 0
			s.RollOffMinDistance, s.RollOffMaxDistance = 30, 300
			s.Parent = blades.PrimaryPart or blades:FindFirstChildWhichIsA("BasePart")
			s:Play()
			motor = s
		end
	end
	local want = if fan then RS:GetAttribute("FanSpin") or 0 else 0
	spin += (want - spin) * math.min(1, dt * 1.5)
	if blades and bladeHome then
		angle = (angle + spin * 2 * math.pi * dt) % (2 * math.pi)
		blades:PivotTo(bladeHome * CFrame.Angles(0, 0, angle))
	end
	if motor then
		motor.Volume = Sounds.IDS.FanMotor.volume * math.clamp(spin / 3, 0, 1.6)
		motor.PlaybackSpeed = 0.7 + math.min(spin, 6) * 0.12
	end
	local blowing = fan ~= nil and RS:GetAttribute("FanBlow") == true
	if blowing then
		local hit = fan:FindFirstChild("Hit") :: BasePart?
		local nz = hit and hit:FindFirstChild("Nozzle") :: Attachment?
		if nz then
			windPart = windPart or makeWind()
			local from = nz.WorldPosition
			local to = Vector3.new(from.X, math.max(8, from.Y - 12), 16)
			;(windPart :: Part).CFrame = CFrame.lookAt(from, to)
		end
	end
	if streaks and puffs and streaks.Enabled ~= blowing then -- (writing Rate every frame would reset the emitters)
		streaks.Enabled = blowing
		puffs.Enabled = blowing
	end
end

local hidCore = false
RunService.RenderStepped:Connect(function(dt)
	fanStep(dt)
	local active = RS:GetAttribute("BossActive") == true and RS:GetAttribute("CannonFight") == true
	gui.Enabled = active
	if active ~= hidCore then
		hidCore = active
		pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, not active)
		end)
	end
	if sign then
		sign.Enabled = active
	end
	if not active then
		return
	end
	-- just under the boss bar (BossClient: 44% wide, aspect 6.2, 1.5% from the top, capped at 10% high)
	local s = gui.AbsoluteSize
	local y = math.floor(0.015 * s.Y + math.min(0.44 * s.X / 6.2, 0.1 * s.Y) + 4)
	hpBack.Position = UDim2.new(0.5, 0, 0, y)
	cBack.Position = UDim2.new(0.5, 0, 0, y + H + 6)

	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		local f = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		hpFill.Size = UDim2.fromScale(f, 1)
		hpFill.Visible = f > 0
		hpGrad.Color = if f > 0.5 then ColorSequence.new(Color3.fromRGB(140, 255, 120), Color3.fromRGB(40, 190, 70))
			elseif f > 0.25 then ColorSequence.new(Color3.fromRGB(255, 225, 90), Color3.fromRGB(230, 150, 30))
			else ColorSequence.new(Color3.fromRGB(255, 110, 110), Color3.fromRGB(200, 30, 50))
		hpL.Text = "YOU  " .. math.ceil(hum.Health) .. " / " .. math.floor(hum.MaxHealth)
	end

	local c = math.clamp(RS:GetAttribute("CannonCharge") or 0, 0, 1)
	cFill.Size = UDim2.fromScale(c, 1)
	cFill.Visible = c > 0
	local pct = math.floor(c * 100)
	local wname = RS:GetAttribute("WeaponName") or "ERASER CANNON"
	cL.Text = wname .. "  " .. pct .. "%"
	local glow = c >= 1 or (os.clock() % 1 < 0.5 and (player:GetAttribute("Dust") or 0) > 0)
	cStroke.Color = if glow then Color3.fromRGB(255, 225, 70) else BLACK
	if sign then
		local n = RS:GetAttribute("CannonCount") or 0
		if n > 0 then -- the 3-2-1 before a shot
			signTop.Text = tostring(n)
			signTop.TextSize = 60
			signTop.TextColor3 = Color3.fromRGB(255, 225, 70)
		else
			signTop.Text = wname
			signTop.TextSize = 26
			signTop.TextColor3 = Color3.fromRGB(255, 170, 210)
		end
		signSub.Text = if (player:GetAttribute("Dust") or 0) > 0 then "POUR YOUR INK HERE!  " .. pct .. "%" else "pour ink here  " .. pct .. "%"
		signSub.TextColor3 = if (player:GetAttribute("Dust") or 0) > 0 then Color3.fromRGB(255, 225, 70) else WHITE
		local fan = workspace:FindFirstChild("GiantFan")
		local fh = fan and fan:FindFirstChild("Hit") :: BasePart?
		sign.Adornee = fh or hit
		local top = if fh then fh.Size.Y / 2 + 4 else 13
		sign.StudsOffsetWorldSpace = Vector3.new(0, top + math.sin(os.clock() * 2) * 0.3, 0)
	end
end)

