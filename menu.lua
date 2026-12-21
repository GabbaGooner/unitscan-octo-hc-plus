-- Settings window: /unitscan config
unitscan.menu = {}
local menu = unitscan.menu
local style = unitscan.style

local WIDTH, HEIGHT = 420, 440
local TABS = { 'Alerts', 'Sounds', 'Display', 'Muted', 'Profile' }
local MUTED_ROWS, MUTED_HEIGHT = 12, 24

local window
local pages = {}
local refreshers = {} -- update every control from the active settings
local copy_source
local built_look -- whether the windows were built in the modern look

local function refresh()
	for _, update in ipairs(refreshers) do update() end
end

local function label(page, text, x, y, font)
	local result = style.text(page, font or 'GameFontHighlightSmall')
	result:SetPoint('TOPLEFT', x, y)
	result:SetText(text)
	return result
end

local function missing_mod(mod)
	if type(mod) == 'table' then
		for _, name in ipairs(mod) do
			if not unitscan.mods[name] then return name end
		end
	elseif mod and not unitscan.mods[mod] then
		return mod
	end
end

-- With mod given (one key or a list) and a client mod missing, the box is greyed out and names the first missing one.
local function checkbox(page, text, x, y, get, set, mod)
	local box = CreateFrame('CheckButton', nil, page, 'UICheckButtonTemplate')
	style.checkbox(box)
	box:SetWidth(24)
	box:SetHeight(24)
	box:SetPoint('TOPLEFT', x, y)
	local caption = text and label(page, text, x + 28, y - 7)
	box:SetScript('OnClick', function()
		set(this:GetChecked() and true or false)
	end)
	local missing = missing_mod(mod)
	if missing then
		box:Disable()
		if caption then caption:SetTextColor(.5, .5, .5) end
		label(page, unitscan.mods.missing_text(missing), x + 28, y - 22):SetTextColor(.5, .5, .5)
		tinsert(refreshers, function() box:SetChecked(nil) end)
		return box
	end
	tinsert(refreshers, function() box:SetChecked(get() and 1 or nil) end)
	return box
end

-- options() returns a list of { key, label }.
local function dropdown(page, name, x, y, width, options, get, set)
	local frame = CreateFrame('Frame', 'unitscan_menu_' .. name, page, 'UIDropDownMenuTemplate')
	style.dropdown(frame)
	frame:SetPoint('TOPLEFT', x - 16, y)
	local function update()
		local text = ''
		for _, option in ipairs(options()) do
			if option.key == get() then text = option.label end
		end
		UIDropDownMenu_SetText(text, frame)
	end
	UIDropDownMenu_Initialize(frame, function()
		for _, option in ipairs(options()) do
			local key = option.key
			UIDropDownMenu_AddButton {
				text = option.label,
				checked = key == get() and 1 or nil,
				func = function()
					set(key)
					update()
				end,
			}
		end
	end)
	UIDropDownMenu_SetWidth(width, frame)
	tinsert(refreshers, update)
end

-- text(value) gives the whole caption. With mod given and that client mod missing,
-- the slider is greyed out and says what to install.
local function slider(page, name, x, y, min, max, step, text, get, set, mod)
	local global = 'unitscan_menu_' .. name
	local frame = CreateFrame('Slider', global, page, 'OptionsSliderTemplate')
	style.slider(frame)
	frame:SetPoint('TOPLEFT', x, y)
	frame:SetWidth(330)
	frame:SetMinMaxValues(min, max)
	frame:SetValueStep(step)
	getglobal(global .. 'Low'):SetText('')
	getglobal(global .. 'High'):SetText('')
	local function show(value)
		getglobal(global .. 'Text'):SetText(text(value))
	end
	frame:SetScript('OnValueChanged', function()
		local value = math.floor(this:GetValue() / step + .5) * step
		set(value)
		show(value)
	end)
	tinsert(refreshers, function()
		local value = get()
		frame:SetValue(value)
		show(value)
	end)
	if mod and not unitscan.mods[mod] then
		frame:EnableMouse(false)
		getglobal(global .. 'Text'):SetTextColor(.5, .5, .5)
		label(page, unitscan.mods.missing_text(mod), x, y - 24):SetTextColor(.5, .5, .5)
	end
end

local function level_text(text)
	return function(value)
		return text .. ': ' .. (value >= unitscan.NEVER and 'never' or value .. ' levels below me')
	end
end

