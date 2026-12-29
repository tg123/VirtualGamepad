-- A virtual gamepad for the mouse. It is on screen all the time, and the button in its middle
-- collapses it.
--
-- In gamepad mode, each key is bound to a hidden button. Clicking that button runs exactly what the
-- key would run. The click goes through a protected button and a /click macro: this works in combat,
-- and it keeps the gamepad UI untainted, as SmartNavigation requires.
--
-- Protected buttons cannot be moved, shown, hidden or changed in combat, so the macros never change.
-- That can be wrong, because a hidden button keeps its last action after a window closes. So PreClick
-- disables the hidden button if the key would not click it right now. This is allowed in combat, as
-- the hidden button is not protected.

local ADDON_NAME, ns = ...

if not (GamepadSharedUtility and GamepadSharedUtility.InputBindingManager) then
	return
end

local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
local PAD_WIDTH, PAD_HEIGHT = 404, 300
local TOGGLE_SIZE = 40 -- also the size of the collapsed pad
local DEFAULT_X, DEFAULT_Y = -200, -120 -- from the right edge of the screen
local DEFAULT_SIZE, MIN_SIZE, MAX_SIZE, SIZE_STEP = 85, 40, 150, 5 -- in percent
local DEFAULT_TRANSPARENCY, MAX_TRANSPARENCY = 25, 80 -- in percent
local ROW_WIDTH = 260 -- in the options
local ICON_NORMAL, ICON_HOVER, ICON_PRESSED = 1, 2, 3 -- InputIconTextureState, which is local to Blizzard's file

-- The positions match the drawing, see tools\draw.js. An arrow is for the D-pad, turned by this angle.
-- Pushing the sticks is missing: that is not a key.
local LAYOUT = {
	{ key = GAMEPAD_TRIGGER_LEFT, x = -110, y = 106, width = 60, height = 26, icon = 24 },
	{ key = GAMEPAD_TRIGGER_RIGHT, x = 110, y = 106, width = 60, height = 26, icon = 24 },
	{ key = GAMEPAD_SHOULDER_LEFT, x = -110, y = 80, width = 88, height = 22, icon = 22 },
	{ key = GAMEPAD_SHOULDER_RIGHT, x = 110, y = 80, width = 88, height = 22, icon = 22 },

	{ key = GAMEPAD_DPAD_TOP, x = -60, y = -17, width = 27, height = 27, arrow = 0 },
	{ key = GAMEPAD_DPAD_LEFT, x = -87, y = -44, width = 27, height = 27, arrow = 90 },
	{ key = GAMEPAD_DPAD_BOTTOM, x = -60, y = -71, width = 27, height = 27, arrow = 180 },
	{ key = GAMEPAD_DPAD_RIGHT, x = -33, y = -44, width = 27, height = 27, arrow = 270 },

	{ key = GAMEPAD_MENU_LEFT, x = -36, y = 32, width = 30, height = 20, icon = 18 },
	{ key = GAMEPAD_MENU_RIGHT, x = 36, y = 32, width = 30, height = 20, icon = 18 },
	{ key = GAMEPAD_STICK_LEFT_PRESS, x = -118, y = 10, width = 44, height = 44, icon = 30 },
	{ key = GAMEPAD_STICK_RIGHT_PRESS, x = 60, y = -46, width = 44, height = 44, icon = 30 },

	{ key = GAMEPAD_FACE_TOP, x = 118, y = 39, width = 32, height = 32, icon = 28 },
	{ key = GAMEPAD_FACE_LEFT, x = 89, y = 10, width = 32, height = 32, icon = 28 },
	{ key = GAMEPAD_FACE_RIGHT, x = 147, y = 10, width = 32, height = 32, icon = 28 },
	{ key = GAMEPAD_FACE_BOTTOM, x = 118, y = -19, width = 32, height = 32, icon = 28 },
}

