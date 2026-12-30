-- Optional: makes the A, B, X and Y hints below some windows clickable too. The options say for which
-- windows. The virtual gamepad does not need this file.
--
-- Transparent protected buttons cover the hints. In combat they cannot be moved, so every place where
-- a chosen window can have hints stays covered, and blocks clicks. The places of some windows can be
-- calculated. The others are remembered once they have been open out of combat.
--
-- The amount popup opens next to the item, so its place is a different one each time. It has a cover of
-- its own, which follows it out of combat and is gone in combat.
--
-- A cover does not know which hints will be below it, so its macro clicks the hidden buttons of all
-- four keys. Before that, PreClick disables all of them, except for the one of the hint under the
-- mouse.
--
-- This only reads from the hints and windows, and changes nothing about them.
local ADDON_NAME, ns = ...
if not ns.GetKeyState then
	return
end

local KEYS = { GAMEPAD_FACE_BOTTOM, GAMEPAD_FACE_RIGHT, GAMEPAD_FACE_LEFT, GAMEPAD_FACE_TOP } -- more do not fit into a macro
local MAX_COVERS = 30
local PADDING_X, PADDING_Y = 7, 9 -- half the gap between hints
local LEGEND_PADDING, HINT_HEIGHT = 10, 24 -- see InputLegendPromptGroup.lua

-- footers: the names of the bars with the hints. fixed: where to find the bars whose place can be
-- calculated, as window, owner of the bar, and its key there. anywhere: the window has no usual place.
-- The loot window is missing: it opens at the mouse, so it is never where it was before.
local WINDOWS = {
	{ key = "bags", footers = { "ContainerFrameCombinedBagsFooter" } },
	{ key = "quest", footers = { "QuestFrameFooter" },
		fixed = { { "QuestFrame", "QuestFrame", "gamepadFooter" } } },
	{ key = "gossip", footers = { "GossipFrameFooter" },
		fixed = { { "GossipFrame", "GossipFrame", "gamepadFooter" } } },
	{ key = "questLog", footers = { "QuestLogFooter", "QuestDetailsFooter", "WorldMapFooter" } },
	{ key = "mail", footers = { "InboxFooter", "SendMailFooter", "OpenMailFooter" },
		fixed = { { "MailFrame", "InboxFrame", "gamepadFooter" }, { "MailFrame", "SendMailFrame", "gamepadFooter" } } },
	{ key = "merchant", footers = { "MerchantFrameFooter" },
		fixed = { { "MerchantFrame", "MerchantFrame", "footer" } } },
	{ key = "amount", footers = { "StackSplitFooter" }, anywhere = true },
	{ key = "character", footers = { "CharacterLeftFooter", "CharacterRightFooter", "CharacterViewerFooter" },
		fixed = { { "CharacterFrame", "CharacterFrame", "leftFooter" } } },
	{ key = "spells", footers = { "SpellsFrameFooter", "ClassTalentsFrameFooter" } },
	{ key = "professions", footers = { "ProfessionsBookPageFooter", "ProfessionsCraftingPageFooter" } },
	{ key = "trainer", footers = { "TrainerUIFooter" } },
	{ key = "menu", footers = { "GameMenuFooter" } },
}

local TEXT = ns.L

local footers = {} -- the bars that contain the hints
local covers = {} -- the most recently used one is the last
local spareCovers = {}
local popupCover -- for the windows that can be anywhere. Not in the lists above, and never saved
local lastPlaces = {}
local calculated = {} -- the footers whose place has been covered in advance
local layout -- the scale and size of the UI for which they were calculated
local optionsChanged = false
local hasStateDrivers
local glow

-- See GROW_WHILE_PRESSED in VirtualGamepad.lua. The size of the pad does not matter here.
local GROW_WHILE_PRESSED = [[
	self:SetWidth(down and 30000 or self:GetAttribute("coverwidth"))
	self:SetHeight(down and 30000 or self:GetAttribute("coverheight"))
]]

local function FindWindow(footerName)
	for _, window in ipairs(WINDOWS) do
		if tContains(window.footers, footerName) then
			return window
		end
	end
end

local function IsChosen(footerName)
	local window = FindWindow(footerName)
	return window and VirtualGamepadDB.hints[window.key]
end

-- Calls func(frame, key, footer) for each visible hint of the chosen windows, until it returns something.
local function ForEachHint(func)
	for footer in pairs(footers) do
		if footer.isShown and IsChosen(footer.debugName) then
			for _, binding in ipairs(footer.promptedBindings) do
				local frame, key = binding.promptFrame, binding.keys[1]
				if frame and #binding.keys == 1 and tContains(KEYS, key) and frame:IsVisible() and frame:GetLeft() then
					local result = func(frame, key, footer)
					if result then
						return result, key
					end
				end
			end
		end
	end
