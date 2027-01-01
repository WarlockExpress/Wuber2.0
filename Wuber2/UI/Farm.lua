-- Module: UI.Farm
-- Purpose: the Farm tab (Wuber2.0 0.0.5), for Warlocks of level 10 and up only: where to farm Soul Shards at the player's level.
--   A Soul Shard comes only from a mob that gives experience (not grey), so the aim is the player's level minus K.UNDER, but never
--   a grey level: the lowest level that still gives experience, if level minus K.UNDER is grey. The zones whose level range holds
--   that level are listed, nearest first; each opens the world map on itself, and "Open the map" opens it on the best one.
--   Zones of the other faction are left out unless the player switches "Show hostile zones" on (W.db.farm.hostile).
-- API: UI.FarmShown() (whether the tab shows: a Warlock of level 10 or more), UI.BuildFarm(body) (the tab, for UI.Window),
--   Mod.GreyAt(level) (the highest grey mob level), Mod.Target(level), Mod.Zones(level, hostile) (the ranked list), Mod.Data(),
--   Mod.ZONES, Mod.K
-- Internals: K, ZONES, levelsOf, nameOf, side, hostileOn, refresh, build
-- Uses: UI.Kit
-- Later: UI.Window (the tab: UI.BuildFarm, UI.FarmShown), W.Map.Open (UI.Map.Map: the one map opener), W.Drive.Shards (Drive.Core),
--   W.Faction (Net.Base)
-- Events: listens On BAG_UPDATE_DELAYED (a redraw while the tab shows: the shard count); fires (none)
-- Standalone: no
-- Test: tests/farm/farm_test.lua
-- From: new in Wuber2.0 0.0.5
--
-- The zone table is the classic world's outdoor zones with their usual level ranges and whose land they are (A Alliance, H Horde,
-- C contested). Where the game answers C_Map.GetMapLevels for a zone, its own range is used instead. Names come from
-- C_Map.GetMapInfo, so they are in the client's language; the English one is the fallback.

local _, W = ...
local Mod = W.Module("UI.Farm", { "UI.Kit" })
local KitMod = W.Mod("UI.Kit")
local UI = W.UI
local T = W.Theme
local S, N = W.Str, W.Num

local K = {
	UNDER = 8,       -- the aim: this many levels under the player
	MIN_LEVEL = 10,  -- the tab shows from this level (Drain Soul)
	SHOW = 6,        -- zones listed
	NEAR = 2,        -- with fewer than 3 that hold the aim: zones that miss it by at most this many levels too
	MAX_LEVEL = 60,
}
Mod.K = K

-- { uiMapID, English name, min, max, land, continent uiMapID }
local ZONES = {
	{ 1411, "Durotar", 1, 10, "H", 1414 }, { 1412, "Mulgore", 1, 10, "H", 1414 }, { 1438, "Teldrassil", 1, 10, "A", 1414 },
	{ 1413, "The Barrens", 10, 25, "H", 1414 }, { 1439, "Darkshore", 10, 20, "A", 1414 },
	{ 1442, "Stonetalon Mountains", 15, 27, "C", 1414 }, { 1440, "Ashenvale", 18, 30, "C", 1414 },
	{ 1441, "Thousand Needles", 25, 35, "C", 1414 }, { 1443, "Desolace", 30, 40, "C", 1414 },
	{ 1445, "Dustwallow Marsh", 35, 45, "C", 1414 }, { 1444, "Feralas", 40, 50, "C", 1414 }, { 1446, "Tanaris", 40, 50, "C", 1414 },
	{ 1447, "Azshara", 45, 55, "C", 1414 }, { 1448, "Felwood", 48, 55, "C", 1414 }, { 1449, "Un'Goro Crater", 48, 55, "C", 1414 },
	{ 1451, "Silithus", 55, 60, "C", 1414 }, { 1452, "Winterspring", 55, 60, "C", 1414 },
	{ 1420, "Tirisfal Glades", 1, 10, "H", 1415 }, { 1426, "Dun Morogh", 1, 10, "A", 1415 }, { 1429, "Elwynn Forest", 1, 10, "A", 1415 },
	{ 1421, "Silverpine Forest", 10, 20, "H", 1415 }, { 1432, "Loch Modan", 10, 20, "A", 1415 }, { 1436, "Westfall", 10, 20, "A", 1415 },
	{ 1433, "Redridge Mountains", 15, 25, "A", 1415 }, { 1431, "Duskwood", 18, 30, "A", 1415 }, { 1437, "Wetlands", 20, 30, "A", 1415 },
	{ 1424, "Hillsbrad Foothills", 20, 30, "C", 1415 }, { 1416, "Alterac Mountains", 30, 40, "C", 1415 },
	{ 1417, "Arathi Highlands", 30, 40, "C", 1415 }, { 1434, "Stranglethorn Vale", 30, 45, "C", 1415 },
	{ 1418, "Badlands", 35, 45, "C", 1415 }, { 1435, "Swamp of Sorrows", 35, 45, "C", 1415 },
	{ 1425, "The Hinterlands", 40, 50, "C", 1415 }, { 1427, "Searing Gorge", 43, 50, "C", 1415 },
	{ 1419, "Blasted Lands", 45, 55, "C", 1415 }, { 1428, "Burning Steppes", 50, 58, "C", 1415 },
	{ 1422, "Western Plaguelands", 51, 58, "C", 1415 }, { 1423, "Eastern Plaguelands", 53, 60, "C", 1415 },
	{ 1430, "Deadwind Pass", 55, 60, "C", 1415 },
}
Mod.ZONES = ZONES

