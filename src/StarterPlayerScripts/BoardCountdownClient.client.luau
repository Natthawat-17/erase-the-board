-- BOARD RESET COUNTDOWN (Claude, 2026-12-05, user): after a board is 100% clean, a big "NEW BOARD IN 10..1"
-- shows at the top of the screen. BoardServer sets ReplicatedStorage attribute "BoardResetAt<zone>" =
-- server time of the reset, and clears it (nil) when the new board appears.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)

local gui = Instance.new("ScreenGui")
gui.Name = "BoardCountdown"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local holder = Instance.new("Frame")
holder.Name = "Holder"
holder.BackgroundTransparency = 1
holder.AnchorPoint = Vector2.new(0.5, 0)
holder.Position = UDim2.new(0.5, 0, 0, 120)
holder.Size = UDim2.fromOffset(420, 64)
holder.Parent = gui
local scale = Instance.new("UIScale")
scale.Parent = holder

local function label(name: string, text: string, x: number, w: number, size: number, col: Color3, ax: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.Text = text
	l.TextSize = size
	l.TextColor3 = col
	l.AnchorPoint = Vector2.new(ax, 0.5)
	l.Position = UDim2.new(0.5, x, 0.5, 0)
	l.Size = UDim2.new(0, w, 1, 0)
	l.TextXAlignment = if ax == 1 then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	l.Parent = holder
	local st = Instance.new("UIStroke")
	st.Thickness = if size >= 50 then 5 else 4
	st.Color = Color3.new(0, 0, 0)
	st.LineJoinMode = Enum.LineJoinMode.Bevel
	st.Parent = l
	return l
end
-- one line right under the BOARD % bar, so it never covers the BOARD CLEAN results window
local title = label("Title", "NEW BOARD IN", 40, 300, 34, Color3.new(1, 1, 1), 1)
local num = label("Num", "10", 52, 90, 60, Color3.fromHex("FFE600"), 0)
local numScale = Instance.new("UIScale")
numScale.Parent = num

local function tick(n: number)
	numScale.Scale = 1.45
	TweenService:Create(numScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	num.TextColor3 = if n <= 3 then Color3.fromHex("FF3B3B") else Color3.fromHex("FFE600")
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	s.Volume = if n <= 3 then 0.7 else 0.4
	s.PlaybackSpeed = if n <= 3 then 1.25 else 1
	SoundService:PlayLocalSound(s)
	s:Destroy()
end

local function fit()
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	scale.Scale = if vp.Y < 500 then 0.5 else math.clamp(vp.Y / 720, 0.6, 1.2)
	-- right under the BOARD % bar
	holder.Position = UDim2.new(0, vp.X / 2, 0, if vp.Y < 500 then 24 else 62)
end

local running = 0
local function watch()
	running += 1
	local id = running
	local resetAt: number? = nil
	for name, v in RS:GetAttributes() do
		if name:sub(1, 12) == "BoardResetAt" and typeof(v) == "number" then
			resetAt = if resetAt then math.min(resetAt, v) else v
		end
	end
	if not resetAt then
		gui.Enabled = false
		return
	end
	fit()
	gui.Enabled = true
	task.spawn(function()
		local last = -1
		while id == running do
			local left = math.ceil((resetAt :: number) - workspace:GetServerTimeNow())
			if left <= 0 then
				num.Text = "0"
				break
			end
			if left ~= last then
				last = left
				num.Text = tostring(left)
				tick(left)
			end
			task.wait(0.05)
		end
		task.wait(1.5) -- safety: hide even if the attribute is never cleared
		if id == running then
			gui.Enabled = false
		end
	end)
end

RS.AttributeChanged:Connect(function(name: string)
	if name:sub(1, 12) == "BoardResetAt" then
		watch()
	end
end)
watch()