local TEXT = {
	tooltip = "Click: collapse or expand\nRight-click: menu\nDrag: move (not in combat)\nMouse wheel: change the size (not in combat)",
	size = "Size",
	resetSize = "Reset size",
	transparency = "Transparency",
	autoHide = "Hide automatically",
	autoHideTooltip = "Collapse the gamepad while none of its keys can be clicked, and expand it when a window opens. In combat, the invisible keys still block clicks.",
	options = "Options",
	gamepadOnly = "This only works while the game shows its gamepad UI.",
}
if GetLocale() == "zhCN" then
	TEXT = {
		tooltip = "点击：收起或展开\n右键：菜单\n拖动：移动（战斗中不行）\n滚轮：调整大小（战斗中不行）",
		size = "大小",
		resetSize = "恢复默认大小",
		transparency = "透明度",
		autoHide = "自动隐藏",
		autoHideTooltip = "没有按键可以点时收起手柄，打开窗口时展开。战斗中，看不见的按键仍然会挡住点击。",
		options = "选项",
		gamepadOnly = "只有游戏处于手柄界面时才能使用。",
	}
elseif GetLocale() == "zhTW" then
	TEXT = {
		tooltip = "點擊：收起或展開\n右鍵：選單\n拖動：移動（戰鬥中不行）\n滾輪：調整大小（戰鬥中不行）",
		size = "大小",
		resetSize = "恢復預設大小",
		transparency = "透明度",
		autoHide = "自動隱藏",
		autoHideTooltip = "沒有按鍵可以點時收起手把，打開視窗時展開。戰鬥中，看不見的按鍵仍然會擋住點擊。",
		options = "選項",
		gamepadOnly = "只有遊戲處於手把介面時才能使用。",
	}
end
-- A button gets no release if the mouse has left it, and the D-pad would move on forever. So it
-- covers the screen while it is pressed. Only a secure snippet can do this in combat.
local GROW_WHILE_PRESSED = [[
	self:SetWidth(down and 20000 or self:GetAttribute("restwidth"))
	self:SetHeight(down and 20000 or self:GetAttribute("restheight"))
]]

-- The pad shrinks around its middle, so that the collapsed pad fits everywhere on the screen.
-- When it hides automatically, Update does this instead.
local TOGGLE_COLLAPSED = ([[
	if self:GetAttribute("automatic") then
		return
	end
	local pad, body = self:GetFrameRef("pad"), self:GetFrameRef("body")
	if body:IsShown() then
		body:Hide()
		pad:SetWidth(%d)
		pad:SetHeight(%d)
	else
		body:Show()
		pad:SetWidth(%d)
		pad:SetHeight(%d)
	end
]]):format(TOGGLE_SIZE, TOGGLE_SIZE, PAD_WIDTH, PAD_HEIGHT)

local pad, body, menu, options, tooltip
local buttons = {}
local hasStateDriver
local placementChanged = false
local placedAtScale
local isAutomatic -- whether the pad hides automatically, which can only change out of combat
local isExpanded = true -- what the player should see then; in combat, the body can only be transparent
local wasClickable
local idleUpdates = 0

-- The player can be in combat while InCombatLockdown() is still false, so check everything that
-- means combat.
local function InCombat()
	return InCombatLockdown() or UnitAffectingCombat("player")
		or C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat)
end

-- Returns whether the key clicks its hidden button right now, and if it wants presses and releases.
local function GetKeyState(key)
	if GetBindingAction(key, true):match("^CLICK (.-):") ~= "InputFunctionBindingButton_" .. key then
		return false, false, false
	end
	local binding = GamepadSharedUtility.InputBindingManager.activeBindings[key]
	local types = binding and binding.registerTypes
	if not types then
		return true, true, false
	end
	return true, tContains(types, "AnyDown"), tContains(types, "AnyUp")
end

ns.InCombat, ns.GetKeyState = InCombat, GetKeyState

local function PreClick(self, _, down)
	local usable, onDown, onUp = GetKeyState(self.key)
	local allowed
	if down then
		-- The mouse is elsewhere if the button is still large because it has missed a release.
		allowed = usable and onDown and self.area:IsMouseOver()
		self.pressed = allowed
	else
		allowed = usable and onUp and self.pressed
		self.pressed = nil
	end

	local hidden = _G[self.hiddenName]
	if hidden then
		hidden:SetEnabled(allowed and true or false)
	end
end

local function PostClick(self)
	local hidden = _G[self.hiddenName]
	if hidden then
		hidden:SetEnabled(true)
	end
end

