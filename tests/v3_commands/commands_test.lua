-- Version 3: every /w2 command answers as in 2.9: the words it prints, what it switches, the page it opens. Loaded by tests/run.lua.
local T = ...
local test, eq, ok, H = T.test, T.eq, T.ok, T.H

local function start(make, who)
	local w = T.newWorld()
	local c = make(w, who)
	T.settle(w)
	local W = c.W
	local said, real = {}, W.Print
	W.Print = function(text, ...) said[#said + 1] = tostring(text) return real(text, ...) end
	-- what one command prints (joined by " / "), the colour codes taken out
	local function run(line)
		for i = #said, 1, -1 do said[i] = nil end
		c:slash(line)
		return (table.concat(said, " / "):gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", ""))
	end
	return w, c, W, W.UI, run
end

local function answers(run, list)
	for _, e in ipairs(list) do
		local got = run(e[1])
		if e.part then ok(got:find(e[2], 1, true), e[1] .. ": " .. got) else eq(got, e[2], e[1]) end
	end
end

test("v3 commands: the switches say what they are now, and change nothing else", function()
	local w, _, W, _, run = start(T.rider)
	answers(run, {
		{ "/w2 map", "Drivers on the world map: off." }, { "/w2 map", "Drivers on the world map: on." },
		{ "/w2 minimap", "Minimap button: off." }, { "/w2 minimap", "Minimap button: on." },
		{ "/w2 updates", "Update notes: on." }, { "/w2 updates off", "Update notes: off." }, { "/w2 updates on", "Update notes: on." },
		{ "/w2 fx off", "Effects: off." }, { "/w2 fx light", "Effects: light." }, { "/w2 fx", "Effects: light." },
		{ "/w2 fx on", "Effects: full." }, { "/w2 fx full", "Effects: full." }, { "/w2 fx much", "Use /w2 fx off, light or on." },
		{ "/w2 advanced", "Advanced mode: off." }, { "/w2 advanced", "Advanced mode: on." },
		{ "/w2 theme cb on", "Colourblind colours: on." }, { "/w2 theme cb off", "Colourblind colours: off." },
		{ "/w2 theme particles low", "Particles: low." }, { "/w2 theme particles", "Particles: low (use off, low, medium, or high)." },
		{ "/w2 theme list", "Theme: ", part = true }, { "/w2 theme list", "Skins: ", part = true },
		{ "/w2 theme nothing", "Use /w2 theme <id|list|test|setup|cb on|off|particles off|low|medium|high>." },
		{ "/w2 xmas on", "Christmas hat preview: on." }, { "/w2 xmas off", "Christmas hat preview: off." },
	})
	eq(W.db.fx, "full") eq(W.db.mapPins, true)
	W.UI.Toggle(true)
	w:advance(3)
	eq(run("/w2 tips"), "", "a tip shows: nothing to say") -- (3.0.0: a tip comes only when it is asked for: there is nothing to turn off)
	eq(H.visible(W.Mod("UI.Tips").Card()), true, "it is there")
	T.clean(w)
end)

test("v3 commands: price, ping, status, mem, test and why", function()
	local w, _, W, _, run = start(T.rider)
	W.Char().price = 10000
	w:advance(60) -- (the login's own question to the drivers is over)
	answers(run, {
		{ "/w2 price", "Your price is " .. W.Money(10000) .. ". Change it with /w2 price 2g." },
		{ "/w2 price abc", "That isn't a price. Try /w2 price 1g or /w2 price 1g 50s." },
		{ "/w2 price 1c", "The lowest fare on Wuber2.0 is " .. W.Money(W.MIN_PRICE) .. ". A driver's time is worth it." },
		{ "/w2 price 99999g", "The highest fare on Wuber2.0 is " .. W.Money(99999999) .. "." },
		{ "/w2 price 1g 60s", "Your price is now " .. W.Money(16000) .. "." },
		{ "/w2 ping", "Drivers have been asked to check in." },
		{ "/w2 ping", " s before asking again.", part = true },
		{ "/w2 status", "version " .. W.VERSION .. ".", part = true }, { "/w2 status", "Driving: offline.", part = true },
		{ "/w2 status", "Messages: ", part = true },
		{ "/w2 mem", "emory", part = true },
		{ "/w2 test", "checks", part = true },
	})
	eq(W.Char().price, 16000)
	local why = run("/w2 why")
	ok(why == "Nothing is hidden right now." or why:find("^Hidden right now, and why: / "), "why: " .. why)
	T.clean(w)
end)

test("v3 commands: the sheets, the pages, a place, and words that are none", function()
	local w, _, W, UI, run = start(T.rider)
	local shown, real = {}, UI.Show
	UI.Show = function(screen, what, ...) shown[#shown + 1] = screen .. " " .. tostring(what) return real(screen, what, ...) end
	eq(run("/w2"), "") ok(UI.IsShown(), "/w2 opens it")
	eq(run("/wuber2"), "") w:advance(2) ok(not UI.IsShown(), "/wuber2 closes it")
	for _, line in ipairs({ "/w2 help", "/w2 settings", "/w2 options" }) do
		shown = {}
		run(line)
		eq(shown[1], "settings nil", line)
	end
	shown = {}
	run("/w2 ratchet") eq(shown[1], "place Ratchet")
	shown = {}
	run("/ride take me to booty bay") eq(shown[1], "place Booty Bay")
	shown = {}
	run("/w2 tanaris") eq(shown[1], "book nil", "a zone: Where to?")
	shown = {}
	run("/w2 blah blah") eq(shown[1], "book nil", "no place: Where to? with the words in it")
	eq(W.ride, nil, "nothing was asked for")
	run("/w2 bug") ok(UI.Bug.Shown(), "bug")
	run("/w2 improve") ok(UI.Bug.ImproveShown(), "improve")
	eq(run("/w2 improve clear"), "Cleared the unsure-requests list.")
	run("/w2 netreport") ok(UI.Bug.NetReportShown(), "netreport")
	run("/w2 theme setup") ok(UI.QuickSetup.IsShown(), "theme setup")
	eq(#w.errors, 0, tostring(w.errors[1])) eq(W.lastError, nil)
	T.clean(w)
end)

test("v3 commands: driving: on, off and the words that go to the driver's own commands", function()
	local w, _, W, UI, run = start(T.driver, T.ANITA)
	run("/w2 drive on") w:advance(1)
	ok(W.DriverBeacon(), "on: riders can see her")
	run("/w2 drive off") w:advance(1)
	ok(not W.DriverBeacon(), "off")
	local got, real = nil, W.Drive.Command
	W.Drive.Command = function(rest) got = rest return real(rest) end
	run("/w2 drive list") eq(got, "list")
	run("/w2 drive") w:advance(1)
	ok(UI.IsShown() and UI.state.tab == "Drive", "alone it opens Drive")
	T.clean(w)
end)

test("v3 commands: a part that did not load is told, never an error", function()
	local w, _, W, UI, run = start(T.rider)
	local bug, setup, picker = UI.Bug, UI.QuickSetup, UI.ThemePicker
	UI.Bug, UI.QuickSetup, UI.ThemePicker = nil, nil, nil
	answers(run, {
		{ "/w2 bug", "The bug report isn't loaded. Restart the game to finish updating Wuber2.0." },
		{ "/w2 improve", "The bug report isn't loaded. Restart the game to finish updating Wuber2.0." },
		{ "/w2 netreport", "The bug report isn't loaded. Restart the game to finish updating Wuber2.0." },
		{ "/w2 theme setup", "Quick setup isn't loaded. Restart the game to finish updating Wuber2.0." },
		{ "/w2 theme test", "Theme preview isn't loaded. Restart the game to finish updating Wuber2.0." },
	})
	UI.Bug, UI.QuickSetup, UI.ThemePicker = bug, setup, picker
	eq(#w.errors, 0, tostring(w.errors[1])) eq(W.lastError, nil)
	T.clean(w)
end)
