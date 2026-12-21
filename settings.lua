-- Saved settings, profiles and mutes.
unitscan = {}

unitscan.MAX_LEVEL = 60
unitscan.NEVER = 60 -- a level limit of 60 means "never ignore"

-- Display order in the menu. A higher priority wins when several mobs load together.
unitscan.KINDS = { 'boss', 'rareelite', 'rare', 'elite', 'dangerous', 'custom' }
unitscan.KIND_INFO = {
	boss = { label = 'Boss', color = { 1, .25, .2 }, priority = 6 },
	rareelite = { label = 'Rare-Elite', color = { 1, .6, .18 }, priority = 5 },
	rare = { label = 'Rare', color = { .72, .83, .95 }, priority = 4 },
	custom = { label = 'My own list', short = 'On your list', color = { .44, .88, .44 }, priority = 3 },
	elite = { label = 'Elite', color = { 1, .82, 0 }, priority = 2 },
	dangerous = { label = 'Dangerous', color = { 1, 1, 1 }, priority = 1 },
}

local DEFAULTS = {
	alert = { boss = true, rareelite = true, rare = true, elite = true, dangerous = true, custom = true },
	sound = {
		boss = 'scourge', rareelite = 'wardrum', rare = 'wardrum',
		elite = 'gruntling', dangerous = 'gruntling', custom = 'gruntling',
	},
	limit = { elite = 10, rare = unitscan.NEVER },
	dungeon_only_rares = true,
	flash = true,
	large_text = true,
	distance = true,
	arrow = true,
	hover = true,
	nameplate = true,
	target_info = true,
	target_glow = true,
	minimap_button = true,
	minimap_angle = 200, -- degrees, 0 = right; away from LibDBIcon's default 225
	hover_sound = 'click',
	alarm_volume = 1,
	hover_volume = .4, -- only with ClassicAPI
	layout = 'cards',
	look = 'auto', -- 'classic', or 'modern' (flat boxes in the style of pfUI); auto is Modern with pfUI, Classic without
	muted = {},   -- upper case name -> time it ends, or true for "until turned back on"
	targets = {}, -- upper case name -> true
}

local character

local function copy(value)
	if type(value) ~= 'table' then return value end
	local result = {}
	for k, v in pairs(value) do result[k] = copy(v) end
	return result
end

local function fill(target, defaults)
	for k, v in pairs(defaults) do
		if target[k] == nil then
			target[k] = copy(v)
		elseif type(v) == 'table' and type(target[k]) == 'table' then
			fill(target[k], v)
		end
	end
	return target
end

local function select_profile()
	local db = UnitscanDB
	if db.use_shared[character] then
		db.shared = fill(db.shared or copy(db.characters[character] or {}), DEFAULTS)
		unitscan.settings = db.shared
	else
		db.characters[character] = fill(db.characters[character] or {}, DEFAULTS)
		unitscan.settings = db.characters[character]
	end
end

function unitscan.load_settings()
	character = UnitName('player') .. ' - ' .. (GetCVar('realmName') or '')
	UnitscanDB = fill(UnitscanDB or {}, { characters = {}, use_shared = {} })
	-- Once: before 2.4.0 every profile stored the old default 'classic', so a chosen Classic
	-- can't be told apart from it. They follow the UI now; a later choice of Classic sticks.
	if not UnitscanDB.look_migrated then
		for _, profile in pairs(UnitscanDB.characters) do
			if profile.look == 'classic' then profile.look = 'auto' end
		end
		if UnitscanDB.shared and UnitscanDB.shared.look == 'classic' then UnitscanDB.shared.look = 'auto' end
		UnitscanDB.look_migrated = true
	end
	select_profile()
end

function unitscan.uses_shared()
	return UnitscanDB.use_shared[character]
end

function unitscan.set_shared(shared)
	UnitscanDB.use_shared[character] = shared and true or nil
	select_profile()
end

function unitscan.other_characters()
	local names = {}
	for name in pairs(UnitscanDB.characters) do
		if name ~= character then tinsert(names, name) end
	end
	sort(names)
	return names
end

-- Replaces the active settings, mutes and own list.
function unitscan.copy_from(name)
	local source = UnitscanDB.characters[name]
	if not source then return end
	if unitscan.uses_shared() then
		UnitscanDB.shared = copy(source)
	else
		UnitscanDB.characters[character] = copy(source)
	end
	select_profile()
end

-- Without seconds the mob stays muted until it is turned back on.
function unitscan.mute(name, seconds)
	unitscan.settings.muted[strupper(name)] = seconds and time() + seconds or true
end

function unitscan.unmute(name)
	unitscan.settings.muted[strupper(name)] = nil
end

function unitscan.is_muted(name)
	local key = strupper(name)
	local ends = unitscan.settings.muted[key]
	if not ends then return false end
	if ends == true or ends > time() then return true end
	unitscan.settings.muted[key] = nil
	return false
end

-- Sorted list of { name, seconds left or nil }.
function unitscan.muted_list()
	local list = {}
	for name, ends in pairs(unitscan.settings.muted) do
		if unitscan.is_muted(name) then
			tinsert(list, { name = name, left = ends ~= true and ends - time() or nil })
		end
	end
	sort(list, function(a, b) return a.name < b.name end)
	return list
end

function unitscan.print(msg)
	DEFAULT_CHAT_FRAME:AddMessage(LIGHTYELLOW_FONT_COLOR_CODE .. '<unitscan> ' .. msg)
end

-- /unitscan debug: also keeps the last messages in the saved variables.
function unitscan.debug(msg)
	if not UnitscanDB.debug then return end
	unitscan.print(msg)
	UnitscanDB.log = UnitscanDB.log or {}
	tinsert(UnitscanDB.log, date('%H:%M:%S') .. ' ' .. msg)
	if table.getn(UnitscanDB.log) > 1000 then tremove(UnitscanDB.log, 1) end
end