-- Otherwise pressing one of our frames closes an open menu before the click arrives.
local function HandlesGlobalMouseEvent()
	return true
end

local function ApplyRestSize(button)
	button:SetSize(button:GetAttribute("restwidth"), button:GetAttribute("restheight"))
end

-- An arrow that can be used like the icons of Blizzard, which show a whole D-pad.
local function CreateArrow(angle)
	local arrow = CreateFrame("Frame", nil, body)
	arrow:SetSize(18, 18)
	local texture = arrow:CreateTexture(nil, "ARTWORK")
	texture:SetAllPoints()
	texture:SetTexture(MEDIA .. "Arrow")
	texture:SetRotation(math.rad(angle))

	function arrow:SetTextureState(state)
		if state == ICON_NORMAL then
			texture:SetVertexColor(0.8, 0.82, 0.88)
		elseif state == ICON_HOVER then
			texture:SetVertexColor(1, 0.82, 0)
		else
			texture:SetVertexColor(1, 1, 1)
		end
	end
	function arrow:SetEnabled() end -- Update fades it
	arrow:SetTextureState(ICON_NORMAL)
	return arrow
end

local function CreateButton(info)
	local button = CreateFrame("Button", nil, body, "SecureActionButtonTemplate")
	button.key = info.key
	button.hiddenName = "InputFunctionBindingButton_" .. info.key
	button:SetAttribute("restwidth", info.width)
	button:SetAttribute("restheight", info.height)
	ApplyRestSize(button)
	button:SetPoint("CENTER", info.x, info.y)
	button:SetPropagateMouseClicks(false) -- the template lets clicks through to the world
	button:SetPassThroughButtons("RightButton") -- to the body, which opens the menu
	button.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent

	button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
	button:SetAttribute("useOnKeyDown", true)
	button:SetAttribute("pressAndHoldAction", true)
	button:SetAttribute("downbutton", "down") -- gives the press attributes of its own
	button:SetAttribute("type-down", "macro")
	button:SetAttribute("macrotext-down", "/click " .. button.hiddenName .. " LeftButton true")
	button:SetAttribute("typerelease", "macro")
	button:SetAttribute("macrotext", "/click " .. button.hiddenName .. " LeftButton false")
	button:SetScript("PreClick", PreClick)
	button:SetScript("PostClick", PostClick)
	SecureHandlerWrapScript(button, "OnClick", button, GROW_WHILE_PRESSED)

	-- Where the button is while it does not cover the screen.
	button.area = CreateFrame("Frame", nil, body)
	button.area:SetSize(info.width, info.height)
	button.area:SetPoint("CENTER", info.x, info.y)

	if info.arrow then
		button.icon = CreateArrow(info.arrow)
	else
		button.icon = CreateFrame("Frame", nil, body, "InputIconTextureFrameTemplate")
		button.icon:SetSize(info.icon, info.icon)
		button.icon:SetInputKey(info.key)
	end
	button.icon:SetPoint("CENTER", info.x, info.y)
	button:SetScript("OnEnter", function(self) self.icon:SetTextureState(ICON_HOVER) end)
	button:SetScript("OnLeave", function(self) self.icon:SetTextureState(ICON_NORMAL) end)
	button:SetScript("OnMouseDown", function(self) self.icon:SetTextureState(ICON_PRESSED) end)
	button:SetScript("OnMouseUp", function(self)
		self.icon:SetTextureState(self.area:IsMouseOver() and ICON_HOVER or ICON_NORMAL)
	end)
	return button
end

local function GetSize()
	return VirtualGamepadDB.size or DEFAULT_SIZE
end

-- The saved position does not depend on the size.
local function ApplyPlacement()
	local size, x, y = GetSize() / 100, VirtualGamepadDB.x, VirtualGamepadDB.y
	placedAtScale = UIParent:GetEffectiveScale()
	pad:SetScale(placedAtScale * size)
	pad:ClearAllPoints()
	if x then
		pad:SetPoint("CENTER", nil, "BOTTOMLEFT", x / size, y / size)
	else
		pad:SetPoint("CENTER", nil, "RIGHT", DEFAULT_X / size, DEFAULT_Y / size)
	end
end

