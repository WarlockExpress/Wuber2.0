-- Unpaid-ride marks shared between drivers (Drive.Trust, Wuber2.0 0.0.4): a rider blocked for leaving without paying, with the
-- fare on the driver's owes list, is told to the other Wuber2.0 drivers on the channel; it is taken back when the block or the
-- fare goes; only the driver who made a mark speaks for it; and the marked rider is told how to clear it.
-- Loaded by tests/run.lua with its helper table T.
local T = ...
local test, eq, ok = T.test, T.eq, T.ok
local ANITA, TESTCHAR, BOB = T.ANITA, T.TESTCHAR, T.BOB

local PREFIX = "WUBER2M"
local function trust(c) return c.W.Mod("Drive.Trust") end
local function DRof(c) return c.W.Drive end

local function world(seed)
	local w = T.newWorld({ seed = seed or 1, frameStep = 0.1 })
	local d1, d2 = T.driver(w, ANITA), T.driver(w, BOB)
	local r = T.rider(w, TESTCHAR)
	w:advance(3)
	T.goOnline(d1)
	T.goOnline(d2)
	r.W.UI.Toggle()
	w:advance(30)
	-- (the fake drivers have no verified summons: a count of 0 is enough here, one test keeps the real floor)
	trust(d1).K.RANK_MIN, trust(d2).K.RANK_MIN = 0, 0
	return w, d1, d2, r
end

-- the rider leaves owing 2g: on the owes list, then blocked for not paying (as DR.NonPayer does)
local function leavesUnpaid(d, name, copper)
	local DR = DRof(d)
	DR.MailOwes({ name = name }, copper or 20000)
	DR.Blacklist(name, DR.NONPAY_REASON .. " (2g)", false, nil, true)
end

