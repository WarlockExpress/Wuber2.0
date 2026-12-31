-- Wuber2.0's backup channels (Net.Express): the Wuber2 names, the copy of every channel message on one of them, and
-- riders and drivers who still meet there when every Wuber channel name is switched off.
-- Loaded by tests/run.lua with its helper table T.
local T = ...
local test, eq, ok = T.test, T.eq, T.ok
local ANITA, TESTCHAR = T.ANITA, T.TESTCHAR

local function ex(c) return c.W.Mod("Net.Express") end
local function world(seed)
	local w = T.newWorld({ seed = seed or 1, frameStep = 0.1 })
	w.channelCycle, w.channelSlots, w.channelLimit = true, true, 20
	w.express = true -- (the backup channel is off in the fake game unless asked for)
	return w
end
local function isExpress(name) return type(name) == "string" and name:lower():find("^wuber2%a[ha]$") ~= nil end
local function inExpress(c)
	for _, e in ipairs(c.player.channels) do if isExpress(e.name) and not e.pending then return e.name end end
	return nil
end
local function sentOnExpress(w, who)
	local out = {}
	for _, e in ipairs(w.addonLog) do
		if e.from == who and e.chatType == "CHANNEL" and isExpress(e.channel) and (e.result == nil or e.result == 0) then out[#out + 1] = e end
	end
	return out
end

test("express: the names of the walk are the faction's own Wuber2 names", function()
	local w = world(1)
	local c = T.rider(w, TESTCHAR)
	local M = ex(c)
	eq(M.Name(1, "H"), "Wuber2AH", "the Horde's first name")
	eq(M.Name(2, "A"), "Wuber2BA", "the Alliance's second name")
	eq(M.Name(1, "X"), nil, "no name without a faction")
	eq(M.Name(#M.K.LETTERS + 1, "H"), nil, "nothing past the walk")
	ok(M.isName("Wuber2AH") and M.isName("5. wuber2zA"), "a name of either faction, with its number too")
	ok(not M.isName("WuberRideH") and not M.isName("Wuber2AX") and not M.isName("Wuber2IH"), "Wuber's names and others are not ours")
	T.clean(w)
end)

test("express: nobody holds a Wuber2 name while Wuber2.0 is not in use", function()
	local w = world(2)
	local c = T.rider(w, TESTCHAR)
	w:advance(90)
	eq(inExpress(c), nil, "a closed window holds no backup name")
	T.clean(w)
end)

test("express: an open driver and a rider with the window open hold the first Wuber2 name, and the driver's beacon goes there too", function()
	local w = world(3)
	local d, r = T.driver(w, ANITA), T.rider(w, TESTCHAR)
	w:advance(3)
	T.goOnline(d)
	r.W.UI.Toggle()
	w:advance(60)
	local want = ex(d).Name(1)
	eq(inExpress(d), want, "the driver holds the first name")
	eq(inExpress(r), want, "the rider holds the same name")
	ok(#sentOnExpress(w, ANITA) > 0, "the driver's channel messages are copied to the backup name")
	ok(ex(d).index() ~= nil, "the driver's backup name is ready")
	ok(r.W.drivers[r.W.Key(ANITA)] ~= nil, "the rider lists the driver")
	T.clean(w)
end)

test("express: with every Wuber channel name switched off, the rider still finds the driver over the Wuber2 name", function()
	local w = world(4)
	local real = w.channelDisabledFor
	w.channelDisabledFor = function(self, client, name)
		if type(name) == "string" and name:lower():find("^wuber") and not isExpress(name) then return true end
		return real(self, client, name)
	end
	local d, r = T.driver(w, ANITA), T.rider(w, TESTCHAR)
	w:advance(3)
	T.goOnline(d)
	r.W.UI.Toggle()
	w:advance(90)
	ok(inExpress(d) ~= nil and inExpress(r) ~= nil, "both hold a backup name")
	ok(#sentOnExpress(w, ANITA) > 0, "the driver speaks on the backup name")
	ok(r.W.drivers[r.W.Key(ANITA)] ~= nil, "the rider lists the driver")
	local _, rs = r.W.ExpressStatus()
	ok(rs.stats.heard > 0, "the rider heard the driver on the backup name")
	T.clean(w)
end)

test("express: a name that asks for a password is skipped and the next one is joined", function()
	local w = world(5)
	local d = T.driver(w, ANITA)
	w:advance(3)
	T.goOnline(d)
	w:advance(40)
	local first = ex(d).Name(1)
	eq(inExpress(d), first, "on the first name")
	d:fire("CHANNEL_PASSWORD_REQUEST", first)
	w:advance(30)
	eq(ex(d).current(), ex(d).Name(2), "on the second name now")
	T.clean(w)
end)

test("express: W.EXPRESS_ON off leaves the backup name and sends nothing there", function()
	local w = world(6)
	local d = T.driver(w, ANITA)
	w:advance(3)
	T.goOnline(d)
	w:advance(40)
	ok(inExpress(d) ~= nil, "held while on")
	d.W.EXPRESS_ON = false
	w:advance(10)
	eq(ex(d).current(), nil, "nothing held once off")
	local before = #sentOnExpress(w, ANITA)
	w:advance(120)
	eq(#sentOnExpress(w, ANITA), before, "nothing more sent there")
	T.clean(w)
end)

test("express: off in the fake game unless the world asks for it, and then nothing is joined or copied", function()
	local w = T.newWorld({ seed = 7, frameStep = 0.1 })
	w.channelCycle, w.channelSlots, w.channelLimit = true, true, 20
	local d = T.driver(w, ANITA)
	w:advance(3)
	T.goOnline(d)
	w:advance(60)
	eq(d.W.EXPRESS_ON, false, "the switch is off")
	eq(inExpress(d), nil, "no backup name")
	eq(#sentOnExpress(w, ANITA), 0, "nothing copied")
	T.clean(w)
end)