local function StopMoving()
	if pad.moving then
		pad.moving = nil
		pad:StopMovingOrSizing()
		pad:SetUserPlaced(false) -- the game would restore the place too, but with another anchor
		local x, y = pad:GetCenter()
		local size = GetSize() / 100
		VirtualGamepadDB.x, VirtualGamepadDB.y = x * size, y * size
		ApplyPlacement()
	end
end

local function SetSize(size)
	VirtualGamepadDB.size = size
	placementChanged = true -- Update applies it, after combat if needed
end

local function OnMouseWheel(_, direction)
	if not InCombat() and not pad.moving then
		SetSize(Clamp(GetSize() + direction * SIZE_STEP, MIN_SIZE, MAX_SIZE))
		options:Refresh()
	end
end

local function ResetSize()
	SetSize(nil)
	options:Refresh()
end
-- The menu and the options are not those of Blizzard. In gamepad mode, those activate gamepad
-- bindings, and that taints the action bars if an addon has filled them.
local function CreateWindow(strata)
	local window = CreateFrame("Frame", nil, nil, "BackdropTemplate")
	window:SetFrameStrata(strata)
	window:SetFrameLevel(200) -- above the pad
	window:SetClampedToScreen(true)
	window:EnableMouse(true)
	window:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	window:SetBackdropColor(0.11, 0.106, 0.133, 0.95)
	window:SetBackdropBorderColor(0.48, 0.38, 0.19)
	window:SetScript("OnShow", function() window:SetScale(UIParent:GetEffectiveScale()) end)
	window.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
	window:Hide()
	return window
end

-- Not the shared GameTooltip, to keep that untainted.
local function SetTooltip(frame, text)
	frame:SetScript("OnEnter", function()
		tooltip:SetScale(UIParent:GetEffectiveScale())
		tooltip:SetOwner(frame, "ANCHOR_TOP")
		tooltip:SetText(text, nil, nil, nil, nil, true)
		tooltip:Show()
	end)
	frame:SetScript("OnLeave", function() tooltip:Hide() end)
end

local function CreateTextButton(parent, text, func)
	local button = CreateFrame("Button", nil, parent)
	button:SetHeight(22)
	button:SetNormalFontObject("GameFontHighlight")
	button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8", "ADD")
	button:GetHighlightTexture():SetAlpha(0.15)
	button:SetText(text)
	button:SetScript("OnClick", func)
	button.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
	return button
end

local function CreateMenu()
	menu = CreateWindow("TOOLTIP")
	menu.items = {}
	menu:RegisterEvent("GLOBAL_MOUSE_DOWN")
	menu:SetScript("OnEvent", function()
		if not menu:IsMouseOver() then
			menu:Hide()
		end
	end)
end

