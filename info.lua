-- Mob info window: health, damage, abilities and a comparison with ordinary mobs.
unitscan.info = {}
local info = unitscan.info
local style = unitscan.style

local WIDTH, HEIGHT = 370, 430
-- Space above and below the text. The window shrinks to its text and scrolls only beyond HEIGHT.
local TOP, BOTTOM = 98, 20
local MAX_TEXT = HEIGHT - TOP - BOTTOM
local RED, GOLD, GREY, WHITE = '|cffff5a4a', '|cffffd100', '|cffa8a090', '|cffffffff'

-- Never worded as "safe" or "killable": the addon doesn't know class, gear or what else is nearby.
local RATINGS = {
	{ 1.3, 'Close to an ordinary mob', WHITE },
	{ 2, 'Stronger than an ordinary mob', GOLD },
	{ 4, 'Much stronger than an ordinary mob', RED },
	{ 10, 'Far stronger than an ordinary mob', RED },
}

local window
local by_name

local function build_index()
	by_name = {}
	for id, data in pairs(unitscan_mobinfo or {}) do
		local key = strupper(data[1])
		local other = by_name[key] and unitscan_mobinfo[by_name[key]]
		-- Several mobs can share a name. Without an id, show the strongest one.
		if not other or data[7] > other[7] then by_name[key] = id end
	end
end

-- The NPC id is part of a creature's GUID: 0xF130 IIIIII CCCCCC.
local function id_from_guid(guid)
	if not guid or string.len(guid) ~= 18 then return end
	return tonumber(string.sub(guid, 7, 12), 16)
end

function info.find(name, guid)
	if not by_name then build_index() end
	local id = id_from_guid(guid)
	local data = id and unitscan_mobinfo[id]
	if data and data[1] == name then return data end
	return unitscan_mobinfo[by_name[strupper(name)] or 0]
end

function info.rating(data)
	local strength = math.sqrt(data[11] * data[12])
	for _, rating in ipairs(RATINGS) do
		if strength < rating[1] then return rating[2], rating[3] end
	end
	return 'Extremely strong', RED
end

-- All dangers of a mob, each once, for example "stun, heal".
function info.dangers(data)
	local list, seen = {}, {}
	for _, id in ipairs(data[14]) do
		for danger in string.gfind(unitscan_spells[id][4], '[^,]+') do
			local _, _, name = strfind(danger, '^%s*(.-)$')
			if not seen[name] then
				seen[name] = true
				tinsert(list, name)
			end
		end
	end
	return table.concat(list, ', ')
end

local function thousands(value)
	local text, count = tostring(value), 1
	while count > 0 do text, count = string.gsub(text, '^(%d+)(%d%d%d)', '%1,%2') end
	return text
end

local function range(low, high)
	if low == high then return thousands(low) end
	return thousands(low) .. ' - ' .. thousands(high)
end

local function fact(label, value)
	return GREY .. label .. ':|r ' .. value .. '\n'
end

function info.describe(data)
	local rating, color = info.rating(data)
	local text = fact('Health', range(data[6], data[7]))
		.. fact('Damage per hit', range(data[8], data[9]))
		.. fact('Armor', thousands(data[10]))
		.. fact('Resistances', data[13] ~= '' and data[13] or 'none listed')
		.. '\n' .. color .. rating .. '|r\n'
		.. format('%sx health and %sx damage per hit of an ordinary level %d mob', data[11], data[12], data[5])
	if data[5] >= UnitLevel('player') + 3 then
		text = text .. '\n' .. RED .. (data[5] - UnitLevel('player')) .. ' levels above you|r'
	end
	local dangers = info.dangers(data)
	if dangers ~= '' then text = text .. '\n' .. RED .. 'Watch out for: ' .. dangers .. '|r' end

	text = text .. '\n\n' .. GOLD .. 'Abilities|r\n'
	local shown = {}
	for _, id in ipairs(data[14]) do
		local spell = unitscan_spells[id]
		local key = spell[1] .. spell[2]
		if not shown[key] then
			shown[key] = true
			local danger = spell[4] ~= ''
			text = text .. (danger and RED or WHITE) .. spell[1] .. (danger and ' (' .. spell[4] .. ')' or '') .. '|r\n'
				.. GREY .. (spell[2] ~= '' and spell[2] or 'No description in the database.')
				.. (spell[3] ~= '' and ' ' .. spell[3] .. '.' or '') .. '|r\n'
		end
	end
	if not next(shown) then
		text = text .. GREY .. 'No abilities listed. The database may be incomplete, so this does not mean it has none.|r\n'
	end
	return text .. '\n' .. GREY .. 'Source: OctoWoW database, ' .. unitscan_mobinfo_date .. '|r'
