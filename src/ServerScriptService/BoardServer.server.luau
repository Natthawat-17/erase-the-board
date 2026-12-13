--!native
-- Owns every zone's board mask (ink layers left per pixel, see Shared.Raster).
-- Validates erase strokes, fills ink buckets, and tells every client which stroke to replay.
-- 1 removed layer = 1 ink in the bucket. The bucket also remembers what that ink is worth
-- ("InkCents" attribute = layers * zone value), so zone 3 ink sells for more.
-- Per zone, ReplicatedStorage gets "Clean<id>" (percent) and "Round<id>";
-- "CleanPercent" stays = zone 1 for the "clean" quest.
-- Gold stickers: each new board hides zone.stickers of them at random spots (only the server knows
-- where). When the ink over one is fully wiped, script.StickerRevealed fires and StickerServer
-- pops it off the board.
-- Remotes: Erase(zoneId, uvA, uvB)  BoardDelta(zoneId, kind, revision, ...)  BoardSnapshot(zoneId)

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local C = require(RS.Shared.Config)
local Raster = require(RS.Shared.Raster)
local Curse = require(RS.Shared.Curse)
local Data = require(script.Parent.Core.Data)

local remotes = RS.Remotes
local cleanRemote = remotes:FindFirstChild("BoardClean") or Instance.new("RemoteEvent")
cleanRemote.Name = "BoardClean"
cleanRemote.Parent = remotes
-- Cursed boards (World 2): CurseFX(kind, worldPosition) with kind "done" (a stroke fully erased: gold sparkle) or
-- "rewrite" (a half-erased stroke wrote itself again: purple burst). See CurseFXClient.
local curseFX = remotes:FindFirstChild("CurseFX") or Instance.new("RemoteEvent")
curseFX.Name = "CurseFX"
curseFX.Parent = remotes

type State = {
	zone: C.Zone,
	board: BasePart,
	mask: buffer,
	totalInk: number,
	cleaned: number, -- layers removed this round
	revision: number,
	round: number,
	resetting: boolean,
	percentDirty: boolean,
	stickers: { { x: number, y: number } }, -- hidden, not found yet (pixel coordinates)
	contrib: { [Player]: number }, -- layers each player removed this round (hand, cart, own drones)
	startedAt: number,
	-- cursed boards only (zone.curse):
	strokes: { Curse.Stroke }?,
	ids: buffer?, -- u16 per pixel: stroke that owns it
	remain: { number }?, -- layers left per stroke
	full: { number }?, -- layers per stroke when whole
	lastHit: { [number]: number }?, -- last time each half-erased stroke was rubbed
}

local states: { [number]: State } = {}
local buckets: { [Player]: { number } } = {}
local snapshotTimes: { [Player]: { [number]: number } } = {}
local fullWarned: { [Player]: boolean } = {}

local STICKER_R = 5 -- pixels around the sticker centre that must be clean to reveal it
local revealed = Instance.new("BindableEvent") -- (zoneId, worldPosition, finder: Player?)
revealed.Name = "StickerRevealed"
revealed.Parent = script
local rubbed = Instance.new("BindableEvent") -- (zoneId, player, worldA, worldB) every accepted eraser stroke
rubbed.Name = "Rubbed"
rubbed.Parent = script
local rng = Random.new()

local function fill(s: State)
	local z = s.zone
	s.mask = buffer.create(z.width * z.height)
	if z.curse then
		s.strokes = Curse.strokes(z.id, s.round, z.width, z.height, z.gutter or 0, z.text)
		s.ids = buffer.create(z.width * z.height * 2)
		local total, per = Curse.fill(s.mask, s.ids, z.width, z.height, s.strokes :: any)
		s.totalInk = math.max(1, total)
		s.remain = per
		s.full = table.clone(per :: any)
		s.lastHit = {}
	else
		s.totalInk = Raster.fill(s.mask, z.width, z.height, Raster.seed(z.id, s.round), C.InkLayers, z.thick, z.veryThick)
	end
	s.cleaned = 0
	s.contrib = {}
	s.startedAt = os.clock()
	s.peak = #Players:GetPlayers() -- most players in the server this round = FASTEST party size (1..4)
	s.adminUsed = false -- an admin board command this round: no FASTEST record (FastestServer)
	s.stickers = {}
	for _ = 1, z.stickers do
		table.insert(s.stickers, { x = rng:NextInteger(24, z.width - 24), y = rng:NextInteger(20, z.height - 20) })
	end
	-- 2026-12-08 early-game fix: lowStickers more in the bottom band (reachable from the floor, no jetpack),
	-- spread across the board width so a new player finds one every minute or two wherever they start
	local low = (z :: any).lowStickers or 0
	for i = 1, low do
		local seg = (z.width - 48) / low
		local x = math.floor(24 + seg * (i - 1) + rng:NextNumber(0.2, 0.8) * seg)
		table.insert(s.stickers, { x = x, y = rng:NextInteger(z.height - 50, z.height - 12) })
	end