local function AddMenuItem(text, func)
	local item = CreateTextButton(menu, text, function()
		menu:Hide()
		func()
	end)
	table.insert(menu.items, item)
	item:SetPoint("TOPLEFT", 4, 18 - 22 * #menu.items)
	item:SetPoint("RIGHT", -4, 0)
	menu:SetHeight(22 * #menu.items + 8)
	menu:SetWidth(math.max(menu:GetWidth(), item:GetTextWidth() + 32))
end

local function OpenMenu(self, button)
	if button == "RightButton" and self:IsMouseOver() then
		menu:Show()
		local x, y = GetCursorPosition()
		menu:ClearAllPoints()
		menu:SetPoint("TOPLEFT", nil, "BOTTOMLEFT", x / menu:GetScale(), y / menu:GetScale())
	end
end

-- Adds a frame as the next row of the options. It can have a Refresh method.
local function AddRow(row, height)
	row:SetPoint("TOPLEFT", 16, -options.nextRow)
	row:SetSize(ROW_WIDTH, height)
	options.nextRow = options.nextRow + height + 4
	options:SetHeight(options.nextRow + 12)
	table.insert(options.rows, row)
end

function ns.AddHeader(text)
	local row = CreateFrame("Frame", nil, options)
	AddRow(row, 28)
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	label:SetPoint("BOTTOMLEFT", 0, 4)
	label:SetText(text)
end

function ns.AddCheckbox(text, tooltipText, get, set)
	local row = CreateFrame("CheckButton", nil, options)
	AddRow(row, 22)
	local box = row:CreateTexture(nil, "BACKGROUND")
	box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
	local mark = row:CreateTexture(nil, "ARTWORK")
	mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
	for _, texture in ipairs({ box, mark }) do
		texture:SetSize(24, 24)
		texture:SetPoint("LEFT", -2, 0)
	end
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("LEFT", 26, 0)
	label:SetText(text)
	SetTooltip(row, tooltipText)

	function row:Refresh()
		mark:SetShown(get())
	end
	row:SetScript("OnClick", function()
		set(not get())
		row:Refresh()
	end)
	return row
end

local function AddSlider(text, minimum, maximum, step, get, set)
	local row = CreateFrame("Frame", nil, options)
	AddRow(row, 40)
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("TOPLEFT")
	label:SetText(text)
	local value = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	value:SetPoint("TOPRIGHT")
	local slider = CreateFrame("Slider", nil, row)
	slider:SetPoint("BOTTOMLEFT")
	slider:SetPoint("BOTTOMRIGHT")
	slider:SetHeight(20)
	local line = slider:CreateTexture(nil, "BACKGROUND")
	line:SetColorTexture(0.27, 0.26, 0.31)
	line:SetPoint("LEFT")
	line:SetPoint("RIGHT")
	line:SetHeight(4)

	slider:SetOrientation("HORIZONTAL")
	local thumb = slider:CreateTexture(nil, "ARTWORK")
	thumb:SetColorTexture(0.84, 0.67, 0.29)
	thumb:SetSize(10, 18)
	slider:SetThumbTexture(thumb)
	slider:SetMinMaxValues(minimum, maximum)
	slider:SetValueStep(step)
	slider:SetObeyStepOnDrag(true)

	function row:Refresh()
		slider:SetValue(get())
		value:SetText(get() .. "%")
	end
	slider:SetScript("OnValueChanged", function(_, newValue, isUserInput)
		if isUserInput then
			set(Round(newValue))
			value:SetText(get() .. "%")
		end
	end)
	row.slider = slider
	return row
end

local function CreateOptions()
	options = CreateWindow("FULLSCREEN_DIALOG")
	options.rows = {}
	options.nextRow = 40
	options:SetWidth(ROW_WIDTH + 32)
	options:SetPoint("CENTER")
	options:SetMovable(true)
	options:RegisterForDrag("LeftButton")
	options:SetScript("OnDragStart", options.StartMoving)
	options:SetScript("OnDragStop", options.StopMovingOrSizing)
	function options:Refresh()
		for _, row in ipairs(options.rows) do
			if row.Refresh then
				row:Refresh()
			end
		end
	end
	options:HookScript("OnShow", options.Refresh)

	local title = options:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -14)
	title:SetText("VirtualGamepad")
	local close = CreateTextButton(options, "X", function() options:Hide() end)
	close:SetSize(24, 24)
	close:SetPoint("TOPRIGHT", -6, -6)

	AddSlider(TEXT.size, MIN_SIZE, MAX_SIZE, SIZE_STEP, GetSize, SetSize)
	AddRow(CreateTextButton(options, TEXT.resetSize, ResetSize), 22)
	AddSlider(TEXT.transparency, 0, MAX_TRANSPARENCY, 5,
		function() return VirtualGamepadDB.transparency end,
		function(value) VirtualGamepadDB.transparency = value end)
	ns.AddCheckbox(TEXT.autoHide, TEXT.autoHideTooltip,
		function() return VirtualGamepadDB.autoHide end,
		function(value) VirtualGamepadDB.autoHide = value end)

	local function Toggle()
		if InputUtil.IsGamepadUIEnabled() then
			options:SetShown(not options:IsShown())
		else
			print("VirtualGamepad: " .. TEXT.gamepadOnly)
		end
	end
	SLASH_VIRTUALGAMEPAD1, SLASH_VIRTUALGAMEPAD2 = "/vgp", "/virtualgamepad"
	SlashCmdList.VIRTUALGAMEPAD = Toggle
	AddMenuItem(TEXT.options, Toggle)
	AddMenuItem(TEXT.resetSize, ResetSize)
end
-- Dragging moves the pad, and a right-click opens the menu.
local function MakeHandle(frame)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function()
		if not InCombat() then
			pad.moving = true
			pad:StartMoving()
		end
	end)
	frame:SetScript("OnDragStop", StopMoving)
	frame:SetScript("OnMouseUp", OpenMenu)
	frame.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
