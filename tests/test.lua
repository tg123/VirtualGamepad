-- Offline test: real Blizzard footer/binding/secure code, fake widgets.
local ROOT = (arg[2] or "../wow-ui-source") .. "/Interface/AddOns/"
local ADDON = arg[1]
unpack = unpack or table.unpack
strmatch, strsub, strlower, format, tinsert, wipe = string.match, string.sub, string.lower, string.format, table.insert, function(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
function tIndexOf(t, v) for i, x in ipairs(t) do if x == v then return i end end end
function Mixin(o, ...) for _, m in ipairs({...}) do for k, v in pairs(m) do o[k] = v end end return o end
function CreateFromMixins(...) return Mixin({}, ...) end
function CreateAndInitFromMixin(m, ...) local o = Mixin({}, m) o:Init(...) return o end
function GenerateClosure(f, ...) local a, n = {...}, select("#", ...) return function(...) local b = {} for i = 1, n do b[i] = a[i] end for i = 1, select("#", ...) do b[n + i] = (select(i, ...)) end return f(unpack(b, 1, n + select("#", ...))) end end
GenerateFlatClosure = GenerateClosure
function hooksecurefunc(t, k, f) if type(t) == "string" then t, k, f = _G, t, k end local o = t[k] t[k] = function(...) local r = {o(...)} f(...) return unpack(r) end end

-- widgets
local tickers = {}
local timers, bindings, frames, combat = {}, {}, {}, false
local F = {}
local function noop() end
local FM = { __index = function(t, k) return F[k] or (type(k) == "string" and k:match("^%u") and k:match("^[SGRCE]%w+") and not k:match("^SmartNav") and k ~= "GetFocusFrameGlow" and k ~= "ControlDescText" and noop) or nil end }
function CreateFrame(kind, name, parent, template)
	local f = setmetatable({ kind = kind, name = name, parent = parent, template = template, shown = true, scripts = {}, attrs = {}, w = 24, h = 24, level = 1, scale = 1 }, FM)
	if name then _G[name] = f end
	frames[#frames + 1] = f
	if template and template:match("WithText") then
		Mixin(f, { SetPromptInputIconKey = noop, SetPromptText = function(s, t) s.label = t end, SetIsHoldAction = noop, EnablePrompt = noop, DisablePrompt = noop, SetDividerType = noop, BeginHold = noop, EndHold = noop })
		f.ControlDescText = { FontString = { c = { 1, 0.8, 0 }, GetTextColor = function(s) return unpack(s.c) end, SetTextColor = function(s, ...) s.c = { ... } end } }
		f.InputIcons = template:match("Two") and { CreateFrame("Frame"), CreateFrame("Frame") } or { CreateFrame("Frame") }
	elseif template == "SecureActionButtonTemplate" then
		f.scripts.OnClick = function(self, b, d) SecureActionButton_OnClick(self, b, d) end
	elseif template and template:match("^SecureHandlerClick") then
		f.scripts.OnClick = function(self, b, d) assert(loadstring("local self, button, down = ... " .. self.attrs._onclick))(self, b, d) end
	end
	return f
end
function F:CreateTexture() return CreateFrame("Texture") end
function F:GetParent() return self.parent end
function F:SetParent(p) self.parent = p end
function F:IsShown() return self.shown end
function F:IsVisible() local f = self while f do if not f.shown then return false end f = f.parent end return true end
function F:Show() if not self.shown then self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
function F:Hide() if self.shown then self.shown = false self.held = nil if self.scripts.OnHide then self.scripts.OnHide(self) end end end
function F:SetShown(s) if s then self:Show() else self:Hide() end end
function F:SetScript(k, f) self.scripts[k] = f end
function F:GetScript(k) return self.scripts[k] end
function F:HookScript(k, f) local o = self.scripts[k] self.scripts[k] = function(...) if o then o(...) end f(...) end end
function F:SetAttribute(k, v) self.attrs[k] = v end
function F:GetAttribute(a, b, c) if b == nil and c == nil then return self.attrs[a] end for _, k in ipairs({ a .. b .. c, "*" .. b .. c, a .. b .. "*", "*" .. b .. "*", b }) do if self.attrs[k] ~= nil then return self.attrs[k] end end end
function F:GetWidth() return self.w end
function F:GetHeight() return self.h end
function F:GetFrameLevel() return self.level end
function F:GetFrameStrata() return "MEDIUM" end
function F:GetEffectiveScale() return 1 end
function F:SetHitRectInsets(l) self.hit = l end
function F:IsObjectType(t) return self.kind == t end
function F:IsForbidden() return false end
function F:HasAccessConstraints() return false end
function F:HasAnyForbiddenAspects() return false end
function F:IsMouseMotionFocus() return self.focus end
function F:GetID() return 0 end
function F:SetPoint(...) self.point = { ... } end
function F:SetAlpha(a) self.alpha = a end
F.UnregisterEvent, F.Disable = noop, noop
function F:GetName() return self.name end
function F:RegisterForClicks(...) self.clicks = {...} end
function F:GetHighlightTexture() self.hl = self.hl or { SetAlpha = function(s, a) s.a = a end } return self.hl end
function F:SetParentKey(k) if self.parent then self.parent[k] = self end end
-- Worst case: Click() ignores RegisterForClicks.
function F:SetEnabled(e) self.disabled = not e end
function F:Click(b, d) if self.disabled then return end self.scripts.OnClick(self, b or "LeftButton", d or false) end
UIParent = CreateFrame("Frame", "UIParent")
C_Timer = { After = function(_, f) timers[#timers + 1] = { f = f, t = 0 } end, NewTicker = function(_, f) tickers[#tickers + 1] = f end, NewTimer = function(t, f) local x = { f = f, t = t } x.Cancel = function() x.dead = true end timers[#timers + 1] = x return x end }
function InGlue() return false end
function InCombatLockdown() return combat end
function SetOverrideBindingClick(_, _, key, name, b) bindings[key] = "CLICK " .. name .. ":" .. (b or "LeftButton") end
function SetOverrideBinding(_, _, key, a) bindings[key] = a end
function GetBindingAction(key) return bindings[key] or "" end
InputUtil = { RegisterForInterfaceTransitions = noop, RegisterGamepadInit = noop, RegisterGamepadUninit = noop, IsGamepadUIEnabled = function() return not keyboardMode end }
EventRegistry = { cbs = {} }
function EventRegistry:RegisterCallback(e, f, o) self.cbs[e] = self.cbs[e] or {} self.cbs[e][o] = f end
function EventRegistry:UnregisterCallback(e, o) if self.cbs[e] then self.cbs[e][o] = nil end end
SmartNavigation = { RegisterCallback = noop, UnregisterCallback = noop, GetCurrentButtonContext = function() return nil end, GetCurrentButton = noop }
function SmartNavigation_IsCurrentButtonClickable() return true end
local errors = {}
UIErrorsFrame = { AddMessage = function(_, m) errors[#errors + 1] = m end }
ERR_NOT_IN_COMBAT = "combat"
ACTION_LABEL_SELECT, FRAME_ACTION_BACK = "Select", "Back"
Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function() return 0 end }) end })

local function load(p) local c = assert(loadfile(ROOT .. p)) c() end
load("Blizzard_SharedXML/Shared/GamepadConstants.lua")
local G = "Blizzard_GamepadSharedUtility/"
load(G .. "GamepadSharedUtility.lua")
load(G .. "InputPrompts/InputLegendPromptGroup.lua")
load(G .. "PromptedBindings/PromptedBinding.lua")
load(G .. "PromptedBindings/PromptedBindingFooter.lua")
for _, f in ipairs({ "InputButtonBinding", "InputActionBinding", "InputFunctionBinding", "InputBindingSet", "InputBindingManager", "BindingSetFactory" }) do load(G .. "InputBindingStack/" .. f .. ".lua") end
load(G .. "InputHandlers/InputButtonUtility.lua")

-- real SecureTemplates, with unknown globals stubbed while it loads and runs
setmetatable(_G, { __index = function(_, k) if type(k) == "string" and k:match("^[%u]_?%w") and k ~= "GamepadRadial" and k ~= "VirtualGamepad" and k ~= "VirtualGamepadDB" then local s = setmetatable({}, { __index = function() return noop end, __call = noop }) return s end end })
securecallfunction = function(f, ...) return f(...) end
forceinsecure = noop
GetCVarBool = function() return false end
IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown, IsMetaKeyDown = noop, noop, noop, noop
IsModifiedClick, UnitExists, SpellCanTargetItem, SpellCanTargetItemID = noop, noop, noop, noop
strsplit = noop
GetModifiedUnit = noop
issecretvalue = noop
scrub = function(...) return ... end
function CopyTable(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
function GetFrameMetatable() return { __index = F } end
load("Blizzard_FrameXML/SecureTemplates.lua")
C_Macro = { RunMacroText = function(text)
	assert(#text <= 255, "macro too long")
	for line in text:gmatch("[^\n]+") do
		local name, b, d = line:match("^/click (%S+) (%S+) (%S+)$")
		assert(name, "bad macro " .. line)
		local button = rawget(_G, name)
		if button then button:Click(b, d == "true") end
	end
end }

-- real SecureHelper and FrameControlsManager
F.SetAttribute = function(self, k, v) self.attrs[k] = v if self.scripts.OnAttributeChanged then self.scripts.OnAttributeChanged(self, k, v) end end
F.SetAttributeNoHandler = function(self, k, v) self.attrs[k] = v end
F.ClearAttribute = function(self, k) self.attrs[k] = nil end
F.AddForbiddenAspects = noop
F.GetScaledCenter = function() return 1, 1 end
GetScaledCenter = function() return 1, 1 end
issecure, issecurevalue = function() return true end, function() return true end
table.create = function() return {} end
C_RestrictedActions = { IsAddOnRestrictionActive = function() return combat end }
local helper = assert(loadfile(ROOT .. "Blizzard_GamepadSmartNavigation/SecureHelper.lua"))()
import = function() return helper end
EventRegistry.TriggerEvent = function(self, e, ...) for o, f in pairs(CopyTable(self.cbs[e] or {})) do f(o, ...) end end
EventRegistry.RegisterFrameEventAndCallback = EventRegistry.RegisterCallback
C_GamePad = { SetAllowHoverEventsWithFreeLook = noop }
GamepadPopupHandler = { Init = function(s) s.visiblePopups = {} GamepadMode.PopupHandler = s end }
InputUtil.RegisterForHighPrioInterfaceTransitions = noop
for _, k in ipairs({ "Hide", "ActivateBinding", "HandlePanelOpen", "SuspendCursor", "HandlePanelClose" }) do SmartNavigation[k] = noop end
GamepadRadial = nil
ArrayIndexOf = nil
load(G .. "FrameControlsManager.lua")

-- core + smart navigation
local log = {}
local function L(s) return function(d) log[#log + 1] = s .. (d == nil and "" or d and "+" or "-") end end
local function expect(what, want) local got = table.concat(log, " ") log = {} assert(got == want, what .. ": expected [" .. want .. "] got [" .. got .. "]") print("ok  " .. what) end
GamepadSharedUtility.InputBindingManager:SetCoreBindingSet(CreateAndInitFromMixin(GamepadSharedUtility.BindingStack.InputBindingSet, "Core", GamepadSharedUtility.InputBindingManager))
local nav = GamepadMode.CreateBindingGroup("SmartNav")
nav:AddFunctionBinding(GAMEPAD_FACE_BOTTOM, L("navclick"))
nav:AddFunctionBinding(GAMEPAD_FACE_RIGHT, L("navclose"))
nav:AddFunctionBinding(GAMEPAD_DPAD_TOP, L("up"), GAMEPAD_BUTTON_ANY_DOWN_OR_UP)
nav:AddFunctionBinding(GAMEPAD_DPAD_LEFT, L("stepleft"))
GamepadMode.ActivateBindingGroup(nav)
local onRelease = GamepadMode.CreateBindingGroup("OnRelease")
onRelease:AddFunctionBinding(GAMEPAD_FACE_RIGHT, L("release"), GAMEPAD_BUTTON_ANY_UP)

-- a quest-like window, created before the addon loads
local quest = CreateFrame("Frame", "QuestLike", UIParent)
local footer = GamepadSharedUtility.CreatePromptedBindingFooter(quest, "QuestFrameFooter")
local chosen = false
local only = PromptedBindingMixin.VISIBILITY_TYPE.ONLY_IF_USABLE
local choose = GamepadSharedUtility.CreatePromptedBinding(GAMEPAD_FACE_BOTTOM, function(d) chosen = true L("choose")(d) footer:Refresh() end, "Choose Reward")
choose:AddCondition(function() return not chosen end) choose:SetVisibilityType(only)
local complete = GamepadSharedUtility.CreatePromptedBinding(GAMEPAD_FACE_BOTTOM, function(d) L("complete")(d) footer:HideAndDeactivateBindings() quest:Hide() end, "Complete")
complete:AddCondition(function() return chosen end) complete:SetVisibilityType(only)
local hold = GamepadSharedUtility.CreateTapOrHoldPromptedBinding(GAMEPAD_FACE_LEFT, 1, L("tap"), L("held"), "Hold", L("down"), L("released"))
local double = GamepadSharedUtility.CreateDoublePromptedBinding(GAMEPAD_SHOULDER_LEFT, GAMEPAD_SHOULDER_RIGHT, L("left"), L("right"), "Page")
local search = GamepadSharedUtility.CreatePromptedBinding(GAMEPAD_STICK_LEFT_PRESS, L("search"))
local searchIcon = CreateFrame("Frame", nil, quest)
search:SetCustomPromptFrame(searchIcon)
footer:AddPromptedBindings({ choose, complete, hold, double, search })
footer:AddStandardBackPrompt()
footer:Finalize()

-- runs the snippet of the addon, but without the limits of the restricted environment
function SecureHandlerWrapScript(frame, script, _, body)
	local original, snippet = frame.scripts[script], assert(loadstring("local self, button, down = ... " .. body))
	frame.scripts[script] = function(self, button, down) if snippet(self, button, down) ~= false then original(self, button, down) end end
end
function SecureHandlerSetFrameRef(frame, label, ref) frame.refs = frame.refs or {} frame.refs[label] = ref end
function RegisterStateDriver(frame, _, states) frame.driver = states end
function UnregisterStateDriver(frame) frame.driver = nil end
function F:GetFrameRef(label) return self.refs[label] end
function F:GetCenter() return 500, 400 end
function F:GetTextWidth() return 50 end
function F:CreateFontString() return CreateFrame("FontString") end
function F:SetText(s) self.text = s end
function F:SetValue(v) self.value = v end
function GetCursorPosition() return 10, 10 end
function Round(v) return math.floor(v + 0.5) end
function F:SetScale(s) self.setScale = s end
function Clamp(v, low, high) return math.min(math.max(v, low), high) end
function F:GetNormalTexture() return CreateFrame("Texture") end
local mouseDown, mouseOver = false, true
function IsMouseButtonDown() return mouseDown end
function F:IsMouseOver() return mouseOver == true or mouseOver == self end
function F:GetLeft() return self.x or 100 end
function F:GetRight() return self:GetLeft() + 60 end
function F:GetBottom() return 200 end
function F:GetTop() return 223 end
function F:SetWidth(w) self.w = w end
function F:SetHeight(h) self.h = h end
function F:SetSize(w, h) self.w, self.h = w, h end
local function loadLocale(locale) function GetLocale() return locale end local result = {} assert(loadfile((ADDON:gsub("VirtualGamepad%.lua$", "Locales.lua"))))("VirtualGamepad", result) return result end
local english = loadLocale("enUS").L
for _, locale in ipairs({ "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
	local texts = loadLocale(locale).L
	for key in pairs(english) do assert(rawget(texts, key), locale .. " has no " .. key) end
	for key in pairs(texts) do assert(rawget(english, key), locale .. " has an unknown " .. key) end
end
print("ok  every text is translated")
assert(loadLocale("xxXX").L.size == english.size) print("ok  English for an unknown language")
local ns = loadLocale("enUS")
for _, file in ipairs({ "VirtualGamepad.lua", "Hints.lua" }) do
	for line in io.lines((ADDON:gsub("VirtualGamepad%.lua$", file))) do for key in (line:gsub("{ key = \"(%w+)\"", "TEXT.%1")):gmatch("TEXT%.(%w+)") do assert(english[key], "no text for " .. key) end end
end
assert(loadfile(ADDON))("VirtualGamepad", ns)
SlashCmdList = {}
-- the real size of the quest window, and the screen of a player
GossipFrame, MerchantFrame, MailFrame, InboxFrame, SendMailFrame, CharacterFrame = false, false, false, false, false, false
QuestFrame = CreateFrame("Frame", "QuestFrame", UIParent) QuestFrame.w, QuestFrame.h, QuestFrame.shown = 338, 496, false
UIPanelWindows = { QuestFrame = { area = "left", pushable = 0 } }
function GetUIPanelLayoutAttribute(name) return ({ TOP_OFFSET = -116, LEFT_OFFSET = 16 })[name] end
function F:GetScale() return 1 end
UIParent.GetTop = function() return 1200 end
VirtualGamepadDB = { autoHide = false, transparency = 0, size = 0.9, x = 700, y = 300, places = { { name = "LootFrameFooter", left = 1, bottom = 1, right = 9, top = 9 }, { name = "InboxFooter", left = 700, bottom = 700, right = 800, top = 742 } } }
assert(loadfile((ADDON:gsub("VirtualGamepad%.lua$", "Hints.lua"))))("VirtualGamepad", ns)
for _, f in ipairs({ unpack(frames) }) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "ADDON_LOADED", "VirtualGamepad") end end
local function tick() local t = timers timers = {} for _, x in ipairs(t) do if x.t == 0 then x.f() elseif not x.dead then timers[#timers + 1] = x end end for _, f in ipairs(tickers) do f() end end
local function elapse() local t = timers timers = {} for _, x in ipairs(t) do if not x.dead then x.f() end end end
local pad, b = VirtualGamepad.pad, {}
local rows = VirtualGamepad.options.rows
local sizeRow, resetRow, transparencyRow, autoRow = rows[1], rows[2], rows[3], rows[4]
local optionKeys = { bags = 6, quest = 7, gossip = 8, questLog = 9, mail = 10 }
local function setOption(key, value) if VirtualGamepadDB.hints[key] ~= value then rows[optionKeys[key]].scripts.OnClick() end assert(VirtualGamepadDB.hints[key] == value) end
for _, button in ipairs(VirtualGamepad.buttons) do b[button.key] = button end
-- the scale of the UI changes after loading
assert(VirtualGamepadDB.size == 90 and math.abs(pad.setScale - 0.9) < 0.001)
UIParent.GetEffectiveScale = function() return 0.64 end tick()
assert(math.abs(pad.setScale - 0.9 * 0.64) < 0.001 and math.abs(pad.point[4] * 0.9 - 700) < 0.01 and VirtualGamepadDB.x == 700) print("ok  the saved size and place are restored, whatever the scale is while loading")
UIParent.GetEffectiveScale = nil VirtualGamepadDB.size, VirtualGamepadDB.x, VirtualGamepadDB.y = nil, nil, nil tick()
local function click(key, d) local o = b[key] o.scripts.PreClick(o, "LeftButton", d) o.scripts.OnClick(o, "LeftButton", d) o.scripts.PostClick(o, "LeftButton", d) end
local function tap(key) click(key, true) click(key, false) end
local A, B, X, LB, RB = GAMEPAD_FACE_BOTTOM, GAMEPAD_FACE_RIGHT, GAMEPAD_FACE_LEFT, GAMEPAD_SHOULDER_LEFT, GAMEPAD_SHOULDER_RIGHT
local function startCombat() combat = true pad:Show() end -- the state driver shows it
local fcm = GamepadMode.FrameControlsManager
-- SmartNavigation, which is not loaded here, binds its keys below those of the footer
quest.FocusGamepad = function() GamepadMode.ActivateBindingGroup(nav) footer:ShowAndActivateBindings() end
quest.UnfocusGamepad = function() footer:HideAndDeactivateBindings() GamepadMode.DeactivateBindingGroup(nav) end
local function openQuest() quest:Show() chosen = false fcm:FrameShown(quest) tick() log = {} end
local function mouseUp() for _, f in ipairs(frames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "GLOBAL_MOUSE_UP") end end tick() tick() end
GamepadMode.DeactivateBindingGroup(nav) bindings[A], bindings[B] = "JUMP", "TOGGLEBACKPACK"

tick() assert(pad:IsShown() and pad.alpha == 1 and b[A].icon.alpha < 1) print("ok  shown while playing, with faded keys")
openQuest()
assert(b[A].icon.alpha == 1) print("ok  usable keys are not faded")

for _, fight in ipairs({ false, true }) do
	local name = fight and "combat: " or ""
	openQuest()
	if fight then startCombat() end
	tap(A) expect(name .. "A runs Choose Reward once", "choose+")
	tap(A) expect(name .. "A then runs Complete, and its release goes nowhere", "complete+")
	fcm:FrameHidden(quest) combat = false openQuest()
	if fight then startCombat() end
	tap(X) expect(name .. "short hold = tap", "down tap")
	click(X, true) elapse() click(X, false) expect(name .. "long hold", "down held released")
	tap(LB) expect(name .. "LB", "left+")
	tap(RB) expect(name .. "RB", "right+")
	tap(GAMEPAD_TRIGGER_RIGHT) expect(name .. "RT", "")
	click(GAMEPAD_DPAD_TOP, true) expect(name .. "D-pad press", "up+") assert(b[GAMEPAD_DPAD_TOP].w > 5000, "release can be missed")
	click(GAMEPAD_DPAD_TOP, false) expect(name .. "D-pad release", "up-") assert(b[GAMEPAD_DPAD_TOP].w < 100, "still covers the screen")
	tap(GAMEPAD_DPAD_LEFT) expect(name .. "D-pad key without release", "stepleft+")
	mouseOver = false tap(A) mouseOver = true expect(name .. "click elsewhere on an enlarged button does nothing", "")
	GamepadMode.ActivateBindingGroup(onRelease)
	click(B, true) expect(name .. "a key that only wants releases ignores the press", "")
	click(B, false) expect(name .. "a key that only wants releases runs on release", "release-")
	GamepadMode.DeactivateBindingGroup(onRelease)
	tap(B) expect(name .. "B closes exactly once", "navclose+")
	assert(not InputFunctionBindingButton_PAD2.disabled, "the real gamepad key stays blocked")
	combat = false
end

startCombat() bindings[A], bindings[B], bindings[X], bindings[GAMEPAD_FACE_TOP] = "JUMP", "TOGGLEBACKPACK", "", "" tick()
assert(pad:IsShown() and b[A].icon.alpha < 1) print("ok  combat: faded without a window")
tap(A) expect("combat: a key does not repeat the action of a closed window", "")
UIParent:Hide() tick() assert(pad:IsShown() and pad.alpha == 0) print("ok  combat: transparent while the UI is hidden")
combat = false tick() assert(not pad:IsShown()) UIParent:Show() tick() assert(pad:IsShown()) print("ok  hidden together with the UI")

-- collapsing
local toggle, body = pad.toggle, VirtualGamepad.body
local function clickToggle() toggle.scripts.OnClick(toggle, "LeftButton", false) toggle.scripts.PostClick(toggle, "LeftButton", false) end
clickToggle() assert(not body:IsShown() and pad.w == toggle.w and VirtualGamepadDB.collapsed) tick() assert(pad:IsShown() and not body:IsShown())
clickToggle() assert(body:IsShown() and pad.w > 300 and not VirtualGamepadDB.collapsed) print("ok  collapses and expands")
body.scripts.OnDragStart(body) body.scripts.OnDragStop(body) assert(math.abs(VirtualGamepadDB.x - 500 * 0.85) < 0.01 and pad.point[1] == "CENTER" and pad.point[4] == 500) print("ok  stays centered after dragging")
local wheel = toggle.scripts.OnMouseWheel
wheel(toggle, 1) tick() assert(VirtualGamepadDB.size == 90 and math.abs(pad.point[4] * 0.9 - 425) < 0.01) print("ok  the wheel changes the size, not the place")
combat = true wheel(toggle, 1) assert(VirtualGamepadDB.size == 90)
sizeRow.slider.scripts.OnValueChanged(sizeRow.slider, 50.0001, true) tick() assert(math.abs(pad.point[4] * 0.9 - 425) < 0.01) combat = false tick() assert(math.abs(pad.point[4] * 0.5 - 425) < 0.01) print("ok  the slider works, after combat if needed")
resetRow.scripts.OnClick() tick() assert(sizeRow.slider.value == 85 and math.abs(pad.point[4] * 0.85 - 425) < 0.01) print("ok  the size can be reset in the options")
combat = true VirtualGamepadDB.x = nil body.scripts.OnDragStart(body) body.scripts.OnDragStop(body) assert(not VirtualGamepadDB.x) combat = false print("ok  combat: cannot be dragged")

-- the UI is hidden while the mouse is down, so the pad must wait for the release
fcm:FrameHidden(quest) openQuest()
mouseDown = true click(B, true) log = {} bindings[A], bindings[B], bindings[X], bindings[GAMEPAD_FACE_TOP] = "", "", "", "" UIParent:Hide() tick() assert(pad:IsShown())
click(B, false) mouseDown = false tick() assert(not pad:IsShown() and b[B].w < 100) UIParent:Show() tick() print("ok  stays until the mouse is released")

-- a reward chosen with the mouse
fcm:FrameHidden(quest) openQuest()
chosen = true -- what QuestInfoItem_OnClick does
tap(A) expect("stale key does nothing (Blizzard bug reproduced)", "")
mouseUp() assert(#fcm.shownFrames == 1 and fcm.focusedFrame == quest and fcm.isUIFocused) print("ok  focus unchanged by the refresh")
tap(A) expect("A completes after choosing with the mouse", "complete+")
fcm:FrameHidden(quest) assert(not fcm.isUIFocused) mouseUp()
assert(not fcm.isUIFocused and #fcm.shownFrames == 0) print("ok  no focus stolen while playing")

-- clickable hints
local menu = VirtualGamepad.menu
local function pick(i) toggle.scripts.OnMouseUp(toggle, "RightButton") assert(menu:IsShown()) local item = menu.items[i] item.scripts.OnClick(item) assert(not menu:IsShown()) end
toggle.scripts.OnMouseUp(toggle, "LeftButton") assert(not menu:IsShown())
VirtualGamepadDB.x, VirtualGamepadDB.y, VirtualGamepadDB.size = 325, 260, 90
pick(2) tick() assert(not VirtualGamepadDB.size and math.abs(pad.point[4] * 0.85 - 325) < 0.01) print("ok  menu: reset size")
pick(1) assert(VirtualGamepad.options:IsShown()) SlashCmdList.VIRTUALGAMEPAD("") assert(not VirtualGamepad.options:IsShown()) print("ok  menu: options")
transparencyRow.slider.scripts.OnValueChanged(transparencyRow.slider, 40, true) tick() assert(pad.alpha == 0.6) VirtualGamepadDB.transparency = 0 print("ok  transparency")

-- hiding automatically
local function combatStarts() pad.scripts.OnEvent(pad, "PLAYER_REGEN_DISABLED") startCombat() end
local function ticks() for _ = 1, 6 do tick() end end
fcm:FrameHidden(quest) bindings[A], bindings[B], bindings[X], bindings[GAMEPAD_FACE_TOP] = "JUMP", "", "", "" for key in pairs(b) do if key ~= A then bindings[key] = "TOGGLEAUTORUN" end end
ticks() assert(body:IsShown())
autoRow.scripts.OnClick() ticks() assert(not body:IsShown() and pad:IsShown() and pad.w == toggle.w) print("ok  automatic: collapsed while no key can be clicked")
clickToggle() tick() assert(body:IsShown() and pad.w > 300) ticks() assert(body:IsShown()) clickToggle() tick() assert(not body:IsShown()) print("ok  automatic: still works by hand")
openQuest() assert(body:IsShown() and body.alpha == 1) print("ok  automatic: expands with a window")
fcm:FrameHidden(quest) bindings[A], bindings[B], bindings[X] = "", "", "" for key in pairs(b) do bindings[key] = "" end tick() assert(body:IsShown()) ticks() assert(not body:IsShown())
combatStarts() tick() assert(body:IsShown() and body.alpha == 0) openQuest() assert(body.alpha == 1) tap(A) expect("automatic: combat: appears and works", "choose+")
clickToggle() tick() assert(body:IsShown() and body.alpha == 0) clickToggle() tick() assert(body.alpha == 1) print("ok  automatic: combat: by hand")
click(GAMEPAD_DPAD_TOP, true) clickToggle() tick() click(GAMEPAD_DPAD_TOP, false) expect("automatic: combat: a release still arrives after collapsing", "up+ up-")
tap(X) expect("automatic: combat: a collapsed pad ignores presses", "") clickToggle() tick() tap(X) expect("automatic: combat: an expanded pad works again", "down tap")
combat = false fcm:FrameHidden(quest) VirtualGamepadDB.collapsed = nil autoRow.scripts.OnClick() ticks() assert(body:IsShown() and body.alpha == 1 and not VirtualGamepadDB.autoHide) print("ok  automatic: can be turned off")
mouseOver = false menu.scripts.OnEvent(menu) mouseOver = true assert(not menu:IsShown()) print("ok  menu: a click elsewhere closes it")
local covers = VirtualGamepad.covers
local function findCover(name) for _, c in ipairs(covers) do if c.place.name == name then return c end end end
assert(findCover("InboxFooter") and not findCover("LootFrameFooter")) print("ok  hints: only places of chosen windows are remembered")
setOption("mail", false) tick() assert(not findCover("InboxFooter") and #VirtualGamepadDB.places == #covers) print("ok  hints: a window can be turned off")
QuestFrame.gamepadFooter = { debugName = "QuestFrameFooter", xOffset = 0, yOffset = 0 }
setOption("quest", false) tick() local before = #covers
setOption("quest", true) UIParent.GetEffectiveScale = function() return 0.64 end tick() UIParent.GetEffectiveScale = nil
local place = covers[#covers].place
-- measured in the game: left 12.16, bottom 348.8, right 123.3, top 375.68
assert(#covers == before + 1 and place.left < 12.16 and place.right > 123.4 and math.abs(place.bottom - 348.8) < 0.01 and math.abs(place.top - 375.68) < 0.01)
print("ok  hints: the quest dialog is covered in advance")
-- as after a login: the saved places come first, then the scale changes, then the footer is created
local function questPlaces() local found = {} for _, p in ipairs(VirtualGamepadDB.places) do if p.name == "QuestFrameFooter" then found[#found + 1] = math.floor(p.left) .. "," .. Round(p.bottom) end end table.sort(found) assert(#VirtualGamepadDB.places == #covers) return table.concat(found, " ") end
local questFooter = QuestFrame.gamepadFooter
table.insert(VirtualGamepadDB.places, { name = "QuestFrameFooter", left = 100, bottom = 560, right = 800, top = 612 })
QuestFrame.gamepadFooter = nil setOption("quest", false) setOption("quest", true) tick() assert(questPlaces() == "10,349 100,560") print("ok  hints: a saved place stays until it can be calculated again")
QuestFrame.gamepadFooter = questFooter tick() assert(questPlaces() == "100,560 16,545", questPlaces())
UIParent.GetEffectiveScale = function() return 0.64 end tick() assert(questPlaces() == "10,349 100,560", questPlaces()) UIParent.GetEffectiveScale = nil print("ok  hints: a new UI scale moves the calculated places and keeps the learned ones")
local function savePlace(name, left, right) table.insert(VirtualGamepadDB.places, { name = name, left = left, bottom = 10, right = right, top = 50 }) end
savePlace("InboxFooter", 0, 900) savePlace("GossipFrameFooter", 10, 90) setOption("mail", true) tick() setOption("mail", false) tick()
assert(findCover("GossipFrameFooter") and not findCover("InboxFooter")) print("ok  hints: a place inside that of another window stays when that one is turned off")
-- more places than covers, while the calculated one is among the oldest, and the last place overlaps another one
QuestFrame.gamepadFooter = nil for i = 1, 30 do savePlace("GossipFrameFooter", i * 100, i * 100 + 50) end savePlace("GossipFrameFooter", 1520, 1570)
setOption("quest", false) setOption("quest", true) tick() assert(#covers == 30 and questPlaces() == "16,545", questPlaces()) print("ok  hints: a calculated place is not given up for learned ones")
local lefts = {} for _, c in ipairs(covers) do lefts[c.place.left] = true end assert(lefts[1520] and not lefts[1500] and lefts[200] and not lefts[100]) print("ok  hints: a shifted place is given up before the oldest one")
setOption("gossip", false) tick() setOption("gossip", true)
setOption("quest", false) tick() QuestFrame.gamepadFooter = nil setOption("quest", true)
local function press(cover, d) cover.scripts.PreClick(cover, "LeftButton", d) cover.scripts.OnClick(cover, "LeftButton", d) cover.scripts.PostClick(cover, "LeftButton", d) end
local function clickHint(cover, frame) mouseOver = frame press(cover, true) press(cover, false) mouseOver = true end
local back = footer.promptedBindings[6]
hold.promptFrame.x = 200
back.promptFrame.x = 300
openQuest() tick()
local cover = covers[#covers]
assert(cover:IsShown() and cover.w == 274 and cover.h == 41, "hints not covered") print("ok  hints: covered")
clickHint(cover, choose.promptFrame) expect("hints: A", "choose+")
clickHint(cover, hold.promptFrame) expect("hints: X", "down tap")
clickHint(cover, back.promptFrame) expect("hints: B", "navclose+")
clickHint(cover, nil) expect("hints: a gap does nothing", "")
GamepadMode.ActivateBindingGroup(onRelease) clickHint(cover, back.promptFrame) expect("hints: a key that only wants releases runs once", "release-") GamepadMode.DeactivateBindingGroup(onRelease)
for i = 1, 4 do assert(not _G["InputFunctionBindingButton_PAD" .. (i == 4 and 1 or i)].disabled) end
-- the click opens a window that is the first one to use Y, so the button for Y is created in the middle of the macro
local Y, opener, opened = GAMEPAD_FACE_TOP, GamepadMode.CreateBindingGroup("Opener"), GamepadMode.CreateBindingGroup("Opened")
opened:AddFunctionBinding(Y, L("opened")) opener:AddFunctionBinding(A, function(d) L("open")(d) GamepadMode.ActivateBindingGroup(opened) end)
assert(not rawget(_G, "InputFunctionBindingButton_" .. Y)) GamepadMode.ActivateBindingGroup(opener) clickHint(cover, choose.promptFrame) expect("hints: a key that is bound for the first time by the click is not clicked too", "open+")
assert(not rawget(_G, "InputFunctionBindingButton_" .. Y).disabled) tap(Y) expect("hints: the new key works after that", "opened+") GamepadMode.DeactivateBindingGroup(opened) GamepadMode.DeactivateBindingGroup(opener)

for _, f in ipairs({ choose.promptFrame, hold.promptFrame, back.promptFrame }) do f.x = f.x and f.x + 900 or 1000 end
local count = #covers tick() tick() assert(#covers == count + 1 and not cover:IsShown() and covers[#covers]:IsShown()) print("ok  hints: a second place gets its own cover")
for _, f in ipairs({ choose.promptFrame, hold.promptFrame, back.promptFrame }) do f.x = f.x - 870 end
local left = cover.place.left for _ = 1, 4 do tick() end assert(#covers == count + 2 and cover.place.left == left and covers[#covers].place.left == left + 30 and #VirtualGamepadDB.places == #covers) print("ok  hints: a slightly shifted place gets its own cover, once")
for _, f in ipairs({ choose.promptFrame, hold.promptFrame, back.promptFrame }) do f.x = f.x - 30 end
combat = true for _, c in ipairs(covers) do c:Show() end tick() chosen = false footer:Refresh() log = {}
clickHint(cover, choose.promptFrame) expect("combat: hints: A in a place that was not the last one", "choose+")
clickHint(covers[#covers], nil) expect("combat: hints: a cover without hints does nothing", "")
VirtualGamepadDB.hints.quest = false clickHint(cover, hold.promptFrame) VirtualGamepadDB.hints.quest = true expect("combat: hints: a cover does nothing for a window that is turned off", "")
combat = false fcm:FrameHidden(quest) tick() assert(not cover:IsShown()) print("ok  hints: not covered without a window")
assert(#VirtualGamepadDB.places == #covers)

-- the real amount popup, which opens somewhere else each time
local popupCover, amountFrame, bought = VirtualGamepad.popupCover, CreateFrame("Frame", "StackSplitFrame", UIParent), L("bought")
amountFrame.shown = false
load("Blizzard_FrameXML/Mainline/StackSplitFrame.lua")
for _, key in ipairs({ "StackSplitText", "StackItemCountText", "LeftButton", "RightButton", "OkayButton", "CancelButton", "SingleItemSplitBackground", "MultiItemSplitBackground" }) do amountFrame[key] = CreateFrame("Frame", nil, amountFrame) end
Mixin(amountFrame, StackSplitMixin) amountFrame.StartFocus = nil amountFrame:SetScript("OnShow", amountFrame.OnShow) amountFrame:SetScript("OnHide", amountFrame.OnHide) amountFrame:SetupGamepad()
local merchantItem = { SplitStack = function(_, amount) bought() log[#log + 1] = amount end }
local prompts = {}
local function openAmount(x)
	amountFrame:OpenStackSplitFrame(20, merchantItem, "BOTTOMLEFT", "TOPLEFT", 1)
	for i, binding in ipairs(amountFrame.footer.promptedBindings) do prompts[i] = binding.promptFrame prompts[i].x = x + i * 100 end
	tick() tick() log = {}
end
local saved = #covers
openAmount(100) assert(popupCover:IsShown() and popupCover.place.left == 293 and popupCover.place.right == 467, "the popup is not covered") print("ok  hints: the amount popup is covered")
StackSplitRightButton_OnClick() clickHint(popupCover, prompts[1]) assert(amountFrame:IsShown()) expect("hints: the amount hint does nothing", "")
clickHint(popupCover, prompts[2]) assert(not amountFrame:IsShown()) expect("hints: Okay takes the amount of the popup", "bought 2")
tick() assert(not popupCover:IsShown())
openAmount(700) assert(popupCover:IsShown() and popupCover.place.left == 893) clickHint(popupCover, prompts[3]) assert(not amountFrame:IsShown()) expect("hints: Cancel closes the popup", "")
assert(#covers == saved and #VirtualGamepadDB.places == saved and not findCover("StackSplitFooter")) print("ok  hints: the places of the popup are not remembered")
openAmount(100) assert(popupCover.driver == "[combat] hide") combat = true popupCover:Hide() tick() assert(not popupCover:IsShown()) combat = false tick() assert(popupCover:IsShown()) print("ok  hints: the popup is only covered out of combat")
VirtualGamepadDB.hints.amount = false tick() assert(not popupCover:IsShown()) VirtualGamepadDB.hints.amount = true tick() tick() assert(popupCover:IsShown()) print("ok  hints: the popup can be turned off")

-- keyboard and mouse
local function countDrivers() local n = pad.driver and 1 or 0 for _, c in ipairs(covers) do if c.driver then n = n + 1 end end return n end
assert(#covers > 0 and countDrivers() == #covers + 1)
keyboardMode = true tick() assert(countDrivers() == 0 and not pad:IsShown()) for _, c in ipairs(covers) do assert(not c:IsShown()) end assert(not popupCover:IsShown())
SlashCmdList.VIRTUALGAMEPAD("") assert(not VirtualGamepad.options:IsShown()) print("ok  nothing on the screen with keyboard and mouse, not even in combat")
keyboardMode = nil tick() assert(countDrivers() == #covers + 1 and pad:IsShown()) print("ok  back with the gamepad UI")
print("ALL PASSED")
