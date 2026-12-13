-- LOBBY: the TOP ERASERS board (★ made by Claude). Reads the global ranking C.TopStore (OrderedDataStore,
-- key u_<UserId> = lifetime ink erased, written by the GAME place's Core/Data after each save) every REFRESH seconds and
-- draws the top 10 on Workspace.Lobby.LeaderboardText (the screen of the leaderboard fixture): two columns of five,
-- gold / silver / bronze for 1-3. Names are looked up once and cached.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)

local REFRESH = 60
local TOP = 10
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local MEDAL = { Color3.fromRGB(255, 205, 60), Color3.fromRGB(215, 225, 235), Color3.fromRGB(230, 150, 90) }

local screen = workspace:WaitForChild("Lobby"):WaitForChild("LeaderboardText", 30)
local gui = screen and screen:FindFirstChild("SignGui") :: SurfaceGui?
if not gui then
	warn("ERASE THE BOARD: Lobby.LeaderboardText not found, no leaderboard")
	return
end

local store: OrderedDataStore? = nil
pcall(function()
	store = DataStoreService:GetOrderedDataStore(C.TopStore)
end)

-- layout: title on top, 2 x 5 rows, a small footer
for _, c in gui:GetChildren() do
	if c:IsA("GuiObject") then
		c:Destroy()
	end
end
local function label(name: string, text: string, pos: UDim2, size: UDim2, color: Color3, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Text = text
	l.TextScaled = true
	l.FontFace = FONT
	l.TextColor3 = color
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.Parent = gui
	return l
end
label("Title", "TOP ERASERS", UDim2.fromScale(0.03, 0.02), UDim2.fromScale(0.94, 0.2), Color3.new(1, 1, 1))
local footer = label("Footer", "", UDim2.fromScale(0.03, 0.9), UDim2.fromScale(0.94, 0.08), Color3.fromRGB(150, 210, 215))
type Row = { name: TextLabel, value: TextLabel }
local rows: { Row } = {}
for i = 1, TOP do
	local col = if i <= 5 then 0 else 1
	local r = (i - 1) % 5
	local x = 0.03 + col * 0.49
	local y = 0.25 + r * 0.128
	local n = label("Name" .. i, "", UDim2.fromScale(x, y), UDim2.fromScale(0.3, 0.11), Color3.new(1, 1, 1), Enum.TextXAlignment.Left)
	local v = label("Value" .. i, "", UDim2.fromScale(x + 0.3, y), UDim2.fromScale(0.15, 0.11), Color3.fromRGB(120, 230, 240), Enum.TextXAlignment.Right)
	rows[i] = { name = n, value = v }
end

local function short(n: number): string
	if n >= 1e9 then
		return string.format("%.1fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e3 then
		return string.format("%.1fK", n / 1e3)
	end
	return tostring(math.floor(n))
end

local names: { [number]: string } = {}
local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	local name = p and p.DisplayName
	if not name then
		local ok, result = pcall(Players.GetNameFromUserIdAsync, Players, userId)
		name = if ok then result else "Player"
	end
	names[userId] = name :: string
	return name :: string
end

local function draw(entries: { { key: string, value: number } }?)
	for i, row in rows do
		local e = entries and entries[i]
		if e then
			local id = tonumber(e.key:match("^u_(%d+)$")) or 0
			local name = nameOf(id)
			if #name > 16 then
				name = name:sub(1, 15) .. "…"
			end
			row.name.Text = i .. ". " .. name
			row.name.TextColor3 = MEDAL[i] or Color3.new(1, 1, 1)
			row.value.Text = short(e.value)
		else
			row.name.Text = if i == 1 and not entries then "" else i .. ". ---"
			row.name.TextColor3 = Color3.fromRGB(110, 150, 160)
			row.value.Text = ""
		end
	end
end

local function refresh()
	if not store then
		footer.Text = "Leaderboard offline"
		draw({})
		return
	end
	local ok, result = pcall(function()
		return (store :: OrderedDataStore):GetSortedAsync(false, TOP):GetCurrentPage()
	end)
	if ok then
		draw(result)
		footer.Text = "Ink erased, all time  •  updates every minute"
	else
		footer.Text = "Could not load the leaderboard, retrying..."
		warn("ERASE THE BOARD: leaderboard read failed:", result)
	end
end

draw({})
footer.Text = "Loading..."
while true do
	refresh()
	task.wait(REFRESH)
end