end

local function CreateBody()
	body = CreateFrame("Frame", nil, pad, "SecureHandlerBaseTemplate")
	body:SetSize(PAD_WIDTH, PAD_HEIGHT)
	body:SetPoint("CENTER")
	body:EnableMouse(true)
	body:SetHitRectInsets(20, 20, 65, 55) -- without the space around the triggers and grips
	MakeHandle(body)

	local drawing = body:CreateTexture(nil, "BACKGROUND")
	drawing:SetTexture(MEDIA .. "Gamepad", nil, nil, "TRILINEAR") -- stays smooth when it is small
	drawing:SetSize(1024 / 1.8, 512 / 1.8)
	drawing:SetPoint("CENTER", 0, -18)

	for i, info in ipairs(LAYOUT) do
		buttons[i] = CreateButton(info)
	end
end

local function CreateToggle()
	local toggle = CreateFrame("Button", nil, pad, "SecureHandlerClickTemplate")
	toggle:SetSize(TOGGLE_SIZE, TOGGLE_SIZE)
	toggle:SetPoint("CENTER")
	toggle:SetFrameLevel(body:GetFrameLevel() + 5)
	toggle:SetNormalTexture(MEDIA .. "Icon")
	toggle:GetNormalTexture():SetTexture(MEDIA .. "Icon", nil, nil, "TRILINEAR")
	toggle:SetHighlightTexture(MEDIA .. "Icon", "ADD")
	toggle:GetHighlightTexture():SetAlpha(0.4)
	MakeHandle(toggle)
	toggle:EnableMouseWheel(true)
	toggle:SetScript("OnMouseWheel", OnMouseWheel)

	SecureHandlerSetFrameRef(toggle, "pad", pad)
	SecureHandlerSetFrameRef(toggle, "body", body)
	toggle:SetAttribute("_onclick", TOGGLE_COLLAPSED)
	toggle:SetScript("PostClick", function()
		if isAutomatic then
			isExpanded = not isExpanded
		else
			VirtualGamepadDB.collapsed = not body:IsShown()
		end
	end)

	SetTooltip(toggle, TEXT.tooltip)
	return toggle
end

local function SetCollapsed(collapsed)
	body:SetShown(not collapsed)
	pad:SetSize(collapsed and TOGGLE_SIZE or PAD_WIDTH, collapsed and TOGGLE_SIZE or PAD_HEIGHT)
end

local function SetAutomatic(automatic)
	isAutomatic = automatic
	pad.toggle:SetAttribute("automatic", automatic)
	wasClickable = nil
	isExpanded = true
	SetCollapsed(not automatic and VirtualGamepadDB.collapsed)
end

-- Expands or collapses only when the keys change, so that the player can still do it by hand.
local function UpdateExpanded(isClickable)
	idleUpdates = isClickable and 0 or idleUpdates + 1
	if isClickable or idleUpdates >= 5 then -- there is a short gap between two windows
		if isClickable ~= wasClickable then
			wasClickable = isClickable
			isExpanded = isClickable
		end
	end
end