end

-- reveal any hidden sticker inside the box (x0..x1, y0..y1) whose spot is now clean
local function checkStickers(s: State, x0: number, y0: number, x1: number, y1: number, finder: Player?)
	local w = s.zone.width
	for i = #s.stickers, 1, -1 do
		local st = s.stickers[i]
		if st.x >= x0 - STICKER_R and st.x <= x1 + STICKER_R and st.y >= y0 - STICKER_R and st.y <= y1 + STICKER_R then
			local clean = true
			for y = st.y - STICKER_R, st.y + STICKER_R do
				for x = st.x - STICKER_R, st.x + STICKER_R do
					if (x - st.x) ^ 2 + (y - st.y) ^ 2 <= STICKER_R * STICKER_R and buffer.readu8(s.mask, y * w + x) > 0 then
						clean = false
						break
					end
				end
				if not clean then
					break
				end
			end
			if clean then
				table.remove(s.stickers, i)
				revealed:Fire(s.zone.id, C.toWorld(s.zone, s.board, st.x, st.y), finder)
			end
		end
	end
end

local function setPercent(s: State)
	local pct = if s.cleaned >= s.totalInk then 100 else math.floor(s.cleaned / s.totalInk * 10000) / 100
	RS:SetAttribute("Clean" .. s.zone.id, pct)
	if s.zone.id == 1 then
		RS:SetAttribute("CleanPercent", pct)
	end
end

-- Every erase goes through here: on cursed boards it also counts what is left of each stroke, marks the strokes
-- that were rubbed, and sparkles the ones that are now fully gone.
local function stampBoard(s: State, ax: number, ay: number, bx: number, by: number, r: number, limit: number, strength: number): number
	local z = s.zone
	if not z.curse then
		return Raster.stamp(s.mask, z.width, z.height, ax, ay, bx, by, r, limit, strength)
	end
	local ids, remain, lastHit = s.ids :: buffer, s.remain :: { number }, s.lastHit :: { [number]: number }
	local touched: { [number]: boolean } = {}
	local n = Raster.stamp(s.mask, z.width, z.height, ax, ay, bx, by, r, limit, strength, function(i, _, take)
		local k = buffer.readu16(ids, i * 2)
		if k > 0 then
			remain[k] -= take
			touched[k] = true
		end
	end)
	local now = os.clock()
	for k in touched do
		if remain[k] <= 0 then
			remain[k] = 0
			lastHit[k] = nil
			local st = (s.strokes :: any)[k]
			curseFX:FireAllClients("done", C.toWorld(z, s.board, st.cx, st.cy))
		else
			lastHit[k] = now
		end
	end
	return n
end

-- STROKES REWRITE: a cursed stroke that was partly erased and then left alone for C.CurseRewrite seconds draws
-- itself again in full (clients redraw it from BoardDelta "curse"). Ink it takes over from overlapping strokes
-- moves to it.
task.spawn(function()
	while true do
		task.wait(1)
		local now = os.clock()
		for _, s in states do
			local z = s.zone
			if not z.curse or s.resetting then
				continue
			end
			local ids, remain, full, lastHit = s.ids :: buffer, s.remain :: { number }, s.full :: { number }, s.lastHit :: { [number]: number }
			for k, t in lastHit do
				if now - t < C.CurseRewrite then
					continue
				end
				lastHit[k] = nil
				if remain[k] <= 0 then
					continue
				end
				local st = (s.strokes :: any)[k]
				local added = Curse.drawStroke(s.mask, z.width, z.height, st, function(i, layersNow, add)
					local j = buffer.readu16(ids, i * 2)
					if j ~= k then
						if j > 0 then
							remain[j] = math.max(0, remain[j] - (layersNow - add))
						end
						buffer.writeu16(ids, i * 2, k)
						remain[k] += layersNow
					else
						remain[k] += add
					end
				end)
				full[k] = math.max(full[k], remain[k])
				if added > 0 then
					s.totalInk += added
					s.revision += 1
					s.percentDirty = true
					remotes.BoardDelta:FireAllClients(z.id, "curse", s.revision, k)
					curseFX:FireAllClients("rewrite", C.toWorld(z, s.board, st.cx, st.cy))
				end
			end
		end
	end
end)

