-- Shows alerts: cards or rows, sound, screen flash and large text.
unitscan.alert = {}
local alert = unitscan.alert
local style = unitscan.style
local KIND_INFO = unitscan.KIND_INFO

local CLOSE_DELAY = 30  -- seconds a card stays after its mob died or unloaded
local SOUND_DELAY = 5   -- elites and other normal alerts share one sound within this time
local ADDON = [[Interface\AddOns\unitscan-octo-hc-plus\]]

alert.SOUNDS = {
	{ key = 'gruntling', label = 'Gruntling horn', file = ADDON .. 'gruntling_horn_bb.ogg' },
	{ key = 'wardrum', label = 'War drum', file = ADDON .. 'Event_wardrum_ogre.ogg' },
	{ key = 'scourge', label = 'Scourge horn', file = ADDON .. 'scourge_horn.ogg' },
	{ key = 'raidwarning', label = 'Raid warning', file = [[Sound\Interface\RaidWarning.wav]] },
	{ key = 'flag', label = 'Flag taken', file = [[Sound\Spells\PVPFlagTaken.wav]] },
	{ key = 'bellhorde', label = 'Horde bell', file = [[Sound\Doodad\BellTollHorde.wav]] },
	{ key = 'bellalliance', label = 'Alliance bell', file = [[Sound\Doodad\BellTollAlliance.wav]] },
	{ key = 'cthun', label = 'C\'Thun: You will die', file = [[Sound\Creature\CThun\CThunYouWillDie.wav]] },
	{ key = 'none', label = 'No sound' },
}

local LAYOUTS = {
	cards = { count = 3, width = 250, height = 66, gap = 4 },
	rows = { count = 4, width = 310, height = 38, gap = 2 },
}

local entries = {}  -- active alerts, sorted for display
local widgets = { cards = {}, rows = {} }
local anchor, more, flash, large_text, menu_entry
local queued        -- most dangerous type waiting for its sound and flash
local last_sound = -100
local next_check = 0
local next_distance = 0
local sequence = 0

function alert.play(key)
	for _, sound in ipairs(alert.SOUNDS) do
		if sound.key == key and sound.file then
			-- Restarting the effects stops other sounds that would drown out the alert.
			if GetCVar('MasterSoundEffects') == '1' then
				SetCVar('MasterSoundEffects', 0)
				SetCVar('MasterSoundEffects', 1)
			end
			PlaySoundFile(sound.file)
		end
	end
end

local function is_priority(kind)
	return kind == 'boss' or kind == 'rare' or kind == 'rareelite'
end

local function find(name)
	local key = strupper(name)
	for i, entry in ipairs(entries) do
		if entry.key == key then return entry, i end
	end
end

local function remove(entry)
	local _, i = find(entry.name)
	if i then tremove(entries, i) end
end

local function target(entry)
	if entry.unit and UnitExists(entry.unit) then
		TargetUnit(entry.unit)
	else
		TargetByName(entry.name, true)
	end
end

local function describe(entry)
	local level = entry.level or '??'
	if entry.kind == 'boss' then level = '??' end
	return level .. ' ' .. (KIND_INFO[entry.kind].short or KIND_INFO[entry.kind].label)
end

-- Widgets ------------------------------------------------------------------

local function move_start()
	if IsControlKeyDown() then
		anchor.moving = true
		anchor:StartMoving()
	end
end

local function move_stop()
	if not anchor.moving then return end
	anchor.moving = nil
	anchor:StopMovingOrSizing()
	unitscan.settings.position = { x = anchor:GetLeft(), y = anchor:GetTop() }
end

local function open_mute_menu()
	local entry = this:GetParent().entry
	if menu_entry ~= entry then CloseDropDownMenus() end
	menu_entry = entry
	ToggleDropDownMenu(1, nil, unitscan_mute_menu, 'cursor', 0, 0)
end