local function sent(w, who, kind)
	local out = {}
	for _, e in ipairs(w.addonLog) do
		if e.from == who and e.prefix == PREFIX and e.chatType == "CHANNEL" and (not kind or tostring(e.text):find("^" .. kind .. ";")) then
			out[#out + 1] = e
		end
	end
	return out
end

local function printed(c, part)
	for _, line in ipairs(c.chatLines or {}) do if line:find(part, 1, true) then return line end end
	return nil
end

test("unpaid marks: a rider blocked for leaving without paying is told to another driver, who sees it on the rider", function()
	local w, d1, d2 = world(1)
	local key = d2.W.Key(TESTCHAR)
	eq(DRof(d2).UnpaidInfo(key), nil, "nothing known before")
	leavesUnpaid(d1, TESTCHAR, 20000)
	w:advance(5)
	local mk = sent(w, ANITA, "MK")
	ok(#mk >= 1, "the driver who was not paid tells the channel")
	ok(tostring(mk[1].text):find("^MK;" .. TESTCHAR .. ";20000;%d+$") ~= nil, "the rider, the gold and the day: " .. tostring(mk[1].text))
	local info = DRof(d2).UnpaidInfo(key)
	ok(info ~= nil and info.n == 1 and info.due == 20000, "the other driver has one report of 2g")
	local line = DRof(d2).UnpaidMarkLine(key)
	ok(line and line:find("One driver reports an unpaid ride", 1, true), "the row's tooltip line: " .. tostring(line))
	T.clean(w)
end)

test("unpaid marks: unblocking the rider takes the mark back everywhere", function()
	local w, d1, d2 = world(2)
	local key = d2.W.Key(TESTCHAR)
	leavesUnpaid(d1, TESTCHAR)
	w:advance(5)
	ok(DRof(d2).UnpaidInfo(key) ~= nil, "control: the other driver has the report")
	DRof(d1).Unblacklist(TESTCHAR)
	w:advance(trust(d1).K.CHECK_EVERY + 5)
	ok(#sent(w, ANITA, "MX") >= 1, "the driver takes it back on the channel")
	eq(DRof(d2).UnpaidInfo(key), nil, "the other driver has no report any more")
	eq(next(DRof(d1).UnpaidMine()), nil, "nor the driver who made it")
	T.clean(w)
end)

test("unpaid marks: settling the fare takes the mark back", function()
	local w, d1, d2 = world(3)
	local key = d2.W.Key(TESTCHAR)
	leavesUnpaid(d1, TESTCHAR)
	w:advance(5)
	DRof(d1).MailForgive(d1.W.Key(TESTCHAR), 20000) -- (what "paid after all" and "owes nothing" do to the owes list)
	w:advance(trust(d1).K.CHECK_EVERY + 5)
	eq(DRof(d2).UnpaidInfo(key), nil, "paid: no report")
	T.clean(w)
end)

test("unpaid marks: a block typed by hand, with no fare on record, is no mark", function()
	local w, d1 = world(4)
	local DR = DRof(d1)
	DR.Blacklist(TESTCHAR, DR.NONPAY_REASON, false, nil, false, true)
	w:advance(5)
	eq(#sent(w, ANITA, "MK"), 0, "nothing told")
	eq(next(DR.UnpaidMine()), nil, "no mark kept")
	T.clean(w)
end)

test("unpaid marks: a crew window's copy of the block is no second mark", function()
	local w, d1 = world(5)
	local DR = DRof(d1)
	DR.MailOwes({ name = TESTCHAR }, 20000)
	DR.Blacklist(TESTCHAR, DR.NONPAY_REASON .. " (2g)", true, nil, true) -- remote: a crew window said
	w:advance(5)
	eq(#sent(w, ANITA, "MK"), 0, "the window that blocked speaks, not its copy")
	T.clean(w)
end)

test("unpaid marks: only the driver who made a mark can take it back", function()
	local w, d1, d2 = world(6)
	local key = d2.W.Key(TESTCHAR)
	leavesUnpaid(d1, TESTCHAR)
	w:advance(5)
	trust(d2).onAddon(PREFIX, "MX;" .. TESTCHAR, "CHANNEL", "Cal Forger")
	ok(DRof(d2).UnpaidInfo(key) ~= nil, "another player's MX leaves Anita's mark alone")
	T.clean(w)
end)

test("unpaid marks: a driver below the verified-summon floor counts for nothing", function()
	local w, d1, d2 = world(7)
	trust(d2).K.RANK_MIN = 10
	local key = d2.W.Key(TESTCHAR)
	leavesUnpaid(d1, TESTCHAR)
	w:advance(5)
	eq(DRof(d2).UnpaidInfo(key), nil, "no count of verified summons: no report shown")
	trust(d2).K.RANK_MIN = 0
	ok(DRof(d2).UnpaidInfo(key) ~= nil, "control: it was heard and kept")
	T.clean(w)
end)

test("unpaid marks: a rank only heard about from others (a told row) never makes a driver count", function()
	local w, d1, d2 = world(8)
	trust(d2).K.RANK_MIN = 10
	local key = d2.W.Key(TESTCHAR)
	leavesUnpaid(d1, TESTCHAR)
	w:advance(5)
	local row = d2.W.drivers[d2.W.Key(ANITA)]
	ok(type(row) == "table", "the driver's row is there")
	row.rank, row.told = 500, true
	eq(DRof(d2).UnpaidInfo(key), nil, "a told row's rank is hearsay: no report shown")
	row.told = nil
	ok(DRof(d2).UnpaidInfo(key) ~= nil, "control: the driver's own rank counts")
	T.clean(w)
end)

test("unpaid marks: at most three marks made on one day count from one driver", function()
	local w, _, d2 = world(8)
	local M, t = trust(d2), d2.W.Mod("Net.Base").clock()
	for i = 1, 4 do M.onAddon(PREFIX, ("MK;Rider%d One;10000;%d"):format(i, t - i), "CHANNEL", "Cal Busy") end
	local n = 0
	for i = 1, 4 do if DRof(d2).UnpaidInfo(d2.W.Key(("Rider%d One"):format(i))) then n = n + 1 end end
	eq(n, M.K.DAY_MAX, "the fourth is refused")
	T.clean(w)
end)

test("unpaid marks: two drivers make a warning, and a marked rider on the list brings a toast", function()
	local w, d1, d2 = world(9)
	local M, t = trust(d2), d2.W.Mod("Net.Base").clock()
	local key = d2.W.Key(TESTCHAR)
	leavesUnpaid(d1, TESTCHAR)
	w:advance(5)
	M.onAddon(PREFIX, ("MK;%s;5000;%d"):format(TESTCHAR, t - 86400 * 3), "CHANNEL", "Cal Third")
	eq(DRof(d2).UnpaidInfo(key).n, 2, "two drivers")
	local line = DRof(d2).UnpaidMarkLine(key)
	ok(line and line:find("2 drivers report unpaid rides", 1, true), "the warning line: " .. tostring(line))
	local alerts = {}
	d2.W.Listen("DRIVE_ALERT", function(text) alerts[#alerts + 1] = text end)
	d2.W.Fire("DRIVE_STATE", { name = TESTCHAR, key = key }, nil)
	ok(alerts[1] and alerts[1]:find("2 drivers report unpaid rides", 1, true), "a toast when the rider is on the list: " .. tostring(alerts[1]))
	T.clean(w)
end)

test("unpaid marks: a driver who knows nothing asks, and the mark's own driver answers", function()
	local w, d1, d2 = world(10)
	local key = d2.W.Key(TESTCHAR)
	DRof(d2).SetOpt("shareUnpaid", false) -- (Bob hears nothing while Anita tells it)
	leavesUnpaid(d1, TESTCHAR)
	w:advance(5)
	DRof(d2).SetOpt("shareUnpaid", true)
	eq(DRof(d2).UnpaidInfo(key), nil, "control: Bob missed it")
	d2.W.Fire("DRIVE_STATE", { name = TESTCHAR, key = key }, nil)
	w:advance(10)
	ok(#sent(w, BOB, "MQ") == 1, "Bob asks once")
	ok(DRof(d2).UnpaidInfo(key) ~= nil, "Anita's answer gives him the report")
	T.clean(w)
end)

test("unpaid marks: the marked rider is told who, how much and how to clear it", function()
	local w, d1, _, r = world(11)
	leavesUnpaid(d1, TESTCHAR, 20000)
	w:advance(5)
	local line = printed(r, "reports that you left without paying")
	ok(line ~= nil, "the rider's own chat says so")
	ok(line and line:find("Mail it to", 1, true) ~= nil, "and how to clear it: " .. tostring(line))
	T.clean(w)
end)

test("unpaid marks: with the setting off nothing is told and nothing is shown", function()
	local w, d1, d2 = world(12)
	DRof(d1).SetOpt("shareUnpaid", false)
	leavesUnpaid(d1, TESTCHAR)
	w:advance(5)
	eq(#sent(w, ANITA, "MK"), 0, "nothing told")
	eq(DRof(d2).UnpaidInfo(d2.W.Key(TESTCHAR)), nil, "nothing heard")
	ok(next(DRof(d1).UnpaidMine()) ~= nil, "the driver's own mark is still kept, unshared")
	T.clean(w)
end)