for _, zone in C.Zones do
	local board = C.getBoard(zone.id)
	if not board then
		warn("ERASE THE BOARD: board for " .. zone.name .. " is missing (Workspace.Map." .. zone.model .. ")")
		continue
	end
	local s = {
		zone = zone, board = board, mask = buffer.create(0), totalInk = 1, cleaned = 0,
		revision = 0, round = 1, resetting = false, percentDirty = false, stickers = {},
		contrib = {}, startedAt = 0,
	}
	fill(s)
	states[zone.id] = s
	RS:SetAttribute("Round" .. zone.id, s.round)
	setPercent(s)
end

-- Throttle percent + "clean" quest updates to 4 per second
task.spawn(function()
	while true do
		task.wait(0.25)
		for _, s in states do
			if s.percentDirty then
				s.percentDirty = false
				setPercent(s)
				if s.zone.id == 1 then
					for _, p in Players:GetPlayers() do
						Data.quest(p, "clean")
					end
				end
			end
		end
	end
end)

local function resetBoard(s: State)
	s.round += 1
	s.revision += 1
	fill(s)
	RS:SetAttribute("Round" .. s.zone.id, s.round)
	setPercent(s)
	remotes.BoardDelta:FireAllClients(s.zone.id, "reset", s.revision, s.round)
	Data.notifyAll("A new dirty board appeared in " .. s.zone.name .. "!", "info")
	s.resetting = false
	RS:SetAttribute("BoardResetAt" .. s.zone.id, nil) -- hides the countdown (BoardCountdownClient)
end

local function credit(s: State, who: any, n: number)
	if typeof(who) == "Instance" and who:IsA("Player") and n > 0 then
		s.contrib[who] = (s.contrib[who] or 0) + n
		who:SetAttribute("TotalErased", (who:GetAttribute("TotalErased") or 0) + n) -- lifetime, for TOP ERASERS
	end
end

