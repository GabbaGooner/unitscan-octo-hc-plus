-- A small simulated 1.12 client, enough to run the addon outside the game.
local wow = { now = 1000, clock = 1700000000, units = {}, chat = {}, sounds = {}, switches = 0, zone = 'Azshara' }

math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

-- Lua 5.0 names that newer versions dropped, and the globals the client adds.
table.getn = function(t) return #t end
math.mod = math.fmod
unpack = table.unpack
format, strfind, strlower, strupper = string.format, string.find, string.lower, string.upper
tinsert, tremove, sort = table.insert, table.remove, table.sort
date = os.date
string.gfind = string.gmatch
getglobal = function(name) return _G[name] end
LIGHTYELLOW_FONT_COLOR_CODE = ''
UNKNOWNOBJECT, UKNOWNBEING = 'Unknown', 'Unknown Being'
UISpecialFrames, SlashCmdList = {}, {}
function GetTime() return wow.now end
function GetCursorPosition() return wow.cursor_x or 0, wow.cursor_y or 0 end
function time() return wow.clock end

-- Frames. Only methods that exist in 1.12 are allowed, so typos fail the tests.
local METHODS = {}
local visible
for name in string.gmatch([[
	SetScript RegisterEvent SetWidth SetHeight SetPoint ClearAllPoints SetAllPoints SetFrameStrata SetAlpha
	SetMovable SetClampedToScreen StartMoving StopMovingOrSizing EnableMouse RegisterForDrag RegisterForClicks
	SetBackdrop SetBackdropColor SetBackdropBorderColor SetID SetMinMaxValues SetValueStep SetText
	SetTextColor SetJustifyH SetFont SetTexture SetTexCoord SetVertexColor SetBlendMode SetGradientAlpha
	Disable Enable SetUnit SetCamera ClearModel SetScrollChild UpdateScrollChildRect SetVerticalScroll
	SetNormalTexture SetPushedTexture SetHighlightTexture SetDisabledTexture SetCheckedTexture SetThumbTexture
	SetFontString SetFrameLevel SetOwner AddLine]], '%S+') do
	METHODS[name] = function() end
end
local frames = {}
function METHODS:SetScript(name, handler) self.scripts[name] = handler end
function METHODS:RegisterEvent(name) self.events[name] = true end
function METHODS:Show() self.shown = true; self.show_count = (self.show_count or 0) + 1 end
function METHODS:Hide() self.shown = false end
function METHODS:IsShown() return self.shown end
function METHODS:IsVisible() return visible(self) end
function METHODS:GetParent() return self.parent end
function METHODS:SetParent(parent) self.parent = parent end
function METHODS:GetID() return self.id end
function METHODS:SetID(id) self.id = id end
function METHODS:SetVertexColor(...) self.color = { ... } end
function METHODS:SetTexture(texture) self.texture = texture end
function METHODS:SetText(text) self.text_value = text end
function METHODS:SetTextColor(...) assert(select('#', ...) >= 3); self.color = { ... } end
function METHODS:SetUnit(unit) self.unit_value = unit end
function METHODS:SetPoint(point, ...) assert(type(point) == 'string'); self.anchor = { point, ... } end
function METHODS:SetBackdrop(backdrop) self.backdrop = backdrop end
function METHODS:SetBackdropBorderColor(...) self.border_color = { ... } end
function METHODS:GetRegions() end
function METHODS:GetThumbTexture() return self.thumb end
function METHODS:GetFrameLevel() return 1 end
function METHODS:SetFrameLevel(level) self.level = level end
function METHODS:GetScript(name) return self.scripts[name] end
function METHODS:GetFont() return [[Fonts\FRIZQT__.TTF]], 12 end
function METHODS:SetChecked(value) self.checked = value end
function METHODS:GetChecked() return self.checked end
-- Text is 12 pixels a line; other frames keep the height they were given.
function METHODS:GetHeight()
	if self.text_value then
		local lines = 1
		for _ in string.gfind(self.text_value, '\n') do lines = lines + 1 end
		return lines * 12
	end
	return self.height or 100
