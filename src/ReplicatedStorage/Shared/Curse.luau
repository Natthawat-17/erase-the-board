--!native
-- CURSED INK (World 2, made by Claude). A cursed board is a clean parchment page with STROKES of purple ink on it:
-- lines of cursed handwriting (each word = one stroke), rune circles, spirals, stars, eyes, crescents and skulls.
-- Every stroke is one polyline with a radius and an ink layer count, generated from a seed (zone + round), so the
-- server and every client build exactly the same strokes without sending them.
--
-- The fight-back rule ("strokes rewrite") lives in BoardServer: a stroke that was partly erased and then left alone
-- for C.CurseRewrite seconds is drawn again in full (BoardDelta "curse", strokeId). Clients redraw it with redraw().
--
-- ids: optional u16 buffer (2 bytes per pixel) = 1-based stroke id that owns each inked pixel (server only).

local Raster = require(script.Parent.Raster)
local StrokeFont = require(script.Parent.StrokeFont)

local Curse = {}

export type Stroke = { pts: { number }, r: number, layers: number, cx: number, cy: number, char: string? } -- char: a letter of zone.text

local function seedOf(zoneId: number, round: number): number
	return round * 7919 + zoneId * 131 + 77
end

-- Build the stroke list of a board. gutter = half width (px) of a strip down the middle kept clean (book spine), or 0.
-- text = words written in cursed capitals across the top of the page (Config zone.text), or nil.
function Curse.strokes(zoneId: number, round: number, W: number, H: number, gutter: number, text: string?): { Stroke }
	local rng = Random.new(seedOf(zoneId, round))
	local list: { Stroke } = {}
	local occupied: { { number } } = {} -- symbol circles {x, y, r} that handwriting avoids
	local scale = math.clamp(math.min(W, H) / 230, 0.45, 1.3) -- symbol size follows the board size
	local margin = math.max(6, math.floor(10 * scale))

	local function add(pts: { number }, r: number, layers: number, char: string?)
		if #pts < 4 then
			return
		end
		local sx, sy, n = 0, 0, #pts / 2
		for k = 1, #pts, 2 do
			sx += pts[k]
			sy += pts[k + 1]
		end
		table.insert(list, { pts = pts, r = r, layers = layers, cx = sx / n, cy = sy / n, char = char })
	end
	local function inGutter(x: number): boolean
		return gutter > 0 and math.abs(x - W / 2) < gutter + 4
	end
	local function freeSpot(x: number, y: number, rad: number): boolean
		if x - rad < margin or x + rad > W - margin or y - rad < margin or y + rad > H - margin then
			return false
		end
		if gutter > 0 and math.abs(x - W / 2) < gutter + rad + 4 then
			return false
		end
		for _, o in occupied do
			if (x - o[1]) ^ 2 + (y - o[2]) ^ 2 < (rad + o[3] + 4) ^ 2 then
				return false
			end
		end
		return true
	end

	-- 0) the page's words (zone.text, "|" = new line) in cursed capitals on the right side, half way down; everything
	--    else keeps clear of them ----------------------------------------------------------------------------------------
	if text and text ~= "" then
		local lines = string.split(text, "|")
		local h = math.min(H * 0.05, 14)
		local widest = 0
		for _, l in lines do
			widest = math.max(widest, StrokeFont.width(l, h))
		end
		local room = W * 0.7
		if widest > room then
			h *= room / widest
		end
		local lineGap = h * 0.6
		local block = #lines * h + (#lines - 1) * lineGap
		local y0 = (H - block) / 2
		for i, l in lines do
			local tw = StrokeFont.width(l, h)
			local x0 = W - margin - 4 - tw -- right-aligned
			local y = y0 + (i - 1) * (h + lineGap)
			for _, g in StrokeFont.layout(l, x0, y, h) do
				add(g.pts, math.max(1.6, h * 0.09), 2, g.char)
			end
			-- keep-out band around the line
			local step = h * 0.8
			local x = x0
			while x <= x0 + tw do
				table.insert(occupied, { x, y + h / 2, h * 0.8 })
				x += step
			end
		end
	end

	-- 1) symbols ------------------------------------------------------------------------------------------------------
	-- small pages (floating books) get one symbol so there is room left for lines of cursed writing
	local symbolCount = if W * H < 8000 then 1 else math.max(2, math.floor(W * H / 9000))
	for _ = 1, symbolCount do
		local rad = rng:NextNumber(14, 26) * scale
		local x, y
		for _ = 1, 40 do
			local tx, ty = rng:NextNumber(margin, W - margin), rng:NextNumber(margin, H - margin)
			if freeSpot(tx, ty, rad) then
				x, y = tx, ty
				break
			end
		end
		if not x then
			continue
		end
		table.insert(occupied, { x, y, rad })
		local r = rng:NextNumber(2.2, 3.2) * math.max(0.8, scale)
		local kind = rng:NextInteger(1, 6)
		if kind == 1 then -- rune circle: ring + star inside (2 strokes)
			local ring = {}
			for a = 0, math.pi * 2 + 0.05, 0.12 do
				table.insert(ring, x + math.cos(a) * rad)
				table.insert(ring, y + math.sin(a) * rad)
			end
			add(ring, r, 3)
			local star = {}
			for k = 0, 5 do
				local a = -math.pi / 2 + k * math.pi * 4 / 5
				table.insert(star, x + math.cos(a) * rad * 0.7)
				table.insert(star, y + math.sin(a) * rad * 0.7)
			end
			add(star, r * 0.8, 2)
		elseif kind == 2 then -- spiral
			local sp = {}
			for a = 0, math.pi * 5, 0.15 do
				local rr = rad * a / (math.pi * 5)
				table.insert(sp, x + math.cos(a) * rr)
				table.insert(sp, y + math.sin(a) * rr)
			end
			add(sp, r, 2)
		elseif kind == 3 then -- crescent moon
			local m = {}
			for a = 0.6, math.pi * 2 - 0.6, 0.12 do
				table.insert(m, x + math.cos(a) * rad)
				table.insert(m, y + math.sin(a) * rad)
			end
			for a = math.pi * 2 - 0.9, 0.9, -0.12 do
				table.insert(m, x + rad * 0.35 + math.cos(a) * rad * 0.7)
				table.insert(m, y + math.sin(a) * rad * 0.7)
			end
			add(m, r, 3)
		elseif kind == 4 then -- eye: almond outline + pupil (2 strokes)
			local e = {}
			for t = 0, 1.001, 0.05 do
				table.insert(e, x - rad + t * rad * 2)
				table.insert(e, y - math.sin(t * math.pi) * rad * 0.55)
			end
			for t = 1, -0.001, -0.05 do
				table.insert(e, x - rad + t * rad * 2)
				table.insert(e, y + math.sin(t * math.pi) * rad * 0.55)
			end
			add(e, r, 2)
			local p = {}
			for a = 0, math.pi * 2 + 0.1, 0.3 do
				table.insert(p, x + math.cos(a) * rad * 0.2)
				table.insert(p, y + math.sin(a) * rad * 0.2)
			end
			add(p, r * 1.3, 3)
		elseif kind == 5 then -- skull: round head + jaw, then two eye holes (3 strokes)
			local s = {}
			for a = math.pi * 0.75, math.pi * 2.25, 0.12 do
				table.insert(s, x + math.cos(a) * rad * 0.8)
				table.insert(s, y + math.sin(a) * rad * 0.75)
			end
			table.insert(s, x + rad * 0.35)
			table.insert(s, y + rad * 0.95)
			table.insert(s, x - rad * 0.35)
			table.insert(s, y + rad * 0.95)
			table.insert(s, s[1])
			table.insert(s, s[2])
			add(s, r, 2)
			for _, side in { -1, 1 } do
				local eye = {}
				for a = 0, math.pi * 2 + 0.1, 0.4 do
					table.insert(eye, x + side * rad * 0.36 + math.cos(a) * rad * 0.09)
					table.insert(eye, y - rad * 0.05 + math.sin(a) * rad * 0.11)
				end
				add(eye, r * 0.9, 3)
			end
		else -- star
			local st = {}
			for k = 0, 5 do
				local a = -math.pi / 2 + k * math.pi * 4 / 5
				table.insert(st, x + math.cos(a) * rad)
				table.insert(st, y + math.sin(a) * rad)
			end
			add(st, r, 2)
		end
	end

	-- 2) cursed handwriting rows (each word = one stroke) --------------------------------------------------------------
	local small = W * H < 8000 -- floating-book pages: tighter lines of shorter words
	local rowGap = if small then 10 else math.max(12, math.floor(19 * scale))
	local y = margin + rowGap * 0.6
	while y < H - margin do
		local x = margin + rng:NextNumber(0, 10)
		while x < W - margin - 14 do
			local len = if small then rng:NextNumber(12, 26) else rng:NextNumber(22, 60) * math.max(0.6, scale)
			local x1 = math.min(x + len, W - margin)
			-- skip words that cross the spine or a symbol
			local blocked = inGutter(x) or inGutter(x1) or (gutter > 0 and x < W / 2 and x1 > W / 2)
			if not blocked then
				for _, o in occupied do
					if math.abs(y - o[2]) < o[3] + rowGap * 0.6 and x1 > o[1] - o[3] - 4 and x < o[1] + o[3] + 4 then
						blocked = true
						break
					end
				end
			end
			if not blocked and x1 - x > 12 then
				local pts = {}
				local amp = rng:NextNumber(3, 6) * math.max(0.7, scale)
				local freq = rng:NextNumber(0.35, 0.6)
				local ph = rng:NextNumber(0, 6.28)
				local slant = rng:NextNumber(-0.15, 0.15)
				for t = 0, x1 - x, 1.5 do
					-- loopy cursive: a wave with a little backward curl every few letters
					local curl = math.sin(t * freq * 0.5 + ph) * amp * 0.5
					table.insert(pts, x + t + math.cos(t * freq + ph) * 1.6)
					table.insert(pts, y + math.sin(t * freq + ph) * amp + curl + slant * t * 0.1)
				end
				add(pts, rng:NextNumber(1.5, 2.3) * math.max(0.8, scale), if rng:NextNumber() < 0.3 then 2 else 1)
			end
			x = x1 + (if small then rng:NextNumber(4, 8) else rng:NextNumber(6, 14))
		end
		y += rowGap
	end
	return list