local function build_alerts(page)
	label(page, 'Type', 10, -4, 'GameFontNormalSmall')
	label(page, 'Alert', 112, -4, 'GameFontNormalSmall')
	for i, kind in ipairs(unitscan.KINDS) do
		local kind = kind
		local y = -18 - (i - 1) * 28
		local info = unitscan.KIND_INFO[kind]
		label(page, info.label, 10, y - 8):SetTextColor(unpack(info.color))
		checkbox(page, nil, 112, y,
			function() return unitscan.settings.alert[kind] end,
			function(value) unitscan.settings.alert[kind] = value end)
	end
	slider(page, 'limit_elite', 14, -212, 0, unitscan.NEVER, 1, level_text('Ignore elites more than'),
		function() return unitscan.settings.limit.elite end,
		function(value) unitscan.settings.limit.elite = value end)
	slider(page, 'limit_rare', 14, -256, 0, unitscan.NEVER, 1, level_text('Ignore rares more than'),
		function() return unitscan.settings.limit.rare end,
		function(value) unitscan.settings.limit.rare = value end)
	checkbox(page, 'In dungeons and raids, only alert for rares and my own list', 8, -286,
		function() return unitscan.settings.dungeon_only_rares end,
		function(value) unitscan.settings.dungeon_only_rares = value end)
end

local function build_sounds(page)
	slider(page, 'alarm_volume', 14, -24, .1, 1, .1,
		function(value) return 'Alarm volume: ' .. math.floor(value * 100 + .5) .. '%' end,
		function() return unitscan.settings.alarm_volume end,
		function(value) unitscan.settings.alarm_volume = value end)
	label(page, "Applies to the addon's horns; game sounds play at full volume.", 14, -44)
	label(page, 'Type', 10, -64, 'GameFontNormalSmall')
	label(page, 'Sound', 160, -64, 'GameFontNormalSmall')
	for i, kind in ipairs(unitscan.KINDS) do
		local kind = kind
		local y = -78 - (i - 1) * 28
		local info = unitscan.KIND_INFO[kind]
		label(page, info.label, 10, y - 8):SetTextColor(unpack(info.color))
		dropdown(page, 'sound_' .. kind, 160, y, 130,
			function() return unitscan.alert.SOUNDS end,
			function() return unitscan.settings.sound[kind] end,
			function(value) unitscan.settings.sound[kind] = value end)
		style.button(page, 'Play', 46, function()
			unitscan.alert.play(unitscan.settings.sound[kind])
		end):SetPoint('TOPLEFT', 326, y - 3)
	end
	checkbox(page, 'Sound when I hover a dangerous mob', 8, -256,
		function() return unitscan.settings.hover end,
		function(value) unitscan.settings.hover = value end)
	dropdown(page, 'hover_sound', 14, -282, 130,
		function() return unitscan.hover.SOUNDS end,
		function() return unitscan.settings.hover_sound end,
		function(value) unitscan.settings.hover_sound = value end)
	style.button(page, 'Play', 46, function()
		unitscan.hover.play(unitscan.settings.hover_sound)
	end):SetPoint('TOPLEFT', 190, -285)
	slider(page, 'hover_volume', 14, -328, 0, 1, .05,
		function(value) return 'Hover volume: ' .. math.floor(value * 100 + .5) .. ' %' end,
		function() return unitscan.settings.hover_volume end,
		function(value) unitscan.settings.hover_volume = value end, 'classicapi')
end