-- BOARD CLEAN results: everyone who removed >= 1% of the ink gets gems (50%..100% of zone.gems,
-- by share) and sees the results screen (BoardClean remote, see BoardCleanClient)
local function awardGems(s: State)
	local zone = s.zone
	local total = math.max(1, s.cleaned)
	local list = {}
	for p, n in s.contrib do
		if p.Parent then
			table.insert(list, { player = p, share = n / total })
		end
	end
	table.sort(list, function(a, b)
		return a.share > b.share
	end)
	local top = {}
	for i = 1, math.min(3, #list) do
		table.insert(top, { name = list[i].player.DisplayName, share = list[i].share })
	end
	local seconds = math.floor(os.clock() - s.startedAt)
	local tenths = math.floor((os.clock() - s.startedAt) * 10)
	local party = math.clamp(math.max(s.peak or 1, #list), 1, 4) -- SOLO / DUO / TRIO / SQUAD board (2026-12-05)
	-- FASTEST CLEANERS board (2026-12-05): the round's top cleaner gets the time
	local rec = game:GetService("ServerStorage"):FindFirstChild("RecordFastClean") :: BindableEvent?
	if rec and list[1] and not s.adminUsed and s.startedAt > 0 then
		local team = {}
		for _, e in list do table.insert(team, e.player) end
		rec:Fire(team, tenths, party) -- the whole team gets the time, one board per party size
	end
	for rank, e in list do
		local gems = 0
		if e.share >= 0.01 then
			gems = math.ceil(zone.gems * (0.5 + math.min(e.share, 0.5)) * C.gemMultiplier(e.player))
			e.player:SetAttribute("Gems", (e.player:GetAttribute("Gems") or 0) + gems)
		end
		cleanRemote:FireClient(e.player, {
			zone = zone.name, seconds = seconds, tenths = tenths, party = party, top = top, share = e.share, rank = rank,
			gems = gems, nextIn = C.BoardResetDelay,
		})
	end
end

local finishedEvent = Instance.new("BindableEvent") -- BossServer: the board was cleaned, a boss comes with the next one
finishedEvent.Name = "Finished"
finishedEvent.Parent = script

local function finished(s: State)
	s.resetting = true
	setPercent(s)
	if RS:GetAttribute("BossActive") then
		-- the boss is alive: no results screen, he just scribbles a new board
		Data.notifyAll("Doodle Rex scribbled a new board!", "warn")
		local round = s.round
		task.delay(3, function()
			if s.round == round then
				resetBoard(s)
			end
		end)
		return
	end
	awardGems(s)
	finishedEvent:Fire(s.zone.id)
	Data.notifyAll(s.zone.name .. " BOARD CLEAN! New board in " .. C.BoardResetDelay .. "s", "quest")
	local r = s.round
	RS:SetAttribute("BoardResetAt" .. s.zone.id, workspace:GetServerTimeNow() + C.BoardResetDelay) -- big 10..1 countdown (2026-12-05)
	task.delay(C.BoardResetDelay, function()
		if s.round == r then -- skip if an admin already made a new board
			resetBoard(s)
		end
	end)
end

remotes.BoardSnapshot.OnServerInvoke = function(player, zoneId)
	local s = typeof(zoneId) == "number" and states[zoneId]
	if not s then
		return nil
	end
	local now = os.clock()
	local times = snapshotTimes[player] or {}
	snapshotTimes[player] = times
	if times[zoneId] and now - times[zoneId] < 1 then
		return nil
	end
	times[zoneId] = now
	return s.revision, s.round, Raster.pack(s.mask, s.zone.width * s.zone.height)
end

local function validUV(v: any): boolean
	return typeof(v) == "Vector2" and v.X == v.X and v.Y == v.Y and v.X >= 0 and v.X <= 1 and v.Y >= 0 and v.Y <= 1
end

remotes.Erase.OnServerEvent:Connect(function(player, zoneId, a, b)
	local s = typeof(zoneId) == "number" and states[zoneId]
	if not s or s.resetting or not validUV(a) or not validUV(b) then
		return
	end
	local zone, board = s.zone, s.board
	if zone.unlock and Data.level(player, zone.unlock) < 1 then
		return -- gate not bought
	end
	-- rate limit: Stroke Speed strokes per second, burst of 6
	local now = os.clock()
	local rate = Data.stat(player, "StrokeSpeed")
	local bucket = buckets[player] or { now, 6 }
	buckets[player] = bucket
	bucket[2] = math.min(6, bucket[2] + (now - bucket[1]) * rate)
	bucket[1] = now
	if bucket[2] < 1 then
		return
	end
	bucket[2] -= 1

	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not head or not humanoid or humanoid.Health <= 0 then
		return
	end
	if not C.heldTool(character) then
		return -- a cleaning tool must be equipped
	end
	local toolId = player:GetAttribute("ToolEquipped")
	local tool = C.toolStats(toolId)
	-- must stand in front of the board
	if board.CFrame:PointToObjectSpace(head.Position).Z >= -board.Size.Z / 2 then
		return
	end

	local ax, ay = a.X * zone.width, a.Y * zone.height
	local bx, by = b.X * zone.width, b.Y * zone.height
	local wa, wb = C.toWorld(zone, board, ax, ay), C.toWorld(zone, board, bx, by)
	if (wa - wb).Magnitude > C.MaxSegmentStuds then
		return
	end
	local reach = Data.stat(player, "Reach") + tool.reach + 2 -- small slack for latency
	if (wa - head.Position).Magnitude > reach or (wb - head.Position).Magnitude > reach then
		return
	end

	Data.scrub(player)
	rubbed:Fire(zone.id, player, wa, wb) -- ScribblerServer: rubbing the Scribbler hurts it (even with a full bucket)

	local capacity = Data.stat(player, "Capacity")
	local dust = player:GetAttribute("Dust") or 0
	local space = capacity - dust
	if space <= 0 then
		if not fullWarned[player] then
			fullWarned[player] = true
			Data.notify(player, "Bucket full! Sell it at the SELL pad", "warn")
		end
		return
	end
	fullWarned[player] = false

	local r = C.brushRadius(Data.stat(player, "BrushSize"), toolId, C.classMul(player, "Radius"), zone)
	local n = stampBoard(s, ax, ay, bx, by, r, space, tool.strength)
	if n == 0 then
		return
	end
	s.cleaned += n
	credit(s, player, n)
	s.revision += 1
	s.percentDirty = true
	remotes.BoardDelta:FireAllClients(zone.id, "stamp", s.revision, ax, ay, bx, by, r, n, tool.strength)
	checkStickers(s, math.min(ax, bx) - r, math.min(ay, by) - r, math.max(ax, bx) + r, math.max(ay, by) + r, player)

	-- Ink Potion (BAG): x2 ink, still never more than the bucket holds
	local gain = if C.potionOn(player, "Ink") then math.max(n, math.min(n * 2, Data.stat(player, "Capacity") - dust)) else n
	player:SetAttribute("Dust", dust + gain)
	player:SetAttribute("InkCents", (player:GetAttribute("InkCents") or 0) + gain * zone.value * C.classMul(player, "InkValue"))
	Data.quest(player, "dust", n)
	if dust + n >= capacity then
		Data.quest(player, "fill")
		fullWarned[player] = true
		Data.notify(player, "Bucket full! Sell it at the SELL pad", "warn")
	end

	if s.cleaned >= s.totalInk then
		finished(s)
	end
end)

-- Admin panel hook (AdminServer calls this; players cannot reach it):
--   Invoke(cmd, zoneId)
--   "reset"  -> fresh dirty board now
--   "clean"  -> erase the whole board (BOARD CLEAN + new board after the delay)
--   "almost" -> erase everything except a strip along the bottom (to test the finish)
local command = Instance.new("BindableFunction")
command.Name = "BoardCommand"
command.OnInvoke = function(cmd: string, zoneId: number?, admin: Player?)
	local s = states[zoneId or 1]
	if not s then
		return false
	end
	local z = s.zone
	if cmd == "reset" then
		resetBoard(s)
		return true
	end
	if s.resetting then
		return false
	end
	local ax, ay, bx, by, r
	s.adminUsed = true
	if cmd == "clean" then
		ax, ay, bx, by, r = 0, z.height / 2, z.width, z.height / 2, z.height
	elseif cmd == "almost" then
		ax, ay, bx, by, r = 0, 0, z.width, 0, z.height * 0.95
	else
		return false
	end
	local n = stampBoard(s, ax, ay, bx, by, r, s.totalInk, C.InkLayers)
	s.cleaned += n
	credit(s, admin, n) -- so the admin sees the BOARD CLEAN screen and gets gems when testing
	s.revision += 1
	setPercent(s)
	remotes.BoardDelta:FireAllClients(z.id, "stamp", s.revision, ax, ay, bx, by, r, n, C.InkLayers)
	checkStickers(s, 0, 0, z.width, z.height, nil)
	if s.cleaned >= s.totalInk then
		finished(s)
	end
	return true
end
command.Parent = script

-- Drone hook (DroneServer calls this; players cannot reach it):
--   Invoke("find", zoneId, nearX?, nearY?, radius?) -> px, py, worldPos   (a random inked pixel, or nil)
--   Invoke("erase", zoneId, px, py, radiusPx, limit, owner) -> layersRemoved, cents
--   Invoke("stamp", zoneId, {ax, ay, bx, by, r, limit, strength}, owner) -> layersRemoved, cents   (CartServer)
--   Invoke("ink", zoneId, {ax, ay, bx, by, r, layers, colour}) -> layersAdded   (ScribblerServer)
local droneApi = Instance.new("BindableFunction")
droneApi.Name = "DroneApi"
droneApi.OnInvoke = function(cmd: string, zoneId: number, a: number?, b: number?, c: number?, d: number?, owner: Player?)
	local s = states[zoneId]
	if not s or s.resetting then
		return nil
	end
	local z = s.zone
	if cmd == "find" then
		for i = 1, 400 do
			local px, py
			if a and b and c and i <= 200 then -- first look near the given spot
				px = math.clamp(math.floor(a + rng:NextNumber(-c, c)), 4, z.width - 5)
				py = math.clamp(math.floor(b + rng:NextNumber(-c, c)), 4, z.height - 5)
			else
				px, py = rng:NextInteger(4, z.width - 5), rng:NextInteger(4, z.height - 5)
			end
			if buffer.readu8(s.mask, py * z.width + px) > 0 then
				return px, py, C.toWorld(z, s.board, px, py)
			end
		end
		return nil
	elseif cmd == "ink" and typeof(a) == "table" then
		-- Scribbler draws new ink: {ax, ay, bx, by, r, layers, colour} -> layers added
		local t = a :: { number }
		local added = Raster.draw(s.mask, z.width, z.height, t[1], t[2], t[3], t[4], t[5], t[6])
		if added == 0 then
			return 0
		end
		s.totalInk += added
		s.revision += 1
		s.percentDirty = true
		remotes.BoardDelta:FireAllClients(z.id, "ink", s.revision, t[1], t[2], t[3], t[4], t[5], t[6], t[7])
		return added
	elseif cmd == "stamp" and typeof(a) == "table" then
		local t = a :: { number }
		local who = b :: any
		local n = stampBoard(s, t[1], t[2], t[3], t[4], t[5], t[6], t[7])
		if n == 0 then
			return 0, 0
		end
		s.cleaned += n
		credit(s, who, n)
		s.revision += 1
		s.percentDirty = true
		remotes.BoardDelta:FireAllClients(z.id, "stamp", s.revision, t[1], t[2], t[3], t[4], t[5], n, t[7])
		checkStickers(s, math.min(t[1], t[3]) - t[5], math.min(t[2], t[4]) - t[5], math.max(t[1], t[3]) + t[5], math.max(t[2], t[4]) + t[5], who)
		if s.cleaned >= s.totalInk then
			finished(s)
		end
		return n, n * z.value
	elseif cmd == "erase" and a and b and c and d then
		local n = stampBoard(s, a, b, a, b, c, d, 1)
		if n == 0 then
			return 0, 0
		end
		s.cleaned += n
		credit(s, owner, n)
		s.revision += 1
		s.percentDirty = true
		remotes.BoardDelta:FireAllClients(z.id, "stamp", s.revision, a, b, a, b, c, n, 1)
		checkStickers(s, a - c, b - c, a + c, b + c, owner)
		if s.cleaned >= s.totalInk then
			finished(s)
		end
		return n, n * z.value
	end
	return nil
end
droneApi.Parent = script

Players.PlayerAdded:Connect(function()
	local n = #Players:GetPlayers()
	for _, s in states do
		s.peak = math.max(s.peak or 0, n)
	end
end)

Players.PlayerRemoving:Connect(function(p)
	buckets[p] = nil
	snapshotTimes[p] = nil
	for _, s in states do
		s.contrib[p] = nil
	end
	fullWarned[p] = nil
end)

-- Robux Mega Board Wipe (wipes ~fraction of remaining ink across Zone 1 in dramatic sweeping bands!)
local nukeFn = Instance.new("BindableFunction")
nukeFn.Name = "Nuke"
nukeFn.OnInvoke = function(buyer: Player?, fraction: number?)
	local s = states[1]
	if not s or s.resetting then return false, 0 end
	local z = s.zone
	local frac = math.clamp(fraction or 0.40, 0.1, 0.9)
	local targetLayers = math.max(1, math.floor((s.totalInk - s.cleaned) * frac))
	local totalRemoved = 0
	local totalCents = 0
	local bands = 8
	local bandR = math.max(18, math.floor(z.height / (bands * 1.4)))
	for b = 1, bands do
		if s.resetting or totalRemoved >= targetLayers then break end
		local y = math.clamp(math.floor(((b - 0.5) / bands) * z.height), 4, z.height - 5)
		local rem = targetLayers - totalRemoved
		local n = stampBoard(s, 4, y, z.width - 5, y, bandR, math.ceil(rem / (bands - b + 1)) + 800, 3)
		if n > 0 then
			totalRemoved += n
			s.cleaned += n
			credit(s, buyer, n)
			totalCents += n * z.value
			s.revision += 1
			s.percentDirty = true
			remotes.BoardDelta:FireAllClients(z.id, "stamp", s.revision, 4, y, z.width - 5, y, bandR, n, 3)
		end
		task.wait(0.08)
	end
	if buyer and totalCents > 0 then
		Data.addCents(buyer, math.floor(totalCents * Data.sellMultiplier(buyer)))
	end
	if s.cleaned >= s.totalInk and not s.resetting then
		finished(s)
	end
	return true, totalRemoved
end
nukeFn.Parent = script



