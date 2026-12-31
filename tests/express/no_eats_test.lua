-- Wuber2.0 0.0.2 ships without Wuber2.0 Eats (Eats/Switch.lua: Eats.ENABLED needs W.EATS_ON): nothing of it is built,
-- shown, sent or said. The fake game builds Eats in for its own tests; w.eats = false plays the release.
-- Loaded by tests/run.lua with its helper table T.
local T = ...
local test, eq, ok, H = T.test, T.eq, T.ok, T.H
local ANITA, TESTCHAR = T.ANITA, T.TESTCHAR

-- every text any FontString of this client holds now, shown or not
local function allTexts(c)
	local out = {}
	for _, obj in ipairs(c.widgets) do
		local s = T.S[obj]
		if s and s.otype == "FontString" and type(s.text) == "string" and s.text ~= "" then out[#out + 1] = s.text end
	end
	return out
end

test("no eats: the release builds no Wuber2.0 Eats, and no word of it is drawn, sent or said", function()
	local w = T.newWorld({ seed = 11, frameStep = 0.1 })
	w.eats = false
	local m = T.rider(w, TESTCHAR, { class = "MAGE" })
	local d = T.driver(w, ANITA)
	w:advance(3)
	eq(m.W.Eats, nil, "W.Eats is not there")
	eq(m.W.EATS_ON, nil, "the release's switch")
	T.goOnline(d)
	m.W.UI.Toggle(true)
	w:advance(3)
	m.W.UI.OpenSettings()
	w:advance(2)
	for _, page in ipairs({ "riding", "ridingAdv" }) do
		if m.W.UI.SettingsPage then pcall(m.W.UI.SettingsPage, page) w:advance(1) end
	end
	w:advance(30)
	for _, text in ipairs(allTexts(m)) do
		ok(not text:find("Eats", 1, true), "no Eats on screen: " .. text)
	end
	for _, e in ipairs(w.addonLog) do
		ok(not (e.text or ""):find("^E~"), "no Eats message on the network: " .. tostring(e.text))
		ok(not (e.text or ""):find("Eats", 1, true), "no Eats word in a message")
	end
	for _, p in ipairs(w.chatPosts or {}) do ok(not tostring(p.text):find("Eats", 1, true), "no Eats in chat: " .. tostring(p.text)) end
	T.clean(w)
end)

test("no eats: the fake game still builds it in for the Eats tests", function()
	local w = T.newWorld({ seed = 12, frameStep = 0.1 })
	local m = T.rider(w, TESTCHAR, { class = "MAGE" })
	w:advance(3)
	ok(type(m.W.Eats) == "table", "W.Eats is there")
	T.clean(w)
end)