local function create_widget(layout)
	local size = LAYOUTS[layout]
	local frame = CreateFrame('Button', nil, anchor)
	frame:SetWidth(size.width)
	frame:SetHeight(size.height)
	frame:RegisterForClicks('LeftButtonUp')
	frame:SetScript('OnMouseDown', move_start)
	frame:SetScript('OnMouseUp', move_stop)
	frame:SetScript('OnClick', function()
		if not IsControlKeyDown() then target(this.entry) end
	end)

	local cards = layout == 'cards'
	style[cards and 'card' or 'row'](frame)

	frame.name = style.text(frame, 'GameFontNormal')
	frame.info = style.text(frame)
	local mute = style.button(frame, 'Mute', 54, open_mute_menu)
	local details = style.button(frame, cards and 'Info' or 'i', cards and 46 or 22, function()
		local entry = this:GetParent().entry
		unitscan.info.open(entry.name, entry.unit, entry.unit)
	end)
	local close = style.close_button(frame, function()
		remove(this:GetParent().entry)
		alert.refresh()
	end)
	close:SetWidth(26)
	close:SetHeight(26)

	if cards then
		frame.model = CreateFrame('PlayerModel', nil, frame)
		frame.model:SetWidth(52)
		frame.model:SetHeight(52)
		frame.model:SetPoint('LEFT', 7, 0)
		frame.name:SetPoint('TOPLEFT', 66, -9)
		frame.name:SetPoint('RIGHT', -28, 0)
		frame.info:SetPoint('TOPLEFT', frame.name, 'BOTTOMLEFT', 0, -2)
		mute:SetPoint('BOTTOMLEFT', 64, 7)
		details:SetPoint('LEFT', mute, 'RIGHT', 4, 0)
		close:SetPoint('TOPRIGHT', -1, -1)
	else
		frame.name:SetPoint('TOPLEFT', 10, -6)
		frame.name:SetPoint('RIGHT', -114, 0)
		frame.info:SetPoint('TOPLEFT', frame.name, 'BOTTOMLEFT', 0, -2)
		frame.info:SetPoint('RIGHT', -170, 0) -- leaves room for the distance and an arrow
		details:SetPoint('RIGHT', -30, 0)
		mute:SetPoint('RIGHT', details, 'LEFT', -2, 0)
		close:SetPoint('RIGHT', -3, 0)
	end

	unitscan.distance.attach(frame, layout)

	frame.glow = frame:CreateTexture(nil, 'OVERLAY')
	frame.glow:SetTexture(style.GLOW)
	frame.glow:SetTexCoord(0, .78125, 0, .66796875)
	frame.glow:SetBlendMode('ADD')
	frame.glow:SetPoint('CENTER', 0, 0)
	frame.glow:SetWidth(size.width * 1.33)
	frame.glow:SetHeight(size.height * 2.2)
	frame.glow:SetAlpha(0)
	frame:SetScript('OnUpdate', function()
		if not this.glow_start then return end
		local t = GetTime() - this.glow_start
		if t < .2 then
			this.glow:SetAlpha(t * 5)
		elseif t < 1.2 then
			this.glow:SetAlpha(1.2 - t)
		else
			this.glow:SetAlpha(0)
			this.glow_start = nil
		end
	end)
	frame:Hide()
	return frame
end

local function fill_widget(frame, entry)
	local color = KIND_INFO[entry.kind].color
	frame:SetBackdropBorderColor(unpack(color))
	frame.name:SetText(entry.name)
	frame.name:SetTextColor(unpack(color))
	frame.info:SetText(describe(entry))
	frame:Show()
	-- Loading a model is slow, so only do it when the card shows another mob.
	if frame.entry ~= entry or frame.unit ~= entry.unit then
		frame.entry = entry
		frame.unit = entry.unit
		if frame.model then
			frame.model:ClearModel()
			if entry.unit and UnitExists(entry.unit) then
				frame.model:SetUnit(entry.unit)
				frame.model:SetCamera(0)
			elseif not entry.unit and UnitName('target') == entry.name then
				frame.model:SetUnit('target')
				frame.model:SetCamera(0)
			end
		end
	end
	unitscan.distance.update(frame) -- after frame.entry is set
	if entry.fresh then
		entry.fresh = nil
		frame.glow:SetVertexColor(unpack(color))
		frame.glow_start = GetTime()
	end
end