end

ns.WINDOWS, ns.FindWindow, ns.ForEachHint = WINDOWS, FindWindow, ForEachHint -- for the tests

local function FindHintUnderMouse()
	return ForEachHint(function(frame)
		return frame:IsMouseOver(PADDING_Y, -PADDING_Y, -PADDING_X, PADDING_X) and frame
	end)
end

local allowedNow -- the key that the current click may use, false for none, nil between clicks

local function EnableHiddenButtons(onlyKey)
	allowedNow = onlyKey
	for _, key in ipairs(KEYS) do
		local hidden = _G["InputFunctionBindingButton_" .. key]
		if hidden then
			hidden:SetEnabled(onlyKey == nil or key == onlyKey)
		end
	end
end

-- A hidden button is created when its key is first bound. If the click itself causes that, by opening
-- a window, the rest of the macro would click the new button.
hooksecurefunc(GamepadSharedUtility, "CreateDownClickButton", function()
	if allowedNow ~= nil then
		EnableHiddenButtons(allowedNow)
	end
end)

local function PreClick(self, _, down)
	local allowedKey = false
	if down then
		local _, key = FindHintUnderMouse()
		local usable, onDown = false, false
		if key then
			usable, onDown = ns.GetKeyState(key)
		end
		self.pressedKey = usable and key
		allowedKey = onDown and self.pressedKey
	elseif self.pressedKey then
		local usable, _, onUp = ns.GetKeyState(self.pressedKey)
		allowedKey = usable and onUp and self.pressedKey
		self.pressedKey = nil
	end
	EnableHiddenButtons(allowedKey)
end

local function PostClick()
	EnableHiddenButtons()
end

local function GetMacro(down)
	local lines = {}
	for i, key in ipairs(KEYS) do
		lines[i] = "/click InputFunctionBindingButton_" .. key .. " LeftButton " .. down
	end
	return table.concat(lines, "\n")
end

local function CreateCover()
	-- No parent: clicking a child of a window moves the gamepad focus to that window.
	local cover = CreateFrame("Button", nil, nil, "SecureActionButtonTemplate")
	cover:SetFrameStrata("FULLSCREEN_DIALOG")
	cover:SetPropagateMouseClicks(false) -- the template lets clicks through to the world
	cover:SetPassThroughButtons("RightButton") -- so that it does not block turning the camera

	cover:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
	cover:SetAttribute("useOnKeyDown", true)
	cover:SetAttribute("pressAndHoldAction", true)
	cover:SetAttribute("downbutton", "down") -- gives the press attributes of its own
	cover:SetAttribute("type-down", "macro")
	cover:SetAttribute("macrotext-down", GetMacro("true"))
	cover:SetAttribute("typerelease", "macro")
	cover:SetAttribute("macrotext", GetMacro("false"))
	cover:SetScript("PreClick", PreClick)
	cover:SetScript("PostClick", PostClick)
	SecureHandlerWrapScript(cover, "OnClick", cover, GROW_WHILE_PRESSED)

	-- Otherwise pressing this closes an open menu before the click arrives.
	function cover:HandlesGlobalMouseEvent()
		return true
	end

	return cover
end

local function Contains(a, b)
	return a.left <= b.left + 1 and a.bottom <= b.bottom + 1 and a.right >= b.right - 1 and a.top >= b.top - 1
end

local function Overlaps(a, b)
	return a.left < b.right and b.left < a.right and a.bottom < b.top and b.bottom < a.top
end

-- Returns the index of the cover to use for a place, and whether the cover has to change.
-- Windows do not share covers, because turning one off removes its covers. A calculated place always
-- replaces the previous one of its footer. A learned one only replaces those that it includes.
local function FindCover(place)
	for i = #covers, 1, -1 do
		local old = covers[i].place
		if not place.fixed and old.name == place.name and Contains(old, place) then
			return i, false
		end
	end
	for i = #covers, 1, -1 do
		local old = covers[i].place
		if old.name == place.name and old.fixed == place.fixed then
			if math.abs(old.left - place.left) < 1 and math.abs(old.bottom - place.bottom) < 1 then
				-- The same window with other hints. Keep the space for the longer ones.
				place.right, place.top = math.max(old.right, place.right), math.max(old.top, place.top)
			end
			if place.fixed or Contains(place, old) then
				return i, true
			end
		end
	end
	if #covers < MAX_COVERS then
		return nil, true
	end
	-- Give up a learned place: one that this window has almost left, or else the oldest.
	local oldest
	for i = #covers, 1, -1 do
		local old = covers[i].place
		if not old.fixed then
			oldest = i
			if old.name == place.name and Overlaps(old, place) then
				break
			end
		end
	end
	return oldest, true
