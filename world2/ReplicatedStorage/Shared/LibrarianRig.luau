-- GHOST LIBRARIAN rig maths (World 2 boss, made by Claude). The model (ServerStorage.LibraryAssets.GhostLibrarian, the
-- user's design sheet, voxel meshes by Claude) is 6 rigid MeshParts with no bones, so she is animated by placing each
-- part around one root CFrame: floating bob, swaying ghost tail, the magic book held in front of her (the WEAK POINT)
-- and the closed spell book orbiting her. LibrarianServer and LibrarianClient use the same numbers.
-- Root = centre of the body. The model faces its LookVector (local -Z = her front).

local R = {}

R.SCALE = 4.1 -- the model is 11 studs tall -> about 45 studs
R.HOME = Vector3.new(0, 46, -115) -- above the stage, in front of the grand board (board face z = -198)

local function off(x: number, y: number, z: number): CFrame
	return CFrame.new(x * R.SCALE, y * R.SCALE, z * R.SCALE)
end

-- the magic book (weak point) in front of her chest, pages toward the players
R.BOOK = off(0, -2.6, -3.2) * CFrame.Angles(math.rad(-20), 0, 0)

-- every part's CFrame for a root, a time (seconds) and a mood ("idle" / "cast" / "dizzy" / "dash")
function R.place(root: CFrame, t: number, mood: string?): { [string]: CFrame }
	local s = R.SCALE
	local bob = math.sin(t * 1.7) * 0.35 * s
	local body = root * CFrame.new(0, bob, 0)
	if mood == "dizzy" then
		body *= CFrame.Angles(math.sin(t * 2.2) * 0.12, 0, math.sin(t * 4) * 0.2)
	elseif mood == "cast" then
		body *= CFrame.Angles(math.rad(-12) + math.sin(t * 20) * 0.03, 0, 0)
	elseif mood == "dash" then
		body *= CFrame.Angles(math.rad(14), 0, 0)
	end
	local out = {}
	out.Ghost_Body = body
	out.Ghost_Glow = body * off(0, -0.25, -1.5)
	-- ghost tail: hangs from under the robe and sways
	out.Ghost_Wisp = body * off(-0.25, -3.4, 0) * CFrame.Angles(math.sin(t * 1.3) * 0.1, 0, math.sin(t * 2.3) * 0.18) * off(0, -1.6, 0)
	-- magic book: held in front; while she is dizzy it droops and wobbles
	local book = body * R.BOOK
	if mood == "dizzy" then
		book *= CFrame.new(0, math.sin(t * 5) * 0.4, 0) * CFrame.Angles(math.rad(-15), 0, math.sin(t * 3) * 0.15)
	elseif mood == "cast" then
		book *= CFrame.new(0, 0.6 * s, 0) * CFrame.Angles(math.rad(-25), 0, 0)
	end
	out.Ghost_BookOpen = book
	-- closed spell book: orbits her (faster while she casts)
	local spin = if mood == "cast" then 3.2 else 1.3
	local a = t * spin
	local orbit = body * CFrame.new(math.cos(a) * 6.5 * s, (1.2 + math.sin(t * 2) * 0.6) * s, math.sin(a) * 6.5 * s)
	out.Ghost_Book = CFrame.new(orbit.Position) * (body - body.Position) * CFrame.Angles(0, -a, math.sin(t * 3) * 0.2)
	out.Ghost_BookGlow = out.Ghost_Book * off(0, 0, -0.6)
	return out
end

-- where the weak point is (the server checks hits against this; no bob, so allow a few studs)
function R.bookPos(root: CFrame): Vector3
	return (root * R.BOOK).Position
end

return R
