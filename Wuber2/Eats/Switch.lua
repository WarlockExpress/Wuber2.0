-- Module: Eats.Switch
-- Purpose: The two off switches of Wuber2.0 Eats. The code switch: Eats.ENABLED, the first code line below; false and Eats
--   registers nothing (no event, no net kind, no card, no secure overlay, no saved key): one changed line and a small
--   release turn Eats off. The saved switch: Wuber2DB.eatsOff (Settings "Wuber2.0 Eats: on/off", /w2 eats off | on), at
--   once with no reload; EATS "off" / "on" tells the other Eats modules (cancel orders politely, stop beacons and
--   positions, hide the advert overlay).
-- API: Eats.ENABLED, Eats.RANKS, W.Eats, Eats.SetOn, Eats.Command
-- Internals: (none)
-- Uses: Eats.Core
-- Later: UI.Commands (/w2 eats, guarded), UI.Settings.Rows (the Settings row, guarded)
-- Events: listens (none); fires EATS ("off" / "on"), SETTINGS ("eatsOff")
-- Standalone: no
-- Test: tests/eats/switch_test.lua
-- From: new in Wuber2.0 2.6.0
--
local _, W = ...
local Eats = W.Mod("Eats.Core")
-- THE CODE SWITCH: false = Wuber2.0 Eats is not built into this Wuber2.0 (nothing of it registers or runs).
-- (Wuber2.0 0.0.2) off for now: no tab, no Settings group, no advert, no word of it anywhere. W.EATS_ON = true (set
-- before the files load: the fake game does, tests/harness.lua) builds it in again.
Eats.ENABLED = W.EATS_ON == true
Eats.RANKS = true   -- THE RANK PICKER SWITCH: on in 2.6.1 (buyer's water/food picker and made-to-order Mages)
local Mod = W.Module("Eats.Switch", { "Eats.Core" })
if not Eats.ENABLED then return end
W.Eats = Eats -- the one public door: callers outside Eats look it up guarded (type(W.Eats) == "table")

-- Eats.SetOn(on): the saved switch (nil is on, the default; true in Wuber2DB.eatsOff is off). Fires EATS when Eats really
-- turns on or off (not while it is unavailable on this client) and SETTINGS when the saved value changed.
function Eats.SetOn(on)
	on = on and true or false
	local db = W.db or W.InitDB()
	if (db.eatsOff ~= true) == on then return end
	local was = Eats.IsOn()
	db.eatsOff = (not on) and true or nil
	local now = Eats.IsOn()
	if was ~= now then W.Fire("EATS", now and "on" or "off") end
	W.Fire("SETTINGS", "eatsOff")
end

-- /w2 eats [on|off]: switches; then says the state (the same words as the card when off or unavailable)
function Eats.Command(rest)
	local word = (W.Str(rest) or ""):lower():match("^(%S*)") or ""
	if word == "off" then Eats.SetOn(false) elseif word == "on" then Eats.SetOn(true) end
	local state, why = Eats.State()
	if state == "off" then
		W.Print(W.L["Wuber2.0 Eats is off (Settings)"])
	elseif state == "unavailable" then
		W.Print(why == "error" and W.L["Wuber2.0 Eats is unavailable on this client (it hit an error)"] or W.L["Wuber2.0 Eats is unavailable on this client"])
	elseif state == "on" then
		W.Print(W.L["Wuber2.0 Eats is on."])
	end
end
