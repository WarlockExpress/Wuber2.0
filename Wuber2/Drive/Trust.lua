-- Module: Drive.Trust
-- Purpose: unpaid-ride marks shared between drivers (Wuber2.0 0.0.4). A rider this driver blocked for leaving without paying,
--   with the fare still on the driver's "owes" list (Drive.Mail), is a mark of this driver's own; while the setting is on, it is
--   told to other Wuber2.0 drivers on the channel, and their marks show on this driver's riders (a toast when a marked rider asks,
--   a line in the row's tooltip). A rider who is marked is told so, with how to clear it.
--   The rules that keep it honest:
--   - A mark is made only from a ride this Wuber2.0 saw: the block for not paying (auto, or the driver's click on "Left after the
--     summon") AND the unpaid fare on the owes list. A block typed by hand for anything else is no mark.
--   - Only the author speaks for a mark: a mark counts only from the driver who made it (the game names the sender; a name inside
--     a message is never believed). There are no relays, so nobody can pass on a mark in another driver's name.
--   - A mark counts only from a driver whose verified summon count (Drive.Rank, the beacon's field 22) is at least K.RANK_MIN, at
--     most K.DAY_MAX marks a day per driver count, and a mark goes after K.KEEP.
--   - It is taken back (MX) as soon as the driver unblocks the rider or the fare is settled (marked paid, or forgiven): the mark
--     lives only while both the block and the owed fare do.
--   Nothing here is ever said in chat: addon messages on the network channel (and the backup channel) only, prefix K.PREFIX.
-- API: DR.UnpaidInfo(key) (what other drivers report about a rider, or nil), DR.UnpaidMarkLine(key) (the row tooltip's line, or nil),
--   DR.UnpaidMine() (this account's own marks), DR.UnpaidSharing() (the setting); Mod.K (constants), Mod.onAddon (the handler, for
--   tests), Mod.tick, Mod.flush, Mod.reset
-- Internals: K, store, day, myMark, activeMine, queue, sendNow, flush, announce, retract, received, reporterOk, info, whenText, alertFor,
--   ask, onBlocked, onRow, tellMe
-- Uses: Net.Notes, Net.Base (clock)
-- Later: Drive.Ready (DR.BlockEntry, DR.NONPAY_REASON), Drive.Mail (DR.MailRecord), Drive.Core (DR.Opt, DR.Alert, DR.IsCrewKey,
--   DR.customers), Net.Express (index: the backup channel), Drive.Rank's count through W.drivers[key].rank
-- Events: listens On CHAT_MSG_ADDON, Listen DRIVE_BLOCKED, Listen DRIVE_STATE, login; fires (none: DRIVE_ALERT through DR.Alert)
-- Standalone: no
-- Test: tests/notes/unpaid_marks_test.lua
-- From: new (local trust notes, step 2: shared unpaid marks)
--
-- Saved data (account-wide): W.db.unpaidMarks = { v = 1,
--   mine = { [rider key] = { name, due, at, shared (true: told on the channel), gone (true: taken back, MX still to go) } },
--   heard = { [rider key] = { name, by = { [driver key] = { name, due, at, rank, got } } } },
--   me = { [my character key] = { [driver key] = { name, due, at } } },
--   sent = { day, n } (marks shared today) }, made the first time something is written.
-- Messages (K.PREFIX, CHANNEL, fields split by ";"): "MK;<rider>;<copper>;<epoch>" a mark of the sender's own;
--   "MX;<rider>" the sender takes theirs back; "MQ;<rider>" a driver asks who has a mark on that rider (only the marks' own
--   drivers answer, with their MK).

local _, W = ...
local Mod = W.Module("Drive.Trust", { "Net.Notes", "Net.Base" })
local BaseMod = W.Mod("Net.Base")
local clock = BaseMod.clock
local S, N = W.Str, W.Num
W.Drive = W.Drive or {}
local DR = W.Drive

local K = {
	PREFIX = "WUBER2M",
	KEEP = 30 * 86400,     -- seconds a mark counts
	FUTURE = 86400,        -- a mark dated more than this in the future is refused
	RANK_MIN = 10,         -- verified summons a driver needs before their marks count
	DAY_MAX = 3,           -- marks a driver shares a day, and marks a day taken from one driver
	WARN_AT = 2,           -- drivers for a warning (one driver: a note)
	HEARD_MAX = 2000,      -- riders kept
	SEND_GAP = 2,          -- seconds between two of our messages (the prefix's own budget: 10, then 1 a second)
	QUEUE_MAX = 40,        -- messages waiting; more are dropped
	ASK_GAP = 600,         -- at most one MQ per rider in this many seconds
	ANSWER_GAP = 60,       -- at most one answer per rider in this many seconds
	ANNOUNCE_AFTER = 60,   -- seconds after login before this driver's own marks are told again
	ANNOUNCE_EVERY = 3600, -- ... and again after this many seconds
	CHECK_EVERY = 30,      -- seconds between the checks that take a mark back
	ALERT_GAP = 600,       -- at most one toast per rider in this many seconds
}
Mod.K = K

local S_ = { queue = {}, lastSent = nil, asked = {}, answered = {}, alerted = {}, told = {}, started = false }

local function now() return (type(GetTime) == "function" and GetTime()) or 0 end

local function store(make)
	local db = W.db
	if type(db) ~= "table" then return nil end
	local s = db.unpaidMarks
	if type(s) ~= "table" or s.v ~= 1 then
		if not make then return nil end
		s = { v = 1 }
		db.unpaidMarks = s
	end
	for _, f in ipairs({ "mine", "heard", "me" }) do if type(s[f]) ~= "table" then s[f] = {} end end
	return s
end

local function day(t) return math.floor((N(t) or 0) / 86400) end

function DR.UnpaidSharing()
	if type(DR.Opt) ~= "function" then return false end
	local ok, v = pcall(DR.Opt, "shareUnpaid")
	return ok and v ~= false
end

---------------------------------------------------------------------------
-- Sending: one small queue of our own, K.SEND_GAP apart, on the network channel and the backup channel
---------------------------------------------------------------------------

local function channelIds()
	local out = {}
	local id = type(W.ChannelIndex) == "function" and W.ChannelIndex() or nil
	if id then out[#out + 1] = id end
	local EX = W.modules and W.modules["Net.Express"] and W.Mod("Net.Express")
	local ex = EX and type(EX.index) == "function" and EX.index() or nil
	if ex and ex ~= id then out[#out + 1] = ex end
	return out
end

local function sendNow(text)
	local CI = C_ChatInfo
	if type(CI) ~= "table" or type(CI.SendAddonMessage) ~= "function" then return false end
	local ids = channelIds()
	if #ids == 0 then return false end
	for _, id in ipairs(ids) do pcall(CI.SendAddonMessage, K.PREFIX, text, "CHANNEL", id) end
	return true
end

function Mod.flush()
	local item = S_.queue[1]
	if not item then return end
	local t = now()
	if S_.lastSent and t - S_.lastSent < K.SEND_GAP then return end
	if not sendNow(item) then return end -- (not on a channel yet: it waits)
	table.remove(S_.queue, 1)
	S_.lastSent = t
end

local function queue(text)
	if #text > 250 then return end
	for _, q in ipairs(S_.queue) do if q == text then return end end
	if #S_.queue >= K.QUEUE_MAX then return end
	S_.queue[#S_.queue + 1] = text
	Mod.flush()
end

local function clean(name) return S(name) and W.Clean(name, 48):gsub(";", "") or nil end

---------------------------------------------------------------------------
-- This driver's own marks
---------------------------------------------------------------------------

local function forNotPaying(reason)
	local tag = S(DR.NONPAY_REASON)
	return tag ~= nil and type(reason) == "string" and reason:find(tag, 1, true) ~= nil
end

-- whether the mark on key still stands: the block for not paying and the owed fare are both there, and it is not too old
local function activeMine(key, m)
	if type(m) ~= "table" or m.gone then return false end
	if clock() - (N(m.at) or 0) > K.KEEP then return false end
	local e = type(DR.BlockEntry) == "function" and DR.BlockEntry(key) or nil
	if type(e) ~= "table" or not forNotPaying(e.reason) then return false end
	local rec = type(DR.MailRecord) == "function" and DR.MailRecord(m.name) or nil
	return type(rec) == "table" and (N(rec.due) or 0) > 0
end

local function markText(m) return ("MK;%s;%d;%d"):format(clean(m.name) or "", math.floor(N(m.due) or 0), math.floor(N(m.at) or 0)) end

-- DRIVE_BLOCKED in the window that blocked (a crew window's copy is no mark of its own)
local function onBlocked(name, reason, _, remote)
	if remote or not forNotPaying(reason) then return end
	local key = W.Key(name)
	if not key or (type(DR.IsCrewKey) == "function" and DR.IsCrewKey(key)) then return end
	local rec = type(DR.MailRecord) == "function" and DR.MailRecord(name) or nil
	local due = type(rec) == "table" and N(rec.due) or 0
	if due <= 0 then return end -- (no fare on record: a block by hand, no mark)
	local s = store(true)
	if not s then return end
	local m = { name = S(rec.name) or name, due = due, at = N(rec.at) or clock() }
	s.mine[key] = m
	W.Log("unpaid.mark", "made", key)
	if not DR.UnpaidSharing() then return end
	local today = day(clock())
	if type(s.sent) ~= "table" or s.sent.day ~= today then s.sent = { day = today, n = 0 } end
	if s.sent.n >= K.DAY_MAX then W.Log("unpaid.mark", "day-cap", key) return end
	s.sent.n = s.sent.n + 1
	m.shared = true
	queue(markText(m))
end

local function retract(key, m)
	if m.shared and DR.UnpaidSharing() then queue("MX;" .. (clean(m.name) or "")) end
	W.Log("unpaid.mark", "taken-back", key)
end

-- the check that takes marks back (unblocked, paid, forgiven, too old), and drops old ones heard
function Mod.tick()
	local s = store(false)
	if not s then return end
	local t = clock()
	for key, m in pairs(s.mine) do
		if not activeMine(key, m) then
			retract(key, m)
			s.mine[key] = nil
		end
	end
	local n = 0
	for key, r in pairs(s.heard) do
		local any = false
		if type(r) == "table" and type(r.by) == "table" then
			for by, e in pairs(r.by) do
				if type(e) ~= "table" or t - (N(e.at) or 0) > K.KEEP then r.by[by] = nil else any = true end
			end
		end
		if any then n = n + 1 else s.heard[key] = nil end
	end
	if n > K.HEARD_MAX then
		-- the riders whose newest mark is oldest go first
		local list = {}
		for key, r in pairs(s.heard) do
			local newest = 0
			for _, e in pairs(r.by) do newest = math.max(newest, N(e.at) or 0) end
			list[#list + 1] = { key = key, at = newest }
		end
		table.sort(list, function(a, b) return a.at < b.at end)
		for i = 1, n - K.HEARD_MAX do s.heard[list[i].key] = nil end
	end
	for me, list in pairs(s.me) do
		for by, e in pairs(list) do if type(e) ~= "table" or t - (N(e.at) or 0) > K.KEEP then list[by] = nil end end
		if next(list) == nil then s.me[me] = nil end
	end
	-- the setting switched off: this driver's marks are taken back once
	if not DR.UnpaidSharing() then
		for _, m in pairs(s.mine) do
			if m.shared then
				queue("MX;" .. (clean(m.name) or ""))
				m.shared = nil
			end
		end
	end
end

local function announce()
	if not DR.UnpaidSharing() then return end
	local s = store(false)
	if not s then return end
	for key, m in pairs(s.mine) do
		if m.shared and activeMine(key, m) then queue(markText(m)) end
	end
end

function DR.UnpaidMine()
	local s, out = store(false), {}
	if s then for key, m in pairs(s.mine) do if activeMine(key, m) then out[key] = m end end end
	return out
end

---------------------------------------------------------------------------
-- What other drivers report
---------------------------------------------------------------------------

-- a driver whose marks count: their verified summon count, as their beacon said (kept from when it was heard)
local function reporterOk(key, e)
	local d = type(W.drivers) == "table" and W.drivers[key] or nil
	if d and d.told then d = nil end -- a told row's rank is hearsay: it never makes a reporter count
	local rank = math.max(N(e and e.rank) or 0, N(d and d.rank) or 0)
	return rank >= K.RANK_MIN
end

-- DR.UnpaidInfo(key): { n (drivers), due (the last one's copper), at (the last one's epoch), name (the last one's driver) } or nil
function DR.UnpaidInfo(key)
	if not key or not DR.UnpaidSharing() then return nil end
	local s = store(false)
	local r = s and s.heard[key]
	if type(r) ~= "table" or type(r.by) ~= "table" then return nil end
	local t, out = clock(), nil
	for by, e in pairs(r.by) do
		if type(e) == "table" and t - (N(e.at) or 0) <= K.KEEP and reporterOk(by, e) then
			out = out or { n = 0, at = -1 }
			out.n = out.n + 1
			if (N(e.at) or 0) > out.at then out.at, out.due, out.name = N(e.at) or 0, N(e.due) or 0, e.name end
		end
	end
	return out
end

local function whenText(at)
	local days = math.floor(math.max(0, clock() - (N(at) or 0)) / 86400)
	if days < 1 then return W.L["today"] end
	return W.Plural(days, "%d day ago", "%d days ago")
end

function DR.UnpaidMarkLine(key)
	local i = DR.UnpaidInfo(key)
	if not i then return nil end
	if i.n >= K.WARN_AT then
		return W.Lf("%d drivers report unpaid rides: the last %s, %s.", i.n, W.Money(i.due), whenText(i.at))
	end
	return W.Lf("One driver reports an unpaid ride: %s, %s.", W.Money(i.due), whenText(i.at))
end

-- a toast for a rider on this driver's list, at most once per K.ALERT_GAP
local function alertFor(key, name)
	local i = DR.UnpaidInfo(key)
	if not i then return false end
	local t = now()
	if S_.alerted[key] and t - S_.alerted[key] < K.ALERT_GAP then return false end
	S_.alerted[key] = t
	local who = W.ShowName(name, "rider")
	local text
	if i.n >= K.WARN_AT then
		text = W.Lf("%s: %d drivers report unpaid rides (the last %s, %s).", who, i.n, W.Money(i.due), whenText(i.at))
	else
		text = W.Lf("%s: one driver reports an unpaid ride (%s, %s).", who, W.Money(i.due), whenText(i.at))
	end
	if type(DR.Alert) == "function" then DR.Alert(text, "nonpayer") end
	return true
end

local function ask(name)
	local key = W.Key(name)
	if not key or not DR.UnpaidSharing() then return end
	local t = now()
	if S_.asked[key] and t - S_.asked[key] < K.ASK_GAP then return end
	S_.asked[key] = t
	queue("MQ;" .. (clean(name) or ""))
end

-- DRIVE_STATE with no state before: a new rider on the list
local function onRow(c, was)
	if was ~= nil or type(c) ~= "table" or not S(c.name) then return end
	local key = c.key or W.Key(c.name)
	if not key or (type(DR.IsCrewKey) == "function" and DR.IsCrewKey(key)) then return end
	if not alertFor(key, c.name) then ask(c.name) end
end

-- the rider's own side: a driver marked this character
local function tellMe(byName, due)
	local k = W.Key(byName)
	if not k or S_.told[k] then return end
	S_.told[k] = true
	local who = W.ShowName(byName, "driver")
	W.Print(W.Lf("%s reports that you left without paying %s. Mail it to %s to clear it.", who, W.Money(due), who))
end

local function received(s, byKey, byName, rider, due, at)
	local rk = W.Key(rider)
	if not rk or rk == byKey then return end
	local t = clock()
	if not at or at > t + K.FUTURE or t - at > K.KEEP or not due or due < 1 or due > 100000000 then return end
	if rk == W.myKey then
		s.me[rk] = type(s.me[rk]) == "table" and s.me[rk] or {}
		s.me[rk][byKey] = { name = byName, due = due, at = at }
		tellMe(byName, due)
		return
	end
	local r = type(s.heard[rk]) == "table" and s.heard[rk] or { name = rider, by = {} }
	if type(r.by) ~= "table" then r.by = {} end
	if not r.by[byKey] then
		-- at most K.DAY_MAX marks made on one day from one driver
		local n, d = 0, day(at)
		for _, other in pairs(s.heard) do
			local e = type(other) == "table" and type(other.by) == "table" and other.by[byKey]
			if type(e) == "table" and day(e.at) == d then n = n + 1 end
		end
		if n >= K.DAY_MAX then W.Log("unpaid.heard", "day-cap", byKey) return end
	end
	local d = type(W.drivers) == "table" and W.drivers[byKey] or nil
	if d and d.told then d = nil end -- only the driver's own beacon gives the rank kept with the mark
	r.name = rider
	r.by[byKey] = { name = byName, due = due, at = at, rank = N(d and d.rank) or (r.by[byKey] and r.by[byKey].rank) or nil, got = t }
	s.heard[rk] = r
	local c = type(DR.customers) == "table" and DR.customers[rk] or nil
	if c then alertFor(rk, S(c.name) or rider) end
end

-- CHAT_MSG_ADDON: only the sender speaks for a mark
function Mod.onAddon(prefix, text, chatType, sender)
	if prefix ~= K.PREFIX or chatType ~= "CHANNEL" or type(text) ~= "string" or type(sender) ~= "string" then return end
	if not DR.UnpaidSharing() then return end
	local byKey = W.Key(sender)
	if not byKey or byKey == W.myKey then return end
	local kind, a, b, c = text:match("^(%u%u);([^;]*);?([^;]*);?([^;]*)$")
	local rider = S(a)
	if not kind or not rider then return end
	local byName = W.CleanName and W.CleanName(sender) or sender
	if kind == "MK" then
		local s = store(true)
		-- (message fields are text: tonumber, whole numbers only)
		local due, at = tonumber(b), tonumber(c)
		due = due and due == math.floor(due) and due or nil
		at = at and at == math.floor(at) and at or nil
		if s then received(s, byKey, byName, rider, due, at) end
	elseif kind == "MX" then
		local s = store(false)
		local rk = W.Key(rider)
		if not (s and rk) then return end
		local r = s.heard[rk]
		if type(r) == "table" and type(r.by) == "table" then
			r.by[byKey] = nil
			if next(r.by) == nil then s.heard[rk] = nil end
		end
		if type(s.me[rk]) == "table" then s.me[rk][byKey] = nil end
	elseif kind == "MQ" then
		local s = store(false)
		local rk = W.Key(rider)
		local m = s and rk and s.mine[rk]
		if not (m and m.shared and activeMine(rk, m)) then return end
		local t = now()
		if S_.answered[rk] and t - S_.answered[rk] < K.ANSWER_GAP then return end
		S_.answered[rk] = t
		queue(markText(m))
	end
end

function Mod.reset()
	S_ = { queue = {}, lastSent = nil, asked = {}, answered = {}, alerted = {}, told = {}, started = S_.started }
end

W.On("CHAT_MSG_ADDON", function(...) Mod.onAddon(...) end)
W.Listen("DRIVE_BLOCKED", onBlocked)
W.Listen("DRIVE_STATE", onRow)
W.OnLogin(function()
	if S_.started then return end
	S_.started = true
	if type(C_ChatInfo) == "table" and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
		pcall(C_ChatInfo.RegisterAddonMessagePrefix, K.PREFIX)
	end
	W.Every(1, Mod.flush)
	W.Every(K.CHECK_EVERY, Mod.tick)
	W.After(K.ANNOUNCE_AFTER, function()
		announce()
		W.Every(K.ANNOUNCE_EVERY, announce)
	end)
end)