end

-- Draw one stroke into the mask (adds ink up to its layer count). onPixel(index, layersNow, added) per changed pixel.
-- Returns the layers added.
function Curse.drawStroke(mask: buffer, W: number, H: number, s: Stroke, onPixel: ((number, number, number) -> ())?): number
	local pts, added = s.pts, 0
	for k = 1, #pts - 3, 2 do
		added += Raster.draw(mask, W, H, pts[k], pts[k + 1], pts[k + 2], pts[k + 3], s.r, s.layers, onPixel)
	end
	return added
end

-- Fresh cursed board: clears the mask and draws every stroke. With `ids`, records which stroke owns each pixel and
-- returns (totalLayers, perStrokeLayers). Without ids returns totalLayers.
function Curse.fill(mask: buffer, ids: buffer?, W: number, H: number, strokes: { Stroke }): (number, { number }?)
	buffer.fill(mask, 0, 0)
	if ids then
		buffer.fill(ids, 0, 0)
	end
	local total = 0
	for k, s in strokes do
		total += Curse.drawStroke(mask, W, H, s, if ids
			then function(i)
				buffer.writeu16(ids, i * 2, k)
			end
			else nil)
	end
	if not ids then
		return total, nil
	end
	-- exact layers left per stroke (overlapping pixels belong to the stroke drawn last)
	local per = table.create(#strokes, 0)
	for i = 0, W * H - 1 do
		local v = buffer.readu8(mask, i)
		if v > 0 then
			local k = buffer.readu16(ids, i * 2)
			if k > 0 then
				per[k] += v
			end
		end
	end
	return total, per
end

return Curse
