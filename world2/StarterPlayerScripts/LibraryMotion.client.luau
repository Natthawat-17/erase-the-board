-- World 2 (Haunted Library): ambient motion, made by Claude. Runs on each client only (looks, no gameplay):
--   CANDLES        (Library.Candles): bob up and down and sway a little, each with its own phase (attribute Bob)
--   FLOATING BOOKS (Library.FloatingBooks, models with attribute Board): slow hover + gentle rock, with their glow plate
--                  and their erasable board (Map.FloatBoardN)
--   LOOSE PAGES    (Library.FloatingBooks.LoosePage): flutter around in small loops
-- The server never moves these parts, so every part is placed from its rest pose (model attribute Home, written by
-- tools/build_library.luau) each frame: nothing drifts. The place streams (StreamingEnabled), so the list is rebuilt
-- whenever something streams in or out. Candle and book models are Atomic, so they always arrive whole.
local RunService = game:GetService("RunService")

local library = workspace:WaitForChild("Library", 60)
if not library then
	return
end
local candles = library:WaitForChild("Candles", 60)
local floating = library:WaitForChild("FloatingBooks", 60)
local map = workspace:WaitForChild("Map", 60) -- erasable boards: Map.FloatBoardN (attribute Book = FloatN) ride on their book

type Item = { parts: { BasePart }, base: { CFrame }, pivot: CFrame, phase: number, kind: string }
local items: { Item } = {}
local all: { BasePart } = {}
local cfs: { CFrame } = {}
-- rest CFrame of every part relative to its pivot, kept per part so a rebuild never reads an already-moved part
local restCache: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

local function collect(parts: { BasePart }, pivot: CFrame, phase: number, kind: string)
	local base = {}
	for i, p in parts do
		local rel = restCache[p]
		if not rel then
			rel = pivot:ToObjectSpace(p.CFrame)
			restCache[p] = rel
		end
		base[i] = rel
	end
	if #parts > 0 then
		table.insert(items, { parts = parts, base = base, pivot = pivot, phase = phase, kind = kind })
	end
end

local function partsOf(root: Instance): { BasePart }
	local out = {}
	if root:IsA("BasePart") then
		table.insert(out, root)
	end
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

local function rebuild()
	table.clear(items)
	if candles then
		for _, c in candles:GetChildren() do
			local home = c:GetAttribute("Home")
			if c:IsA("Model") and typeof(home) == "CFrame" then
				collect(partsOf(c), home, c:GetAttribute("Bob") or 0, "candle")
			end
		end
	end
	if floating then
		local pageN = 0
		for _, b in floating:GetChildren() do
			local home = b:GetAttribute("Home")
			if b:IsA("Model") and b:GetAttribute("Board") and typeof(home) == "CFrame" then
				local parts = partsOf(b)
				local glow = floating:FindFirstChild(b.Name .. "_Glow")
				if glow and glow:IsA("BasePart") then
					table.insert(parts, glow)
				end
				if map then
					for _, m in map:GetChildren() do
						if m:GetAttribute("Book") == b.Name then
							for _, p in partsOf(m) do
								table.insert(parts, p)
							end
						end
					end
				end
				collect(parts, home, #items * 1.7, "book")
			elseif b:IsA("BasePart") and b.Name == "LoosePage" then
				pageN += 1
				if not restCache[b] then
					restCache[b] = CFrame.identity
				end
				-- a page is its own pivot: remember where it started
				local start = b:GetAttribute("Home") or b.CFrame
				b:SetAttribute("Home", start) -- local only, keeps the start after rebuilds
				collect({ b }, start, pageN * 0.9, "page")
			end
		end
	end
	table.clear(all)
	table.clear(cfs)
	for _, it in items do
		for _, p in it.parts do
			table.insert(all, p)
		end
	end
end

local dirty = true
local function markDirty()
	dirty = true
end
for _, f in { candles, floating, map } do
	if f then
		f.DescendantAdded:Connect(markDirty)
		f.DescendantRemoving:Connect(markDirty)
	end
end

local function offset(it: Item, t: number): CFrame
	local ph = it.phase
	if it.kind == "candle" then
		return CFrame.new(0, math.sin(t * 1.1 + ph) * 1.6, 0) * CFrame.Angles(math.sin(t * 0.8 + ph) * 0.06, t * 0.15 + ph, math.cos(t * 0.7 + ph) * 0.06)
	elseif it.kind == "book" then
		-- small (±1 stud, ±1.5°): the server checks erase reach against the board where it really is
		return CFrame.new(0, math.sin(t * 0.6 + ph) * 1, 0) * CFrame.Angles(math.sin(t * 0.45 + ph) * 0.025, math.sin(t * 0.3 + ph) * 0.02, math.cos(t * 0.5 + ph) * 0.025)
	else -- page: small loop + flutter
		return CFrame.new(math.cos(t * 0.7 + ph) * 3, math.sin(t * 1.3 + ph) * 2, math.sin(t * 0.7 + ph) * 3)
			* CFrame.Angles(math.sin(t * 2.4 + ph) * 0.5, t * 0.6, math.cos(t * 2 + ph) * 0.4)
	end
end

local acc = 0
RunService.RenderStepped:Connect(function(dt)
	acc += dt
	if acc < 1 / 30 then -- 30 updates per second is plenty for slow floating motion
		return
	end
	acc = 0
	if dirty then
		dirty = false
		rebuild()
	end
	local t = os.clock()
	local i = 0
	for _, it in items do
		local world = it.pivot * offset(it, t)
		for k = 1, #it.parts do
			i += 1
			cfs[i] = world * it.base[k]
		end
	end
	if i > 0 then
		local ok = pcall(workspace.BulkMoveTo, workspace, all, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		if not ok then
			dirty = true -- a part streamed out between rebuilds
		end
	end
end)