end

local function create()
	window = CreateFrame('Frame', 'unitscan_info', UIParent)
	window:SetWidth(WIDTH)
	window:SetHeight(HEIGHT)
	window:SetPoint('TOP', UIParent, 'CENTER', 0, 40 + HEIGHT / 2)
	window:SetFrameStrata('DIALOG')
	window:EnableMouse(true)
	window:SetMovable(true)
	window:RegisterForDrag('LeftButton')
	window:SetScript('OnDragStart', function() this:StartMoving() end)
	window:SetScript('OnDragStop', function() this:StopMovingOrSizing() end)
	tinsert(UISpecialFrames, 'unitscan_info')
	style.window(window, 'Mob Info')
	style.close_button(window, function() window:Hide() end):SetPoint('TOPRIGHT', -4, -4)

	window.model = CreateFrame('PlayerModel', nil, window)
	window.model:SetWidth(56)
	window.model:SetHeight(56)
	window.model:SetPoint('TOPLEFT', 20, -34)
	window.name = style.text(window, 'GameFontNormalLarge')
	window.kind = style.text(window, 'GameFontHighlight')
	window.kind:SetPoint('TOPLEFT', window.name, 'BOTTOMLEFT', 0, -4)

	local scroll = CreateFrame('ScrollFrame', 'unitscan_info_scroll', window, 'UIPanelScrollFrameTemplate')
	style.scrollbar(scroll)
	scroll:SetPoint('TOPLEFT', 22, -TOP)
	scroll.scrollBarHideable = 1
	local page = CreateFrame('Frame', nil, scroll)
	page:SetWidth(WIDTH - 68)
	page:SetHeight(10)
	window.body = style.text(page, 'GameFontHighlightSmall')
	window.body:SetPoint('TOPLEFT', 0, 0)
	window.body:SetWidth(WIDTH - 68)
	scroll:SetScrollChild(page)
	window.scroll, window.page = scroll, page
	window.bar = getglobal('unitscan_info_scrollScrollBar')
end

-- Wraps the text at the given width and returns its height.
local function measure(width, right)
	window.page:SetWidth(width)
	window.body:SetWidth(width)
	window.scroll:SetPoint('BOTTOMRIGHT', -right, BOTTOM)
	return window.body:GetHeight()
end

-- Fits the window to its text, keeping the top edge where it is. The scrollbar shows only when needed.
local function fit()
	local height = measure(WIDTH - 44, 22)
	local scrolls = height > MAX_TEXT
	if scrolls then
		height = measure(WIDTH - 68, 42) + 10
		window.bar:Show()
	else
		window.bar:Hide()
	end
	window.page:SetHeight(height)
	local top, left = window:GetTop(), window:GetLeft()
	window:SetHeight(TOP + BOTTOM + math.min(height, MAX_TEXT))
	if top and left then
		window:ClearAllPoints()
		window:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left, top)
	end
	window.scroll:SetVerticalScroll(0)
	window.scroll:UpdateScrollChildRect()
end

-- unit is optional and only used for the portrait and the exact NPC id.
function info.open(name, guid, unit)
	local data = info.find(name, guid)
	if not data then
		unitscan.print('No info about "' .. name .. '". Only elites, rares, bosses and listed mobs are included.')
		return
	end
	if not window then create() end
	local kind = unitscan.KIND_INFO[data[2]]
	local level = data[4] == data[5] and data[5] or data[4] .. '-' .. data[5]
	window.name:SetText(data[1])
	window.name:SetTextColor(unpack(kind.color))
	window.kind:SetText('Level ' .. level .. ' ' .. kind.label .. '  ' .. data[3])
	window.body:SetText(info.describe(data))
	window:Show()
	window.name:ClearAllPoints()
	if unit and UnitExists(unit) then
		window.name:SetPoint('TOPLEFT', 84, -44)
		window.model:Show()
		window.model:ClearModel()
		window.model:SetUnit(unit)
		window.model:SetCamera(0)
	else
		window.name:SetPoint('TOPLEFT', 24, -44)
		window.model:Hide()
	end
	fit()
end

-- /unitscan info [name]: without a name, shows the current target.
function info.command(name)
	if name ~= '' then
		info.open(name)
	elseif UnitName('target') then
		info.open(UnitName('target'), GetUnitGUID and GetUnitGUID('target'), 'target')
	else
		unitscan.print('Target a mob, or type /unitscan info name.')
	end
end