end

local function ResizeCover(cover)
	cover:SetSize(cover:GetAttribute("coverwidth"), cover:GetAttribute("coverheight"))
end

local function MoveCover(cover, place)
	cover.place = place
	local scale = UIParent:GetEffectiveScale()
	cover:SetScale(scale)
	cover:SetAttribute("coverwidth", (place.right - place.left) / scale)
	cover:SetAttribute("coverheight", (place.top - place.bottom) / scale)
	ResizeCover(cover)
	cover:ClearAllPoints()
	cover:SetPoint("CENTER", nil, "BOTTOMLEFT", (place.left + place.right) / 2 / scale, (place.bottom + place.top) / 2 / scale)
end

local function CoverPlace(place)
	local index, changed = FindCover(place)
	local cover = index and table.remove(covers, index)
	if not cover then
		cover = table.remove(spareCovers) or CreateCover()
		RegisterStateDriver(cover, "visibility", "[combat] show") -- out of combat, Update decides
	end
	table.insert(covers, cover)
	if not changed then
		return cover
	end

	MoveCover(cover, place)

	VirtualGamepadDB.places = {}
	for i, other in ipairs(covers) do
		VirtualGamepadDB.places[i] = other.place
	end
	return cover
end

-- Returns where a window will have its hints if it is the only one on the left side of the screen.
-- See UpdateUIPanelPositions and ClampUIPanelY in UIParentPanelManager.lua. Calling those could taint.
local function CalculatePlace(window, footer)
	local info = UIPanelWindows[window:GetName()]
	if not info or info.area ~= "left" or footer.customAnchor then
		return nil
	end
	local scale, screenTop = window:GetScale(), UIParent:GetTop()
	local y = GetUIPanelLayoutAttribute("TOP_OFFSET") + (info.yoffset or 0)
	y = math.max(y, (info.bottomClampOverride or 140) + (info.height or window:GetHeight()) * scale - screenTop)
	y = math.min(y, info.minYOffset or -10)

	local left = GetUIPanelLayoutAttribute("LEFT_OFFSET") + (info.xoffset or 0) + footer.xOffset * scale
	local top = screenTop + y + (footer.yOffset - window:GetHeight() - LEGEND_PADDING) * scale
	local pixels = UIParent:GetEffectiveScale()
	return {
		name = footer.debugName,
		fixed = true,
		left = left * pixels,
		right = (left + window:GetWidth() * scale) * pixels, -- the hints depend on what the window shows
		top = (top + PADDING_Y * scale) * pixels,
		bottom = (top - (HINT_HEIGHT + PADDING_Y) * scale) * pixels,
	}
end

local function CoverFixedPlaces()
	-- The scale also changes shortly after loading. Until a footer exists, its saved place stays.
	local newLayout = table.concat({ UIParent:GetEffectiveScale(), UIParent:GetWidth(), UIParent:GetHeight() }, " ")
	if layout ~= newLayout then
		layout = newLayout
		wipe(calculated)
	end
	for _, info in ipairs(WINDOWS) do
		for _, fixed in ipairs(VirtualGamepadDB.hints[info.key] and info.fixed or {}) do
			local window, owner = _G[fixed[1]], _G[fixed[2]]
			local footer = owner and owner[fixed[3]] -- missing until the gamepad is used
			if window and footer and not calculated[footer] and window:GetHeight() > 0 then
				calculated[footer] = true
				local place = CalculatePlace(window, footer)
				if place then
					CoverPlace(place)
				end
			end
		end
	end
end

-- Starts over with the remembered places of the windows that are chosen now.
local function ResetCovers()
	for _, cover in ipairs(covers) do
		UnregisterStateDriver(cover, "visibility")
		cover:Hide()
		table.insert(spareCovers, cover)
	end
	wipe(covers)
	wipe(calculated)
	local places = VirtualGamepadDB.places or {}
	VirtualGamepadDB.places = {}
	for _, place in ipairs(places) do
		if IsChosen(place.name) then
			CoverPlace(place)
		end
	end
end

-- Returns the area of the visible hints of each footer in pixels.
local function FindPlaces()
	local places = {}
	ForEachHint(function(frame, _, footer)
		local place = places[footer]
		if not place then
			place = { name = footer.debugName, left = math.huge, bottom = math.huge, right = 0, top = 0 }
			places[footer] = place
		end
		local scale = frame:GetEffectiveScale()
		place.left = math.min(place.left, (frame:GetLeft() - PADDING_X) * scale)
		place.bottom = math.min(place.bottom, (frame:GetBottom() - PADDING_Y) * scale)
		place.right = math.max(place.right, (frame:GetRight() + PADDING_X) * scale)
		place.top = math.max(place.top, (frame:GetTop() + PADDING_Y) * scale)
	end)
	return places
