-- The Farm tab (UI.Farm, Wuber2.0 0.0.5): where a Warlock farms Soul Shards. The aim is 8 levels under the player but never a grey
-- level (grey mobs give no shard); the zones that hold the aim are listed nearest first; the other faction's zones only with the
-- switch on; the tab is there for Warlocks of level 10 and up only, between Trips and Drive.
-- Loaded by tests/run.lua with its helper table T.
local T = ...
local test, eq, ok = T.test, T.eq, T.ok

local function farm(c) return c.W.Mod("UI.Farm") end

local function client(opts)
	opts = opts or {}
	local w = T.newWorld({ seed = 1 })
	local c = w:addClient(opts.name or "Farra Shard", { spot = "Orgrimmar", class = opts.class or "WARLOCK", allowMissing = not T.HAVE_UI })
	local level = opts.level or 60
	c.env.UnitLevel = function() return level end
	w:advance(3)
	return w, c
end

test("farm: the aim is 8 levels under, but never a grey level", function()
	local w, c = client()
	local F = farm(c)
	eq(F.GreyAt(60), 48, "grey at 60: 48 and below")
	eq(F.Target(60), 52, "60: level 52 mobs")
	eq(F.Target(50), 42, "50: 42 (grey is 39 and below)")
	eq(F.GreyAt(30), 22, "grey at 30: 22 and below")
	eq(F.Target(30), 23, "30: 22 would be grey, so 23")
	eq(F.Target(20), 14, "20: 12 would be grey, so 14")
	for level = 10, 60 do ok(F.Target(level) > F.GreyAt(level), "never grey at level " .. level) end
	T.clean(w)
end)

test("farm: the zones listed hold the aim, nearest first, at most six", function()
	local w, c = client({ level = 60 })
	local zones = farm(c).Zones(60, false)
	ok(#zones >= 3 and #zones <= 6, "three to six zones: " .. #zones)
	for _, z in ipairs(zones) do ok(z.min <= 52 and z.max >= 52, z.name .. " holds level 52") end
	for i = 2, #zones do ok(zones[i - 1].gap <= zones[i].gap, "nearest first") end
	T.clean(w)
end)

test("farm: the other faction's zones only with the switch on", function()
	local w, c = client({ level = 15 }) -- (a Horde player in Orgrimmar; the aim is 10)
	local F = farm(c)
	local function sides(list) local s = {} for _, z in ipairs(list) do s[z.side] = (s[z.side] or 0) + 1 end return s end
	eq(sides(F.Zones(15, false)).hostile, nil, "off: no Alliance zone")
	ok((sides(F.Zones(15, true)).hostile or 0) > 0, "on: Alliance zones too, marked hostile")
	T.clean(w)
end)

test("farm: the tab is for Warlocks of level 10 and up only", function()
	local w, c = client({ level = 60 })
	ok(c.W.UI.FarmShown(), "a level 60 Warlock")
	c.env.UnitLevel = function() return 9 end
	ok(not c.W.UI.FarmShown(), "not below level 10 (no Drain Soul yet)")
	T.clean(w)
	local w2, m = client({ class = "MAGE", name = "Mia Frost" })
	ok(not m.W.UI.FarmShown(), "never for another class")
	T.clean(w2)
end)

test("farm: the tab stands between Trips and Drive, and shows the aim and the zones", function()
	if not T.HAVE_UI then return end
	local w, c = client({ level = 60 })
	c.W.UI.Toggle()
	w:advance(2)
	local order = c.W.UI.TabOrder()
	local at = {}
	for i, name in ipairs(order) do at[name] = i end
	ok(at.Farm and at.Trips and at.Farm == at.Trips + 1, "Farm after Trips: " .. table.concat(order, ", "))
	ok(at.Drive == nil or at.Drive == at.Farm + 1, "and before Drive: " .. table.concat(order, ", "))
	ok(c.W.UI.EnsureTab("Farm") ~= nil, "the tab builds")
	local d = farm(c).Data()
	eq(d.aimTitle, "Mobs around level 52", "the aim")
	ok(#d.zones >= 3, "zones to go to")
	T.clean(w)
end)

test("farm: a mage has no Farm tab", function()
	if not T.HAVE_UI then return end
	local w, c = client({ class = "MAGE", name = "Mia Frost" })
	c.W.UI.Toggle()
	w:advance(2)
	for _, name in ipairs(c.W.UI.TabOrder()) do ok(name ~= "Farm", "no Farm tab shown") end
	T.clean(w)
end)

test("farm: a zone's button opens the world map on it", function()
	local w, c = client({ level = 60 })
	local opened
	c.W.Map.Open = function(id) opened = id return true end
	local zones = farm(c).Zones(60, false)
	ok(farm(c).openMap(zones[1].id), "opened")
	eq(opened, zones[1].id, "on the zone")
	T.clean(w)
end)