local function Update()
	local isClickable = false
	for _, button in ipairs(buttons) do
		local usable = GetKeyState(button.key)
		isClickable = isClickable or usable
		button.icon:SetEnabled(usable)
		button.icon:SetAlpha(usable and 1 or 0.35)
	end
	UpdateExpanded(isClickable)
	body:SetAlpha((isExpanded or not isAutomatic) and 1 or 0)

	local isGamepadMode = InputUtil.IsGamepadUIEnabled()
	local shown = isGamepadMode and UIParent:IsShown() or false
	pad:SetAlpha(shown and 1 - VirtualGamepadDB.transparency / 100 or 0)
	if not shown then
		menu:Hide()
		options:Hide()
	end

	-- The scale of the UI can still change after the addon has loaded.
	placementChanged = placementChanged or UIParent:GetEffectiveScale() ~= placedAtScale
	if placementChanged and not InCombat() and not pad.moving then
		placementChanged = false
		ApplyPlacement()
	end
	-- Hiding a pressed button would take its release away.
	if not InCombat() and not IsMouseButtonDown("LeftButton") then
		if hasStateDriver ~= isGamepadMode then
			-- If the UI is hidden when combat starts, it can come back during combat.
			hasStateDriver = isGamepadMode
			if isGamepadMode then
				RegisterStateDriver(pad, "visibility", "[combat] show")
			else
				UnregisterStateDriver(pad, "visibility")
			end
		end
		pad:SetShown(shown)
		for _, button in ipairs(buttons) do
			ApplyRestSize(button)
		end

		if isAutomatic ~= VirtualGamepadDB.autoHide then
			SetAutomatic(VirtualGamepadDB.autoHide)
		end
		if isAutomatic then
			SetCollapsed(not isExpanded)
		end
		body:EnableMouse(true)
	end
end

-- The body cannot be shown in combat, so it has to be there from the start. But if it is invisible,
-- at least the space between its keys does not block clicks.
local function OnCombatStart()
	StopMoving()
	if isAutomatic then
		SetCollapsed(false)
		body:EnableMouse(isExpanded)
	end
end
local function CreatePad()
	-- No parent: clicking a child of a window moves the gamepad focus to that window.
	pad = CreateFrame("Frame", "VirtualGamepadPad", nil, "SecureHandlerBaseTemplate")
	pad:SetFrameStrata("FULLSCREEN_DIALOG")
	pad:SetFrameLevel(100) -- above the covers in Hints.lua
	pad:SetMovable(true)
	pad:SetClampedToScreen(true)
	ApplyPlacement()
	pad:SetScript("OnHide", StopMoving)
	pad:RegisterEvent("PLAYER_REGEN_DISABLED") -- moving is not allowed anymore after this
	pad:SetScript("OnEvent", OnCombatStart)

	tooltip = CreateFrame("GameTooltip", "VirtualGamepadTooltip", nil, "GameTooltipTemplate")
	tooltip:SetFrameStrata("TOOLTIP")
	tooltip:SetFrameLevel(300)
	CreateMenu()
	CreateOptions()
	CreateBody()
	pad.toggle = CreateToggle()
	SetAutomatic(VirtualGamepadDB.autoHide)

	C_Timer.NewTicker(0.1, Update)
end

-- Clicking something in a window with the mouse, such as a quest reward, does not refresh the keys.
-- A would keep the action "Choose Reward", which does nothing once a reward is chosen.
-- The refresh must run untainted. FrameShown and FrameHidden are wrapped by Blizzard to be safe for
-- addons and end with a refresh, so announce a dummy window and take it back.
local dummyWindow = CreateFrame("Frame", nil, UIParent)
dummyWindow:SetSize(1, 1)
dummyWindow:SetPoint("CENTER")

local function RefreshKeys()
	local manager = GamepadMode.FrameControlsManager
	-- Without the focus check, this would move the focus from the game to the windows.
	if InCombat() or not InputUtil.IsGamepadUIEnabled() or not manager.isUIFocused then
		return
	end
	manager:FrameShown(dummyWindow, false, false)
	manager:FrameHidden(dummyWindow)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("GLOBAL_MOUSE_UP")
events:SetScript("OnEvent", function(self, event, name)
	if event == "GLOBAL_MOUSE_UP" then
		C_Timer.After(0, RefreshKeys) -- after the click itself has been handled
	elseif name == ADDON_NAME then
		self:UnregisterEvent("ADDON_LOADED")
		VirtualGamepadDB = VirtualGamepadDB or {}
		if VirtualGamepadDB.size and VirtualGamepadDB.size < 2 then
			VirtualGamepadDB.size = Round(VirtualGamepadDB.size * 100) -- it was not in percent before
		end
		VirtualGamepadDB.transparency = VirtualGamepadDB.transparency or DEFAULT_TRANSPARENCY
		if VirtualGamepadDB.autoHide == nil then
			VirtualGamepadDB.autoHide = true
		end
		CreatePad()
		VirtualGamepad = { pad = pad, body = body, buttons = buttons, menu = menu, options = options }
	end
end)
