--!strict
-- ERASE THE BOARD: shared settings. Change numbers here to rebalance the game.
-- Money is stored in cents (an integer) so it never shows rounding errors.

local C = {}

-- Zones: one whiteboard each. Board pixels = writing surface studs * PixelsPerStud.
--   model    = Workspace.Map.<model>, its writing surface part is called "Surface"
--   thick / veryThick = noise levels for 2 / 3 ink layers (lower = more thick ink)
--   value    = cents per ink layer before Sell Value
--   unlock   = upgrade id bought at the zone gate (nil = always open)
--   stickers / stickerCents = gold stickers hidden under the ink of each new board, and the cash each pays
--   gems     = gems for cleaning the board (BOARD CLEAN screen): helpers with >= 1% get 50%..100% of it,
--              scaled by their share (half the board or more = all of it)
C.PixelsPerStud = 2.5 -- the board spans the whole front wall (384 studs); an EditableImage is at most 1023 px wide
--   curse    = true: a CURSED board (World 2): clean parchment with purple ink strokes that rewrite themselves
--              (Shared.Curse); gutter = clean strip (px, half width) down the middle for a book spine;
--              spine = "left" / "right": pixel edge of a single page that touches the spine (drawn as a shaded crease)
--   style    = "cursed": a normal fully inked board drawn in the library look (purple ink, cursed pattern + zone.text)
--              "sumi": World 3 look: rice paper, grey-to-black sumi ink, big brush strokes + red hanko seals + zone.text
export type Zone = {
	id: number, name: string, model: string, width: number, height: number,
	thick: number, veryThick: number, value: number, unlock: string?,
	stickers: number, stickerCents: number, gems: number,
	curse: boolean?, gutter: number?, spine: string?, text: string?, style: string?,
}

