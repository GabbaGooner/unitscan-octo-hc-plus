-- Start-up and slash commands.
local frame = CreateFrame('Frame')
frame:RegisterEvent('VARIABLES_LOADED')
frame:SetScript('OnEvent', function()
	unitscan.load_settings()
	unitscan.alert.load()
	unitscan.detection.start()
end)

local function print_names(title, names)
	sort(names)
	unitscan.print(title)
	for _, name in ipairs(names) do unitscan.print('  ' .. name) end
end

local function list()
	local own, zone = {}, {}
	for name in pairs(unitscan.settings.targets) do tinsert(own, name) end
	for name in pairs(unitscan_zonetargets or {}) do tinsert(zone, name) end
	print_names('Your own list:', own)
	print_names('Dangerous mobs in this zone, besides all elites, rares and bosses:', zone)
	unitscan.print('Type /unitscan config for settings, /unitscan ignored for muted mobs.')
end

local function toggle_target(name)
	local targets = unitscan.settings.targets
	local key = strupper(name)
	if targets[key] then
		targets[key] = nil
		unitscan.print('- ' .. key)
	else
		targets[key] = true
		unitscan.print('+ ' .. key)
		unitscan.detection.recheck(name)
	end
end

SLASH_UNITSCAN1 = '/unitscan'
function SlashCmdList.UNITSCAN(parameter)
	local _, _, name = strfind(parameter, '^%s*(.-)%s*$')
	local command = strlower(name)
	if name == '' then
		list()
	elseif command == 'config' then
		unitscan.menu.open('Alerts')
	elseif command == 'ignored' then
		unitscan.menu.open('Muted')
	elseif command == 'debug' then
		UnitscanDB.debug = not UnitscanDB.debug or nil
		unitscan.print('Debug messages ' .. (UnitscanDB.debug and 'on' or 'off'))
	else
		toggle_target(name)
	end
end

SLASH_UNITSCANTARGET1 = '/unitscantarget'
function SlashCmdList.UNITSCANTARGET()
	unitscan.alert.target_last()
end