local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c, d = pcall(fn, ...)
	if not ok then return nil end
	return a, b, c, d
end

-- The highest level of a grey mob (no experience, so no Soul Shard) for a player of this level: the classic rule.
function Mod.GreyAt(level)
	level = math.floor(N(level) or 0)
	if level <= 5 then return 0 end
	if level < 40 then return level - math.floor(level / 10) - 5 end
	if level < 60 then return level - math.floor(level / 5) - 1 end
	return level - 12
end

-- The level to aim for: K.UNDER under the player, never grey.
function Mod.Target(level)
	level = math.floor(N(level) or 0)
	return math.max(level - K.UNDER, Mod.GreyAt(level) + 1, 1)
end

local function levelsOf(z)
	local C = type(C_Map) == "table" and C_Map or nil
	local lo, hi = call(C and C.GetMapLevels, z[1])
	lo, hi = N(lo), N(hi)
	if lo and hi and lo >= 1 and hi >= lo and hi <= K.MAX_LEVEL + 10 then return lo, hi end
	return z[3], z[4]
end

local function nameOf(id, english)
	local C = type(C_Map) == "table" and C_Map or nil
	local info = call(C and C.GetMapInfo, id)
	return type(info) == "table" and S(info.name) or english
end

-- "own", "contested" or "hostile" for this player
local function side(land)
	if land == "C" then return "contested" end
	local mine = type(W.Faction) == "function" and W.Faction() or ""
	if mine == "" or mine == land then return "own" end
	return "hostile"
end

local function hostileOn()
	local f = type(W.db) == "table" and W.db.farm
	return type(f) == "table" and f.hostile == true
end