function alert.refresh()
	sort(entries, function(a, b)
		local pa, pb = is_priority(a.kind), is_priority(b.kind)
		if pa ~= pb then return pa end
		return a.sequence > b.sequence
	end)
	local layout = unitscan.settings.layout
	local size = LAYOUTS[layout]
	for name, list in pairs(widgets) do
		if name ~= layout then
			for _, frame in ipairs(list) do frame:Hide() end
		end
	end
	for i = 1, size.count do
		local frame = widgets[layout][i]
		if entries[i] and not frame then
			frame = create_widget(layout)
			frame:SetPoint('TOPLEFT', anchor, 'TOPLEFT', 0, -(i - 1) * (size.height + size.gap))
			widgets[layout][i] = frame
		end
		if entries[i] then
			fill_widget(frame, entries[i])
		elseif frame then
			frame:Hide()
		end
	end
	anchor:SetWidth(size.width)
	anchor:SetHeight(size.height)
	local hidden = table.getn(entries) - size.count
	if hidden > 0 then
		more:ClearAllPoints()
		more:SetPoint('TOP', anchor, 'TOP', 0, -size.count * (size.height + size.gap))
		more:SetText('+' .. hidden .. ' more')
		more:Show()
	else
		more:Hide()
	end
end

-- Effects ------------------------------------------------------------------

local function play_effects()
	local kind = queued
	queued = nil
	local now = GetTime()
	if not is_priority(kind) and now - last_sound < SOUND_DELAY then return end
	last_sound = now
	alert.play(unitscan.settings.sound[kind])
	if unitscan.settings.flash then
		local r, g, b = unpack(KIND_INFO[kind].color)
		flash.edges.TOP:SetGradientAlpha('VERTICAL', r, g, b, 0, r, g, b, .7)
		flash.edges.BOTTOM:SetGradientAlpha('VERTICAL', r, g, b, .7, r, g, b, 0)
		flash.edges.LEFT:SetGradientAlpha('HORIZONTAL', r, g, b, .7, r, g, b, 0)
		flash.edges.RIGHT:SetGradientAlpha('HORIZONTAL', r, g, b, 0, r, g, b, .7)
		flash.start = now
		flash:Show()
	end
end

local function create_flash()
	flash = CreateFrame('Frame', nil, UIParent)
	flash:SetAllPoints(UIParent)
	flash:SetFrameStrata('FULLSCREEN_DIALOG')
	flash:SetAlpha(0)
	flash:Hide()
	flash.edges = {}
	for _, side in ipairs { 'TOP', 'BOTTOM', 'LEFT', 'RIGHT' } do
		local edge = flash:CreateTexture(nil, 'BACKGROUND')
		edge:SetTexture(1, 1, 1)
		edge:SetBlendMode('ADD')
		if side == 'TOP' or side == 'BOTTOM' then
			edge:SetPoint(side .. 'LEFT', 0, 0)
			edge:SetPoint(side .. 'RIGHT', 0, 0)
			edge:SetHeight(90)
		else
			edge:SetPoint('TOP' .. side, 0, 0)
			edge:SetPoint('BOTTOM' .. side, 0, 0)
			edge:SetWidth(90)
		end
		flash.edges[side] = edge
	end
	flash:SetScript('OnUpdate', function()
		local t = GetTime() - this.start
		if t >= 4.5 then
			this:SetAlpha(0)
			this:Hide()
			return
		end
		local phase = math.mod(t, 1.5) -- three pulses: fade in, hold, fade out
		if phase < .5 then
			this:SetAlpha(phase * 2)
		elseif phase < 1 then
			this:SetAlpha(1)
		else
			this:SetAlpha((1.5 - phase) * 2)
		end
	end)
end

local function create_large_text()
	large_text = CreateFrame('Frame', nil, UIParent)
	large_text:SetWidth(800)
	large_text:SetHeight(40)
	large_text:SetPoint('CENTER', 0, 160)
	large_text:SetFrameStrata('HIGH')
	large_text:Hide()
	large_text.text = large_text:CreateFontString(nil, 'OVERLAY')
	large_text.text:SetFont([[Fonts\FRIZQT__.TTF]], 28, 'OUTLINE')
	large_text.text:SetPoint('CENTER', 0, 0)
	large_text:SetScript('OnUpdate', function()
		local t = GetTime() - this.start
		if t > 5 then
			this:Hide()
		else
			this:SetAlpha(math.min(1, 5 - t))
		end
	end)
end

-- Public -------------------------------------------------------------------

-- A mob of this name is around, but it doesn't set off a new alarm.
function alert.still_here(mob, guid)
	local entry = find(mob.name)
	if not entry or mob.dead then return end
	if guid and not (entry.unit and UnitExists(entry.unit) and not UnitIsDead(entry.unit)) then
		entry.unit = guid
		entry.gone = nil
		alert.refresh()
	end
	entry.seen = GetTime()