local function build_display(page)
	label(page, 'Look', 12, -8)
	dropdown(page, 'look', 14, -20, 150, -- wide enough for 'Automatic (matches your UI)'
		function()
			return {
				{ key = 'auto', label = 'Automatic (matches your UI)' },
				{ key = 'classic', label = 'Classic' },
				{ key = 'modern', label = 'Modern' },
			}
		end,
		function() return unitscan.settings.look end,
		function(value)
			unitscan.settings.look = value
			unitscan.alert.refresh()
			refresh()
		end)
	label(page, 'Alert layout', 212, -8)
	dropdown(page, 'layout', 214, -20, 130,
		function()
			return { { key = 'cards', label = 'Cards with portrait' }, { key = 'rows', label = 'Compact rows' } }
		end,
		function() return unitscan.settings.layout end,
		function(value)
			unitscan.settings.layout = value
			unitscan.alert.refresh()
		end)
	checkbox(page, 'Flash the screen edges', 8, -60,
		function() return unitscan.settings.flash end,
		function(value) unitscan.settings.flash = value end)
	checkbox(page, 'Large text for rares and bosses', 8, -86,
		function() return unitscan.settings.large_text end,
		function(value) unitscan.settings.large_text = value end)
	checkbox(page, 'Show distance to the mob', 8, -112,
		function() return unitscan.settings.distance end,
		function(value) unitscan.settings.distance = value end, { 'nampower', 'unitxp' })
	checkbox(page, 'Show an arrow pointing to the mob', 8, -148,
		function() return unitscan.settings.arrow end,
		function(value) unitscan.settings.arrow = value end, { 'nampower', 'classicapi' })
	checkbox(page, 'Symbol beside nameplates (only while nameplates are shown)', 8, -184,
		function() return unitscan.settings.nameplate end,
		function(value) unitscan.settings.nameplate = value end, 'nampower')
	checkbox(page, 'Info button on the target frame', 8, -210,
		function() return unitscan.settings.target_info end,
		function(value)
			unitscan.settings.target_info = value
			unitscan.targetinfo.update()
		end)
	checkbox(page, 'Glow on the target frame for dangerous mobs', 8, -236,
		function() return unitscan.settings.target_glow end,
		function(value) unitscan.settings.target_glow = value end)
	checkbox(page, 'Show minimap button', 8, -262,
		function() return unitscan.settings.minimap_button end,
		function(value)
			unitscan.settings.minimap_button = value
			unitscan.minimap.update()
		end)
	style.button(page, 'Show test alert', 110, unitscan.alert.test):SetPoint('TOPLEFT', 12, -308)
	style.button(page, 'Reset position', 100, function()
		unitscan.settings.position = nil
		unitscan.alert.apply_position()
	end):SetPoint('TOPLEFT', 128, -308)
	label(page, 'Ctrl-drag to move alerts.', 236, -314)
	-- The windows are built once, so a new look reaches them only after a reload.
	local notice = label(page, 'Windows change after a reload.', 12, -344)
	local reload = style.button(page, 'Reload', 70, function() ReloadUI() end)
	reload:SetPoint('TOPLEFT', 190, -338)
	tinsert(refreshers, function()
		if style.modern() ~= built_look then
			notice:Show()
			reload:Show()
		else
			notice:Hide()
			reload:Hide()
		end
	end)
end

local function time_left(seconds)
	if not seconds then return 'Until turned back on' end
	if seconds >= 3600 then
		return format('%d h %d min', math.floor(seconds / 3600), math.floor(math.mod(seconds, 3600) / 60))
	end
	return format('%d min', math.ceil(seconds / 60))
end

local function build_muted(page)
	local empty = label(page, 'No muted mobs. Use the Mute button on an alert.', 12, -12)
	local scroll = CreateFrame('ScrollFrame', 'unitscan_menu_muted', page, 'FauxScrollFrameTemplate')
	style.scrollbar(scroll)
	scroll:SetPoint('TOPLEFT', 0, -4)
	scroll:SetWidth(346)
	scroll:SetHeight(MUTED_ROWS * MUTED_HEIGHT)
	local rows = {}
	local function update()
		local list = unitscan.muted_list()
		local count = table.getn(list)
		FauxScrollFrame_Update(scroll, count, MUTED_ROWS, MUTED_HEIGHT)
		local offset = FauxScrollFrame_GetOffset(scroll)
		for i = 1, MUTED_ROWS do
			local item = list[i + offset]
			local row = rows[i]
			if item then
				row.mob = item.name
				local data = unitscan.rules.lookup(item.name)
				row.name:SetText(item.name)
				row.name:SetTextColor(unpack((unitscan.KIND_INFO[data and data[1] or ''] or unitscan.KIND_INFO.dangerous).color))
				row.left:SetText(time_left(item.left))
				row:Show()
			else
				row:Hide()
			end
		end
		if count > 0 then empty:Hide() else empty:Show() end
	end
	for i = 1, MUTED_ROWS do
		local row = CreateFrame('Frame', nil, page)
		row:SetWidth(346)
		row:SetHeight(MUTED_HEIGHT)
		row:SetPoint('TOPLEFT', 0, -4 - (i - 1) * MUTED_HEIGHT)
		row.name = label(row, '', 12, -7)
		row.left = label(row, '', 170, -7)
		style.button(row, 'Unmute', 60, function()
			local mob = this:GetParent().mob
			unitscan.unmute(mob)
			unitscan.detection.recheck(mob)
			update()
		end):SetPoint('TOPLEFT', 284, -2)
		rows[i] = row
	end
	scroll:SetScript('OnVerticalScroll', function()
		FauxScrollFrame_OnVerticalScroll(MUTED_HEIGHT, update)
	end)
	local next_update = 0
	page:SetScript('OnUpdate', function() -- keeps the time left current
		if GetTime() < next_update then return end
		next_update = GetTime() + 5
		update()
	end)
	style.button(page, 'Unmute all', 90, function()
		unitscan.settings.muted = {}
		unitscan.detection.scan_soon()
		update()
	end):SetPoint('TOPLEFT', 254, -8 - MUTED_ROWS * MUTED_HEIGHT)
	tinsert(refreshers, update)
