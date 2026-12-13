--!native
-- Draws every zone's inky whiteboard with an EditableImage and replays strokes from the server.
-- Thick ink (2-3 layers, see Shared.Raster) is drawn darker; each pass peels one shade off.
-- Needs: Game Settings > Security > "Allow Mesh / Image APIs" = ON.

local RS = game:GetService("ReplicatedStorage")
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Raster = require(RS.Shared:WaitForChild("Raster"))
local Curse = require(RS.Shared:WaitForChild("Curse"))
local StrokeFont = require(RS.Shared:WaitForChild("StrokeFont"))
-- written across the middle of every whiteboard in big marker (erased with the rest of the ink)
local BOARD_TEXT = "TWOFISHFLY ♥ CVE_9"
local remotes = RS:WaitForChild("Remotes")

-- Colours (shared by every zone) --------------------------------------------------
local function hash(i: number): number
	-- cheap deterministic 0..1 noise per pixel
	local h = ((i + 1013) * 2654435761) % 4294967296
	return ((h // 65536) % 65536) / 65535
end

-- marker colours (index 1..5), drawn on top of a smeared ink film
local MARKERS = {
	{ 222, 48, 56 }, -- red
	{ 38, 92, 214 }, -- blue
	{ 32, 160, 78 }, -- green
	{ 34, 36, 48 }, -- black
	{ 150, 70, 200 }, -- purple
}

-- ink film colour per layer count (1 = thin grey-blue film, 3 = thick dark navy)
local FILM = {
	{ 170, 178, 200, 1.0 }, -- r, g, b, how much the smudge/marker colour shows
	{ 112, 120, 156, 0.8 },
	{ 58, 64, 98, 0.6 },
}

-- library-look boards (World 2, zone.style "cursed"): purple ink film per layer count, with the cursed pattern on top
local LIB_FILM = {
	{ 150, 118, 192, 1.0 },
	{ 98, 66, 148, 0.85 },
	{ 58, 34, 98, 0.7 },
}
local LIB_PATTERN = {
	[6] = { 220, 170, 255 }, -- cursed writing + symbols (lilac)
	[7] = { 255, 196, 232 }, -- the makers' names (pink)
	[8] = { 255, 80, 130 }, -- the heart
}

-- sumi-ink boards (World 3, zone.style "sumi"): grey ink wash per layer count (1 = light wash, 3 = charcoal), with
-- glossy black brush calligraphy, red hanko seals and the makers' names on top
local SUMI_FILM = {
	{ 186, 182, 176, 1.0 },
	{ 112, 108, 106, 0.85 },
	{ 58, 56, 60, 0.7 },
}
local SUMI_PATTERN = {
	[6] = { 12, 12, 16 }, -- brush calligraphy (glossy black)
	[7] = { 236, 104, 78 }, -- the makers' names (vermilion)
	[8] = { 255, 80, 110 }, -- the heart
	[9] = { 200, 38, 40 }, -- hanko seals (red)
}

-- cursed boards (World 2): purple ink per layer count (1 = faded violet, 3 = deep glowing purple)
local CURSE_INK = {
	{ 176, 120, 236 },
	{ 138, 64, 214 },
	{ 104, 30, 176 },
}

local handlers: { [number]: (string, number, ...any) -> () } = {}

local function startZone(zone: C.Zone)
	local board: BasePart?
	for _ = 1, 40 do
		board = C.getBoard(zone.id)
		if board then
			break
		end
		task.wait(0.5)
	end
	if not board then
		return
	end

	local W, H = zone.width, zone.height
	local TOTAL = W * H
	local size = Vector2.new(W, H)

	local ok, image = pcall(function()
		return AssetService:CreateEditableImage({ Size = size })
	end)
	if not ok or not image then
		warn("ERASE THE BOARD: EditableImage unavailable. Turn on Game Settings > Security > Allow Mesh / Image APIs.", image)
		return
	end

	local gui = board:FindFirstChild("ChalkGui") :: SurfaceGui?
	if not gui then
		gui = Instance.new("SurfaceGui")
		gui.Name = "ChalkGui"
		gui.Face = Enum.NormalId.Front
		gui.LightInfluence = 1
		gui.Parent = board
	end
	local label = Instance.new("ImageLabel")
	label.Name = "Chalk"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.ImageContent = Content.fromObject(image)
	label.Parent = gui

	local pixels = buffer.create(TOTAL * 4)
	local mask = buffer.create(TOTAL)
	local scribble = buffer.create(TOTAL) -- 0 = film only, 1..5 = marker colour
	local fullRedraw = true
	local cursed = zone.curse == true -- cursed-stroke boards (rewrite rule)
	local libLook = zone.style == "cursed" -- fully inked board drawn in the library look
	local sumi = zone.style == "sumi" -- fully inked board drawn in the World 3 sumi-ink look
	local look = cursed or libLook -- parchment paper
	local strokes: { Curse.Stroke } = {}
	local gutter = zone.gutter or 0
	local spine = zone.spine -- "left" / "right": this page's pixel edge at the book spine
	local dirtyRows: { [number]: boolean } = {}

	local function put(i: number, r: number, g: number, b: number)
		local o = i * 4
		buffer.writeu8(pixels, o, math.clamp(r, 0, 255))
		buffer.writeu8(pixels, o + 1, math.clamp(g, 0, 255))
		buffer.writeu8(pixels, o + 2, math.clamp(b, 0, 255))
		buffer.writeu8(pixels, o + 3, 255)
	end

	-- clean whiteboard: bright white with a faint sheen
	-- cursed boards: old parchment, darker towards the edges and in the book's gutter
	local function paintClean(i: number)
		local n = (hash(i) - 0.5) * 4
		if sumi then -- rice paper: warm white with long soft fibres
			local x, y = i % W, i // W
			local fib = math.noise(x / 5, y / 37, 8.4) * 6 + math.noise(x / 31, y / 31, 1.7) * 4
			put(i, 242 + fib + n, 238 + fib + n, 228 + fib * 0.9 + n)
			return
		end
		if look then
			local x, y = i % W, i // W
			local fib = (math.noise(x / 9, y / 31, 2.1) + math.noise(x / 40, y / 40, 5.3)) * 7
			local ex = math.min(x, W - 1 - x) / W
			local ey = math.min(y, H - 1 - y) / H
			local edge = math.clamp(1 - math.min(ex, ey) * 9, 0, 1) * 26
			local gut = if gutter > 0 then math.clamp(1 - math.abs(x - W / 2) / (gutter * 3), 0, 1) * 40 else 0
			if spine then -- crease shadow fading out from the spine edge
				local dist = if spine == "right" then W - 1 - x else x
				gut += math.clamp(1 - dist / (W * 0.14), 0, 1) ^ 2 * 48
			end
			local d = edge + gut
			put(i, 246 + fib + n - d, 234 + fib + n - d * 1.1, 206 + fib * 0.8 + n - d * 1.4)
			return
		end
		put(i, 248 + n, 250 + n, 253 + n)
	end

	local function drawScribbles(round: number)
		buffer.fill(scribble, 0, 0)
		local rng = Random.new(round * 7919 + zone.id * 131)
		local colour = 1
		local function dot(cx: number, cy: number, rad: number)
			for y = math.max(0, math.floor(cy - rad)), math.min(H - 1, math.floor(cy + rad)) do
				for x = math.max(0, math.floor(cx - rad)), math.min(W - 1, math.floor(cx + rad)) do
					if (x - cx) ^ 2 + (y - cy) ^ 2 <= rad * rad then
						buffer.writeu8(scribble, y * W + x, colour)
					end
				end
			end
		end
		local function line(ax: number, ay: number, bx: number, by: number, rad: number)
			local steps = math.max(1, math.ceil(math.max(math.abs(bx - ax), math.abs(by - ay))))
			for k = 0, steps do
				local t = k / steps
				dot(ax + (bx - ax) * t, ay + (by - ay) * t, rad)
			end
		end
		local count = math.floor(34 * TOTAL / (576 * 240)) -- same density on bigger boards
		for _ = 1, count do
			colour = rng:NextInteger(1, #MARKERS)
			local kind = rng:NextInteger(1, 6)
			local cx, cy = rng:NextNumber(30, W - 30), rng:NextNumber(25, H - 25)
			local rad = rng:NextNumber(1.6, 3.2)
			if kind == 1 then -- wavy line
				local len, amp, freq = rng:NextNumber(60, 200), rng:NextNumber(3, 14), rng:NextNumber(0.03, 0.12)
				for t = 0, len, 1 do
					dot(cx - len / 2 + t, cy + math.sin(t * freq) * amp, rad)
				end
			elseif kind == 2 then -- circle
				local rr = rng:NextNumber(8, 28)
				for a = 0, math.pi * 2, 0.04 do
					dot(cx + math.cos(a) * rr, cy + math.sin(a) * rr, rad)
				end
			elseif kind == 3 then -- zig-zag "handwriting"
				local x, y = cx, cy
				for _ = 1, rng:NextInteger(6, 14) do
					local nx, ny = x + rng:NextNumber(4, 12), cy + rng:NextNumber(-10, 10)
					line(x, y, nx, ny, rad)
					x, y = nx, ny
				end
			elseif kind == 4 then -- star
				local rr = rng:NextNumber(10, 24)
				local px, py
				for k = 0, 5 do
					local a = -math.pi / 2 + k * math.pi * 4 / 5
					local x, y = cx + math.cos(a) * rr, cy + math.sin(a) * rr
					if px then
						line(px, py, x, y, rad)
					end
					px, py = x, y
				end
			elseif kind == 5 then -- smiley
				local rr = rng:NextNumber(12, 22)
				for a = 0, math.pi * 2, 0.04 do
					dot(cx + math.cos(a) * rr, cy + math.sin(a) * rr, rad)
				end
				dot(cx - rr * 0.35, cy - rr * 0.3, rad * 1.4)
				dot(cx + rr * 0.35, cy - rr * 0.3, rad * 1.4)
				for a = 0.5, math.pi - 0.5, 0.05 do
					dot(cx + math.cos(a) * rr * 0.55, cy + math.sin(a) * rr * 0.45, rad)
				end
			else -- maths: "x + y = ?"-style crosses and bars
				local s = rng:NextNumber(5, 9)
				local x = cx - s * 5
				for k = 1, rng:NextInteger(3, 5) do
					if k % 2 == 1 then
						line(x - s, cy - s, x + s, cy + s, rad)
						line(x - s, cy + s, x + s, cy - s, rad)
					else
						line(x - s, cy, x + s, cy, rad)
						line(x, cy - s, x, cy + s, rad)
					end
					x += s * 3
				end
			end
		end
		-- the makers' names in marker on the right side of the board, half way up: purple letters, red heart
		local h = math.floor(H * 0.07) -- 7% of the board height
		local tw = StrokeFont.width(BOARD_TEXT, h)
		if tw > W * 0.92 then
			h = math.floor(h * W * 0.92 / tw)
			tw = StrokeFont.width(BOARD_TEXT, h)
		end
		local textRad = math.max(2, h * 0.06)
		for _, st in StrokeFont.layout(BOARD_TEXT, W - tw - W * 0.05, (H - h) / 2, h) do
			colour = if st.char == "♥" then 1 else 5
			local pts = st.pts
			for k = 1, #pts - 3, 2 do
				line(pts[k], pts[k + 1], pts[k + 2], pts[k + 3], textRad)
			end
		end
	end

	-- World 3 look: big tapered brush strokes and kanji-like clusters (code 6), red hanko seals (9), names (7 / 8)
	local function drawSumiPattern(round: number)
		buffer.fill(scribble, 0, 0)
		local rng = Random.new(round * 4099 + zone.id * 61 + 3)
		local code = 6
		local function dot(cx: number, cy: number, rad: number)
			for y = math.max(0, math.floor(cy - rad)), math.min(H - 1, math.floor(cy + rad)) do
				for x = math.max(0, math.floor(cx - rad)), math.min(W - 1, math.floor(cx + rad)) do
					if (x - cx) ^ 2 + (y - cy) ^ 2 <= rad * rad then
						buffer.writeu8(scribble, y * W + x, code)
					end
				end
			end
		end
		-- one brush stroke: press (fat), drag (thinning), lift (tapered tail)
		local function stroke(ax: number, ay: number, bx: number, by: number, rad: number, bend: number)
			local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
			local steps = math.max(2, math.ceil(len / 1.5))
			local nx, ny = -(by - ay) / math.max(len, 1), (bx - ax) / math.max(len, 1)
			for k = 0, steps do
				local t = k / steps
				local off = math.sin(t * math.pi) * bend
				local r = rad * (if t < 0.12 then 0.8 + t * 3 else 1.15 - t * 0.85)
				dot(ax + (bx - ax) * t + nx * off, ay + (by - ay) * t + ny * off, math.max(1, r))
			end
		end
		local scale = math.sqrt(TOTAL / (1020 * 575))
		-- kanji-like glyph clusters in columns, like the concept's calligraphy
		for _ = 1, math.floor(10 * scale * scale) do
			code = 6
			local gx, gy, gs = rng:NextNumber(60, W - 60), rng:NextNumber(60, H - 60), rng:NextNumber(34, 70) * scale
			for _ = 1, rng:NextInteger(3, 6) do
				local ax, ay = gx + rng:NextNumber(-0.5, 0.5) * gs, gy + rng:NextNumber(-0.5, 0.5) * gs
				local horiz = rng:NextNumber() < 0.5
				local bx = ax + (if horiz then rng:NextNumber(0.4, 1) * gs else rng:NextNumber(-0.2, 0.2) * gs)
				local by = ay + (if horiz then rng:NextNumber(-0.15, 0.15) * gs else rng:NextNumber(0.4, 1) * gs)
				stroke(ax, ay, bx, by, rng:NextNumber(3.5, 6.5) * scale, rng:NextNumber(-6, 6))
			end
		end
		-- a few long sweeping strokes across the scroll
		for _ = 1, math.floor(6 * scale * scale) do
			code = 6
			local ax, ay = rng:NextNumber(40, W - 40), rng:NextNumber(40, H - 40)
			local a = rng:NextNumber(-0.6, 0.6) + (if rng:NextNumber() < 0.3 then math.pi / 2 else 0)
			local len = rng:NextNumber(120, 300) * scale
			stroke(ax, ay, ax + math.cos(a) * len, ay + math.sin(a) * len, rng:NextNumber(7, 12) * scale, rng:NextNumber(-30, 30))
		end
		-- red hanko seals: a hollow square with a seal-script mark inside
		for _ = 1, 4 do
			code = 9
			local sz = rng:NextNumber(34, 56) * scale
			local x0, y0 = rng:NextNumber(30, W - 30 - sz), rng:NextNumber(30, H - 30 - sz)
			local b = math.max(2, sz * 0.09)
			stroke(x0, y0, x0 + sz, y0, b, 0); stroke(x0 + sz, y0, x0 + sz, y0 + sz, b, 0)
			stroke(x0 + sz, y0 + sz, x0, y0 + sz, b, 0); stroke(x0, y0 + sz, x0, y0, b, 0)
			for k = 1, 3 do
				local yy = y0 + sz * k / 4
				stroke(x0 + sz * 0.22, yy, x0 + sz * 0.78, yy + rng:NextNumber(-3, 3), b * 0.7, 0)
			end
			stroke(x0 + sz * 0.5, y0 + sz * 0.18, x0 + sz * 0.5, y0 + sz * 0.82, b * 0.7, 0)
		end
		-- the makers' names, right side half way up (same as the other boards)
		local h = math.floor(H * 0.07)
		local tw = StrokeFont.width(BOARD_TEXT, h)
		if tw > W * 0.92 then
			h = math.floor(h * W * 0.92 / tw)
			tw = StrokeFont.width(BOARD_TEXT, h)
		end
		local textRad = math.max(2, h * 0.06)
		for _, st in StrokeFont.layout(BOARD_TEXT, W - tw - W * 0.05, (H - h) / 2, h) do
			code = if st.char == "♥" then 8 else 7
			local pts = st.pts
			for k = 1, #pts - 3, 2 do
				stroke(pts[k], pts[k + 1], pts[k + 2], pts[k + 3], textRad, 0)
			end
		end
	end

	-- dirty board pixel with `layers` of ink: marker line, or the smeared ink film around it
	local function paintInk(i: number, layers: number)
		if layers <= 0 then
			paintClean(i)
			return
		end
		if sumi then
			local f = SUMI_FILM[math.min(layers, #SUMI_FILM)]
			local grain = (hash(i) - 0.5) * 8
			local c = SUMI_PATTERN[buffer.readu8(scribble, i)]
			if c then
				local k = 0.55 + 0.45 * f[4]
				put(i, c[1] * k + grain, c[2] * k + grain, c[3] * k + grain)
			else
				local x, y = i % W, i // W
				-- ink wash: soft blooms and streaks along the brush direction
				local wash = (math.noise(x / 60, y / 22, 3.3) * 26 + math.noise(x / 11, y / 11, 9.1) * 8) * f[4]
				put(i, f[1] + wash + grain, f[2] + wash + grain, f[3] + wash * 1.05 + grain)
			end
			return
		end
		if libLook then
			local f = LIB_FILM[math.min(layers, #LIB_FILM)]
			local grain = (hash(i) - 0.5) * 10
			local m = buffer.readu8(scribble, i)
			local c = LIB_PATTERN[m]
			if c then
				local k = f[4]
				put(i, c[1] * k + grain, c[2] * k + grain, c[3] * k + grain)
			else
				local x, y = i % W, i // W
				local smudge = (math.noise(x / 46, y / 46, 0.5) * 30 + math.noise(x / 13, y / 13, 4.2) * 9) * f[4]
				put(i, f[1] + smudge + grain, f[2] + smudge * 0.8 + grain, f[3] + smudge + grain)
			end
			return
		end
		if cursed then
			local c = CURSE_INK[math.min(layers, #CURSE_INK)]
			local g = (hash(i) - 0.5) * 14
			put(i, c[1] + g, c[2] + g * 0.6, c[3] + g)
			return
		end
		local f = FILM[math.min(layers, #FILM)]
		local x, y = i % W, i // W
		local grain = (hash(i) - 0.5) * 12
		local m = buffer.readu8(scribble, i)
		if m > 0 then
			local c = MARKERS[m]
			local k = f[4]
			put(i, c[1] * k + grain, c[2] * k + grain, c[3] * k + grain)
		else
			local smudge = (math.noise(x / 46, y / 46, 0.5) * 34 + math.noise(x / 13, y / 13, 4.2) * 10) * f[4]
			put(i, f[1] + smudge + grain, f[2] + smudge + grain, f[3] + smudge * 0.6 + grain)
		end
	end

	local function paintAll()
		for i = 0, TOTAL - 1 do
			paintInk(i, buffer.readu8(mask, i))
		end
		fullRedraw = true
	end

	-- library look: the cursed pattern (writing, symbols, zone.text) as colours over the ink film (looks only: the
	-- board itself is a normal fully inked board)
	local function drawCursePattern(round: number)
		buffer.fill(scribble, 0, 0)
		local tmp = buffer.create(TOTAL)
		for _, st in Curse.strokes(zone.id, round, W, H, 0, zone.text) do
			local col = if st.char == "♥" then 8 elseif st.char then 7 else 6
			Curse.drawStroke(tmp, W, H, st, function(i)
				buffer.writeu8(scribble, i, col)
			end)
		end
	end

	local function fillBoard(round: number)
		if sumi then
			drawSumiPattern(round)
			Raster.fill(mask, W, H, Raster.seed(zone.id, round), C.InkLayers, zone.thick, zone.veryThick)
			paintAll()
			return
		end
		if libLook then
			drawCursePattern(round)
			Raster.fill(mask, W, H, Raster.seed(zone.id, round), C.InkLayers, zone.thick, zone.veryThick)
			paintAll()
			return
		end
		if cursed then
			strokes = Curse.strokes(zone.id, round, W, H, gutter, zone.text)
			Curse.fill(mask, nil, W, H, strokes)
			paintAll()
			return
		end
		drawScribbles(round)
		Raster.fill(mask, W, H, Raster.seed(zone.id, round), C.InkLayers, zone.thick, zone.veryThick)
		paintAll()
	end

	local function revealPixel(i: number, layersLeft: number)
		paintInk(i, layersLeft)
		dirtyRows[i // W] = true
	end

	-- Sync with server -----------------------------------------------------------
	local revision: number? = nil
	local pending: { [number]: { any } } = {}

	local function applyEvent(ev: { any })
		local kind = ev[1]
		if kind == "stamp" then
			Raster.stamp(mask, W, H, ev[3], ev[4], ev[5], ev[6], ev[7], ev[8], ev[9] or 1, revealPixel)
		elseif kind == "ink" then -- Scribbler: (ax, ay, bx, by, r, layers, marker colour)
			local colour = ev[9] or 1
			Raster.draw(mask, W, H, ev[3], ev[4], ev[5], ev[6], ev[7], ev[8], function(i, layers)
				buffer.writeu8(scribble, i, colour)
				revealPixel(i, layers)
			end)
		elseif kind == "curse" then -- a half-erased cursed stroke wrote itself again: (strokeId)
			local st = strokes[ev[3]]
			if st then
				Curse.drawStroke(mask, W, H, st, revealPixel)
			end
		elseif kind == "reset" then
			fillBoard(ev[3])
		end
	end

	local function drain()
		while revision and pending[revision + 1] do
			revision += 1
			local ev = pending[revision]
			pending[revision] = nil
			applyEvent(ev)
		end
	end

	handlers[zone.id] = function(kind, rev, ...)
		if revision and rev <= revision then
			return
		end
		pending[rev] = { kind, rev, ... }
		drain()
	end

	local function snapshot(): boolean
		local success, rev, round, bits = pcall(function()
			return remotes.BoardSnapshot:InvokeServer(zone.id)
		end)
		if not success or not rev then
			return false
		end
		if cursed then
			strokes = Curse.strokes(zone.id, round, W, H, gutter, zone.text)
		elseif libLook then
			drawCursePattern(round)
		elseif sumi then
			drawSumiPattern(round)
		else
			drawScribbles(round)
		end
		Raster.unpack(bits, TOTAL, mask)
		paintAll()
		revision = rev
		for n in pending do
			if n <= rev then
				pending[n] = nil
			end
		end
		drain()
		return true
	end

	task.spawn(function()
		while not snapshot() do
			task.wait(1)
		end
		-- if we ever fall behind (missing revision), resync
		while true do
			task.wait(2)
			if revision and next(pending) and not pending[revision + 1] then
				snapshot()
			end
		end
	end)

	-- Upload changed rows each frame
	RunService.RenderStepped:Connect(function()
		if fullRedraw then
			fullRedraw = false
			table.clear(dirtyRows)
			image:WritePixelsBuffer(Vector2.zero, size, pixels)
			game:GetService("Players").LocalPlayer:SetAttribute("BoardReady", true) -- the loading screen waits for this
			return
		end
		if next(dirtyRows) then
			local minY, maxY = H, -1
			for y in dirtyRows do
				if y < minY then minY = y end
				if y > maxY then maxY = y end
			end
			table.clear(dirtyRows)
			local rows = maxY - minY + 1
			local slice = buffer.create(rows * W * 4)
			buffer.copy(slice, 0, pixels, minY * W * 4, rows * W * 4)
			image:WritePixelsBuffer(Vector2.new(0, minY), Vector2.new(W, rows), slice)
		end
	end)
end

-- one listener for every zone; events that arrive before a zone is ready are kept
local early: { [number]: { { any } } } = {}
remotes:WaitForChild("BoardDelta").OnClientEvent:Connect(function(zoneId, ...)
	local handler = handlers[zoneId]
	if handler then
		handler(...)
	else
		early[zoneId] = early[zoneId] or {}
		table.insert(early[zoneId], table.pack(...))
	end
end)

for _, zone in C.Zones do
	task.spawn(function()
		startZone(zone)
		local handler = handlers[zone.id]
		if handler and early[zone.id] then
			for _, ev in early[zone.id] do
				handler(table.unpack(ev, 1, ev.n))
			end
			early[zone.id] = nil
		end
	end)
end
