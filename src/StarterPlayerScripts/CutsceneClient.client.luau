--!strict
-- World 1 story entry cutscene (~18.4 s, first entry only; replayable via Admin "Replay cutscene").
-- 5-Act story introducing the Classroom, the Giant Whiteboard, Doodle Rex, Recycler & Shop, and the player's mission:
--   0.0 -  3.8 : Act 1 — Quiet classroom after hours, low glide down the desk aisle
--   3.8 -  7.4 : Act 2 — Rise over the desks to reveal the colossal inked whiteboard
--   7.4 - 11.8 : Act 3 — Lights flicker, Doodle Rex stalks to center, turns & ROARS (shake + boom), then darts away
--  11.8 - 15.6 : Act 4 — Lights snap back on, tour of the Ink Recycler (SELL) and Upgrades Shop (SHOP)
--  15.6 - 18.4 : Act 5 — Whoosh back behind the player facing the board, smooth handoff into Tutorial
-- CutsceneServer sets player attribute Intro = "pending"; we fire IntroDone at the end (or on skip).

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local UIS = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local pgui = player:WaitForChild("PlayerGui")

if game.PlaceId ~= 83431339801456 and not RunService:IsStudio() then
	return
end

-- wait for the server's answer
local t0 = os.clock()
while player:GetAttribute("Intro") == nil and os.clock() - t0 < 20 do
	task.wait(0.2)
end

