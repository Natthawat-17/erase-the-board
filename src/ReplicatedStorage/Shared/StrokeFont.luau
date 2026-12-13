--!strict
-- STROKE FONT (made by Claude): capital letters, digits, "_", " " and a heart as pen strokes, so text can be written onto
-- a board as ink (BoardRenderClient for World 1 marker text, Shared.Curse for World 2 cursed text). Server and clients
-- get exactly the same lines from the same call.
-- A glyph = a list of strokes; a stroke = a flat list x1, y1, x2, y2 ... in a 0..1 box (x right, y DOWN).
-- Only the characters this game writes are drawn; unknown characters are left as a gap.

local StrokeFont = {}

local function arc(cx: number, cy: number, rx: number, ry: number, a0: number, a1: number, steps: number): { number }
	local pts = {}
	for i = 0, steps do
		local a = a0 + (a1 - a0) * i / steps
		table.insert(pts, cx + math.cos(a) * rx)
		table.insert(pts, cy + math.sin(a) * ry)
	end
	return pts
end

local heart = {}
for i = 0, 40 do
	local t = i / 40 * math.pi * 2
	local x = 16 * math.sin(t) ^ 3
	local y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
	table.insert(heart, 0.5 + x / 34)
	table.insert(heart, 0.45 - y / 34)
end

local nine = arc(0.5, 0.3, 0.3, 0.3, 0, math.pi * 2, 20)

StrokeFont.GLYPHS = {
	A = { { 0, 1, 0.5, 0, 1, 1 }, { 0.22, 0.6, 0.78, 0.6 } },
	C = { arc(0.55, 0.5, 0.45, 0.5, math.rad(-50), math.rad(-310), 18) },
	E = { { 1, 0, 0, 0, 0, 1, 1, 1 }, { 0, 0.5, 0.75, 0.5 } },
	F = { { 1, 0, 0, 0, 0, 1 }, { 0, 0.5, 0.7, 0.5 } },
	H = { { 0, 0, 0, 1 }, { 1, 0, 1, 1 }, { 0, 0.5, 1, 0.5 } },
	I = { { 0.5, 0, 0.5, 1 }, { 0.15, 0, 0.85, 0 }, { 0.15, 1, 0.85, 1 } },
	L = { { 0, 0, 0, 1, 0.9, 1 } },
	O = { arc(0.5, 0.5, 0.5, 0.5, 0, math.pi * 2, 24) },
	S = { { 0.95, 0.12, 0.75, 0, 0.25, 0, 0.03, 0.18, 0.12, 0.42, 0.88, 0.58, 0.98, 0.8, 0.78, 1, 0.22, 1, 0.02, 0.88 } },
	T = { { 0, 0, 1, 0 }, { 0.5, 0, 0.5, 1 } },
	V = { { 0, 0, 0.5, 1, 1, 0 } },
	W = { { 0, 0, 0.22, 1, 0.5, 0.35, 0.78, 1, 1, 0 } },
	Y = { { 0, 0, 0.5, 0.5, 1, 0 }, { 0.5, 0.5, 0.5, 1 } },
	["_"] = { { 0, 1.08, 1, 1.08 } },
	["9"] = { nine, { 0.8, 0.3, 0.8, 0.75, 0.6, 1, 0.25, 0.92 } },
	["♥"] = { heart },
}

-- The width (in glyph heights) each character takes; the gap between characters is added by layout.
local WIDTH = { I = 0.45, ["♥"] = 0.9, [" "] = 0.45, ["_"] = 0.65 }

-- Lay out `text` with its top-left at (x, y), glyph height h (pixels), returns strokes in pixel coordinates:
-- { { pts = {x1, y1, ...}, char = "T" } }. advance = glyph width + gap, in glyph heights (default 0.62 + 0.18).
function StrokeFont.layout(text: string, x: number, y: number, h: number, width: number?, gap: number?): { { pts: { number }, char: string } }
	local w = (width or 0.62) * h
	local g = (gap or 0.18) * h
	local out = {}
	local cx = x
	for _, code in utf8.codes(text) do
		local ch = utf8.char(code)
		local gw = (WIDTH[ch] or (width or 0.62)) * h
		local glyph = StrokeFont.GLYPHS[ch]
		if glyph then
			for _, stroke in glyph do
				local pts = table.create(#stroke)
				for k = 1, #stroke, 2 do
					pts[k] = cx + stroke[k] * gw
					pts[k + 1] = y + stroke[k + 1] * h
				end
				table.insert(out, { pts = pts, char = ch })
			end
		end
		cx += gw + g
	end
	local _ = w
	return out
end

-- total width in pixels of `text` at glyph height h (same rules as layout)
function StrokeFont.width(text: string, h: number, width: number?, gap: number?): number
	local total, n = 0, 0
	for _, code in utf8.codes(text) do
		local ch = utf8.char(code)
		total += (WIDTH[ch] or (width or 0.62)) * h
		n += 1
	end
	return total + math.max(0, n - 1) * (gap or 0.18) * h
end

return StrokeFont