end
function METHODS:SetHeight(height) self.height = height end
function METHODS:SetWidth(width) self.width = width end
function METHODS:GetWidth() return self.width or 100 end
function METHODS:SetAlpha(alpha) self.alpha = alpha end
function METHODS:SetFrameStrata(strata) self.strata = strata end
function METHODS:GetFrameStrata() return self.strata or 'MEDIUM' end
function METHODS:GetLeft() return 10 end
function METHODS:GetCenter() return 500, 500 end
function METHODS:GetEffectiveScale() return 1 end
function METHODS:GetTop() return 20 end
function METHODS:GetValue() return self.value end
function METHODS:SetValue(value)
	self.value = value
	if self.scripts.OnValueChanged then wow.call(self, 'OnValueChanged') end
end
local objects = {} -- every frame, texture and text, for wow.has_text
local function object(parent)
	local result = setmetatable({ scripts = {}, events = {}, shown = true, parent = parent }, {
		__index = function(_, key)
			if METHODS[key] then return METHODS[key] end
			if string.find(key, '^[A-Z]') then error('not a known 1.12 method: ' .. key, 2) end
		end,
	})
	tinsert(objects, result)
	return result
end
function METHODS:CreateTexture() return object(self) end
function METHODS:CreateFontString() return object(self) end
-- Named children of the templates we use, as far as the addon reaches them by name.
local CHILDREN = {
	OptionsSliderTemplate = { 'Low', 'High', 'Text' },
	UIDropDownMenuTemplate = { 'Left', 'Middle', 'Right', 'Text', 'Icon', 'Button=' },
	CharacterFrameTabButtonTemplate = { 'Left', 'Middle', 'Right', 'LeftDisabled', 'MiddleDisabled', 'RightDisabled' },
	UIPanelScrollFrameTemplate = { 'ScrollBar=', 'ScrollBarScrollUpButton=', 'ScrollBarScrollDownButton=' },
	FauxScrollFrameTemplate = { 'ScrollBar=', 'ScrollBarScrollUpButton=', 'ScrollBarScrollDownButton=' },
}
function CreateFrame(kind, name, parent, template)
	local frame = object(parent)
	tinsert(frames, frame)
	if name then _G[name] = frame; frame.global_name = name end
	if kind == 'Slider' then frame.thumb = object(frame) end
	for _, part in ipairs(CHILDREN[template] or {}) do
		local _, _, child, is_frame = string.find(part, '^(%a+)(=?)$')
		if is_frame == '=' then
			CreateFrame(child == 'ScrollBar' and 'Slider' or 'Button', name .. child, frame)
		else
			_G[name .. child] = object(frame)
		end
	end
	return frame
end
-- Font objects of the game, for SetFont.
for _, name in ipairs { 'GameFontNormal', 'GameFontNormalSmall', 'GameFontNormalLarge', 'GameFontHighlight',
	'GameFontHighlightSmall' } do
	_G[name] = object()
end
UIParent = object()
WorldFrame = object()
function METHODS:GetChildren() return unpack(self.children or {}) end
function METHODS:GetName(flag) if flag == 1 then return self.guid end return self.global_name end
function wow.nameplate(guid)
	local plate = object(WorldFrame)
	plate.guid = guid
	WorldFrame.children = WorldFrame.children or {}
	tinsert(WorldFrame.children, plate)
	return plate
end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) tinsert(wow.chat, msg) end }

function visible(frame)
	while frame do
		if not frame.shown then return false end
		frame = frame.parent
	end
	return true
end
function wow.call(frame, name)
	local previous = this
	this = frame
	frame.scripts[name]()
	this = previous
end
function wow.fire(name, value)
	event, arg1 = name, value
	for _, frame in ipairs(frames) do
		if frame.events[name] and frame.scripts.OnEvent then wow.call(frame, 'OnEvent') end
	end
end
function wow.run(seconds)
	for _ = 1, math.floor(seconds * 10 + .5) do
		wow.now = wow.now + .1
		wow.clock = wow.clock + .1
		for _, frame in ipairs(frames) do
			if frame.scripts.OnUpdate and visible(frame) then wow.call(frame, 'OnUpdate') end
		end
	end
