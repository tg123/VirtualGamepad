-- Tests in the real client, run with /vgptest. They cover what tests/test.lua cannot check with its fake
-- widgets: protected buttons, restricted snippets, taint, and the size of the texts.
-- Loaded only through the packager debug block in VirtualGamepad.toc, so the released package never has them.
--
-- The tests never click the buttons of the addon. A click from code is tainted, and the restricted
-- environment could keep that taint and stop working in combat. SecureHandlerExecute is safe.
local ADDON_NAME, ns = ...
if not ns.GetKeyState then
	return
end

local tests = {}

-- where: "any", "peace" (out of combat) or "combat"
local function Test(where, name, func)
	table.insert(tests, { where = where, name = name, func = func })
end

local function Check(condition, message)
	if not condition then
		error(message, 2)
	end
end

local SKIP = {}
local function Skip(reason)
	error({ skip = SKIP, reason = reason }, 0)
end

-- What Blizzard has blocked because of this addon since the last reload.
local blocked = {}
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("ADDON_ACTION_BLOCKED")
watcher:RegisterEvent("ADDON_ACTION_FORBIDDEN")
watcher:SetScript("OnEvent", function(_, _, addon, func)
	if addon == ADDON_NAME then
		table.insert(blocked, tostring(func))
	end
end)