end

local function build_profile(page)
	checkbox(page, 'Character-specific settings', 8, -8,
		function() return not unitscan.uses_shared() end,
		function(value)
			unitscan.set_shared(not value)
			unitscan.alert.apply_position()
			unitscan.alert.refresh()
			unitscan.minimap.update()
			refresh()
		end)
	label(page, 'Covers settings, muted mobs and your own list. Turn it off to\nuse one set for all characters that have it turned off.', 36, -36)
	label(page, 'Copy from', 12, -88)
	dropdown(page, 'copy', 90, -80, 160,
		function()
			local options = {}
			for _, name in ipairs(unitscan.other_characters()) do
				tinsert(options, { key = name, label = name })
			end
			return options
		end,
		function() return copy_source end,
		function(value) copy_source = value end)
	style.button(page, 'Copy', 60, function()
		if not copy_source then return end
		unitscan.copy_from(copy_source)
		unitscan.print('Settings copied from ' .. copy_source .. '.')
		unitscan.alert.apply_position()
		unitscan.alert.refresh()
		unitscan.minimap.update()
		refresh()
	end):SetPoint('TOPLEFT', 290, -83)
	label(page, 'This replaces your current settings. Only characters that have\nlogged in with this addon are listed.', 12, -120)
end

local function select_tab(index)
	PanelTemplates_SetTab(window, index)
	for i, page in ipairs(pages) do
		if i == index then page:Show() else page:Hide() end
	end
	refresh()
end

local function create()
	built_look = style.modern()
	window = CreateFrame('Frame', 'unitscan_settings', UIParent)
	window:Hide()
	window:SetWidth(WIDTH)
	window:SetHeight(HEIGHT)
	window:SetPoint('CENTER', 0, 40)
	window:SetFrameStrata('DIALOG')
	window:EnableMouse(true)
	window:SetMovable(true)
	window:RegisterForDrag('LeftButton')
	window:SetScript('OnDragStart', function() this:StartMoving() end)
	window:SetScript('OnDragStop', function() this:StopMovingOrSizing() end)
	tinsert(UISpecialFrames, 'unitscan_settings') -- Escape closes it
	style.window(window, 'Unitscan Settings')
	style.close_button(window, function() window:Hide() end):SetPoint('TOPRIGHT', -4, -4)

	for i, name in ipairs(TABS) do
		local page = CreateFrame('Frame', nil, window)
		page:SetPoint('TOPLEFT', 20, -40)
		page:SetPoint('BOTTOMRIGHT', -20, 20)
		pages[i] = page

		local tab = CreateFrame('Button', 'unitscan_settingsTab' .. i, window, 'CharacterFrameTabButtonTemplate')
		style.tab(tab)
		tab:SetID(i)
		tab:SetText(name)
		tab:SetScript('OnClick', function() select_tab(this:GetID()) end)
		-- Classic tabs overlap each other and the window edge; flat ones sit side by side below it.
		local modern = style.modern()
		if i == 1 then
			tab:SetPoint('TOPLEFT', window, 'BOTTOMLEFT', modern and 0 or 14, modern and -2 or 6)
		else
			tab:SetPoint('LEFT', 'unitscan_settingsTab' .. (i - 1), 'RIGHT', modern and 2 or -14, 0)
		end
		PanelTemplates_TabResize(0, tab)
	end
	PanelTemplates_SetNumTabs(window, table.getn(TABS))
	build_alerts(pages[1])
	build_sounds(pages[2])
	build_display(pages[3])
	build_muted(pages[4])
	build_profile(pages[5])
end

-- For the minimap button: opens the first tab, or closes the window when it is open.
function menu.toggle()
	if window and window:IsShown() then
		window:Hide()
	else
		menu.open('Alerts')
	end
end

function menu.open(name)
	if not window then create() end
	local index = 1
	for i, tab in ipairs(TABS) do
		if tab == name then index = i end
	end
	window:Show()
	select_tab(index)
end