end
-- Clicks the visible button with this label; parent_name picks one alert by its mob.
function wow.click(label, parent_name)
	for _, frame in ipairs(frames) do
		if frame.text_value == label and frame.scripts.OnClick and visible(frame)
			and (not parent_name or frame.parent.entry and frame.parent.entry.name == parent_name) then
			wow.call(frame, 'OnClick')
			return
		end
	end
	error('no visible button: ' .. label)
end
-- Is there a visible object with exactly this text?
function wow.has_text(text)
	for _, item in ipairs(objects) do
		if item.text_value == text and visible(item) then return true end
	end
	return false
end
function wow.count_text(text)
	local n = 0
	for _, item in ipairs(objects) do
		if item.text_value == text and visible(item) then n = n + 1 end
	end
	return n
end
-- Every frame or texture for which pred(object) is true, in creation order.
function wow.all(pred)
	local found = {}
	for _, o in ipairs(objects) do
		if pred(o) then tinsert(found, o) end
	end
	return found
end
-- The visible alert widget for this mob.
function wow.widget(name)
	for _, frame in ipairs(frames) do
		if frame.entry and frame.entry.name == name and visible(frame) then return frame end
	end
end
-- Names on visible alerts, top to bottom.
function wow.alerts()
	local names = {}
	for _, frame in ipairs(frames) do
		if frame.entry and visible(frame) then tinsert(names, frame.entry.name) end
	end
	return table.concat(names, ', ')
end

-- Templates and menus.
for _, name in ipairs { 'PanelTemplates_SetTab', 'PanelTemplates_SetNumTabs', 'PanelTemplates_TabResize',
	'UIDropDownMenu_SetWidth', 'FauxScrollFrame_Update', 'FauxScrollFrame_OnVerticalScroll', 'CloseDropDownMenus' } do
	_G[name] = function() end
end
function FauxScrollFrame_GetOffset() return 0 end
function ReloadUI() wow.reloads = (wow.reloads or 0) + 1 end
function UIDropDownMenu_SetText(text, frame) frame.text_value = text end
function UIDropDownMenu_Initialize(frame, init) frame.init = init; init() end
function UIDropDownMenu_AddButton(info) tinsert(wow.menu or {}, info) end
function ToggleDropDownMenu(_, _, frame) wow.open_menu(frame) end
function wow.open_menu(frame) wow.menu = {}; frame.init() end
function wow.choose(label)
	for _, item in ipairs(wow.menu) do
		if item.text == label then return item.func() end
	end
	error('no menu item: ' .. label)
end

-- Units.
wow.units.player = { name = 'Tester', level = 60, player = true }
local function guid_of(unit)
	if unit == 'target' then return wow.target end
	if unit == 'mouseover' then return wow.mouseover end
	return unit
end
local function get(unit) return wow.units[guid_of(unit) or ''] end
local function flag(value) return value and 1 or nil end
function UnitName(unit) local u = get(unit); return u and (u.named == false and 'Unknown' or u.name) end
function UnitExists(unit) return flag(get(unit)) end
function UnitLevel(unit) return get(unit).level end
function UnitClassification(unit) return get(unit).rank or 'normal' end
function UnitIsDead(unit) local u = get(unit); return flag(u and u.dead) end
function UnitIsDeadOrGhost(unit) return UnitIsDead(unit) end
function UnitCanAttack(unit) local u = get(unit); return flag(u and not u.friendly) end
function UnitReaction(unit) local u = get(unit); return u and (u.neutral and 4 or u.friendly and 5 or 2) end
function UnitIsPlayer(unit) local u = get(unit); return flag(u and u.player) end
function UnitPlayerControlled(unit) local u = get(unit); return flag(u and (u.player or u.pet)) end
function UnitAffectingCombat() return flag(wow.combat) end
function IsInInstance() return flag(wow.instance) end
function IsAddOnLoaded(name) return flag(wow.loaded == name) end
function IsControlKeyDown() return nil end
function GetZoneText() return wow.zone end
function GetCVar(name) return name == 'realmName' and 'OctoWoW' or '1' end
function SetCVar() end
function PlaySound() end
function PlaySoundFile(file) tinsert(wow.sounds, file) end
function UIErrorsFrame_OnEvent() end
local function set_target(guid)
	wow.last_target, wow.target = wow.target, guid
	wow.switches = wow.switches + 1
	wow.fire('PLAYER_TARGET_CHANGED')
