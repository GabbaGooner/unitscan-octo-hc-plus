-- Finds mobs: Nampower unit events first, TargetByName as a backup.
unitscan.detection = {}
local detection = unitscan.detection

local EVENTS = {
	'UNIT_PORTRAIT_UPDATE_GUID', -- fires when a mob loads, even if it stands still
	'UNIT_NAME_UPDATE_GUID',     -- usually first right after login
	'UNIT_FLAGS_GUID',
	'UNIT_COMBAT_GUID',
}
local NAME_TIMEOUT = 5     -- seconds to wait for the server to send a name
local SCAN_INTERVAL = 5    -- backup scan with Nampower
local SCAN_INTERVAL_OLD = 1 -- without Nampower the scan is all we have
local SEEN_BACKOFF = 15    -- without Nampower: pause for a name after finding it
local INACTIVE_BACKOFF = 60

local has_nampower = unitscan.mods.nampower
local frame = CreateFrame('Frame')
local tracked = {}  -- guid -> { key, inactive }
local pending = {}  -- guid -> GetTime() of the event
local queue = {}    -- pending guids in the order they arrived
local names = {}    -- upper case name -> number of tracked mobs
local backoff = {}  -- upper case name -> GetTime() when to scan again
local last_seen = {} -- upper case name -> GetTime(), without Nampower
local next_tick, next_scan = 0, 0
local attacking, shooting, running

local function name_known(name)
	return name and name ~= '' and name ~= UNKNOWNOBJECT and name ~= UKNOWNBEING
end

local function enqueue(guid)
	if pending[guid] then return end
	pending[guid] = GetTime()
	tinsert(queue, guid)
end

local function forget(guid)
	local key = tracked[guid].key
	names[key] = names[key] > 1 and names[key] - 1 or nil
	tracked[guid] = nil
end

local function track(guid, mob, source)
	local key = strupper(mob.name)
	local entry = tracked[guid]
	if not entry then
		entry = { key = key }
		tracked[guid] = entry
		names[key] = (names[key] or 0) + 1
	end
	local result = unitscan.rules.check(mob)
	entry.inactive = result == 'inactive'
	if result == 'alert' then
		unitscan.alert.show(mob, guid)
	else
		unitscan.alert.still_here(mob, guid)
	end
	if not mob.player then
		unitscan.debug(source .. ' ' .. mob.name .. ' ' .. guid .. ' ' .. (mob.kind or 'normal') .. ' ' .. result)
	end
end

local function on_guid_event(guid)
	if type(guid) ~= 'string' then return end
	local entry = tracked[guid]
	if not entry or entry.inactive and event == 'UNIT_FLAGS_GUID' then enqueue(guid) end
end

local function process_pending()
	if not queue[1] then return end
	local guids = queue
	queue = {}
	for _, guid in ipairs(guids) do
		local since = pending[guid]
		if name_known(UnitName(guid)) then
			pending[guid] = nil
			track(guid, unitscan.rules.read_unit(guid), 'event')
		elseif GetTime() - since > NAME_TIMEOUT then
			pending[guid] = nil -- the next event tries again
		else
			tinsert(queue, guid)
		end
	end
end

local function forget_unloaded()
	for guid in pairs(tracked) do
		if not UnitExists(guid) then forget(guid) end
	end
end

-- The mob is the current target while this runs.
local function on_scan_hit()
	local mob = unitscan.rules.read_unit('target')
	local key = strupper(mob.name)
	if has_nampower then
		local guid = GetUnitGUID('target')
		if guid and not tracked[guid] then track(guid, mob, 'backup scan') end
		return
	end
	local now = GetTime()
	local still_here = last_seen[key] and now - last_seen[key] < SEEN_BACKOFF * 2
	last_seen[key] = now
	backoff[key] = now + SEEN_BACKOFF
	if still_here then
		unitscan.alert.still_here(mob)
	elseif unitscan.rules.check(mob) == 'alert' then
		unitscan.alert.show(mob)
	else
		last_seen[key] = nil
		backoff[key] = now + INACTIVE_BACKOFF
	end
end

local function nothing() end

local function scan()
	local play_sound, show_error = PlaySound, UIErrorsFrame_OnEvent
	PlaySound, UIErrorsFrame_OnEvent = nothing, nothing
	local now = GetTime()
	local before = UnitName('target')
	detection.scanning = true -- the target switches below are not the player's
	for _, name in ipairs(unitscan.rules.scan_names()) do
		local key = strupper(name)
		-- The current target's own name is skipped, or we could land on its twin.
		if not names[key] and not (backoff[key] and backoff[key] > now)
			and not (before and strupper(before) == key) then
			TargetByName(name, true)
			local found = UnitName('target')
			if found and strupper(found) == key then
				on_scan_hit()
				if before then TargetLastTarget() else ClearTarget() end
			end
		end
	end
	detection.scanning = false
	PlaySound, UIErrorsFrame_OnEvent = play_sound, show_error
end

local function can_scan()
	return not attacking and not shooting and not UnitAffectingCombat('player')
		and not UnitIsDeadOrGhost('player')
end

function detection.start()
	running = true
	next_scan = GetTime() + 2
	if not has_nampower then
		unitscan.print('Nampower was not found. Using the old scan: it switches your target and cannot warn you in combat.')
	end
end

-- Scan soon, for example after the zone changed.
function detection.scan_soon()
	backoff = {}
	next_scan = math.min(next_scan, GetTime() + 1)
end

-- Look again at mobs of this name that are already around.
function detection.recheck(name)
	local key = strupper(name)
	for guid, entry in pairs(tracked) do
		if entry.key == key then enqueue(guid) end
	end
	detection.scan_soon()
end

frame:SetScript('OnEvent', function()
	if event == 'PLAYER_ENTER_COMBAT' then attacking = true
	elseif event == 'PLAYER_LEAVE_COMBAT' then attacking = false
	elseif event == 'START_AUTOREPEAT_SPELL' then shooting = true
	elseif event == 'STOP_AUTOREPEAT_SPELL' then shooting = false
	elseif strfind(event, '_GUID$') then on_guid_event(arg1)
	else
		unitscan.rules.load_zone()
		if running then detection.scan_soon() end
	end
end)
for _, name in ipairs {
	'PLAYER_ENTER_COMBAT', 'PLAYER_LEAVE_COMBAT', 'START_AUTOREPEAT_SPELL', 'STOP_AUTOREPEAT_SPELL',
	'PLAYER_ENTERING_WORLD', 'ZONE_CHANGED_NEW_AREA', 'MINIMAP_ZONE_CHANGED',
} do frame:RegisterEvent(name) end
if has_nampower then
	for _, name in ipairs(EVENTS) do frame:RegisterEvent(name) end
end

frame:SetScript('OnUpdate', function()
	if not running then return end
	process_pending()
	local now = GetTime()
	if now >= next_tick then
		next_tick = now + 1
		forget_unloaded()
	end
	if now >= next_scan and can_scan() then
		next_scan = now + (has_nampower and SCAN_INTERVAL or SCAN_INTERVAL_OLD)
		scan()
	end
end)
