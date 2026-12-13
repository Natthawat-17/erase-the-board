-- 2026-12-05 (Claude): Magic Eraser loses the Erase Beam; World 1 tools (Eraser/Sponge/Squeegee) leave the shop once the
-- player owns any World 2 tool (Config retireWith + C.shopHidden, ShopClient row visibility). Run in each place (Edit).
-- Builds every new source first and writes only if all anchors are found. Backups: ETBBackup.*_preRetire.
local RS, SP, SS = game.ReplicatedStorage, game.StarterPlayer.StarterPlayerScripts, game.ServerStorage
local function rep(s, a, b) local i, j = s:find(a, 1, true); assert(i, "missing: " .. a:sub(1, 70)); return s:sub(1, i - 1) .. b .. s:sub(j + 1) end
local jobs = {}
do
	local inst = RS.Shared.Config
	local s = inst.Source
	s = rep(s, [[	hideIn: { number }?, -- worlds whose shop does not list or sell it (World 2 sells its own haunted-library tools)]],
		[[	hideIn: { number }?, -- worlds whose shop does not list or sell it (World 2 sells its own haunted-library tools)
	retireWith: { string }?, -- hidden from the shop once the player owns any of these (World 1 tools after a World 2 tool)]])
	s = rep(s, "C.Upgrades = {", [[-- owning any of these retires the World 1 tools from every shop (2026-12-05)
local W2_TOOLS = { "GhostQuill", "SpellbookWiper", "PhantomMop", "GiantEraser", "MagicEraser" }

C.Upgrades = {]])
	for _, n in { "Eraser", "Sponge", "Squeegee" } do
		s = rep(s, 'id = "' .. n .. '", tab = "Tool", name = "' .. n .. '", hideIn = { 2 },', 'id = "' .. n .. '", tab = "Tool", name = "' .. n .. '", hideIn = { 2 }, retireWith = W2_TOOLS,')
	end
	s = rep(s, [[desc = "World 2 tool. Brush x3 (x2 on cursed ink), +5 reach, 3 layers. F = Erase Beam", requires = "GiantEraser",]],
		[[desc = "World 2 tool. Brush x3 (x2 on cursed ink), +5 reach, 3 layers per pass", requires = "GiantEraser",]])
	s = rep(s, "tool = { power = 3, reach = 5, strength = 3, curse = 2, beam = true },", "tool = { power = 3, reach = 5, strength = 3, curse = 2 }, -- Erase Beam removed 2026-12-05 (user)")
	s = rep(s, "-- highest level this world's shop sells (0 = not sold here)", [[-- not listed in this player's shop: hidden in this world, or retired by owning a newer tool (retireWith)
function C.shopHidden(u: Upgrade?, player: Instance): boolean
	if not u then
		return false
	end
	if u.hideIn and table.find(u.hideIn, C.World) then
		return true
	end
	for _, id in u.retireWith or {} do
		if (player:GetAttribute(id) or 0) >= 1 then
			return true
		end
	end
	return false
end
-- highest level this world's shop sells (0 = not sold here)]])
	table.insert(jobs, { inst, s, "Config_preRetire" })
end
local sc = SP:FindFirstChild("ShopClient")
if sc then
	local s = sc.Source
	s = rep(s, [[			row.Visible = row:GetAttribute("Tab") == name]], [[			row.Visible = row:GetAttribute("Tab") == name and not C.shopHidden(C.UpgradeById[row.Name], player)]])
	s = rep(s, [[	for id, row in rows do
		local u = C.UpgradeById[id]
		local l = level(u)]], [[	for id, row in rows do
		local u = C.UpgradeById[id]
		row.Visible = row:GetAttribute("Tab") == currentTab and not C.shopHidden(u, player) -- old tools leave once a newer one is owned
		local l = level(u)]])
	table.insert(jobs, { sc, s, "ShopClient_preRetire" })
end
local bk = SS:FindFirstChild("ETBBackup") or Instance.new("Folder", SS)
bk.Name = "ETBBackup"
local out = {}
for _, j in jobs do
	if not bk:FindFirstChild(j[3]) then
		local c = j[1]:Clone()
		c.Name = j[3]
		if c:IsA("BaseScript") then c.Disabled = true end
		c.Parent = bk
	end
	j[1].Source = j[2]
	table.insert(out, j[1].Name)
end
require(RS.Shared.Config:Clone())
return "patched: " .. table.concat(out, ", ")