-- Mod.Zones(level, hostile) -> { { id, name, min, max, side, continent, gap } }, nearest first (gap: how far the aim is from the
-- middle of the zone's range)
function Mod.Zones(level, hostile)
	local aim = Mod.Target(level)
	local holds, near = {}, {}
	for _, z in ipairs(ZONES) do
		local lo, hi = levelsOf(z)
		local s = side(z[5])
		if hostile or s ~= "hostile" then
			local it = { id = z[1], name = nameOf(z[1], z[2]), min = lo, max = hi, side = s, continent = z[6],
				gap = math.abs((lo + hi) / 2 - aim) }
			if aim >= lo and aim <= hi then holds[#holds + 1] = it
			elseif aim >= lo - K.NEAR and aim <= hi + K.NEAR then near[#near + 1] = it end
		end
	end
	local order = function(a, b) if a.gap ~= b.gap then return a.gap < b.gap end return a.id < b.id end
	table.sort(holds, order)
	table.sort(near, order)
	if #holds < 3 then for _, it in ipairs(near) do holds[#holds + 1] = it end end
	while #holds > K.SHOW do table.remove(holds) end
	return holds
end

local function playerLevel() return math.floor(N(call(UnitLevel, "player")) or 0) end

function UI.FarmShown()
	local _, class = call(UnitClass, "player")
	return class == "WARLOCK" and playerLevel() >= K.MIN_LEVEL
end

-- Everything the tab shows, in words
function Mod.Data()
	local level = playerLevel()
	local aim, grey = Mod.Target(level), Mod.GreyAt(level)
	local shards = type(W.Drive) == "table" and call(W.Drive.Shards) or nil
	local out = {
		level = level, aim = aim, grey = grey, hostile = hostileOn(),
		aimTitle = W.Lf("Mobs around level %d", aim),
		aimSub = W.Lf("You are level %d. Mobs of level %d and below are grey and give no shard.", level, grey),
		shards = N(shards) and W.Lf("%d in your bags", N(shards)) or nil,
		zones = {},
	}
	for _, z in ipairs(Mod.Zones(level, out.hostile)) do
		local sub = W.Lf("Levels %d-%d", z.min, z.max) .. " · " .. nameOf(z.continent, z.continent == 1414 and "Kalimdor" or "Eastern Kingdoms")
		if z.side == "contested" then sub = sub .. " · " .. W.L["Contested"]
		elseif z.side == "hostile" then sub = sub .. " · " .. W.L["Hostile"] end
		out.zones[#out.zones + 1] = { id = z.id, title = z.name, sub = sub }
	end
	out.none = #out.zones == 0 and W.Lf("No zone fits level %d.", aim) or nil
	return out
end

---------------------------------------------------------------------------
-- The tab
---------------------------------------------------------------------------

local tab -- { page, info, aimRow, shardRow, optRow, zones (group), rows, none }

local function openMap(id)
	local M = W.Map
	if type(M) ~= "table" or type(M.Open) ~= "function" then return false end
	if W.InCombat and W.InCombat() then
		if UI.Toast then UI.Toast(W.L["Leave combat first, then open the map."], "warn") end
		return false
	end
	return M.Open(id) == true
end
Mod.openMap = openMap

local function refresh()
	if not (tab and tab.page) then return end
	local d = Mod.Data()
	tab.aimRow:SetTitle(d.aimTitle)
	tab.aimRow:SetSub(d.aimSub)
	tab.shardRow:SetValue(d.shards or "")
	tab.shardRow:SetShown(d.shards ~= nil)
	for i, row in ipairs(tab.rows) do
		local z = d.zones[i]
		row:SetShown(z ~= nil)
		if z then
			row:SetTitle(z.title)
			row:SetSub(z.sub)
			row.zoneId = z.id
			if row.button then row.button.zoneId = z.id end
		end
	end
	tab.best.zoneId = d.zones[1] and d.zones[1].id or nil
	tab.best:SetShown(d.zones[1] ~= nil)
	tab.none:SetText(d.none or "")
	tab.none:SetShown(d.none ~= nil)
	for _, g in ipairs({ tab.info, tab.opt, tab.zones }) do if g.Layout then g:Layout() end end
	if tab.page.column and tab.page.column.Layout then tab.page.column.changed = true tab.page.column:Layout() end
end
Mod.refresh = refresh

function UI.BuildFarm(body)
	local page = UI.Page(body, { title = W.L["Farm"], small = W.L["Soul Shards drop only from mobs that give experience. The best zones are about 8 levels under yours."], root = true })
	local col = page.column
	local inner = KitMod.WIN_W - 2 * T.Look("pad.page")
	tab = { page = page, rows = {} }
	tab.info = T.RowGroup(col.body, inner)
	tab.aimRow = tab.info:Row({ title = "", sub = "", icon = "soulshard" })
	tab.shardRow = tab.info:Row({ title = W.L["Soul Shards"], right = "value", value = "" })
	col:Add(tab.info, { gap = "gap.usual" })
	tab.opt = T.RowGroup(col.body, inner)
	tab.optRow = tab.opt:Row({ title = W.L["Show hostile zones"], right = "switch", on = hostileOn(),
		tip = { title = W.L["Show hostile zones"], body = W.L["Also lists zones of the other faction, where its guards attack you."] },
		onChange = function(on)
			W.db.farm = type(W.db.farm) == "table" and W.db.farm or {}
			W.db.farm.hostile = on and true or nil
			refresh()
		end })
	col:Add(tab.opt, { gap = "gap.usual" })
	tab.zones = T.RowGroup(col.body, inner)
	tab.best = tab.zones:Row({ title = W.L["Open the map on the best zone"], right = "chevron",
		onClick = function(self) if self.zoneId then openMap(self.zoneId) end end })
	for i = 1, K.SHOW do
		tab.rows[i] = tab.zones:Row({ title = "", sub = "", right = "button", value = W.L["Map"],
			onClick = function(self) local r = self.zoneId and self or self:GetParent() if r and r.zoneId then openMap(r.zoneId) end end })
	end
	col:Add(tab.zones, { gap = "gap.usual" })
	tab.none = T.Text(col.body, "sub", "muted", "CENTER", "regular")
	col:Add(tab.none, { gap = "gap.usual" })
	page.update = refresh
	page.chosen = refresh
	body:HookScript("OnShow", refresh)
	page:Open()
	refresh()
end

local function redrawIfShown()
	if tab and tab.page and tab.page.frame and tab.page.frame.IsVisible and tab.page.frame:IsVisible() then refresh() end
end
W.On("BAG_UPDATE_DELAYED", redrawIfShown)
