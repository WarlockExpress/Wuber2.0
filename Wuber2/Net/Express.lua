-- Module: Net.Express
-- Purpose: Wuber2.0's own backup channels (Wuber2AH, Wuber2BH, ... for the Horde; Wuber2AA, Wuber2BA, ... for the
--   Alliance), beside Wuber's. Wuber2.0 speaks Wuber's protocol on Wuber's channels (Net.Channels, Net.ChannelSlots,
--   Net.ChannelSpread are unchanged), so it hears every Wuber and Wyft rider and driver there. When those names are passworded,
--   full, silent or refused, Wuber2.0 players still meet on one Wuber2 name of their own:
--   * While Wuber2.0 is in use (Net.ChannelSlots.inUse: an open driver, an open window, a bell...) this client holds ONE
--     Wuber2 name, the lowest of its faction's walk (K.LETTERS) that is not skipped. Nothing is joined at login, in a fight
--     or while the chat list has no room (Net.Channels' limit); K.AFTER s after Wuber2.0 stops being used it is left.
--   * Every channel message Wuber2.0 sends on Wuber's channel (W.SendChannel) or the community's (CX.send) goes out a
--     second time on the Wuber2 name (Net.Transport, Mod.TARGET), within its own budget (K.PER_MIN in any minute; a game
--     throttle holds it K.HOLD s). A newer copy of the same kind replaces a waiting one.
--   * What arrives on a Wuber2 name is read like any channel message (Net.Inbox), but never counts for Wuber's channels:
--     their echo, "others heard", the walk's places and the bridge are not touched by it.
--   * A name is skipped for K.SKIP s (the next one is joined) when the game refuses the join, asks for a password, bans or kicks
--     this client there, or when K.MISSES of this client's own copies in a row never came back (K.ECHO_WAIT s each).
--   Whispers stay the network: nothing here is ever needed for a ride, it only lets Wuber2.0 players find each other.
-- API: W.EXPRESS_ON (the switch, on), W.ExpressStatus, W.ExpressReady, Mod.announce, Mod.Name, Mod.Names, Mod.isName, Mod.isOurs, Mod.index, Mod.current,
--   Mod.maySend, Mod.throttled, Mod.sent, Mod.echo, Mod.heard, Mod.notice, Mod.tick, Mod.reset, Mod.K, Mod.TARGET
-- Internals: S (this session's state), letter, faction, room, join, leave, skip, joined
-- Uses: Core.Base, Net.Base (now, joinAsked, answered, turnedAway, holdGameNumbers)
-- Later: Net.Channels (limit), Net.ChannelSlots (inUse), Net.Transport (expressCopy: the queue), Net.Beacons (beaconFor,
--   qArgs, W.SendBeacon), read at run time
-- Events: On CHANNEL_PASSWORD_REQUEST, On CHAT_MSG_CHANNEL_NOTICE, On CHAT_MSG_CHANNEL_NOTICE_USER, login; fires (none)
-- Standalone: no
-- Test: tests/express/express_test.lua
-- From: new in Wuber2.0 0.0.1
--
local _, W = ...
local Mod = W.Module("Net.Express", { "Core.Base", "Net.Base" })
local BaseMod = W.Mod("Net.Base")
local now = BaseMod.now

if W.EXPRESS_ON == nil then W.EXPRESS_ON = true end

local K = {
	PREFIX = "Wuber2", -- every name says openly whose it is
	LETTERS = { "A", "B", "C", "D", "E", "F", "G", "H", "J", "K", "L", "M", "N", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z" },
	TICK = 2,          -- s between two looks
	SETTLE = 20,       -- s after login before the first join (the game's own channels come first)
	JOIN_WAIT = 5,     -- s a join is given to take
	AFTER = 120,       -- s the name is kept after Wuber2.0 stops being used
	SKIP = 1800,       -- s a name that failed is left alone
	ECHO_WAIT = 12,    -- s her own copy has to come back in
	MISSES = 2,        -- copies in a row with no echo: the name is silent (skipped)
	PER_MIN = 6,       -- copies in any rolling minute at most
	HOLD = 60,         -- s every copy is held after the game throttled one
	LIMIT = 18,        -- joined channels at which nothing more is joined (Net.Channels.limit when it has one)
	PASSWORD_DIALOG = "CHAT_CHANNEL_PASSWORD",
	-- the client's own notice types for a lock on this client (never their words)
	LOCKS = { WRONG_PASSWORD = true, BANNED = true, PLAYER_KICKED = true, PLAYER_BANNED = true, NOT_ALLOWED_IN_CHANNEL = true },
}
Mod.K = K
Mod.TARGET = "\1express" -- the transport queue's target for a copy (Net.Transport)

local S
function Mod.reset()
	S = {
		cur = nil,         -- the name held (joined or joining)
		joinAt = nil,      -- when the join of cur was asked
		ready = false,     -- the game listed cur and let her in
		skip = {},         -- lower name -> until when it is skipped
		usedAt = nil,      -- the last time Wuber2.0 was in use
		loginAt = nil,
		sends = {},        -- times of the copies sent in the last minute
		holdUntil = 0,
		waiting = nil,     -- the time of the oldest copy not echoed yet
		misses = 0,
		echoAt = nil, heardAt = nil,
		stats = { joins = 0, skips = 0, sent = 0, echoes = 0, heard = 0, dropped = 0 },
	}
end
Mod.reset()

local function lower(s)
	if type(s) ~= "string" or W.Plain(s) == nil then return nil end
	return (s:lower():gsub("^%d+%.%s*", ""))
end

local function faction()
	local f = type(W.Faction) == "function" and W.Faction() or ""
	if f == "H" or f == "A" then return f end
	return nil
end

-- The i-th name of a faction's walk (1-based), nil past the walk or with no faction.
function Mod.Name(i, f)
	f = f or faction()
	local l = K.LETTERS[tonumber(i) or 0]
	if not (l and (f == "H" or f == "A")) then return nil end
	return K.PREFIX .. l .. f
end

function Mod.Names(f)
	local out = {}
	for i = 1, #K.LETTERS do out[i] = Mod.Name(i, f) end
	return out
end

local LETTER = {}
for _, l in ipairs(K.LETTERS) do LETTER[l:lower()] = true end
-- Whether s is one of the Wuber2 names (either faction's).
function Mod.isName(s)
	s = lower(s)
	if not s then return false end
	local l, f = s:match("^" .. K.PREFIX:lower() .. "(%a)([ha])$")
	return l ~= nil and LETTER[l] == true and f ~= nil
end

local function channelId(name)
	if type(GetChannelName) ~= "function" or not name then return nil end
	local ok, id = pcall(GetChannelName, name)
	id = ok and tonumber(W.Plain(id)) or nil
	return (id and id > 0) and id or nil
end

-- The game's number of the name held, once the game has let her in; else nil.
function Mod.index()
	if not (S.cur and S.ready) then return nil end
	local id = channelId(S.cur)
	if not id then S.ready = false end
	return id
end

function Mod.current() return S.cur end

-- Whether a channel message (its name and number, as CHAT_MSG_ADDON gives them) came over the Wuber2 name.
function Mod.isOurs(chanName, localID)
	if Mod.isName(chanName) then return true end
	local id = tonumber(W.Plain(localID))
	return id ~= nil and id > 0 and S.ready and id == channelId(S.cur)
end

local function inUse()
	local slots = W.modules["Net.ChannelSlots"] and W.Mod("Net.ChannelSlots") or nil
	if not (slots and slots.inUse) then return false end
	local ok, on = pcall(slots.inUse)
	return ok and on == true
end

-- Whether one more channel may be joined: below Net.Channels' limit, and the game's own /1 and /2 are in.
local function room()
	if BaseMod.holdGameNumbers and BaseMod.holdGameNumbers() then return false end
	if type(GetChannelList) ~= "function" then return true end
	local res = { pcall(GetChannelList) }
	if not res[1] then return false end
	local n = 0
	for i = 2, table.maxn(res), 3 do if tonumber(W.Plain(res[i])) then n = n + 1 end end
	local C = W.modules["Net.Channels"] and W.Mod("Net.Channels") or nil
	local limit = C and C.limit and tonumber(C.limit()) or K.LIMIT
	return n + 1 <= limit
end

local function leave(why)
	local name = S.cur
	S.cur, S.ready, S.joinAt, S.waiting, S.misses = nil, false, nil, nil, 0
	if name and type(LeaveChannelByName) == "function" and channelId(name) then
		W.Log("channel.leave", "express-" .. tostring(why or "off"), nil, name)
		pcall(LeaveChannelByName, name)
	end
end

local function skip(name, why)
	local l = lower(name)
	if not l then return end
	S.skip[l] = now() + K.SKIP
	S.stats.skips = S.stats.skips + 1
	W.Log("channel.skip", "express-" .. tostring(why or "?"), nil, name)
	if lower(S.cur) == l then leave(why) end
end

local function nextName()
	local t = now()
	for i = 1, #K.LETTERS do
		local n = Mod.Name(i)
		if not n then return nil end
		if (S.skip[n:lower()] or -1e9) <= t then return n end
	end
	return nil
end

local function join(name)
	local fn = (type(JoinTemporaryChannel) == "function" and JoinTemporaryChannel)
		or (type(JoinChannelByName) == "function" and JoinChannelByName) or nil
	if not fn then return end
	S.cur, S.ready, S.joinAt, S.waiting, S.misses = name, false, now(), nil, 0
	S.stats.joins = S.stats.joins + 1
	if BaseMod.joinAsked then BaseMod.joinAsked(name) end
	pcall(fn, name)
	W.After(0.5, function() if S.cur == name and W.HideChannel then W.HideChannel(name) end end)
end

-- One look (every K.TICK s once logged in).
function Mod.tick()
	if not S.loginAt then return end
	local t = now()
	if W.EXPRESS_ON ~= true or not faction() then
		if S.cur then leave("off") end
		return
	end
	if inUse() then S.usedAt = t end
	if not S.usedAt or t - S.usedAt > K.AFTER then
		if S.cur then leave("not-in-use") end
		return
	end
	if S.cur then
		if not S.ready then
			if BaseMod.turnedAway and BaseMod.turnedAway(S.cur) then return skip(S.cur, "refused") end
			if channelId(S.cur) and (not BaseMod.answered or BaseMod.answered(S.cur)) then
				S.ready = true
				if W.HideChannel then W.HideChannel(S.cur) end
				Mod.announce()
			elseif t - (S.joinAt or t) >= K.JOIN_WAIT then
				return skip(S.cur, "no-join")
			end
			return
		end
		if not channelId(S.cur) then -- put out of it (a kick, a ban): skipped
			return skip(S.cur, "out")
		end
		if S.waiting and t - S.waiting >= K.ECHO_WAIT then
			S.waiting = nil
			S.misses = S.misses + 1
			if S.misses >= K.MISSES then return skip(S.cur, "silent") end
		end
		return
	end
	if t - S.loginAt < K.SETTLE or W.InCombat() or not room() then return end
	local name = nextName()
	if name then join(name) end
end

-- Whether a Wuber2 name is held and ready (Net.Beacons: a beacon or a question may go with no Wuber channel at all).
function W.ExpressReady()
	return W.EXPRESS_ON == true and Mod.index() ~= nil
end

-- Just in on a Wuber2 name: an open driver says her beacon there, anybody else asks once who drives (a Q), so those who
-- are already there know of each other at once and not only at the next beacon.
function Mod.announce()
	local B = W.modules["Net.Beacons"] and W.Mod("Net.Beacons") or nil
	local driving = B and B.beaconFor and B.beaconFor(nil) ~= nil
	if driving then
		if type(W.SendBeacon) == "function" then W.After(1, function() W.Safe("express beacon", W.SendBeacon) end) end
	elseif B and B.qArgs then
		local ok, args = pcall(B.qArgs, "")
		if ok and type(args) == "table" then Mod.copy("Q", W.Encode("Q", unpack(args)), "ask") end
	end
end

-- Whether a copy may go now (the budget and the hold); counts it when it may.
function Mod.maySend()
	local t = now()
	if t < S.holdUntil or not Mod.index() then return false end
	local keep = {}
	for _, at in ipairs(S.sends) do if t - at < 60 then keep[#keep + 1] = at end end
	S.sends = keep
	if #keep >= K.PER_MIN then return false end
	keep[#keep + 1] = t
	return true
end

-- The game throttled a copy: every copy waits K.HOLD s.
function Mod.throttled() S.holdUntil = now() + K.HOLD end

-- A copy went out (the game took it): its echo is awaited.
function Mod.sent()
	S.stats.sent = S.stats.sent + 1
	S.waiting = S.waiting or now()
end

-- Her own message came back: true when it came on the Wuber2 name (Net.Inbox: nothing more is done with it).
function Mod.echo(chanName, localID)
	if not Mod.isOurs(chanName, localID) then return false end
	S.echoAt, S.waiting, S.misses = now(), nil, 0
	S.stats.echoes = S.stats.echoes + 1
	return true
end

-- Another player's message on a Wuber2 name (Net.Inbox): the name works.
function Mod.heard(chanName, localID)
	if not Mod.isOurs(chanName, localID) then return false end
	S.heardAt = now()
	S.stats.heard = S.stats.heard + 1
	return true
end

-- The copy of a channel message (Net.Transport's W.SendChannel and CX.send): queued for the Wuber2 name when one is held.
function Mod.copy(kind, text, coalesce)
	if W.EXPRESS_ON ~= true or type(text) ~= "string" or not Mod.index() then return false end
	local T = W.modules["Net.Transport"] and W.Mod("Net.Transport") or nil
	if not (T and T.expressCopy) then return false end
	return T.expressCopy(kind, text, coalesce)
end

-- A notice from the game about one of our names: a lock is a skip.
function Mod.notice(kind, name, who)
	if not Mod.isName(name) or not K.LOCKS[W.Str(kind) or ""] then return false end
	if who ~= nil then -- (a _USER notice names a player: only one about this character is ours)
		local me = W.Key(W.UnitName("player"))
		if W.Key(W.Str(who)) ~= me then return false end
	end
	skip(name, "lock-" .. tostring(kind):lower())
	return true
end

-- Diagnostics (/w2 status, the bug report).
function W.ExpressStatus()
	local name = S.cur or "-"
	local state = not S.cur and "none" or (S.ready and "joined" or "joining")
	local skipped = 0
	for _, at in pairs(S.skip) do if at > now() then skipped = skipped + 1 end end
	return ("express=%s %s sent=%d echoes=%d heard=%d skipped=%d"):format(name, state, S.stats.sent, S.stats.echoes,
		S.stats.heard, skipped), S
end

W.On("CHANNEL_PASSWORD_REQUEST", function(name)
	if not Mod.isName(name) then return end
	skip(name, "password")
	if type(StaticPopup_Hide) == "function" then pcall(StaticPopup_Hide, K.PASSWORD_DIALOG) end
end)
W.On("CHAT_MSG_CHANNEL_NOTICE", function(kind, _, _, _, _, _, _, _, chanName)
	Mod.notice(kind, chanName)
end)
W.On("CHAT_MSG_CHANNEL_NOTICE_USER", function(kind, who, _, _, _, _, _, _, chanName)
	Mod.notice(kind, chanName, who)
end)

-- The join notices and anything said on a Wuber2 name never show in chat.
local function filter(_, _, _, _, _, chanString, _, _, _, _, chanBase)
	local ok, ours = pcall(function() return Mod.isName(chanBase) or Mod.isName(chanString) end)
	return (ok and ours) and true or false
end
Mod.filter = filter

W.OnLogin(function()
	S.loginAt = now()
	local add = (type(ChatFrame_AddMessageEventFilter) == "function" and ChatFrame_AddMessageEventFilter)
		or (type(ChatFrameUtil) == "table" and type(ChatFrameUtil.AddMessageEventFilter) == "function"
			and function(event, fn) return ChatFrameUtil.AddMessageEventFilter(event, fn) end) or nil
	if add then
		for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER",
			"CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE" }) do
			pcall(add, event, filter)
		end
	end
	W.Every(K.TICK, function() W.Safe("express channel", Mod.tick) end)
end)