end

-- With keyboard and mouse, the covers must not appear in combat and block clicks.
local function UpdateStateDrivers()
	local isGamepadMode = InputUtil.IsGamepadUIEnabled()
	if hasStateDrivers ~= isGamepadMode then
		hasStateDrivers = isGamepadMode
		for _, cover in ipairs(covers) do
			if isGamepadMode then
				RegisterStateDriver(cover, "visibility", "[combat] show")
			else
				UnregisterStateDriver(cover, "visibility")
				cover:Hide()
			end
		end
		if not isGamepadMode then
			popupCover:Hide()
		end
	end
	return isGamepadMode
end

local function Update()
	-- Hiding a pressed cover would take its release away.
	if ns.InCombat() or IsMouseButtonDown("LeftButton") or not UpdateStateDrivers() then
		return
	end
	if optionsChanged then
		optionsChanged = false
		ResetCovers()
	end
	CoverFixedPlaces()
	local used, places, popupPlace = {}, FindPlaces(), nil
	for footer, place in pairs(places) do
		-- Wait until the window is not moving anymore, or dragging it would leave a trail of covers.
		local last = lastPlaces[footer]
		if last and Contains(last, place) and Contains(place, last) then
			if FindWindow(place.name).anywhere then
				popupPlace = place
			else
				used[CoverPlace(CopyTable(place))] = true
			end
		end
	end
	lastPlaces = places
	if popupPlace then
		MoveCover(popupCover, popupPlace)
	end
	popupCover:SetShown(popupPlace ~= nil)
	for _, cover in ipairs(covers) do
		ResizeCover(cover)
		cover:SetShown(used[cover] or false)
	end
end

local function IsMouseOnCover()
	for _, cover in ipairs(covers) do
		if cover:IsMouseMotionFocus() then
			return true
		end
	end
	return popupCover:IsMouseMotionFocus()
end

local function UpdateGlow()
	if IsMouseOnCover() then
		local frame, key = FindHintUnderMouse()
		if frame and ns.GetKeyState(key) then
			glow:SetScale(frame:GetEffectiveScale())
			glow:ClearAllPoints()
			glow:SetPoint("TOPLEFT", frame, -PADDING_X, PADDING_Y - 3)
			glow:SetPoint("BOTTOMRIGHT", frame, PADDING_X, 3 - PADDING_Y)
			glow:SetAlpha(IsMouseButtonDown("LeftButton") and 0.6 or 0.3)
			return
		end
	end
	glow:SetAlpha(0)
end

local function CreateOptions()
	ns.AddHeader(TEXT.hintsHeader)
	for _, window in ipairs(WINDOWS) do
		local tooltip = TEXT.hintsTooltip
		if window.anywhere then
			tooltip = TEXT.hintsPeace
		elseif not window.fixed then
			tooltip = tooltip .. "\n\n" .. TEXT.hintsLearned
		end
		ns.AddCheckbox(TEXT[window.key], tooltip,
			function() return VirtualGamepadDB.hints[window.key] end,
			function(value)
				VirtualGamepadDB.hints[window.key] = value
				optionsChanged = true
			end)
	end
end
-- Each footer registers for this event when it is shown.
hooksecurefunc(EventRegistry, "RegisterCallback", function(_, event, _, owner)
	if event == "Gamepad.RefreshFrameFocus" and type(owner) == "table" and owner.promptedBindings then
		footers[owner] = true
	end
end)

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
	if name ~= ADDON_NAME then
		return
	end
	self:UnregisterEvent("ADDON_LOADED")

	popupCover = CreateCover()
	popupCover:Hide()
	RegisterStateDriver(popupCover, "visibility", "[combat] hide") -- out of combat, Update decides

	glow = CreateFrame("Frame")
	glow:SetFrameStrata("FULLSCREEN_DIALOG")
	glow:SetAlpha(0)
	local texture = glow:CreateTexture(nil, "ARTWORK")
	texture:SetAllPoints()
	texture:SetColorTexture(1, 0.82, 0)
	texture:SetBlendMode("ADD")
	glow:SetScript("OnUpdate", UpdateGlow)

	VirtualGamepadDB.hints = VirtualGamepadDB.hints or {}
	for _, window in ipairs(WINDOWS) do
		if VirtualGamepadDB.hints[window.key] == nil then
			VirtualGamepadDB.hints[window.key] = true
		end
	end
	ResetCovers()
	VirtualGamepad.covers, VirtualGamepad.popupCover = covers, popupCover
	C_Timer.NewTicker(0.1, Update)
	CreateOptions()
end)
