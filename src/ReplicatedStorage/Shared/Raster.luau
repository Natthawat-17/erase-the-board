--!native
-- Shared board maths. The server and every client run exactly the same loops with the
-- same numbers, so they agree on the board without sending pixel lists over the network.
--
-- mask: buffer of u8, one per pixel = ink layers left (0 = clean, 1 = thin film,
-- 2 = thick ink, 3 = very thick). A stroke removes up to `strength` layers per pixel.

local Raster = {}

-- Thick-ink patches come from smooth noise seeded by the zone + round number.
-- thick / veryThick: noise level above which a pixel gets 2 / 3 layers (higher = fewer).
-- Each zone sets its own levels in Config.Zones.
function Raster.layersAt(x: number, y: number, seed: number, maxLayers: number, thick: number, veryThick: number): number
	local n = math.noise(x / 42, y / 42, seed) + math.noise(x / 14, y / 14, seed + 7.3) * 0.3
	local l = 1
	if n > thick then
		l = 2
	end
	if n > veryThick then
		l = 3
	end
	return math.min(l, maxLayers)
end

-- noise seed for a zone's board in a given round
function Raster.seed(zoneId: number, round: number): number
	return round * 1.618 + zoneId * 37.31
end

-- Fill a fresh board. Returns the total number of layers (= ink on the board).
function Raster.fill(mask: buffer, width: number, height: number, seed: number, maxLayers: number, thick: number, veryThick: number): number
	local total = 0
	for y = 0, height - 1 do
		local row = y * width
		for x = 0, width - 1 do
			local l = Raster.layersAt(x, y, seed, maxLayers, thick, veryThick)
			buffer.writeu8(mask, row + x, l)
			total += l
		end
	end
	return total
end

-- Stamp a capsule from (ax,ay) to (bx,by) with radius r, removing up to `strength`
-- layers from each inked pixel. Stops after `limit` layers. onPixel(index, layersLeft, removed)
-- is called for every pixel that changed. Returns how many layers were removed.
function Raster.stamp(
	mask: buffer, width: number, height: number,
	ax: number, ay: number, bx: number, by: number, r: number,
	limit: number, strength: number, onPixel: ((number, number, number) -> ())?
): number
	local dx, dy = bx - ax, by - ay
	local lenSq = dx * dx + dy * dy
	local rr = r * r
	local count = 0
	local y0 = math.max(0, math.floor(math.min(ay, by) - r))
	local y1 = math.min(height - 1, math.floor(math.max(ay, by) + r))
	local x0 = math.max(0, math.floor(math.min(ax, bx) - r))
	local x1 = math.min(width - 1, math.floor(math.max(ax, bx) + r))
	for y = y0, y1 do
		local cy = y + 0.5 - ay
		local row = y * width
		for x = x0, x1 do
			local i = row + x
			local v = buffer.readu8(mask, i)
			if v > 0 then
				local cx = x + 0.5 - ax
				local t = 0
				if lenSq > 0 then
					t = math.clamp((cx * dx + cy * dy) / lenSq, 0, 1)
				end
				local ex, ey = cx - dx * t, cy - dy * t
				if ex * ex + ey * ey <= rr then
					local take = math.min(v, strength, limit - count)
					v -= take
					buffer.writeu8(mask, i, v)
					count += take
					if onPixel then
						onPixel(i, v, take)
					end
					if count >= limit then
						return count
					end
				end
			end
		end
	end
	return count
end

-- Draw NEW ink (the Scribbler event): every pixel in the capsule gets at least `layers` layers.
-- onPixel(index, layersNow, added) is called for every pixel that changed. Returns layers added.
function Raster.draw(
	mask: buffer, width: number, height: number,
	ax: number, ay: number, bx: number, by: number, r: number,
	layers: number, onPixel: ((number, number, number) -> ())?
): number
	local dx, dy = bx - ax, by - ay
	local lenSq = dx * dx + dy * dy
	local rr = r * r
	local added = 0
	local y0 = math.max(0, math.floor(math.min(ay, by) - r))
	local y1 = math.min(height - 1, math.floor(math.max(ay, by) + r))
	local x0 = math.max(0, math.floor(math.min(ax, bx) - r))
	local x1 = math.min(width - 1, math.floor(math.max(ax, bx) + r))
	for y = y0, y1 do
		local cy = y + 0.5 - ay
		local row = y * width
		for x = x0, x1 do
			local i = row + x
			local v = buffer.readu8(mask, i)
			if v < layers then
				local cx = x + 0.5 - ax
				local t = 0
				if lenSq > 0 then
					t = math.clamp((cx * dx + cy * dy) / lenSq, 0, 1)
				end
				local ex, ey = cx - dx * t, cy - dy * t
				if ex * ex + ey * ey <= rr then
					buffer.writeu8(mask, i, layers)
					added += layers - v
					if onPixel then
						onPixel(i, layers, layers - v)
					end
				end
			end
		end
	end
	return added
end

-- Pack the mask at 2 bits per pixel for late joiners (4x smaller).
function Raster.pack(mask: buffer, total: number): buffer
	local out = buffer.create(math.ceil(total / 4))
	for i = 0, total - 1 do
		local v = buffer.readu8(mask, i)
		if v ~= 0 then
			local byte = i // 4
			buffer.writeu8(out, byte, bit32.bor(buffer.readu8(out, byte), bit32.lshift(math.min(v, 3), (i % 4) * 2)))
		end
	end
	return out
end

function Raster.unpack(bits: buffer, total: number, mask: buffer)
	for i = 0, total - 1 do
		local v = bit32.band(bit32.rshift(buffer.readu8(bits, i // 4), (i % 4) * 2), 3)
		buffer.writeu8(mask, i, v)
	end
end

return Raster
