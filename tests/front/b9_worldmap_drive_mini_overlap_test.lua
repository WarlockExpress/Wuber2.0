-- Issue #227: WorldMapFrame overlaps Wuber2DriveMini when opening the world map
-- Proof: crew driver at 1920x1080 with Wuber2.0 scale 2.2 opens the world map via W.Map.Open()
-- while Wuber2.0 is closed; WorldMapFrame and Wuber2DriveMini must not overlap.
local T = ...
local test, eq, ok, H = T.test, T.eq, T.ok, T.H

local E = assert(loadfile(T.dir .. "/layout/engine.lua"))(H)

test("#227: WorldMapFrame and Wuber2DriveMini do not overlap when opening the world map", function()
	local tagOff = E.tag({ Wuber2 = H.ADDONS.Wuber2 })
	local pw, ph, ui = 1920, 1080, 1.0
	local unitH = 768 / ui
	local unitW = pw / ph * unitH
	local w = T.newWorld({})
	local lead = T.driver(w, T.BOB, { spot = "Orgrimmar" })
	local d = w:addClient("Anita Lift", {
		spot = "Orgrimmar",
		class = "MAGE",
		addons = { "Wuber2" },
		screenW = unitW,
		screenH = unitH,
		physW = pw,
		physH = ph,
	})
	T.settle(w)
	local W = d.W
	W.db.coach = true
	W.db.scale = 2.2
	W.db.scaleV = 2
	W.db.drive = W.db.drive or {}
	W.db.drive.button = W.db.drive.button or {}
	W.db.drive.button.scale = 2.2
	W.db.drive.button.sizeSet = true
	W.Char().wizard = true
	if W.UI and W.UI.ApplyScale then W.UI.ApplyScale() end
	if W.Drive and W.Drive.SetScale then W.Drive.SetScale(2.2) end

	-- Join lead's crew so d is a crew driver with Wuber2DriveMini shown
	T.goOnline(lead)
	local okO, whyO = lead.W.Drive.OfferCrew("Anita Lift")
	w:advance(2)
	W.Drive.AnswerOffer(lead.W.myKey, true)
	w:group({ lead.player.name, d.player.name })
	w:advance(2)
	W.UI.Toggle(false)
	w:advance(2)

	local mini = d.env.Wuber2DriveMini
	ok(mini and mini:IsShown(), "control: Wuber2DriveMini is shown before opening map")

	W.Map.Open(1414)
	w:advance(0.3)

	local wm = d.env.WorldMapFrame
	ok(wm and wm:IsShown(), "control: WorldMapFrame is shown")
	ok(not mini:IsShown(), "Wuber2DriveMini hides while WorldMapFrame is open")
	ok(d.env.Wuber2DriveButton and d.env.Wuber2DriveButton:IsShown(), "secure Wuber2DriveButton stays shown")

	local hits = E.check(d)
	tagOff()
	local overlaps = {}
	for _, h in ipairs(hits) do
		if h.kind == "windows" and tostring(h.key):find("Wuber2DriveMini", 1, true) and tostring(h.key):find("WorldMapFrame", 1, true) then
			overlaps[#overlaps + 1] = tostring(h.key) .. ": " .. tostring(h.detail)
		end
	end
	eq(#overlaps, 0, "no WorldMapFrame/Wuber2DriveMini overlap: " .. table.concat(overlaps, "; "))

	wm:Hide()
	w:advance(0.5)
	ok(mini:IsShown(), "Wuber2DriveMini returns when WorldMapFrame closes")
	T.clean(w)
end)