local running = false
local function run()
	running = true

	-- black screen + hidden HUD right away so HUD never flashes before cutscene starts
	local hidden: { ScreenGui } = {}
	local hiding = true
	local function hideGui(g: Instance)
		if hiding and g:IsA("ScreenGui") and g.Name ~= "Cutscene" and g.Name ~= "LoadingScreen" and g.Enabled then
			g.Enabled = false
			table.insert(hidden, g)
		end
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "Cutscene"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.ResetOnSpawn = false
	gui.Parent = pgui

	local BAR = 0.13
	local function bar(top: boolean): Frame
		local f = Instance.new("Frame")
		f.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
		f.BorderSizePixel = 0
		f.Size = UDim2.fromScale(1, BAR)
		f.AnchorPoint = Vector2.new(0, if top then 0 else 1)
		f.Position = UDim2.fromScale(0, if top then 0 else 1)
		f.ZIndex = 2
		f.Parent = gui
		return f
	end
	local barTop, barBottom = bar(true), bar(false)

	local fade = Instance.new("Frame")
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	fade.BorderSizePixel = 0
	fade.Size = UDim2.fromScale(1, 1)
	fade.ZIndex = 5
	fade.Parent = gui

	for _, g in pgui:GetChildren() do
		hideGui(g)
	end
	local hideConn = pgui.ChildAdded:Connect(hideGui)

	-- hide Roblox CoreGui Backpack hotbar so the [1] Eraser slot never covers the subtitle bar
	local backpackWasEnabled = true
	pcall(function()
		backpackWasEnabled = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)

	local function abort()
		hiding = false
		hideConn:Disconnect()
		pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, backpackWasEnabled)
		end)
		gui:Destroy()
		for _, g in hidden do
			if g.Parent then
				g.Enabled = true
			end
		end
		running = false
	end

	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	while pgui:FindFirstChild("LoadingScreen") do
		task.wait(0.1)
	end

	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart", 10) :: BasePart
	if not hrp then
		abort()
		return
	end

	local sfxFolder = SoundService:WaitForChild("CutsceneW1", 10)
	local doneRemote = RS:WaitForChild("IntroDone", 10) :: RemoteEvent
	if not sfxFolder or not doneRemote then
		abort()
		return
	end
	pcall(function()
		ContentProvider:PreloadAsync(sfxFolder:GetChildren())
	end)

	local function snd(name: string): Sound?
		return sfxFolder:FindFirstChild(name) :: Sound?
	end
	local playing: { Sound } = {}
	local function play(name: string, vol: number?, pitch: number?): Sound?
		local base = snd(name)
		if not base then
			return nil
		end
		local s = base:Clone()
		if vol then
			s.Volume = vol
		end
		s.PlaybackSpeed = pitch or 1
		s.Parent = SoundService
		s:Play()
		table.insert(playing, s)
		s.Ended:Connect(function()
			s:Destroy()
		end)
		return s
	end

	---------------------------------------------------------------------------------------------------------------------------
	-- Story UI: chapter badge (top bar), subtitle narration (bottom bar), progress line, Skip button
	local FONT_TITLE = Font.new("rbxasset://fonts/families/FredokaOne.json")
	local FONT_BODY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

	local chapterBadge = Instance.new("TextLabel")
	chapterBadge.Name = "ChapterBadge"
	chapterBadge.BackgroundTransparency = 1
	chapterBadge.AnchorPoint = Vector2.new(0.5, 0.5)
	chapterBadge.Position = UDim2.fromScale(0.5, 0.52)
	chapterBadge.Size = UDim2.fromScale(0.6, 0.52)
	chapterBadge.FontFace = FONT_TITLE
	chapterBadge.TextScaled = true
	chapterBadge.TextColor3 = Color3.fromRGB(110, 235, 245)
	chapterBadge.TextTransparency = 1
	chapterBadge.Text = "WORLD 1  •  THE CLASSROOM"
	chapterBadge.ZIndex = 3
	chapterBadge.Parent = barTop
	do
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(10, 24, 34)
		st.Thickness = 2
		st.Parent = chapterBadge
	end

	local speakerLbl = Instance.new("TextLabel")
	speakerLbl.Name = "Speaker"
	speakerLbl.BackgroundTransparency = 1
	speakerLbl.AnchorPoint = Vector2.new(0.5, 0)
	speakerLbl.Position = UDim2.fromScale(0.5, 0.12)
	speakerLbl.Size = UDim2.fromScale(0.7, 0.24)
	speakerLbl.FontFace = FONT_TITLE
	speakerLbl.TextScaled = true
	speakerLbl.TextColor3 = Color3.fromRGB(255, 210, 75)
	speakerLbl.TextTransparency = 1
	speakerLbl.Text = ""
	speakerLbl.ZIndex = 3
	speakerLbl.Parent = barBottom

	local subLbl = Instance.new("TextLabel")
	subLbl.Name = "Subtitle"
	subLbl.BackgroundTransparency = 1
	subLbl.AnchorPoint = Vector2.new(0.5, 0)
	subLbl.Position = UDim2.fromScale(0.5, 0.38)
	subLbl.Size = UDim2.fromScale(0.76, 0.44)
	subLbl.FontFace = FONT_BODY
	subLbl.TextScaled = true
	subLbl.TextColor3 = Color3.new(1, 1, 1)
	subLbl.TextTransparency = 1
	subLbl.Text = ""
	subLbl.ZIndex = 3
	subLbl.Parent = barBottom
	do
		local c = Instance.new("UITextSizeConstraint")
		c.MaxTextSize = 28
		c.Parent = subLbl
		local st = Instance.new("UIStroke")
		st.Color = Color3.new(0, 0, 0)
		st.Thickness = 2
		st.Parent = subLbl
	end

	-- thin progress line along the top edge of bottom letterbox bar
	local progTrack = Instance.new("Frame")
	progTrack.BackgroundColor3 = Color3.fromRGB(40, 50, 62)
	progTrack.BorderSizePixel = 0
	progTrack.Size = UDim2.new(1, 0, 0, 3)
	progTrack.Position = UDim2.new(0, 0, 0, 0)
	progTrack.ZIndex = 3
	progTrack.Parent = barBottom

	local progFill = Instance.new("Frame")
	progFill.BackgroundColor3 = Color3.fromRGB(70, 225, 240)
	progFill.BorderSizePixel = 0
	progFill.Size = UDim2.fromScale(0, 1)
	progFill.ZIndex = 4
	progFill.Parent = progTrack

	-- clean SKIP button on bottom-right
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.Text = "SKIP  ⏭"
	skip.TextScaled = true
	skip.FontFace = FONT_BODY
	skip.TextColor3 = Color3.new(1, 1, 1)
	skip.BackgroundColor3 = Color3.fromRGB(28, 36, 48)
	skip.BackgroundTransparency = 0.2
	skip.AnchorPoint = Vector2.new(1, 0.5)
	skip.Position = UDim2.new(1, -22, 0.5, 0)
	skip.Size = UDim2.fromOffset(112, 38)
	skip.ZIndex = 4
	skip.Parent = barBottom
	do
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = skip
		local p = Instance.new("UIPadding")
		p.PaddingTop, p.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
		p.PaddingLeft, p.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
		p.Parent = skip
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(160, 210, 225)
		st.Transparency = 0.35
		st.Thickness = 2
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = skip
	end

	local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
		local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
		tw:Play()
		return tw
	end

	---------------------------------------------------------------------------------------------------------------------------
	-- lock controls + camera
	local controls: any = nil
	pcall(function()
		local pmod = player:WaitForChild("PlayerScripts"):FindFirstChild("PlayerModule")
		if pmod then
			controls = (require(pmod :: ModuleScript) :: any):GetControls()
			controls:Disable()
		end
	end)
	local wasAnchored = hrp.Anchored
	hrp.Anchored = true
	local cam = workspace.CurrentCamera
	local oldFov = cam.FieldOfView
	cam.CameraType = Enum.CameraType.Scriptable

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "CutsceneCC"
	cc.Parent = Lighting

	---------------------------------------------------------------------------------------------------------------------------
	-- 5-Act Camera Path
	local function look(from: Vector3, at: Vector3): CFrame
		return CFrame.lookAt(from, at)
	end
	local function endCF(): CFrame
		local r = hrp.CFrame
		local back = -r.LookVector
		local pos = r.Position + back * 14 + Vector3.new(0, 7, 0)
		return CFrame.lookAt(pos, r.Position + Vector3.new(0, 2.5, 0) + r.LookVector * 6)
	end

	-- Find live Compactor / Shop centers so Act 4 still frames them even if moved!
	local map = workspace:FindFirstChild("Map")
	local compModel = map and map:FindFirstChild("Compactor") :: Model?
	local shopModel = map and map:FindFirstChild("Shop") :: Model?
	local crewModel = map and map:FindFirstChild("Crew") :: Model?
	local compPos = if compModel then compModel:GetBoundingBox().Position else Vector3.new(-182, 7, 40)
	local shopPos = if shopModel then shopModel:GetBoundingBox().Position else Vector3.new(87, 10, -10)
	local rightHub = if crewModel then shopPos:Lerp(crewModel:GetBoundingBox().Position, 0.45) else shopPos

	type Key = { t: number, cf: CFrame, fov: number, cut: boolean? }
	local KEYS: { Key } = {
		-- Act 1 (0.0 - 3.8): low glide down the giant classroom aisle (emphasizes tiny Cleaner scale!)
		{ t = 0.0,  cf = look(Vector3.new(0, 5, 218), Vector3.new(0, 14, 110)), fov = 60 },
		{ t = 3.8,  cf = look(Vector3.new(0, 11, 152), Vector3.new(0, 32, 0)), fov = 62 },
		-- Act 2 (3.8 - 7.4): soar up over giant desks to reveal the colossal inked whiteboard
		{ t = 6.2,  cf = look(Vector3.new(0, 44, 96), Vector3.new(0, 58, -43)), fov = 66 },
		{ t = 7.4,  cf = look(Vector3.new(0, 48, 76), Vector3.new(0, 52, -43)), fov = 68 },
		-- Act 3 (7.4 - 11.8): wide dramatic frame on the board for Doodle Rex stalk + center ROAR
		{ t = 9.0,  cf = look(Vector3.new(0, 40, 78), Vector3.new(0, 38, -24)), fov = 72 },
		{ t = 10.6, cf = look(Vector3.new(0, 36, 66), Vector3.new(0, 36, -24)), fov = 76 },
		{ t = 11.75, cf = look(Vector3.new(10, 40, 76), Vector3.new(60, 36, -24)), fov = 72 },
		-- Act 4 (11.8 - 15.6): sunlit tour of Ink Recycler (left wall) -> Upgrade Shop & Drone Bay (right front)
		{ t = 11.85, cf = look(compPos + Vector3.new(62, 18, 12), compPos + Vector3.new(0, 2, 0)), fov = 62, cut = true },
		{ t = 13.7,  cf = look(Vector3.new(0, 26, 62), Vector3.new(30, 12, 0)), fov = 64 },
		{ t = 15.6,  cf = look(rightHub + Vector3.new(-10, 22, 62), rightHub + Vector3.new(0, 2, 0)), fov = 64 },
	}
	local WHOOSH_T = 15.6
	local END_T = 17.8
	local TOTAL = 18.4

	local function smooth(k: number): number
		return k * k * (3 - 2 * k)
	end
	local function camAt(t: number): (CFrame, number)
		if t >= WHOOSH_T then
			local k = smooth(math.clamp((t - WHOOSH_T) / (END_T - WHOOSH_T), 0, 1))
			local last = KEYS[#KEYS]
			return last.cf:Lerp(endCF(), k), last.fov + (oldFov - last.fov) * k
		end
		for i = 1, #KEYS - 1 do
			local a, b = KEYS[i], KEYS[i + 1]
			if t <= b.t then
				local k = math.clamp((t - a.t) / math.max(b.t - a.t, 0.001), 0, 1)
				if b.cut then
					k = if k < 1 then 0 else 1
				else
					k = smooth(k)
				end
				return a.cf:Lerp(b.cf, k), a.fov + (b.fov - a.fov) * k
			end
		end
		local last = KEYS[#KEYS]
		return last.cf, last.fov
	end

	---------------------------------------------------------------------------------------------------------------------------
	-- Story Beats (ERASE SQUAD lore: shrink-warp -> living ink -> Doodle Rex -> Recycler/Shop/Drones -> mission)
	type Beat = { t0: number, t1: number, speaker: string, text: string, accent: Color3 }
	local BEATS: { Beat } = {
		{
			t0 = 0.5, t1 = 3.6,
			speaker = "ERASE HQ  •  SHRINK WARP COMPLETE",
			text = "Welcome to Sector 1, Cleaner! We shrank you down to tackle the ink up close.",
			accent = Color3.fromRGB(115, 235, 255),
		},
		{
			t0 = 3.9, t1 = 7.2,
			speaker = "ERASE HQ  •  LIVING INK",
			text = "After school, forgotten ink came alive — too thick for humans to wipe away.",
			accent = Color3.fromRGB(255, 215, 95),
		},
		{
			t0 = 7.6, t1 = 11.6,
			speaker = "ALERT  •  DOODLE REX",
			text = "A living doodle — DOODLE REX — claimed the board, and its ink is spreading to other worlds!",
			accent = Color3.fromRGB(255, 95, 85),
		},
		{
			t0 = 12.0, t1 = 15.4,
			speaker = "YOUR MISSION",
			text = "Scrub the ink, recycle it at the SELL pad for cash, and upgrade jetpacks & drones!",
			accent = Color3.fromRGB(115, 245, 160),
		},
		{
			t0 = 15.7, t1 = 18.2,
			speaker = "CLEAN THE BOARD!",
			text = "Clean 100% to draw Doodle Rex out — and stop the Living Ink before it spreads!",
			accent = Color3.fromRGB(255, 215, 70),
		},
	}

	local activeBeat: Beat? = nil
	local function updateStoryUI(t: number)
		progFill.Size = UDim2.fromScale(math.clamp(t / END_T, 0, 1), 1)
		chapterBadge.TextTransparency = 1 - math.clamp((t - 0.3) / 0.8, 0, 1)

		local found: Beat? = nil
		for _, b in BEATS do
			if t >= b.t0 and t <= b.t1 then
				found = b
				break
			end
		end
		if found ~= activeBeat then
			activeBeat = found
			if found then
				speakerLbl.Text = found.speaker
				speakerLbl.TextColor3 = found.accent
				subLbl.Text = found.text
			end
		end
		if found then
			local fadeIn = math.clamp((t - found.t0) / 0.35, 0, 1)
			local fadeOut = math.clamp((found.t1 - t) / 0.35, 0, 1)
			local alpha = math.min(fadeIn, fadeOut)
			speakerLbl.TextTransparency = 1 - alpha
			subLbl.TextTransparency = 1 - alpha
		else
			speakerLbl.TextTransparency = 1
			subLbl.TextTransparency = 1
		end
	end

	---------------------------------------------------------------------------------------------------------------------------
	-- Doodle Rex silhouette: stalks from left -> pauses at center & turns to ROAR -> dashes out right
	local Rig: any = nil
	pcall(function()
		Rig = require(RS:WaitForChild("Shared"):WaitForChild("RexRig") :: ModuleScript)
	end)
	local REX_S = 6.5
	local rex: Model? = nil
	local rexParts: { [string]: BasePart } = {}
	do
		local tpl = RS:FindFirstChild("CutsceneRex") :: Model?
		if tpl and Rig then
			local m = tpl:Clone()
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					if d.Name:sub(1, 4) == "Hit_" or d.Name == "RootPart" then
						d.Transparency = 1
					else
						d.Size *= REX_S
						d.Color = Color3.new(0, 0, 0)
						d.Material = Enum.Material.SmoothPlastic
					end
					d.CastShadow = false
				elseif d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance") or d:IsA("ParticleEmitter") or d:IsA("Light") then
					d:Destroy()
				end
			end
			local h = Instance.new("Highlight")
			h.FillColor = Color3.new(0, 0, 0)
			h.FillTransparency = 0
			h.OutlineColor = Color3.fromRGB(255, 70, 60)
			h.OutlineTransparency = 0.1
			h.DepthMode = Enum.HighlightDepthMode.Occluded
			h.Parent = m
			for _, j in Rig.Joints do
				local p = m:FindFirstChild(j.name)
				if p and p:IsA("BasePart") then
					rexParts[j.name] = p
				end
			end
			local rp = m:FindFirstChild("RootPart")
			if rp and rp:IsA("BasePart") then
				rexParts.Root = rp
			end
			rex = m
		end
	end

	local REX_T0, REX_ROAR0, REX_ROAR1, REX_T1 = 7.6, 9.2, 10.6, 11.75
	local function rexAt(t: number)
		if not rex then
			return
		end
		if t < REX_T0 or t > REX_T1 then
			rex.Parent = nil
			return
		end
		rex.Parent = workspace
		local x: number
		local faceTarget: Vector3
		local animSpeed = 3.2
		if t < REX_ROAR0 then
			-- Stalk in from left to center
			local k = smooth((t - REX_T0) / (REX_ROAR0 - REX_T0))
			x = -215 + 215 * k
			faceTarget = Vector3.new(x + 20, 0, -24 + 25 * k)
		elseif t < REX_ROAR1 then
			-- Center pause: faces the camera and roars!
			x = 0
			faceTarget = Vector3.new(0, 0, 60)
			animSpeed = 6.5
		else
			-- Dash away to the right
			local k = smooth((t - REX_ROAR1) / (REX_T1 - REX_ROAR1))
			x = 235 * k
			faceTarget = Vector3.new(x + 30, 0, -24)
			animSpeed = 4.5
		end
		local root = CFrame.lookAt(Vector3.new(x, 0, -24), faceTarget)
		local pose = Rig.pose("Idle", t * animSpeed)
		local cfs = Rig.solve(pose, root, REX_S)
		for name, part in rexParts do
			local cf = cfs[name]
			if cf then
				part.CFrame = cf
			end
		end
	end

	---------------------------------------------------------------------------------------------------------------------------
	-- Lighting flicker during Act 3 (7.4 - 11.8)
	local function darkness(t: number): number
		if t < 7.4 or t > 11.85 then
			return 0
		end
		if t < 7.50 then
			return 1
		elseif t < 7.58 then
			return 0.15
		elseif t < 7.68 then
			return 0.95
		elseif t < 11.60 then
			return 0.82
		elseif t < 11.70 then
			return 0.2
		end
		return 0.75
	end

	---------------------------------------------------------------------------------------------------------------------------
	-- Sound cues synced to story beats
	local cues = {
		{ t = 0.15, f = function() play("Chalk", 0.55) end },
		{ t = 0.6, f = function()
			local m = play("Music", 0)
			if m then
				m.Looped = true
				tween(m, 1.8, { Volume = (snd("Music") :: Sound).Volume })
			end
		end },
		{ t = 1.4, f = function() play("ClockTick", 0.30) end },
		{ t = 2.8, f = function() play("ClockTick", 0.35) end },
		{ t = 4.6, f = function() play("ClockTick", 0.45) end },
		{ t = 5.5, f = function() play("ClockTick", 0.60) end },
		{ t = 6.3, f = function() play("ClockTick", 0.75) end },
		{ t = 6.9, f = function() play("ClockTick", 0.95) end },
		{ t = 7.4, f = function() play("Flicker") end },
		{ t = 9.1, f = function() play("Growl", 0.9) end },
		{ t = 9.4, f = function() play("Boom", 0.85) end },
		{ t = 11.95, f = function() play("Sting", 0.55) end },
		{ t = 15.65, f = function() play("Whoosh", 0.75) end },
		{ t = 17.7, f = function() play("Sting", 0.70) end },
	}
	local nextCue = 1

	---------------------------------------------------------------------------------------------------------------------------
	local finished = false
	local start = os.clock()
	local conn: RBXScriptConnection? = nil
	local skipInputConn: RBXScriptConnection? = nil

	local function finish(skipped: boolean)
		if finished then
			return
		end
		finished = true
		running = false
		if conn then
			conn:Disconnect()
		end
		if skipInputConn then
			skipInputConn:Disconnect()
		end
		doneRemote:FireServer()
		if rex then
			rex:Destroy()
		end
		cc:Destroy()
		for _, s in playing do
			if s.Parent then
				if s.Name == "Music" then
					local tw = tween(s, 1.4, { Volume = 0 })
					tw.Completed:Connect(function()
						s:Destroy()
					end)
				elseif skipped then
					s:Destroy()
				end
			end
		end
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = oldFov
		if controls then
			controls:Enable()
		end
		if hrp.Parent then
			hrp.Anchored = wasAnchored
		end
		hiding = false
		hideConn:Disconnect()
		pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, backpackWasEnabled)
		end)
		for _, g in hidden do
			if g.Parent then
				g.Enabled = true
			end
		end
		skip.Visible = false
		local d = if skipped then 0.35 else 0.6
		tween(barTop, d, { Position = UDim2.fromScale(0, -BAR) })
		tween(barBottom, d, { Position = UDim2.fromScale(0, 1 + BAR) })
		tween(fade, d, { BackgroundTransparency = 1 })
		task.delay(d + 0.1, function()
			gui:Destroy()
		end)
	end

	skip.Activated:Connect(function()
		finish(true)
	end)
	skipInputConn = UIS.InputBegan:Connect(function(io)
		if io.KeyCode == Enum.KeyCode.ButtonB then
			finish(true)
		end
	end)

	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		fade.BackgroundTransparency = math.clamp(t / 1.0, 0, 1)

		local cf, fov = camAt(t)
		-- Dramatic roar rumble when Doodle Rex roars at center (9.35 - 10.35)
		if t > 9.35 and t < 10.35 then
			local a = (10.35 - t) * 0.9
			cf *= CFrame.Angles(
				math.rad(math.random(-12, 12) * a * 0.12),
				math.rad(math.random(-12, 12) * a * 0.12),
				0
			)
		end
		cam.CFrame = cf
		cam.FieldOfView = fov

		for _, g in pgui:GetChildren() do
			hideGui(g)
		end

		local dk = darkness(t)
		cc.Brightness = -0.38 * dk
		cc.Contrast = 0.35 * dk
		cc.Saturation = -0.55 * dk
		cc.TintColor = Color3.new(1, 1 - 0.12 * dk, 1 - 0.14 * dk)

		rexAt(t)
		updateStoryUI(t)

		while cues[nextCue] and t >= cues[nextCue].t do
			task.spawn(cues[nextCue].f)
			nextCue += 1
		end
		if t >= END_T + 0.1 and t < TOTAL then
			finish(false)
		end
	end)
end

if player:GetAttribute("Intro") == "pending" then
	run()
end
-- admin "Replay cutscene" sets Intro back to "pending"
player:GetAttributeChangedSignal("Intro"):Connect(function()
	if player:GetAttribute("Intro") == "pending" and not running then
		task.spawn(run)
	end
end)