-- Places in this experience. The start place is the LOBBY (lobby/ folder); the boards live in GAME (src/) and WORLD2.
C.LobbyPlaceId = 96357313632381
C.GamePlaceId = 83431339801456
C.World2PlaceId = 134119660861939
C.World3PlaceId = 102402639160278
-- Which world this server is (the same code runs in every place). Studio Edit/Play of each place has its real PlaceId.
C.World = if game.PlaceId == C.World2PlaceId then 2 elseif game.PlaceId == C.World3PlaceId then 3 else 1
-- worlds players can travel to (lobby PLAY pads, portals). World 2 opens after beating Doodle Rex once
-- (player attribute World2Unlocked, saved); World 3 after beating the Ghost Librarian once (World3Unlocked, saved).
C.WorldPlaceIds = { C.GamePlaceId, C.World2PlaceId, C.World3PlaceId }
C.WorldNames = { "THE CLASSROOM", "HAUNTED LIBRARY", "SUMI-INK CITADEL" }
-- lobby WORLDS picker (LobbyPadClient) + the light ring on a busy PLAY pad: one colour per world, and how to unlock it
C.WorldColors = { Color3.fromRGB(80, 205, 120), Color3.fromRGB(170, 110, 255), Color3.fromRGB(235, 75, 65) }
-- card pictures (Studio shots of each world, assets/worlds/*.png, uploaded 2026-11-26)
C.WorldImages = { "rbxassetid://127341784171646", "rbxassetid://111574367669575", "rbxassetid://102457687031456" }
C.WorldLockText = { "", "BEAT DOODLE REX IN WORLD 1", "BEAT THE GHOST LIBRARIAN IN WORLD 2" }
function C.worldOpen(player: Instance, world: number): boolean
	return world == 1 or (world == 2 and player:GetAttribute("World2Unlocked") == true)
		or (world == 3 and player:GetAttribute("World3Unlocked") == true)
end

C.WorldZones = {
	[1] = {
		{ id = 1, name = "ZONE 1", model = "Board", width = 960, height = 290, thick = 0.16, veryThick = 0.4, value = 1, stickers = 3, lowStickers = 8, stickerCents = 1500, gems = 5 }, -- 384 x 116 studs: the whole front wall, floor to ceiling, hung on the classroom's front wall
	},
	-- World 2, the Haunted Library: ONE grand board on the back wall (user's choice), 408 x 190 studs (World 1: 384 x 116).
	-- Fully inked, almost all of it 2-3 layers thick (harder than World 1), drawn in the library look (style "cursed": parchment, purple ink with
	-- cursed writing, symbols and the makers' names on top). Size = studs x 2.5 (tools/build_library.luau prints it).
	-- Ink is worth 5x. No gold stickers (StickerServer is World 1 only).
	[2] = {
		{ id = 1, name = "GRAND BOARD", model = "GrandBoard", width = 1020, height = 475, thick = -0.35, veryThick = 0.05, value = 5, stickers = 0, stickerCents = 0, gems = 15, style = "cursed", text = "TWOFISHFLY|♥ CVE_9" },
	},
	-- World 3, the Sumi-Ink Citadel: ONE hanging scroll on the castle wall (tools/build_citadel.luau), 408 x 230 studs.
	-- One step thicker than World 2 (user's choice): nearly every pixel 3 layers. Ink is worth 15x. Drawn in the "sumi" look.
	[3] = {
		{ id = 1, name = "SCROLL BOARD", model = "ScrollBoard", width = 1020, height = 575, thick = -0.75, veryThick = -0.25, value = 15, stickers = 0, stickerCents = 0, gems = 40, style = "sumi", text = "TWOFISHFLY|♥ CVE_9" },
	},
} :: { [number]: { Zone } }
C.Zones = C.WorldZones[C.World]
C.CurseRewrite = 8 -- seconds a half-erased cursed stroke waits before it writes itself again
C.PartyCountdown = 30 -- seconds a party waits for friends on a PLAY pad
C.PartySoloHold = 10 -- seconds on the SOLO pad before it starts (time to pick a world; the leader can press START sooner)

-- Erasing
C.MaxSegmentStuds = 10 -- longest stroke piece accepted in one message
C.MaxBrushPx = 120 -- biggest brush radius allowed (pixels), whatever the tool
C.EraseScale = 0.3 -- ONE knob for every erase radius (hand tools, cart, drones): lower = thinner lines = longer erasing
C.InkLayers = 3 -- thickest ink on the board (1..3). Thick ink takes more passes but gives more ink

-- Ink Recycler (internally still called the Compactor)
C.CapsuleInterval = 1.2 -- seconds between ink blocks on the belt
C.BeltSpeed = 8 -- studs per second
C.BoardResetDelay = 20 -- seconds after 100% before a fresh board

-- Jetpack (fuel = seconds of full thrust; see the Jetpack / FuelTank / Thrust upgrades)
C.JetHoverFall = 5 -- studs/s you sink while hovering (jump released, fuel left)
C.JetHoverDrain = 0.35 -- fuel per second while hovering
C.JetRefill = 0.5 -- fraction of the tank refilled per second on the ground

-- Uploaded UI icons (rbxassetid)
C.Icons = {
	Coin = "rbxassetid://110008806248584",
	CoinStack = "rbxassetid://135376620591331",
	CoinBonus = "rbxassetid://98073056341114",
	InkBucket = "rbxassetid://128092739049798",
	InkBucketFull = "rbxassetid://139408676420554",
	InkTank = "rbxassetid://128092739049798",
	RecyclerSpeed = "rbxassetid://119116213662812",
	Gem = "rbxassetid://93794881697399", -- drawn for this game (BOARD CLEAN gems)
	Sneakers = "rbxassetid://117916579265155",
	Jetpack = "rbxassetid://79354929971206",
	FuelTank = "rbxassetid://99602150897765",
	Thrust = "rbxassetid://117074261797346",
	BrushSize = "rbxassetid://102634555810682",
	StrokeSpeed = "rbxassetid://91779776776793",
	Reach = "rbxassetid://80458601865079",
	DronePower = "rbxassetid://82761550096953",
	DroneBattery = "rbxassetid://136107313413437",
	StickerHunter = "rbxassetid://136251708969385",
	ScribblerSlayer = "rbxassetid://101252937572224",
}

C.Tabs = { "General", "Tool", "Bag", "Vehicles", "Gems" }

-- Rebirth (RebirthServer): pay nothing, but need this much cash; resets cash, tools, zones and
-- every cash upgrade. Keeps gems, gem upgrades, stickers, quests and the Cash Boost.
-- Each rebirth: permanent sell cash multiplier +RebirthBonus, and gems.
C.RebirthBaseCost = 2500000 -- cents ($25,000) for the first rebirth
C.RebirthGrowth = 2.5
C.RebirthBonus = 0.5 -- +50% sell cash per rebirth
function C.rebirthCost(rebirths: number): number
	return math.floor(C.RebirthBaseCost * C.RebirthGrowth ^ rebirths)
end
function C.rebirthMultiplier(rebirths: number): number
	return 1 + C.RebirthBonus * rebirths
end
function C.rebirthGems(rebirths: number): number -- gems for doing rebirth number (rebirths + 1)
	return 10 + 5 * rebirths
end

-- Cash Boost (Gems tab): x2 sell cash. Player attribute "BoostUntil" = os.time() when it ends
C.BoostSeconds = 600 -- per purchase
C.BoostMaxSeconds = 3600 -- most you can stack
C.BoostMultiplier = 2

-- Cleaning tools: power multiplies Brush Size, reach is added to Reach,
-- strength = ink layers removed per pass (thick ink has 2-3 layers).
-- The model comes from ReplicatedStorage.ToolModels[id].
-- curse = brush multiplier on CURSED boards (World 2); beam = has the Erase Beam (key F, C.BeamCooldown)
export type ToolStats = { power: number, reach: number, strength: number, curse: number?, beam: boolean? }

export type Upgrade = {
	id: string,
	tab: string,
	name: string,
	desc: string,
	max: number,
	baseCost: number, -- cents (or gems when gems = true) for level 0 -> 1
	growth: number,
	team: boolean?,
	icon: string?,
	requires: string?, -- id of an upgrade that must be owned first
	tool: ToolStats?, -- set on cleaning tools (bought once, then equipped)
	preview: string?, -- ReplicatedStorage.ToolModels child shown as the row picture
	world: number?, -- can only be BOUGHT in this world (owning it works everywhere)
	gems: boolean?, -- priced in gems instead of cash (Gems tab)
	consumable: boolean?, -- can be bought again and again (no level), e.g. the Cash Boost
	value: (number) -> number,
	format: (number) -> string,
}

local function int(suffix: string): (number) -> string
	return function(v: number): string
		return string.format("%d%s", v, suffix)
	end
end

local function owned(v: number): string
	return if v >= 1 then "Owned" else "Not owned"
end
local function level(l: number): number
	return l
end

C.Upgrades = {
	-- Tool tiers, cheapest first. Each needs the one before it.
	{
		id = "Eraser", tab = "Tool", name = "Eraser", desc = "Your starter eraser. 1 layer per pass",
		max = 1, baseCost = 0, growth = 1, tool = { power = 1, reach = 0, strength = 1 },
		value = level, format = owned,
	},
	{
		id = "Sponge", tab = "Tool", name = "Sponge", desc = "Brush x1.5, 1 layer per pass", requires = "Eraser",
		max = 1, baseCost = 2500, growth = 1, tool = { power = 1.5, reach = 0, strength = 1 },
		value = level, format = owned,
	},
	{
		id = "Squeegee", tab = "Tool", name = "Squeegee", desc = "Brush x2, +4 reach, 2 layers per pass", requires = "Sponge",
		max = 1, baseCost = 15000, growth = 1, tool = { power = 2, reach = 4, strength = 2 },
		value = level, format = owned,
	},
	{
		id = "GiantEraser", tab = "Tool", name = "Giant Eraser", desc = "Brush x2.8, 2 layers per pass", requires = "Squeegee",
		max = 1, baseCost = 80000, growth = 1, tool = { power = 2.8, reach = 2, strength = 2 },
		value = level, format = owned,
	},
	{
		id = "InkVacuum", tab = "Tool", name = "Ink Vacuum", desc = "Brush x3.6, +6 reach, 3 layers per pass", requires = "GiantEraser",
		max = 1, baseCost = 400000, growth = 1, tool = { power = 3.6, reach = 6, strength = 3 },
		value = level, format = owned,
	},
	-- World 2 tool (designed by Claude): a pink eraser on a gold wand with a teal crystal. Brush x3 (x2 more on cursed
	-- ink), 3 layers per pass, and the ERASE BEAM: press F to wipe a long line across the page (C.Beam*).
	{
		id = "MagicEraser", tab = "Tool", name = "Magic Eraser", world = 2,
		desc = "World 2 tool. Brush x3 (x2 on cursed ink), +5 reach, 3 layers. F = Erase Beam", requires = "Squeegee",
		max = 1, baseCost = 1000000, growth = 1, tool = { power = 3, reach = 5, strength = 3, curse = 2, beam = true }, -- $10,000
		value = level, format = owned,
	},
	-- Zone gates (bought at the gate itself; hidden from the shop list)
	{
		id = "Zone2", tab = "Zones", name = "Zone 2", desc = "Bigger board, ink worth x3",
		max = 1, baseCost = 75000, growth = 1,
		value = level, format = owned,
	},
	{
		id = "Zone3", tab = "Zones", name = "Zone 3", desc = "Huge board, ink worth x10", requires = "Zone2",
		max = 1, baseCost = 1500000, growth = 1,
		value = level, format = owned,
	},
	-- Ride-on cleaner (CartServer): bought once, then it is a hotbar item
	{
		id = "CleanerCart", tab = "Vehicles", name = "Cleaner Cart", desc = "Drive it into a board: wipes the bottom wide, 2 layers per pass", preview = "CleanerCart",
		max = 1, baseCost = 250000, growth = 1,
		value = level, format = owned,
	},
	-- Crew helpers (DroneServer)
	{
		id = "Drones", tab = "Vehicles", name = "Eraser Drone", desc = "Flies to your board and erases ink for the crew", preview = "EraserDrone",
		max = 4, baseCost = 30000, growth = 2.5,
		value = level, format = int(" drones"),
	},
	{
		id = "DronePower", tab = "Vehicles", name = "Drone Power", desc = "Each drone erases faster", requires = "Drones", icon = "DronePower",
		max = 8, baseCost = 40000, growth = 1.8,
		value = function(l) return 60 + 30 * l end, format = int(" ink/s"),
	},
	{
		id = "DroneBattery", tab = "Vehicles", name = "Drone Battery", desc = "Drones work longer before recharging", requires = "Drones", icon = "DroneBattery",
		max = 8, baseCost = 35000, growth = 1.7,
		value = function(l) return 30 + 10 * l end, format = int(" s"),
	},
	{
		id = "BrushSize", tab = "Tool", name = "Brush Size", desc = "Erase a wider line", icon = "BrushSize",
		max = 12, baseCost = 200, growth = 1.55,
		value = function(l) return 3.4 + 0.9 * l end, format = int(" px"), -- 2026-12-08: early levels each visibly wider (old 2 + l: levels 0 and 1 were both radius 1 px), level 14 unchanged
	},
	{
		id = "StrokeSpeed", tab = "Tool", name = "Stroke Speed", desc = "More strokes per second", icon = "StrokeSpeed",
		max = 10, baseCost = 300, growth = 1.6,
		value = function(l) return 10 + 3 * l end, format = int("/s"),
	},
	{
		id = "Reach", tab = "Tool", name = "Reach", desc = "Erase from farther away", icon = "Reach",
		max = 6, baseCost = 400, growth = 1.8,
		value = function(l) return 16 + 2 * l end, format = int(" studs"),
	},
	{
		id = "Capacity", tab = "Bag", name = "Ink Bucket", desc = "Carry more ink", icon = "InkTank",
		max = 12, baseCost = 150, growth = 1.5,
		value = function(l) return math.floor(500 * 1.5 ^ l) end, format = int(""), -- starts at 500 so new players fill & sell early
	},
	{
		id = "WalkSpeed", tab = "General", name = "Sneakers", desc = "Walk faster", icon = "Sneakers",
		max = 8, baseCost = 200, growth = 1.7,
		value = function(l) return 16 + 2 * l end, format = int(""),
	},
	{
		id = "Jetpack", tab = "General", name = "Jetpack", desc = "Hold JUMP in the air to fly up the board", icon = "Jetpack",
		max = 1, baseCost = 400, growth = 1,
		value = function(l) return l end,
		format = function(v) return if v >= 1 then "Ready" else "Locked" end,
	},
	{
		id = "FuelTank", tab = "General", name = "Fuel Tank", desc = "Fly longer before refuelling", requires = "Jetpack", icon = "FuelTank",
		max = 10, baseCost = 350, growth = 1.6,
		value = function(l) return 4 + 2 * l end, format = int(" s"),
	},
	{
		id = "Thrust", tab = "General", name = "Thrust", desc = "Fly up faster", requires = "Jetpack", icon = "Thrust",
		max = 6, baseCost = 450, growth = 1.7,
		value = function(l) return 16 + 3 * l end, format = int(" studs/s"),
	},
	{
		id = "SellValue", tab = "General", name = "Sell Value", desc = "More cash per ink block", icon = "CoinStack",
		max = 8, baseCost = 500, growth = 1.65,
		value = function(l) return 1 + 0.15 * l end,
		format = function(v) return string.format("x%.2f", v) end,
	},
	{
		id = "CompactorSpeed", tab = "General", name = "Recycler Speed", desc = "Whole crew: recycle ink faster", icon = "RecyclerSpeed",
		max = 8, baseCost = 800, growth = 1.75, team = true,
		value = function(l) return math.floor(60 * 1.35 ^ l) end, format = int(" ink/s"),
	},
	-- Gem shop (paid with gems from BOARD CLEAN and the Scribbler)
	{
		id = "GemPolish", tab = "Gems", name = "Gem Polish", desc = "Sales pay more", icon = "Gem", gems = true,
		max = 10, baseCost = 10, growth = 1.35,
		value = function(l) return 1 + 0.1 * l end,
		format = function(v) return string.format("x%.1f", v) end,
	},
	{
		id = "StickerHunter", tab = "Gems", name = "Sticker Hunter", desc = "Gold stickers pay more", icon = "StickerHunter", gems = true,
		max = 5, baseCost = 15, growth = 1.6,
		value = function(l) return 1 + 0.25 * l end,
		format = function(v) return string.format("x%.2f", v) end,
	},
	{
		id = "ScribblerSlayer", tab = "Gems", name = "Scribbler Slayer", desc = "Hit the Scribbler harder", icon = "ScribblerSlayer", gems = true,
		max = 3, baseCost = 20, growth = 2,
		value = level, format = int(" extra dmg"),
	},
	{
		id = "CashBoost", tab = "Gems", name = "Cash Boost", desc = "x2 sell cash, 10 min (max 1 hour)", icon = "CoinBonus", gems = true, consumable = true,
		max = 1, baseCost = 25, growth = 1,
		value = level, format = owned,
	},
} :: { Upgrade }

C.UpgradeById = {} :: { [string]: Upgrade }
for _, u in C.Upgrades do
	C.UpgradeById[u.id] = u
end

function C.cost(u: Upgrade, level: number): number
	return math.floor(u.baseCost * u.growth ^ level + 0.5)
end

-- Equipped tool stats. toolId comes from the player's "ToolEquipped" attribute.
function C.toolStats(toolId: string?): ToolStats
	local u = toolId and C.UpgradeById[toolId]
	return (u and u.tool) or (C.UpgradeById.Eraser.tool :: ToolStats)
end

C.FewPlayerBrush = { 1.5, 1.25 } -- brush x when 1 / 2 players are in the server (2026-12-09, agy)
function C.fewPlayerMul(): number
	if C.World ~= 1 then
		return 1 -- World 1 only, keeps the 4-5 h pace (user's choice 2026-12-09, Claude)
	end
	local n = math.max(1, #game:GetService("Players"):GetPlayers())
	return C.FewPlayerBrush[n] or 1
end

function C.brushRadius(brushSize: number, toolId: string?, classMul: number?, zone: Zone?): number
	local t = C.toolStats(toolId)
	local curse = if zone and (zone.curse or zone.style == "cursed") then t.curse or 1 else 1
	return math.clamp(brushSize * t.power * (classMul or 1) * curse * C.EraseScale * C.fewPlayerMul(), 1, C.MaxBrushPx)
end

-- Magic Eraser ERASE BEAM: a straight wipe across the board through the aimed point (along the board's width)
C.BeamCooldown = 10 -- seconds
C.BeamLength = 36 -- studs
C.BeamRadius = 3 -- studs (half the beam's thickness)

-- Classes (rolled at the Class station in the LOBBY, saved in DataStore "ETBClass_v1"; read by the game place) ------
-- passive.mul / skill.mul multiply a stat for the whole time (passive) or while the skill is running (skill).
-- Stats: StrokeSpeed Capacity DronePower (real upgrades) + Radius (brush), SellMul (cash per sale), InkValue (ink worth
-- when erased), JetDrain (fuel burnt), CartRate / CartWidth (cleaner cart). Skills are activated with Q / the skill button.
C.Rarities = {
	Common = Color3.fromRGB(205, 210, 215), Uncommon = Color3.fromRGB(90, 210, 110), Rare = Color3.fromRGB(80, 150, 255),
	Epic = Color3.fromRGB(180, 100, 245), Legendary = Color3.fromRGB(255, 160, 40), Mythic = Color3.fromRGB(255, 90, 210),
}
C.StatNames = { "ERASE SPEED", "INK CAPACITY", "AUTOMATION", "MOBILITY", "SPECIAL" }
C.Classes = {
	{
		id = "Cleaner", chance = 40, name = "Cleaner", rarity = "Common", model = "Class_Cleaner",
		tags = "Starter / Speed", stats = { 6, 4, 2, 4, 3 }, -- Erase speed, Ink capacity, Automation, Mobility, Special (1-10, for the class window)
		role = "Starter class. Simple and easy for new players.",
		passive = { text = "Erase speed +10%", mul = { StrokeSpeed = 1.1 } },
		skill = { id = "QuickWipe", name = "Quick Wipe", text = "Erase speed +30% for 6s", duration = 6, cooldown = 30, mul = { StrokeSpeed = 1.3 } },
	},
	{
		id = "InkCollector", chance = 27, name = "Ink Collector", rarity = "Uncommon", model = "Class_InkCollector",
		tags = "Farming / Selling", stats = { 4, 9, 3, 4, 5 }, -- Erase speed, Ink capacity, Automation, Mobility, Special (1-10, for the class window)
		role = "Farms ink and sells for cash.",
		passive = { text = "Bucket capacity +25%", mul = { Capacity = 1.25 } },
		skill = { id = "InkMagnet", name = "Ink Magnet", text = "Bucket capacity +50% for 12s", duration = 12, cooldown = 40, mul = { Capacity = 1.5 } },
	},
	{
		id = "Engineer", chance = 16, name = "Engineer", rarity = "Rare", model = "Class_Engineer",
		tags = "Automation / Support", stats = { 5, 5, 9, 5, 6 }, -- Erase speed, Ink capacity, Automation, Mobility, Special (1-10, for the class window)
		role = "Builds a crew of drones and robots.",
		passive = { text = "Drones work 15% faster", mul = { DronePower = 1.15 } },
		skill = { id = "Overclock", name = "Overclock", text = "Automation speed +50% for 10s", duration = 10, cooldown = 40, mul = { DronePower = 1.5 } },
	},
	{
		id = "InkAlchemist", chance = 10, name = "Ink Alchemist", rarity = "Epic", model = "Class_InkAlchemist",
		tags = "Money / Economy", stats = { 5, 6, 4, 5, 8 }, -- Erase speed, Ink capacity, Automation, Mobility, Special (1-10, for the class window)
		role = "Turns ink into more cash for expensive tools.",
		passive = { text = "Coins from ink +15%", mul = { SellMul = 1.15 } },
		skill = { id = "GoldenInk", name = "Golden Ink", text = "Ink you erase is worth x2 for 8s", duration = 8, cooldown = 40, mul = { InkValue = 2 } },
	},
	{
		id = "MechaPilot", chance = 5, name = "Mecha Pilot", rarity = "Legendary", model = "Class_MechaPilot",
		tags = "Mobility / Late game", stats = { 6, 6, 5, 9, 7 }, -- Erase speed, Ink capacity, Automation, Mobility, Special (1-10, for the class window)
		role = "Made for the giant board and the late game.",
		passive = { text = "Jetpack burns 25% less fuel, cart +15%", mul = { JetDrain = 0.75, CartRate = 1.15 } },
		skill = { id = "TurboClean", name = "Turbo Clean", text = "Cart erase width +50% for 10s", duration = 10, cooldown = 40, mul = { CartWidth = 1.5 } },
	},
	{
		id = "VoidEraser", chance = 2, name = "Void Eraser", rarity = "Mythic", model = "Class_VoidEraser",
		tags = "Area Erase / Burst", stats = { 8, 5, 3, 6, 10 }, -- Erase speed, Ink capacity, Automation, Mobility, Special (1-10, for the class window)
		role = "A rare class with a flashy special skill.",
		passive = { text = "Erase radius +20%", mul = { Radius = 1.2 } },
		skill = { id = "BlackHole", name = "Black Hole Erase", text = "Erase a huge circle where you aim", duration = 0, cooldown = 90, mul = {}, blackHoleStuds = 24 },
	},
}
C.ClassById = {} :: { [string]: any }
for _, c in C.Classes do
	C.ClassById[c.id] = c
end
C.ClassStore = "ETBClass_v1"
C.TopStore = "ETBTopErasers_v1" -- OrderedDataStore: u_<UserId> = lifetime ink erased (game writes it on save, lobby shows the top 10)
-- Getting a class: SPIN in the lobby's Class station. A spin costs SpinCost GEMS and fills the selected slot with a
-- random class (weights = class.chance, they add up to 100). Gems live in the MAIN save, which only the game place writes:
-- the lobby never writes it, it adds the price to the class record's gemSpent instead. When the player joins the game,
-- ClassServer takes (gemSpent - GemPaid) gems off and sets GemPaid = gemSpent; GemPaid is saved in the main save, so
-- the gems and the "already paid" mark are always saved together. Free gems in the lobby = saved gems - that difference.
-- The record lives in its own DataStore key, never in the main save, so lobby and game can both change it safely:
--   { v = 3, gemSpent = total gems ever spent on classes (can go below 0 with admin gem credit),
--     slots = { "Cleaner", "", "" }, slotsOpen = 1..3, active = slot index (0 = none, -1 = taken off with UNEQUIP), outfit = wear the class outfit }
C.SpinCost = 15 -- gems
C.SlotCosts = { 0, 75, 300 } -- gems to open slot 1 (free), 2, 3
C.MaxSlots = #C.Classes -- every class has its own place: all classes you ever roll stay in MY CLASSES (no slot limit in the UI)
C.NoClass = {
	id = "", name = "No class", rarity = "Common", role = "", passive = { text = "", mul = {} },
	skill = { id = "", name = "", text = "", duration = 0, cooldown = 0, mul = {} },
}

function C.classOf(player: Instance?): any
	local id = player and player:GetAttribute("Class")
	return C.ClassById[id] or C.NoClass
end

-- SETTINGS (★ made by Claude, 2026-11-26): the gear button top-left, lobby and every world (SettingsClient).
-- Saved per player in their own DataStore key (C.SettingsStore, u_<UserId>) by SettingsServer, so the lobby and the
-- worlds can both write it without touching the main save. Player attributes Set_<id> hold the live values.
C.SettingsStore = "ETBSettings_v1"
C.SettingsList = {
	{ id = "Music", name = "Music", kind = "slider", default = 100 },
	{ id = "SFX", name = "Sound Effects", kind = "slider", default = 100 },
	{ id = "Shake", name = "Camera Shake", kind = "toggle", default = true },
	{ id = "Effects", name = "Effects", kind = "toggle", default = true },
	{ id = "LowGfx", name = "Low Graphics", kind = "toggle", default = false },
}
C.SettingById = {}
for _, st in C.SettingsList do
	C.SettingById[st.id] = st
end
-- the live value of a setting on a player (attribute Set_<id>, default when not loaded yet)
function C.setting(player: Instance, id: string): any
	local v = player:GetAttribute("Set_" .. id)
	if v == nil then
		local st = C.SettingById[id]
		return st and st.default
	end
	return v
end

-- COSMETICS (★ made by Claude): bought with GEMS in the lobby SHOP, put on in the lobby GARAGE, worn in every world.
-- They live in the class record (field cos) for the same reason classes do: the lobby never writes the main save, so a
-- purchase adds its price to the record's gemSpent and the game place takes the gems off (ClassServer settleGems).
--   cos = { owned = { [id] = true }, eq = { Eraser = id or "", Jetpack = ..., Drone = ..., Hat = ..., Effect = ... } }
-- Player attributes (C.applyCos): CosOwned = "id,id,..." and Eq_<slot> = the id worn in that slot ("" = default).
-- Special erasers are as strong as the best eraser you bought in that world, plus their own skill (skill field).
-- model = the name of its model in ReplicatedStorage.Cosmetics (sculpted with stud-voxel; missing = default look).
-- Jetpacks (PlayerServer): height = x the torso height, nozzles = flame points as fractions of the model's width/height
-- from its bottom centre, shavings = pencil-shaving particles with the flame, wings = flapping wing models (CosmeticClient).
C.CosSlots = { "Eraser", "Jetpack", "Drone", "Hat", "Effect" }
C.CosSlotNames = { Eraser = "ERASERS", Jetpack = "JETPACKS", Drone = "DRONES", Hat = "HATS & TAILS", Effect = "EFFECTS" }
C.Cosmetics = {
	{ id = "CometEraser", slot = "Eraser", name = "Comet Eraser", price = 400, rarity = "Rare", model = "Cos_CometEraser",
		desc = "A blazing star-shaped eraser with a comet tail.", skill = "Every 10th swipe throws a ring that wipes a circle of ink" },
	{ id = "SakuraBrush", slot = "Eraser", name = "Sakura Brush", price = 1200, rarity = "Legendary", model = "Cos_SakuraBrush",
		desc = "A giant sumi brush with blossoming sakura.", skill = "Sakura petals drift out and wipe small spots of ink around you" },
	{ id = "PencilRocket", slot = "Jetpack", name = "Pencil Rocket", price = 150, rarity = "Uncommon", model = "Cos_PencilRocket",
		desc = "Two sharpened pencils strapped to your back. The flame sheds pencil shavings.",
		height = 1.45, nozzles = { Vector2.new(-0.317, 0), Vector2.new(0.317, 0) }, shavings = true },
	{ id = "PaperCrane", slot = "Jetpack", name = "Paper Crane", price = 800, rarity = "Epic", model = "Cos_PaperCrane",
		desc = "A crane folded from notebook paper. Its wings flap while you fly.",
		height = 1.5, nozzles = { Vector2.new(0, 0.02) }, wings = true },
	{ id = "ChalkBot", slot = "Drone", name = "Chalk Bot", price = 200, rarity = "Uncommon", model = "Cos_ChalkBot",
		desc = "A little chalk-stick robot drone." },
	{ id = "InkKoi", slot = "Drone", name = "Ink Koi", price = 1000, rarity = "Epic", model = "Cos_InkKoi",
		desc = "A floating ink koi fish that swims through the air." },
	{ id = "EraserCap", slot = "Hat", name = "Eraser Cap", price = 100, rarity = "Common", model = "Cos_EraserCap",
		desc = "A pink pencil-eraser hat." },
	{ id = "OniHorns", slot = "Hat", name = "Devil Horns", price = 600, rarity = "Rare", model = "Cos_OniHorns",
		desc = "Red devil horns. A little bit evil." },
	{ id = "AngelHalo", slot = "Hat", name = "Angel Halo", price = 600, rarity = "Rare", model = "Cos_AngelHalo",
		desc = "A glowing golden halo that floats over your head." },
	{ id = "ChalkDust", slot = "Effect", name = "Rainbow Chalk Dust", price = 250, rarity = "Uncommon",
		desc = "Rainbow chalk dust puffs off your eraser while you wipe." },
	{ id = "GoldSparkle", slot = "Effect", name = "Gold Sparkle", price = 1500, rarity = "Legendary",
		desc = "Golden sparkles burst from everything you erase." },
	-- GROUP REWARD only (2026-12-01): not sold, not in the SHOP; the Lobby GROUP REWARD chest gives it (LobbyGroupReward)
	{ id = "GroupCap", slot = "Hat", name = "Group Cap", price = 0, rarity = "Epic", model = "Cos_GroupCap", group = true,
		desc = "Members-only cap from the GROUP REWARD chest." },
}

-- GROUP REWARD (2026-12-01): members of this Roblox group claim Gems + the Group Cap once at the Lobby chest.
-- The ERASE THE BOARD community: roblox.com/communities/958213455 (0 = no group: the chest says "coming soon").
C.Group = { Id = 958213455, Gems = 100, Hat = "GroupCap" }
C.CosmeticById = {}
for _, c in C.Cosmetics do
	C.CosmeticById[c.id] = c
end

-- a valid cos field from whatever was stored (only real ids; worn items must be owned and in their own slot)
function C.cosRecord(old: any): any
	local r = { owned = {}, eq = {} }
	for _, s in C.CosSlots do
		r.eq[s] = ""
	end
	if typeof(old) ~= "table" then
		return r
	end
	if typeof(old.owned) == "table" then
		for id, v in old.owned do
			if v == true and C.CosmeticById[id] then
				r.owned[id] = true
			end
		end
	end
	if typeof(old.eq) == "table" then
		for _, s in C.CosSlots do
			local id = old.eq[s]
			local c = C.CosmeticById[id]
			if c and c.slot == s and r.owned[id] then
				r.eq[s] = id
			end
		end
	end
	return r
end

function C.applyCos(player: Instance, cos: any)
	local list = {}
	for _, c in C.Cosmetics do
		if cos.owned[c.id] then
			table.insert(list, c.id)
		end
	end
	player:SetAttribute("CosOwned", table.concat(list, ","))
	for _, s in C.CosSlots do
		player:SetAttribute("Eq_" .. s, cos.eq[s] or "")
	end
end

function C.ownsCos(player: Instance, id: string): boolean
	return table.find(string.split(player:GetAttribute("CosOwned") or "", ","), id) ~= nil
end

-- PET GACHA (★ FOLK Stud UI Pet Shop + 4 Classic Studded Eggs + 20 Collectible Pets!)
-- Stored in the class record's pets field (atomic UpdateAsync via LobbyClass.Mutate, same gemSpent economy as classes/shop):
--   pets = { owned = { [petId] = count }, eq = petId or "", pity = 0 }
-- Player attributes (C.applyPets): PetsOwned = "id:count,...", Eq_Pet = equipped pet id ("" = none), PetPity = 0..9.
C.PetSpinCost = 25 -- default single-hatch cost (Spirit Egg)
C.PetDuplicateRefund = 8
C.PetPityTarget = 10 -- guaranteed Epic or Legendary on every 10th hatch!

C.PetIcons = {
	Stud = "rbxassetid://3014551673",
	Rays = "rbxassetid://101267161684975",
	Paw = "rbxassetid://125377585799058",
	Diamond = "rbxassetid://85631552786822",
	Book = "rbxassetid://80017972556520",
	Crown = "rbxassetid://84130800919167",
	Egg_Spirit = "rbxassetid://97713781173660",
	Egg_Wild = "rbxassetid://117436851020399",
	Egg_Ocean = "rbxassetid://137978716159124",
	Egg_Dino = "rbxassetid://137218055578387",
}

C.PetEggs = {
	{
		id = "Spirit", name = "SPIRIT EGG", rank = "FEATURED", tag = "NEW!",
		model = "Egg_Spirit", icon = C.PetIcons.Egg_Spirit,
		price = 25, price3 = 70, price10 = 215, refund = 8,
		color = "purple", featured = true,
		pets = { "BabyGhost", "Bubble", "Minty", "Blushy", "Starlit" },
	},
	{
		id = "Wild", name = "Wild Egg", rank = "CLASSIC",
		model = "Egg_Wild", icon = C.PetIcons.Egg_Wild,
		price = 30, price3 = 82, price10 = 255, refund = 10,
		color = "blue",
		pets = { "Bunny", "Fox", "Penguin", "Lion", "LuckyCat" },
	},
	{
		id = "Ocean", name = "Ocean Egg", rank = "EXCLUSIVE",
		model = "Egg_Ocean", icon = C.PetIcons.Egg_Ocean,
		price = 50, price3 = 135, price10 = 425, refund = 16,
		color = "crimson",
		pets = { "Clownfish", "SeaTurtle", "Octopus", "Orca", "AbyssLeviathan" },
	},
	{
		id = "Dino", name = "Dino Egg", rank = "ETERNAL",
		model = "Egg_Dino", icon = C.PetIcons.Egg_Dino,
		price = 80, price3 = 215, price10 = 680, refund = 25,
		color = "gold",
		pets = { "Triceratops", "Velociraptor", "Stegosaurus", "TRex", "Mosasaurus" },
	},
}
C.PetEggById = {} :: { [string]: any }
for _, e in C.PetEggs do
	C.PetEggById[e.id] = e
end

C.Pets = {
	-- SPIRIT EGG (Featured)
	{
		id = "BabyGhost", egg = "Spirit", name = "Baby Ghost", rarity = "Common", chance = 45, model = "Pet_BabyGhost", power = 10,
		desc = "A shy pearl-white eraser spirit who cheers you on.",
		bonusText = "+10% Sell Cash", mul = { SellMul = 1.10 },
	},
	{
		id = "Bubble", egg = "Spirit", name = "Bubble", rarity = "Uncommon", chance = 28, model = "Pet_Bubble", power = 18,
		desc = "A bouncy sky-cyan bubble spirit packed with extra ink space.",
		bonusText = "+15% Bucket • +10% Cash", mul = { Capacity = 1.15, SellMul = 1.10 },
	},
	{
		id = "Minty", egg = "Spirit", name = "Minty", rarity = "Rare", chance = 16, model = "Pet_Minty", power = 26,
		desc = "A minty-fresh spirit that widens every eraser swipe.",
		bonusText = "+15% Radius • +15% Cash", mul = { Radius = 1.15, SellMul = 1.15 },
	},
	{
		id = "Blushy", egg = "Spirit", name = "Blushy", rarity = "Epic", chance = 8, model = "Pet_Blushy", power = 38,
		desc = "A sweet sakura-pink spirit bursting with lucky eraser charm.",
		bonusText = "+25% Cash • +15% Radius", mul = { SellMul = 1.25, Radius = 1.15 },
	},
	{
		id = "Starlit", egg = "Spirit", name = "Starlit", rarity = "Legendary", chance = 3, model = "Pet_Starlit", power = 65,
		desc = "A radiant starlight spirit crowned in gold. Ultimate board companion!",
		bonusText = "+45% Cash • +20% Radius • +20% Bucket", mul = { SellMul = 1.45, Radius = 1.20, Capacity = 1.20 },
	},

	-- WILD EGG
	{
		id = "Bunny", egg = "Wild", name = "Meadow Bunny", rarity = "Common", chance = 45, model = "Pet_Bunny", power = 12,
		desc = "A fluffy white meadow hopper with lucky paws.",
		bonusText = "+12% Sell Cash", mul = { SellMul = 1.12 },
	},
	{
		id = "Fox", egg = "Wild", name = "Ember Fox", rarity = "Uncommon", chance = 28, model = "Pet_Fox", power = 20,
		desc = "A nimble forest fox that speeds up ink collection.",
		bonusText = "+15% Cash • +12% Bucket", mul = { SellMul = 1.15, Capacity = 1.12 },
	},
	{
		id = "Penguin", egg = "Wild", name = "Frost Penguin", rarity = "Rare", chance = 16, model = "Pet_Penguin", power = 30,
		desc = "A chilly waddler that glides cleanly across the board.",
		bonusText = "+18% Radius • +18% Cash", mul = { Radius = 1.18, SellMul = 1.18 },
	},
	{
		id = "Lion", egg = "Wild", name = "Savanna Lion", rarity = "Epic", chance = 8, model = "Pet_Lion", power = 46,
		desc = "King of the sunny savanna with a mighty eraser roar.",
		bonusText = "+30% Cash • +18% Radius", mul = { SellMul = 1.30, Radius = 1.18 },
	},
	{
		id = "LuckyCat", egg = "Wild", name = "Lucky Cat", rarity = "Legendary", chance = 3, model = "Pet_LuckyCat", power = 74,
		desc = "Waves a golden coin for huge cash payouts on every sell!",
		bonusText = "+55% Cash • +20% Bucket • +15% Radius", mul = { SellMul = 1.55, Capacity = 1.20, Radius = 1.15 },
	},

	-- OCEAN EGG
	{
		id = "Clownfish", egg = "Ocean", name = "Clownfish", rarity = "Common", chance = 45, model = "Pet_Clownfish", power = 16,
		desc = "A bright coral swimmer that splashes ink clean.",
		bonusText = "+16% Cash • +10% Bucket", mul = { SellMul = 1.16, Capacity = 1.10 },
	},
	{
		id = "SeaTurtle", egg = "Ocean", name = "Sea Turtle", rarity = "Uncommon", chance = 28, model = "Pet_SeaTurtle", power = 25,
		desc = "Carries a huge reinforced shell full of recycled ink.",
		bonusText = "+25% Bucket • +15% Cash", mul = { Capacity = 1.25, SellMul = 1.15 },
	},
	{
		id = "Octopus", egg = "Ocean", name = "Coral Octopus", rarity = "Rare", chance = 16, model = "Pet_Octopus", power = 36,
		desc = "Eight tentacles erase a much wider area at once!",
		bonusText = "+22% Radius • +22% Cash", mul = { Radius = 1.22, SellMul = 1.22 },
	},
	{
		id = "Orca", egg = "Ocean", name = "Tidal Orca", rarity = "Epic", chance = 8, model = "Pet_Orca", power = 56,
		desc = "Sweeps huge waves of ink into your bucket effortlessly.",
		bonusText = "+38% Cash • +25% Bucket", mul = { SellMul = 1.38, Capacity = 1.25 },
	},
	{
		id = "AbyssLeviathan", egg = "Ocean", name = "Abyss Leviathan", rarity = "Legendary", chance = 3, model = "Pet_AbyssLeviathan", power = 88,
		desc = "Glowing deep-sea guardian radiating massive erasing power.",
		bonusText = "+65% Cash • +25% Radius • +25% Bucket", mul = { SellMul = 1.65, Radius = 1.25, Capacity = 1.25 },
	},

	-- DINO EGG
	{
		id = "Triceratops", egg = "Dino", name = "Triceratops", rarity = "Common", chance = 45, model = "Pet_Triceratops", power = 24,
		desc = "Three sturdy horns plow straight through stubborn ink.",
		bonusText = "+22% Cash • +15% Bucket", mul = { SellMul = 1.22, Capacity = 1.15 },
	},
	{
		id = "Velociraptor", egg = "Dino", name = "Velociraptor", rarity = "Uncommon", chance = 28, model = "Pet_Velociraptor", power = 35,
		desc = "Razor-fast dino buddy that turbocharges every swipe.",
		bonusText = "+25% Radius • +22% Cash", mul = { Radius = 1.25, SellMul = 1.22 },
	},
	{
		id = "Stegosaurus", egg = "Dino", name = "Stegosaurus", rarity = "Rare", chance = 16, model = "Pet_Stegosaurus", power = 50,
		desc = "Armored plates store tons of extra ink on every run.",
		bonusText = "+35% Bucket • +30% Cash", mul = { Capacity = 1.35, SellMul = 1.30 },
	},
	{
		id = "TRex", egg = "Dino", name = "Magma T-Rex", rarity = "Epic", chance = 8, model = "Pet_TRex", power = 72,
		desc = "Volcanic dino tyrant whose fiery roar obliterates ink!",
		bonusText = "+50% Cash • +28% Radius", mul = { SellMul = 1.50, Radius = 1.28 },
	},
	{
		id = "Mosasaurus", egg = "Dino", name = "Mosasaurus", rarity = "Legendary", chance = 3, model = "Pet_Mosasaurus", power = 100,
		desc = "Apex prehistoric titan — the strongest pet in ERASE THE BOARD!",
		bonusText = "+80% Cash • +30% Radius • +30% Bucket", mul = { SellMul = 1.80, Radius = 1.30, Capacity = 1.30 },
	},
}
C.PetById = {} :: { [string]: any }
for _, p in C.Pets do
	C.PetById[p.id] = p
end

function C.petRecord(old: any): any
	local r = { owned = {}, eq = "", pity = 0 }
	if typeof(old) ~= "table" then
		return r
	end
	if typeof(old.owned) == "table" then
		for id, v in old.owned do
			if C.PetById[id] then
				local n = if typeof(v) == "number" and v == v then math.max(1, math.floor(v)) elseif v == true then 1 else 0
				if n > 0 then
					r.owned[id] = n
				end
			end
		end
	end
	if typeof(old.eq) == "string" and C.PetById[old.eq] and (r.owned[old.eq] or 0) > 0 then
		r.eq = old.eq
	end
	if typeof(old.pity) == "number" and old.pity == old.pity then
		r.pity = math.clamp(math.floor(old.pity), 0, C.PetPityTarget - 1)
	end
	return r
end

function C.applyPets(player: Instance, pets: any)
	local parts = {}
	for _, p in C.Pets do
		local cnt = pets.owned[p.id]
		if cnt and cnt > 0 then
			table.insert(parts, p.id .. ":" .. cnt)
		end
	end
	player:SetAttribute("PetsOwned", table.concat(parts, ","))
	player:SetAttribute("Eq_Pet", pets.eq or "")
	player:SetAttribute("PetPity", pets.pity or 0)
end

function C.petCount(player: Instance?, id: string): number
	if not player then
		return 0
	end
	local raw = player:GetAttribute("PetsOwned")
	if typeof(raw) ~= "string" or raw == "" then
		return 0
	end
	for _, entry in string.split(raw, ",") do
		local pid, cnt = entry:match("^([^:]+):(%d+)$")
		if pid == id then
			return tonumber(cnt) or 0
		end
	end
	return 0
end

function C.ownsPet(player: Instance?, id: string): boolean
	return C.petCount(player, id) > 0
end

function C.petOf(player: Instance?): any?
	local id = player and player:GetAttribute("Eq_Pet")
	return if typeof(id) == "string" then C.PetById[id] else nil
end

function C.rollPetForEgg(eggId: string, rng: Random, forceEpicPlus: boolean?): string
	local egg = C.PetEggById[eggId] or C.PetEggs[1]
	local pool = {}
	local total = 0
	for _, pid in egg.pets do
		local p = C.PetById[pid]
		if p then
			local ok = not forceEpicPlus or p.rarity == "Epic" or p.rarity == "Legendary"
			if ok then
				table.insert(pool, p)
				total += p.chance
			end
		end
	end
	if #pool == 0 then
		return egg.pets[1]
	end
	local x = rng:NextNumber() * total
	for _, p in pool do
		x -= p.chance
		if x <= 0 then
			return p.id
		end
	end
	return pool[1].id
end

function C.rollPet(rng: Random): string
	return C.rollPetForEgg("Spirit", rng, false)
end

-- a valid record from whatever was stored (nil = brand new player, v1 = { class = id })
function C.classRecord(old: any): any
	local r = { v = 4, gemSpent = 0, slots = {}, slotsOpen = C.MaxSlots, active = 0, outfit = true, cos = C.cosRecord(nil), pets = C.petRecord(nil) }
	for i = 1, C.MaxSlots do
		r.slots[i] = ""
	end
	if typeof(old) ~= "table" then
		return r
	end
	r.gemSpent = if typeof(old.gemSpent) == "number" and old.gemSpent == old.gemSpent then math.floor(old.gemSpent) else 0
	r.cos = C.cosRecord(old.cos)
	r.pets = C.petRecord(old.pets)
	r.outfit = old.outfit ~= false -- false = the player hides the class outfit (OUTFIT button)
	if typeof(old.slots) == "table" then
		for i = 1, C.MaxSlots do
			if C.ClassById[old.slots[i]] then
				r.slots[i] = old.slots[i]
			end
		end
	elseif C.ClassById[old.class] then
		r.slots[1] = old.class
	end
	r.slotsOpen = C.MaxSlots
	local a = if typeof(old.active) == "number" then math.floor(old.active) else 0
	if a == -1 then -- the player took the class off on purpose (UNEQUIP): stay without one
		r.active = -1
		return r
	end
	if a < 1 or a > r.slotsOpen or r.slots[a] == "" then
		a = 0
		for i = 1, r.slotsOpen do
			if r.slots[i] ~= "" then
				a = i
				break
			end
		end
	end
	r.active = a
	return r
end

-- mirror a record onto the player's attributes (Class = the active slot's class, "" = none)
function C.applyClassRecord(player: Instance, r: any)
	player:SetAttribute("GemSpent", r.gemSpent)
	player:SetAttribute("SlotsOpen", r.slotsOpen)
	player:SetAttribute("WearOutfit", r.outfit ~= false)
	player:SetAttribute("ActiveSlot", math.max(r.active, 0))
	for i = 1, C.MaxSlots do
		player:SetAttribute("Slot" .. i, r.slots[i])
	end
	player:SetAttribute("Class", if r.active > 0 then r.slots[r.active] else "")
	C.applyCos(player, r.cos or C.cosRecord(nil))
	C.applyPets(player, r.pets or C.petRecord(nil))
end

-- weighted random class id
function C.rollClass(rng: Random, owned: { [string]: boolean }?): string
	local total = 0
	for _, c in C.Classes do
		total += if owned and owned[c.id] then 0 else c.chance
	end
	local x = rng:NextNumber() * total
	for _, c in C.Classes do
		x -= if owned and owned[c.id] then 0 else c.chance
		if x <= 0 and not (owned and owned[c.id]) then
			return c.id
		end
	end
	for _, c in C.Classes do
		if not (owned and owned[c.id]) then
			return c.id
		end
	end
	return C.Classes[1].id
end

function C.skillActive(player: Instance): boolean
	return (player:GetAttribute("SkillEnds") or 0) > workspace:GetServerTimeNow()
end

-- multiplier for one stat from the player's class passive, equipped pet, and (while running) skill
function C.classMul(player: Instance?, stat: string): number
	if not player then
		return 1
	end
	local cls = C.classOf(player)
	local m = cls.passive.mul[stat] or 1
	local sm = cls.skill.mul[stat]
	if sm and C.skillActive(player) then
		m *= sm
	end
	local pet = C.petOf(player)
	if pet and pet.mul and pet.mul[stat] then
		m *= pet.mul[stat]
	end
	return m
end

-- upgrade value with the class multiplier applied (bucket size stays a whole number)
function C.classStat(player: Instance?, id: string, base: number): number
	local v = base * C.classMul(player, id)
	return if id == "Capacity" then math.floor(v + 0.5) else v
end

-- The cleaning tool the character is holding (tools made by ToolServer carry an "ETBTool" attribute)
function C.heldTool(character: Model?): Tool?
	if not character then
		return nil
	end
	for _, t in character:GetChildren() do
		if t:IsA("Tool") and t:GetAttribute("ETBTool") then
			return t
		end
	end
	return nil
end

-- Tutorial quests, in order. kind tells the server what counts.
-- 2026-12-09 (Claude) early-game fix step 5: short quests (1-2 min each) that walk a new player up to the first boss.
-- World 1 uses goldink / sticker / scribbler / boss:<kind> (GoldInkServer, StickerServer, ScribblerServer, BossServer
-- call Data.quest); Worlds 2-3 (and the Lobby) have none of those, so their slots use erase / earn / clean quests.
local W1 = C.World ~= 2 and C.World ~= 3
C.Quests = {
	{ kind = "dust", text = "Erase 150 ink", goal = 150, reward = 100 },
	{ kind = "fill", text = "Fill your ink bucket", goal = 1, reward = 150 },
	{ kind = "deposit", text = "Sell ink at the SELL pad", goal = 1, reward = 200 },
	{ kind = "buy:BrushSize", text = "Buy a Brush Size upgrade", goal = 1, reward = 300 },
	{ kind = "buy:Capacity", text = "Buy a bigger Ink Bucket (Bag tab)", goal = 1, reward = 300 },
	{ kind = "buy:Jetpack", text = "Buy the Jetpack (General tab)", goal = 1, reward = 400 },
	if W1 then { kind = "goldink", text = "Rub a GOLD INK splat", goal = 1, reward = 500 }
		else { kind = "dust", text = "Erase 2,000 ink", goal = 2000, reward = 500 },
	if W1 then { kind = "sticker", text = "Find a gold sticker", goal = 1, reward = 500 }
		else { kind = "earn", text = "Earn $25.00", goal = 2500, reward = 500 },
	{ kind = "clean", text = "Clean 5% of the board", goal = 5, reward = 500 },
	if W1 then { kind = "scribbler", text = "Beat the Scribbler", goal = 1, reward = 800 }
		else { kind = "clean", text = "Clean 10% of the board", goal = 10, reward = 800 },
	if W1 then { kind = "boss:DoodleRex", text = "Erase DOODLE REX (at 10%)", goal = 1, reward = 1500 }
		else { kind = "earn", text = "Earn $100.00", goal = 10000, reward = 1500 },
	if C.World == 2 then { kind = "buy:GhostQuill", text = "Buy the Ghost Quill (Tool tab)", goal = 1, reward = 1000 }
		elseif C.World == 3 then { kind = "buy:SumiBrush", text = "Buy the Sumi Brush (Tool tab)", goal = 1, reward = 1000 } -- World 3 sells only its own tools
		else { kind = "buy:Sponge", text = "Buy the Sponge (Tool tab)", goal = 1, reward = 1000 }, -- World 2 does not sell the Sponge
	if W1 then { kind = "boss:Inktopus", text = "Erase INKTOPUS (at 40%)", goal = 1, reward = 2500 }
		else { kind = "clean", text = "Clean 25% of the board", goal = 25, reward = 2500 },
}

function C.money(cents: number): string
	local whole = math.floor(cents / 100)
	local s = tostring(whole):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if s:sub(1, 1) == "," then
		s = s:sub(2)
	end
	return string.format("$%s.%02d", s, cents % 100)
end

function C.comma(n: number): string
	local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if s:sub(1, 1) == "," then
		s = s:sub(2)
	end
	return s
end

-- The writing surface of a zone (zone 1 if no id). Its Front face (LookVector side) faces the players.
function C.getBoard(zoneId: number?): BasePart?
	local zone = C.Zones[zoneId or 1]
	local map = workspace:FindFirstChild("Map")
	local model = zone and map and map:FindFirstChild(zone.model)
	local surface = model and model:FindFirstChild("Surface", true)
	return if surface and surface:IsA("BasePart") then surface else nil
end

-- World point on a zone's board -> pixel coordinates (0..width, 0..height)
function C.toPixel(zone: Zone, board: BasePart, point: Vector3): Vector2
	local p = board.CFrame:PointToObjectSpace(point)
	return Vector2.new((0.5 - p.X / board.Size.X) * zone.width, (0.5 - p.Y / board.Size.Y) * zone.height)
end

function C.toWorld(zone: Zone, board: BasePart, px: number, py: number): Vector3
	return board.CFrame:PointToWorldSpace(
		Vector3.new((0.5 - px / zone.width) * board.Size.X, (0.5 - py / zone.height) * board.Size.Y, -board.Size.Z / 2)
	)
end

-- Can this player erase in the zone? (pass the player's level of the zone's unlock upgrade)
function C.zoneOpen(zone: Zone, unlockLevel: number): boolean
	return zone.unlock == nil or unlockLevel >= 1
end

return C