Test("any", "nothing has been blocked since the last reload", function()
	Check(#blocked == 0, table.concat(blocked, ", "))
end)

Test("any", "the gamepad UI is not tainted", function()
	local bindings = GamepadSharedUtility.InputBindingManager.activeBindings
	local fields = {
		{ "SmartNavigation", SmartNavigation, { "currentButton", "activeInfo" } },
		{ "FrameControlsManager", GamepadMode.FrameControlsManager, { "isUIFocused", "focusedFrame", "shownFrames" } },
		{ "InputBindingManager", GamepadSharedUtility.InputBindingManager, { "activeBindings", "bindingSetStack" } },
		{ "activeBindings", bindings, {} },
		{ "GamepadSharedUtility", GamepadSharedUtility, { "CreateDownClickButton" } }, -- Hints.lua hooks it
	}
	for key in pairs(bindings) do
		table.insert(fields[4][3], key)
	end
	for _, info in ipairs(fields) do
		for _, key in ipairs(info[3]) do
			local _, addon = issecurevariable(info[2], key)
			Check(addon ~= ADDON_NAME, info[1] .. "." .. key .. " is tainted")
		end
	end
end)

Test("any", "no unexpected globals", function()
	local allowed = {
		VirtualGamepad = true, VirtualGamepadDB = true, VirtualGamepadPad = true,
		SLASH_VIRTUALGAMEPAD1 = true, SLASH_VIRTUALGAMEPAD2 = true, SLASH_VIRTUALGAMEPADTEST1 = true,
	}
	for name in pairs(_G) do
		if type(name) == "string" and name:upper():find("VIRTUALGAMEPAD", 1, true) then
			Check(allowed[name] or name:find("^VirtualGamepadTooltip"), name)
		end
	end
end)

Test("any", "the buttons are protected", function()
	Check(#VirtualGamepad.buttons == 16, #VirtualGamepad.buttons .. " buttons")
	local frames = { VirtualGamepad.pad, VirtualGamepad.body, VirtualGamepad.pad.toggle, VirtualGamepad.popupCover }
	for _, list in ipairs({ VirtualGamepad.buttons, VirtualGamepad.covers }) do
		for _, button in ipairs(list) do
			table.insert(frames, button)
		end
	end
	for i, frame in ipairs(frames) do
		Check(select(2, frame:IsProtected()), "frame " .. i .. " is not protected")
	end
end)

Test("any", "usable keys have a hidden button that is not protected", function()
	local count = 0
	for _, button in ipairs(VirtualGamepad.buttons) do
		if ns.GetKeyState(button.key) then
			count = count + 1
			local hidden = _G[button.hiddenName]
			Check(hidden, button.hiddenName .. " is missing")
			Check(hidden:IsEnabled(), button.hiddenName .. " is disabled")
			Check(not hidden:IsProtected(), button.hiddenName .. " is protected")
		end
	end
	if count == 0 then
		Skip("open a window with hints first")
	end
end)

Test("any", "visible hints are covered", function()
	local count = 0
	ns.ForEachHint(function(frame, key, footer)
		local covers = VirtualGamepad.covers
		if ns.FindWindow(footer.debugName).anywhere then
			if ns.InCombat() then
				return
			end
			covers = { VirtualGamepad.popupCover }
		end
		count = count + 1
		local scale = frame:GetEffectiveScale()
		local x, y = frame:GetCenter()
		x, y = x * scale, y * scale
		local covered = false
		for _, cover in ipairs(covers) do
			local place = cover.place
			covered = covered or cover:IsShown()
				and x > place.left and x < place.right and y > place.bottom and y < place.top
		end
		Check(covered, footer.debugName .. " " .. key)
	end)
	if count == 0 then
		Skip("open a window with hints first")
	end
end)

Test("any", "the windows with calculated places are on the left", function()
	for _, window in ipairs(ns.WINDOWS) do
		for _, fixed in ipairs(window.fixed or {}) do
			local info = UIPanelWindows[fixed[1]]
			Check(info and info.area == "left", fixed[1])
		end
	end
	Check(type(GetUIPanelLayoutAttribute("TOP_OFFSET")) == "number", "TOP_OFFSET")
	Check(type(GetUIPanelLayoutAttribute("LEFT_OFFSET")) == "number", "LEFT_OFFSET")
end)

Test("any", "the texts fit into the options, in every language", function()
	local label = VirtualGamepad.options:CreateFontString(nil, "ARTWORK")
	local width = VirtualGamepad.options.rows[1]:GetWidth()
	local room = { hintsHeader = width, resetSize = width, size = width - 45, transparency = width - 45, autoHide = width - 26, feedback = width }
	for _, window in ipairs(ns.WINDOWS) do
		room[window.key] = width - 26 -- the box
	end
	local tooLong = {}
	for locale, texts in pairs(ns.LOCALES) do
		for key, available in pairs(room) do
			label:SetFontObject(key == "hintsHeader" and "GameFontNormal" or "GameFontHighlight")
			label:SetText(texts[key] .. (key == "feedback" and "  farmer1992@gmail.com" or ""))
			if label:GetStringWidth() > available then
				table.insert(tooLong, ("%s %s: %d of %d"):format(locale, key, label:GetStringWidth(), available))
			end
		end
	end
	label:SetText("")
	label:Hide()
	Check(#tooLong == 0, table.concat(tooLong, ", "))
end)

Test("peace", "the gamepad is where it was saved, and on the screen", function()
	if not VirtualGamepad.pad:IsShown() then
		Skip("the gamepad is hidden")
	end
	local pad, scale = VirtualGamepad.pad, UIParent:GetEffectiveScale()
	local x, y = pad:GetCenter()
	x, y = x * pad:GetEffectiveScale() / scale, y * pad:GetEffectiveScale() / scale
	Check(x > 0 and x < UIParent:GetWidth() and y > 0 and y < UIParent:GetHeight(), ("%d, %d is not on the screen"):format(x, y))
	local savedX, savedY = VirtualGamepadDB.x, VirtualGamepadDB.y
	if savedX then
		Check(math.abs(x - savedX) < 1 and math.abs(y - savedY) < 1,
			("saved %d, %d but is at %d, %d"):format(savedX, savedY, x, y))
	end
end)

Test("peace", "the snippet of the middle button collapses and expands", function()
	local pad, body, toggle = VirtualGamepad.pad, VirtualGamepad.body, VirtualGamepad.pad.toggle
	local automatic, shown, width = toggle:GetAttribute("automatic"), body:IsShown(), pad:GetWidth()
	toggle:SetAttribute("automatic", false)
	SecureHandlerExecute(toggle, toggle:GetAttribute("_onclick"))
	local otherShown, otherWidth = body:IsShown(), pad:GetWidth()
	SecureHandlerExecute(toggle, toggle:GetAttribute("_onclick"))
	toggle:SetAttribute("automatic", automatic)
	Check(otherShown ~= shown, "the body did not change")
	Check((otherWidth > width) == otherShown, "the size did not change")
	Check(body:IsShown() == shown and math.abs(pad:GetWidth() - width) < 1, "it did not change back")
end)

Test("peace", "the snippet of the keys covers the screen while pressed", function()
	local screenWidth = UIParent:GetWidth() * UIParent:GetEffectiveScale()
	for _, button in ipairs(VirtualGamepad.buttons) do
		SecureHandlerExecute(button, "local down = true " .. ns.GROW_WHILE_PRESSED)
		local reach = button:GetWidth() / 2 * button:GetEffectiveScale()
		SecureHandlerExecute(button, "local down = false " .. ns.GROW_WHILE_PRESSED)
		Check(reach > screenWidth, button.key .. " does not reach from one edge of the screen to the other")
		Check(math.abs(button:GetWidth() - button:GetAttribute("restwidth")) < 1, button.key .. " did not shrink")
	end
end)

Test("combat", "the keys and covers are there in combat", function()
	Check(VirtualGamepad.pad:IsShown() and VirtualGamepad.pad:GetAlpha() > 0, "the gamepad is hidden")
	if VirtualGamepadDB.autoHide then
		Check(VirtualGamepad.body:IsShown(), "the keys are hidden, so they cannot appear during combat")
	end
	for i, cover in ipairs(VirtualGamepad.covers) do
		Check(cover:IsShown(), "cover " .. i .. " is hidden")
	end
	Check(not VirtualGamepad.popupCover:IsShown(), "the cover of the popup blocks clicks")
end)

function ns.RunTests()
	local where = ns.InCombat() and "combat" or "peace"
	local isGamepadMode = InputUtil.IsGamepadUIEnabled()
	local result = { where = where, passed = {}, failed = {}, skipped = {} }
	for _, test in ipairs(tests) do
		if not isGamepadMode then
			table.insert(result.skipped, test.name .. ": the game does not show its gamepad UI")
		elseif test.where ~= "any" and test.where ~= where then
			table.insert(result.skipped, test.name .. ": only in " .. test.where)
		else
			local ok, err = pcall(test.func)
			if ok then
				table.insert(result.passed, test.name)
			elseif type(err) == "table" and err.skip == SKIP then
				table.insert(result.skipped, test.name .. ": " .. err.reason)
			else
				table.insert(result.failed, test.name .. ": " .. tostring(err))
			end
		end
	end
	for _, text in ipairs(result.skipped) do
		print("VirtualGamepad: skipped " .. text)
	end
	for _, text in ipairs(result.failed) do
		print("VirtualGamepad: |cffff4040FAILED|r " .. text)
	end
	print(("VirtualGamepad: tests in %s: %d passed, %d failed, %d skipped"):format(where, #result.passed, #result.failed, #result.skipped))
	return result
end

SLASH_VIRTUALGAMEPADTEST1 = "/vgptest"
SlashCmdList.VIRTUALGAMEPADTEST = function() return ns.RunTests() end

-- Lets an agent run the tests, if the Debugolem addon is enabled.
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
	local debugolem = Debugolem and Debugolem:New(ADDON_NAME)
	if debugolem then
		debugolem:Command("test", { desc = "Run the tests in the game", args = {}, run = ns.RunTests })
	end
end)