end
function TargetUnit(guid) set_target(guid) end
function ClearTarget() set_target(nil) end
function TargetLastTarget() set_target(wow.last_target) end
function TargetByName(name)
	for guid, u in pairs(wow.units) do
		if guid ~= 'player' and strupper(u.name) == strupper(name) then
			if guid ~= wow.target then set_target(guid) end
			return
		end
	end
end

-- silent: the mob loads without an event.
function wow.spawn(guid, unit, silent)
	wow.units[guid] = unit
	if not silent then wow.fire('UNIT_PORTRAIT_UPDATE_GUID', guid) end
end
-- The mouse moves over a unit.
function wow.hover(guid)
	wow.mouseover = guid
	wow.fire('UPDATE_MOUSEOVER_UNIT')
end
function wow.despawn(guid)
	wow.units[guid] = nil
	if wow.target == guid then wow.target = nil end
end

-- Position of a unit in yards; only the player has one by default.
local function position(unit)
	local u = get(unit)
	if not u then return end
	if unit == 'player' then return u.x or 0, u.y or 0, u.z or 0 end
	if u.x then return u.x, u.y or 0, u.z or 0 end
end

function wow.start(options)
	-- The addon files are loaded again on every start, so forget the mods of the last one.
	for _, name in ipairs { 'GetNampowerVersion', 'GetUnitField', 'GetUnitGUID', 'UnitXP', 'C_PlayerInfo',
		'GetPlayerFacing', 'C_Sound', 'UnitPosition', 'GetMinimapShape' } do
		_G[name] = nil
	end
	wow.facing, wow.played, wow.mouseover = 0, {}, nil
	if options.unitxp or options.broken_unitxp then
		function UnitXP(command, a, b)
			if options.broken_unitxp then error('UnitXP is broken') end
			if command == 'nop' then return true end
			if command == 'distanceBetween' then
				local x1, y1, z1 = position(a)
				local x2, y2, z2 = position(b)
				if not x1 or not x2 then return nil end
				return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2 + (z1 - z2) ^ 2)
			end
		end
	end
	METHODS.SetRotation = nil
	if options.classicapi then
		function METHODS:SetRotation(value) self.rotation = value end
		-- Unit x is north, y is west. The real client returns west first, north second
		-- (measured in the game 2026-12-17; ClassicAPI's docs say the reverse).
		C_PlayerInfo = { UnitPosition = function(unit)
			local x, y, z = position(unit)
			if x then return y, x, z, 0 end
		end }
		function GetPlayerFacing() return wow.facing end
		C_Sound = { PlaySoundWithOptions = function(params)
			tinsert(wow.played, { kit = params.soundKitID, volume = params.volumeOverride })
			return not options.sound_fails
		end }
	end
	if options.nampower then
		function GetNampowerVersion() return 4, 6, 2 end
		function GetUnitField(unit, field) return field == 'npcFlags' and get(unit).npc_flags or 0 end
		function GetUnitGUID(unit) return get(unit) and guid_of(unit) end
	end
	-- Blizzard's target frame and the tooltip always exist; pfUI's target frame comes after VARIABLES_LOADED.
	_G.pfTarget = nil
	TargetFrame = CreateFrame('Frame', 'TargetFrame', UIParent)
	TargetFrame:SetFrameStrata('LOW')
	-- the name bar, colored by reaction; another addon may remove it
	TargetFrameNameBackground = not options.no_name_bar and TargetFrame:CreateTexture() or nil
	GameTooltip = object(UIParent)
	Minimap = CreateFrame('Frame', 'Minimap', UIParent) -- 140 wide, its center at 500, 500
	Minimap:SetWidth(140)
	GameTooltip.shown = false
	UnitscanDB = options.db
	wow.loaded = options.loaded
	wow.units.player.level = options.level or 60
	for line in io.lines('unitscan-octo-hc-plus.toc') do
		if string.find(line, '^[^#].*%.lua') then assert(loadfile(line))() end
	end
	wow.fire('VARIABLES_LOADED')
	if options.pftarget then CreateFrame('Button', 'pfTarget', UIParent):SetFrameStrata('BACKGROUND') end
	wow.fire('PLAYER_ENTERING_WORLD')
	wow.run(1)
end

return wow
