-- Decides what a mob is and whether it sets off the alarm.
unitscan.rules = {}
local rules = unitscan.rules

local REPEAT_DELAY = 90
local FLIGHT_MASTER_FLAG = 8 -- in npcFlags
local RANKS = { worldboss = 'boss', rareelite = 'rareelite', rare = 'rare', elite = 'elite' }

local last_alert = {} -- upper case name -> GetTime()
local by_name

-- The original unitscan uses the same two globals for its zone list. Keep our own
-- copy and leave its list alone, in case both addons are running.
local fill_zone_list = unitscan_zone_targets
local zone_list = {}

function rules.load_zone()
	local theirs = unitscan_zonetargets
	fill_zone_list()
	zone_list = unitscan_zonetargets or {}
	unitscan_zonetargets = theirs
end

function rules.zone_names()
	local names = {}
	for name in pairs(zone_list) do tinsert(names, name) end
	return names
end

-- Database entry of a mob: { type, level }, or nil.
function rules.lookup(name)
	if not by_name then
		by_name = {}
		for _, mobs in pairs(unitscan_mobdata or {}) do
			for mob, data in pairs(mobs) do by_name[strupper(mob)] = data end
		end
	end
	return by_name[strupper(name)]
end

-- Flight masters are elite and often attackable, but leave players alone.
local function is_flight_master(unit)
	if not GetUnitField or UnitIsPlayer(unit) then return false end
	local flags = GetUnitField(unit, 'npcFlags') or 0
	return math.mod(math.floor(flags / FLIGHT_MASTER_FLAG), 2) == 1
end

function rules.read_unit(unit)
	return {
		name = UnitName(unit),
		level = UnitLevel(unit),
		rank = UnitClassification(unit),
		dead = UnitIsDead(unit),
		attackable = UnitCanAttack(unit, 'player'),
		player = UnitIsPlayer(unit),
		flight_master = is_flight_master(unit),
		pet = not UnitIsPlayer(unit) and UnitPlayerControlled(unit),
		-- The database calls Thrall and others bosses, so only the live reaction counts.
		neutral = not UnitIsPlayer(unit) and UnitReaction(unit, 'player') == 4,
	}
end

-- Type and real level. The game reports level -1 ("??") for bosses and for
-- anything 10 or more levels above the player.
function rules.classify(mob)
	local data = rules.lookup(mob.name)
	local level = mob.level
	local hidden = not level or level < 0
	if hidden then level = data and data[2] end

	local kind = RANKS[mob.rank or '']
	if not mob.player then
		if data and data[1] == 'boss' or hidden and kind and UnitLevel('player') >= unitscan.MAX_LEVEL then
			kind = 'boss'
		end
		if not kind and zone_list[mob.name] then kind = 'dangerous' end
		if mob.flight_master or data and data[1] == 'flightmaster' then kind = nil end
	end
	if not kind and unitscan.settings.targets[strupper(mob.name)] then kind = 'custom' end
	return kind, level
end

-- Everything that can be decided without seeing the mob.
function rules.wanted(name, kind, level, neutral)
	local settings = unitscan.settings
	if unitscan.is_muted(name) then return false end
	if settings.targets[strupper(name)] and settings.alert.custom then return true end
	if not kind or not settings.alert[kind] then return false end

	local rare = kind == 'rare' or kind == 'rareelite'
	if neutral and not rare then return false end
	if settings.dungeon_only_rares and not rare and IsInInstance() then return false end

	if kind ~= 'boss' and level then
		local limit = rare and settings.limit.rare or settings.limit.elite
		if limit < unitscan.NEVER and UnitLevel('player') - level > limit then return false end
	end
	return true
end

-- Returns 'alert', 'inactive' (dead or not attackable, may change) or 'ignore'.
function rules.check(mob)
	mob.kind, mob.real_level = rules.classify(mob)
	if mob.pet or not rules.wanted(mob.name, mob.kind, mob.real_level, mob.neutral) then return 'ignore' end
	if not mob.player and (mob.dead or not mob.attackable) then return 'inactive' end
	local last = last_alert[strupper(mob.name)]
	if last and GetTime() - last < REPEAT_DELAY then return 'ignore' end
	last_alert[strupper(mob.name)] = GetTime()
	return 'alert'
end

-- Type of a unit that would set off the alarm now, for the hover sound. Unlike
-- check, this has no repeat delay and does not change it.
function rules.danger(unit)
	local mob = rules.read_unit(unit)
	if not mob.name or mob.player or mob.pet or mob.dead or not mob.attackable then return nil end
	local kind, level = rules.classify(mob)
	if rules.wanted(mob.name, kind, level, mob.neutral) then return kind end
end

-- Names for the backup scan in the current zone.
function rules.scan_names()
	local names, seen = {}, {}
	local function add(name, kind, level)
		local key = strupper(name)
		if not seen[key] and rules.wanted(name, kind, level) then
			seen[key] = true
			tinsert(names, name)
		end
	end
	for name in pairs(unitscan.settings.targets) do add(name, 'custom') end
	local zone = GetZoneText() or ''
	local mobs = unitscan_mobdata and (unitscan_mobdata[zone] or unitscan_mobdata['The ' .. zone])
	for name, data in pairs(mobs or {}) do add(name, data[1], data[2]) end
	for name in pairs(zone_list) do
		local data = rules.lookup(name)
		add(name, data and data[1] or 'dangerous', data and data[2])
	end
	return names
end
