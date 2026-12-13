-- BOARD CLEAN results screen. BoardServer fires Remotes.BoardClean to everyone who helped clean
-- a board, with: zone, seconds, top = {{name, share}}, share, rank, gems, nextIn.
-- The screen is a copy of the UI pack's Rewards panel (GameUI.Main.Rewards stays untouched):
--   header = "ZONE 1 BOARD CLEAN!", left card = gems earned, right list = top 3 cleaners with bars.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local player = Players.LocalPlayer

local gui = player:WaitForChild("PlayerGui"):WaitForChild("GameUI")
local main = gui:WaitForChild("Main")
local source = main:WaitForChild("Rewards")

local AUTO_CLOSE = 12

local function setText(label: Instance?, text: string, color: Color3?)
	if not label or not (label:IsA("TextLabel") or label:IsA("TextButton")) then
		return
	end
	label.Text = text
	local inner = label:FindFirstChild("InnerText")
	if inner and inner:IsA("TextLabel") then
		inner.Text = text
		if color then
			inner.TextColor3 = color
		end
	elseif color then
		label.TextColor3 = color
	end
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local current: Frame? = nil

local function close(panel: Frame)
	if current ~= panel then
		return
	end
	current = nil
	local scale = panel:FindFirstChild("PopScale") :: UIScale?
	if scale then
		local t = TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
		t:Play()
		t.Completed:Wait()
	end
	panel:Destroy()
end

local function show(info: any)
	if current then
		current:Destroy()
		current = nil
	end
	local panel = source:Clone() :: Frame
	panel.Name = "BoardClean"
	panel.ZIndex += 20

	-- header
	local header = panel:FindFirstChild("Header")
	local container = header and header:FindFirstChild("Container")
	if container then
		setText(container:FindFirstChild("Text"), info.zone .. " BOARD CLEAN!")
		local icon = container:FindFirstChild("Icon")
		if icon and icon:IsA("ImageLabel") then
			icon.Image = C.Icons.Gem
		end
	end

	local body = panel:FindFirstChild("Main")
	-- left card: your reward
	local item = body and body:FindFirstChild("Item")
	if item then
		if info.gems > 0 then
			setText(item:FindFirstChild("Title"), "+" .. info.gems .. " GEMS!")
		else
			setText(item:FindFirstChild("Title"), "NO GEMS")
		end
		setText(item:FindFirstChild("Rarity"), string.format("You cleaned %d%% (#%d)", math.floor(info.share * 100 + 0.5), info.rank))
		setText(item:FindFirstChild("Desc"), if info.gems > 0 then "Cleaned in " .. clock(info.seconds) else "Clean 1% to get gems")
		local card = item:FindFirstChild("Main")
		if card then
			local icon = card:FindFirstChild("Icon")
			if icon and icon:IsA("ImageLabel") then
				icon.Image = C.Icons.Gem
			end
			setText(card:FindFirstChild("Title"), "Gems")
			local quelly = card:FindFirstChild("Texture") and card.Texture:FindFirstChild("Quelly")
			if quelly then
				quelly:Destroy() -- the pack's mascot doodle
			end
		end
	end

	-- right list: top cleaners
	local req = body and body:FindFirstChild("Req")
	if req then
		setText(req:FindFirstChild("Text"), "Top cleaners:")
		local rows = {}
		for _, c in req:GetChildren() do
			if c.Name == "Template" then
				table.insert(rows, c)
			end
		end
		for i, row in rows do
			local entry = info.top[i]
			row.Visible = entry ~= nil
			if entry then
				local pct = math.floor(entry.share * 100 + 0.5)
				setText(row:FindFirstChild("Text"), string.format("%d. %s  %d%%", i, entry.name, pct))
				local bar = row:FindFirstChild("Bar")
				if bar and bar:IsA("GuiObject") then
					bar.Size = UDim2.fromScale(0, 1)
					TweenService:Create(bar, TweenInfo.new(0.8, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(math.clamp(entry.share, 0.02, 1), 1) }):Play()
				end
			end
		end
		local okButton = req:FindFirstChild("Close")
		if okButton and okButton:IsA("GuiButton") then
			local inner = okButton:FindFirstChild("Container")
			setText(inner and inner:FindFirstChild("Text"), "NICE!")
			okButton.Active = true
			okButton.Activated:Connect(function()
				close(panel)
			end)
		end
	end
	local topClose = container and container:FindFirstChild("Close")
	if topClose and topClose:IsA("GuiButton") then
		topClose.Active = true
		topClose.Activated:Connect(function()
			close(panel)
		end)
	end

	-- pop in
	local scale = Instance.new("UIScale")
	scale.Name = "PopScale"
	scale.Scale = 0
	scale.Parent = panel
	panel.Visible = true
	panel.Parent = main
	current = panel
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(AUTO_CLOSE, function()
		close(panel)
	end)
end

RS:WaitForChild("Remotes"):WaitForChild("BoardClean").OnClientEvent:Connect(show)