end

function alert.show(mob, guid)
	local entry = find(mob.name)
	if not entry then
		entry = { name = mob.name, key = strupper(mob.name) }
		tinsert(entries, entry)
	end
	sequence = sequence + 1
	entry.kind = mob.kind
	entry.level = mob.real_level
	entry.unit = guid
	entry.seen = GetTime()
	entry.gone = nil
	entry.fresh = true
	entry.sequence = sequence
	alert.last_name, alert.last_unit = mob.name, guid

	unitscan.print(mob.name .. ' (' .. describe(entry) .. ') is nearby!')
	if not queued or KIND_INFO[mob.kind].priority > KIND_INFO[queued].priority then queued = mob.kind end
	if unitscan.settings.large_text and is_priority(mob.kind) then
		large_text.text:SetText(mob.name .. ' - ' .. describe(entry))
		large_text.text:SetTextColor(unpack(KIND_INFO[mob.kind].color))
		large_text.start = GetTime()
		large_text:SetAlpha(1)
		large_text:Show()
	end
	alert.refresh()
end

function alert.close(name)
	local entry = find(name)
	if entry then
		remove(entry)
		alert.refresh()
	end
end

function alert.target_last()
	if alert.last_name then target { name = alert.last_name, unit = alert.last_unit } end
end

function alert.test()
	alert.show { name = 'Test rare', kind = 'rare', real_level = UnitLevel('player') }
	alert.show { name = 'Test elite', kind = 'elite', real_level = UnitLevel('player') }
end

function alert.apply_position()
	local position = unitscan.settings.position
	anchor:ClearAllPoints()
	if position then
		anchor:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', position.x, position.y)
	else
		anchor:SetPoint('TOP', UIParent, 'TOP', 0, -140)
	end
end

local function close_finished()
	local now, changed = GetTime(), false
	for i = table.getn(entries), 1, -1 do
		local entry = entries[i]
		local here
		if entry.unit then
			here = UnitExists(entry.unit) and not UnitIsDead(entry.unit)
		else
			here = now - entry.seen < CLOSE_DELAY
		end
		if here then
			entry.gone = nil
		elseif not entry.gone then
			entry.gone = now
		elseif now - entry.gone >= CLOSE_DELAY then
			tremove(entries, i)
			changed = true
		end
	end
	if changed then alert.refresh() end
end

function alert.load()
	anchor = CreateFrame('Frame', nil, UIParent)
	anchor:SetFrameStrata('HIGH')
	anchor:SetMovable(true)
	anchor:SetClampedToScreen(true)
	anchor:SetWidth(LAYOUTS.cards.width)
	anchor:SetHeight(LAYOUTS.cards.height)
	alert.apply_position()
	more = anchor:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
	more:Hide()
	create_flash()
	create_large_text()

	local menu = CreateFrame('Frame', 'unitscan_mute_menu', UIParent, 'UIDropDownMenuTemplate')
	UIDropDownMenu_Initialize(menu, function()
		if not menu_entry then return end
		UIDropDownMenu_AddButton { text = 'Mute ' .. menu_entry.name, isTitle = 1, notCheckable = 1 }
		for _, choice in ipairs {
			{ '15 minutes', 15 * 60 }, { '1 hour', 60 * 60 }, { '8 hours', 8 * 60 * 60 }, { 'Until I turn it back on' },
		} do
			local label, seconds = choice[1], choice[2]
			UIDropDownMenu_AddButton {
				text = label, notCheckable = 1,
				func = function()
					unitscan.mute(menu_entry.name, seconds)
					unitscan.print(menu_entry.name .. ' muted: ' .. strlower(label))
					alert.close(menu_entry.name)
				end,
			}
		end
	end, 'MENU')

	local updater = CreateFrame('Frame')
	updater:SetScript('OnUpdate', function()
		if queued then play_effects() end
		if GetTime() >= next_distance then
			next_distance = GetTime() + .2
			for _, frame in ipairs(widgets[unitscan.settings.layout]) do
				if frame:IsShown() then unitscan.distance.update(frame) end
			end
		end
		if GetTime() >= next_check then
			next_check = GetTime() + 1
			close_finished()
		end
	end)
end
