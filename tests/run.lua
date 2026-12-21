-- Offline tests. Run from the addon folder: lua tests/run.lua
-- Every test starts a fresh copy of the addon in its own Lua process.
local tests, order = {}, {}
local function test(name, run) tests[name] = run; table.insert(order, name) end

local wow
local function start(options)
	options = options or {}
	if options.nampower == nil then options.nampower = true end
	wow = dofile('tests/wow.lua')
	wow.start(options)
end
local function equal(actual, expected)
	if actual ~= expected then
		error('expected "' .. tostring(expected) .. '", got "' .. tostring(actual) .. '"', 2)
	end
end
local function distance_text(name)
	local frame = wow.widget(name)
	local text = frame and frame.distance and frame.distance.text_value
	if text and text ~= '' then return text end
end
local function distance_color(name) return table.concat(wow.widget(name).distance.color, ',') end
local function near(a, b)
	if not a or math.abs(a - b) > .001 then error('expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end
end
local function arrow_rotation(name)
	local arrow = wow.widget(name).arrow
	if arrow and arrow.shown then return arrow.rotation end
end
local function visible_widget(name) return wow.widget(name) end
local function elite(name, level) return { name = name, level = level or 55, rank = 'elite' } end
local function rare(name, level) return { name = name, level = level or 55, rank = 'rare' } end

test('elite, rare and rare-elite alert; normal mobs do not', function()
	start()
	wow.spawn('0x1', elite('Some Elite')); wow.spawn('0x2', rare('Some Rare'))
	wow.spawn('0x3', { name = 'Some Rare-Elite', level = 55, rank = 'rareelite' })
	wow.spawn('0x4', { name = 'Boar', level = 55 })
	wow.run(1)
	equal(wow.alerts(), 'Some Rare-Elite, Some Rare, Some Elite')
end)
test('friendly, dead, pets and players stay silent', function()
	start()
	wow.spawn('0x1', { name = 'Guard', level = 55, rank = 'elite', friendly = true })
	wow.spawn('0x2', { name = 'Corpse', level = 55, rank = 'elite', dead = true })
	wow.spawn('0x3', { name = 'Pet', level = 55, rank = 'elite', pet = true })
	wow.spawn('0x4', { name = 'Other Player', level = 60, player = true })
	wow.run(1)
	equal(wow.alerts(), '')
end)
test('flight masters stay silent unless they are on the own list', function()
	start()
	wow.spawn('0x1', { name = 'Unlisted', level = 55, rank = 'elite', npc_flags = 11 })
	wow.spawn('0x2', elite('Dungar Longdrink')); wow.spawn('0x3', { name = 'Vendor', level = 55, rank = 'elite', npc_flags = 4 })
	wow.run(1); equal(wow.alerts(), 'Vendor')
	unitscan.mute('Dungar Longdrink'); SlashCmdList.UNITSCAN('ignored'); unitscan.unmute('Dungar Longdrink')
	SlashCmdList.UNITSCAN('Dungar Longdrink'); wow.run(1); equal(wow.alerts(), 'Dungar Longdrink, Vendor')
end)
test('without Nampower flight masters are known from the database', function()
	start { nampower = false }
	wow.zone = 'Stormwind City'; wow.spawn('0x1', elite('Dungar Longdrink'), true); wow.run(10)
	equal(wow.alerts(), ''); equal(wow.switches, 0)
end)
test('a mob that becomes attackable later alerts', function()
	start()
	wow.spawn('0x1', { name = 'Sleeper', level = 55, rank = 'elite', friendly = true }); wow.run(1)
	wow.units['0x1'].friendly = nil
	wow.fire('UNIT_FLAGS_GUID', '0x1'); wow.run(1)
	equal(wow.alerts(), 'Sleeper')
end)
test('waits for the name', function()
	start()
	local mob = elite('Slow Name'); mob.named = false
	wow.spawn('0x1', mob); wow.run(2); equal(wow.alerts(), '')
	mob.named = nil; wow.run(1); equal(wow.alerts(), 'Slow Name')
end)
test('works in combat without touching the target', function()
	start()
	wow.spawn('0x1', { name = 'Boar', level = 55 }); wow.target = '0x1'
	wow.combat = true; wow.run(1)
	local switches = wow.switches
	wow.spawn('0x2', rare('Patrol')); wow.run(20)
	equal(wow.alerts(), 'Patrol'); equal(wow.switches, switches); equal(wow.target, '0x1')
end)
test('the backup scan finds a listed mob without an event and restores the target', function()
	start()
	wow.spawn('0x1', { name = 'Boar', level = 55 }); wow.target = '0x1'
	wow.spawn('0x2', rare('Magister Hawkhelm', 52), true); wow.run(7)
	equal(wow.alerts(), 'Magister Hawkhelm'); equal(wow.target, '0x1')
	local switches = wow.switches
	wow.run(30); equal(wow.switches, switches)
end)
test('the backup scan leaves no target behind', function()
	start()
	wow.spawn('0x2', rare('Magister Hawkhelm', 52), true); wow.run(7)
	equal(wow.alerts(), 'Magister Hawkhelm'); equal(wow.target, nil)
end)
test('level limits differ for elites and rares', function()
	start()
	wow.spawn('0x1', elite('Low Elite', 49)); wow.spawn('0x2', elite('Edge Elite', 50)); wow.spawn('0x3', rare('Low Rare', 5))
	wow.run(1); equal(wow.alerts(), 'Low Rare, Edge Elite')
end)
test('dungeons only alert for rares and the own list', function()
	start()
	SlashCmdList.UNITSCAN('My Boss')
	wow.instance = true
	wow.spawn('0x1', elite('Trash')); wow.spawn('0x2', rare('Dungeon Rare'))
	wow.spawn('0x3', { name = 'Raid Boss', level = -1, rank = 'worldboss' }); wow.spawn('0x4', elite('My Boss'))
	wow.run(1); equal(wow.alerts(), 'Dungeon Rare, My Boss')
end)
test('?? is a boss at 60, but an elite with its real level below that', function()
	start()
	wow.spawn('0x1', { name = 'Cliff Breaker', level = -1, rank = 'elite' }); wow.run(1)
	equal(unitscan.rules.classify(unitscan.rules.read_unit('0x1')), 'boss')
	wow.units.player.level = 20
	local kind, level = unitscan.rules.classify(unitscan.rules.read_unit('0x1'))
	equal(kind, 'elite'); equal(level, 55)
end)
test('same name: again only after 90 seconds and a new load', function()
	start()
	wow.spawn('0x1', elite('Twin')); wow.run(1)
	wow.click('Mute', 'Twin'); unitscan.alert.close('Twin')
	wow.spawn('0x2', elite('Twin')); wow.run(1); equal(wow.alerts(), '')
	wow.run(100); equal(wow.alerts(), '')
	wow.spawn('0x3', elite('Twin')); wow.run(1); equal(wow.alerts(), 'Twin')
end)
test('timed mute ends, permanent mute stays', function()
	start()
	wow.spawn('0x1', elite('Caster')); wow.spawn('0x2', elite('Healer')); wow.run(1)
	wow.click('Mute', 'Caster'); wow.choose('15 minutes')
	wow.click('Mute', 'Healer'); wow.choose('Until I turn it back on')
	equal(wow.alerts(), '')
	wow.despawn('0x1'); wow.despawn('0x2'); wow.run(100)
	wow.spawn('0x3', elite('Caster')); wow.run(1); equal(wow.alerts(), '')
	wow.clock = wow.clock + 16 * 60
	wow.spawn('0x4', elite('Caster')); wow.spawn('0x5', elite('Healer')); wow.run(1)
	equal(wow.alerts(), 'Caster')
	SlashCmdList.UNITSCAN('ignored'); wow.click('Unmute')
	equal(unitscan.is_muted('Healer'), false)
end)
test('a camp plays one sound, a rare right after it plays its own', function()
	start()
	wow.spawn('0x1', elite('A')); wow.spawn('0x2', elite('B')); wow.run(1); wow.spawn('0x3', elite('C')); wow.run(1)
	equal(#wow.sounds, 1)
	wow.spawn('0x4', rare('R')); wow.run(1)
	equal(#wow.sounds, 2); equal(string.find(wow.sounds[2], 'wardrum') ~= nil, true)
end)
test('cards close 30 seconds after the mob is gone', function()
	start()
	wow.spawn('0x1', elite('Gone')); wow.run(60); equal(wow.alerts(), 'Gone')
	wow.despawn('0x1'); wow.run(20); equal(wow.alerts(), 'Gone')
	wow.run(15); equal(wow.alerts(), '')
end)
test('shows three cards or four rows, rares first', function()
	start()
	wow.spawn('0x1', rare('R')); wow.run(.5)
	for i = 2, 6 do wow.spawn('0x' .. i, elite('E' .. i)); wow.run(.5) end
	equal(wow.alerts(), 'R, E6, E5')
	unitscan.settings.layout = 'rows'; unitscan.alert.refresh()
	equal(wow.alerts(), 'R, E6, E5, E4')
end)
test('clicking a card targets that exact mob', function()
	start()
	wow.spawn('0x1', elite('Twin')); wow.run(1); wow.spawn('0x2', elite('Twin')); wow.run(1)
	SlashCmdList.UNITSCANTARGET(); equal(wow.target, '0x1')
end)
test('without Nampower the old scan works, warns once and does not repeat', function()
	start { nampower = false }
	wow.spawn('0x1', rare('Magister Hawkhelm', 52), true); wow.run(3)
	equal(wow.alerts(), 'Magister Hawkhelm'); equal(wow.target, nil)
	wow.run(200); equal(#wow.sounds, 1)
end)
test('settings per character, shared settings and copying', function()
	start { db = { characters = { ['Alt - OctoWoW'] = { muted = { ['OLD MOB'] = true }, limit = { elite = 3 } } } } }
	equal(unitscan.settings.limit.elite, 10)
	unitscan.copy_from('Alt - OctoWoW')
	equal(unitscan.settings.limit.elite, 3); equal(unitscan.is_muted('Old Mob'), true); equal(unitscan.settings.flash, true)
	unitscan.settings.limit.elite = 7
	equal(UnitscanDB.characters['Alt - OctoWoW'].limit.elite, 3)
	unitscan.set_shared(true); unitscan.settings.limit.elite = 1
	unitscan.set_shared(false); equal(unitscan.settings.limit.elite, 7)
end)
test('unmuting or listing a mob that is already nearby alerts', function()
	start()
	wow.spawn('0x1', elite('Near')); wow.spawn('0x2', { name = 'Boar', level = 55 }); wow.run(1)
	wow.click('Mute', 'Near'); wow.choose('8 hours'); wow.run(100); equal(wow.alerts(), '')
	SlashCmdList.UNITSCAN('ignored'); wow.click('Unmute'); wow.run(1); equal(wow.alerts(), 'Near')
	SlashCmdList.UNITSCAN('boar'); wow.run(1)
	equal(wow.alerts(), 'Boar, Near')
end)
test('leaves the data of the original unitscan alone and warns about it', function()
	local targets, zone = { ['OLD NAME'] = true }, { ['Their Mob'] = true }
	unitscan_targets, unitscan_zonetargets = targets, zone
	start { loaded = 'unitscan-turtle-hc' }
	wow.fire('MINIMAP_ZONE_CHANGED'); wow.run(10)
	equal(unitscan_targets, targets); equal(unitscan_zonetargets, zone)
	equal(string.find(table.concat(wow.chat, ' '), 'also running') ~= nil, true)
end)
test('normal mobs on the zone list alert as dangerous', function()
	start()
	local name
	for _, listed in ipairs(unitscan.rules.zone_names()) do
		if not unitscan.rules.lookup(listed) then name = listed end
	end
	wow.spawn('0x1', { name = name, level = 55 }); wow.run(1)
	equal(wow.alerts(), name)
end)
local function info_text() return _G.unitscan_info.body.text_value end
test('the Info button shows facts, rating and dangers of that mob', function()
	start()
	wow.spawn('0xF1300019F6000001', { name = 'Monnos the Elder', level = 54, rank = 'rareelite' }); wow.run(1)
	wow.click('Info', 'Monnos the Elder')
	local text = info_text()
	for _, part in ipairs { 'Health:|r 9,038', 'Much stronger', '2.3x health and 2.6x damage', 'Watch out for: stun, knockback',
		'War Stomp (stun, knockback)', 'stunning them for 5 sec', 'cooldown 20 seconds', 'Trample', 'Source: OctoWoW database' } do
		equal(string.find(text, part, 1, true) ~= nil, true)
	end
	equal(_G.unitscan_info.name.text_value, 'Monnos the Elder'); equal(_G.unitscan_info.model.unit_value, '0xF1300019F6000001')
end)
test('the rows layout has a small info button', function()
	start(); unitscan.settings.layout = 'rows'
	wow.spawn('0x1', rare('Magister Hawkhelm', 52)); wow.run(1)
	wow.click('i', 'Magister Hawkhelm'); equal(string.find(info_text(), 'Multi%-Shot') ~= nil, true)
end)
test('missing abilities are called possibly incomplete, not harmless', function()
	start(); SlashCmdList.UNITSCAN('info 7:XT')
	equal(string.find(info_text(), 'may be incomplete', 1, true) ~= nil, true)
	equal(string.find(info_text(), 'Watch out', 1, true), nil)
end)
test('the GUID picks the right mob when names repeat', function()
	start()
	unitscan_mobinfo[1] = { 'Twin', 'elite', 'Beast', 10, 10, 100, 100, 1, 2, 0, 1, 1, '', {} }
	unitscan_mobinfo[2] = { 'Twin', 'rare', 'Beast', 50, 50, 9000, 9000, 1, 2, 0, 1, 1, '', {} }
	equal(unitscan.info.find('Twin')[5], 50)
	equal(unitscan.info.find('Twin', '0xF130000001000005')[5], 10)
	equal(unitscan.info.find('Twin', '0xF130000099000005')[5], 50)
end)
test('each danger is listed once', function()
	start()
	unitscan_spells[1] = { 'Bash', '', '', 'stun' }; unitscan_spells[2] = { 'Stomp', '', '', 'stun, fear' }
	equal(unitscan.info.dangers { 'Mob', 'elite', '', 1, 1, 1, 1, 1, 1, 0, 1, 1, '', { 1, 2 } }, 'stun, fear')
end)
test('the data tags heals, polymorphs, triggered stuns, poisons and disarms', function()
	start()
	for id, tags in pairs { [1026] = 'heal', [851] = 'polymorph', [8716] = 'stun', [3358] = 'heal, poison', [6713] = 'disarm',
		[20989] = 'sleep', [17820] = 'less healing', [15744] = '' } do
		equal(unitscan_spells[id][4], tags)
	end
end)
test('/unitscan info: target, name, unknown name and no target', function()
	start()
	SlashCmdList.UNITSCAN('info'); equal(string.find(wow.chat[#wow.chat], 'Target a mob') ~= nil, true)
	SlashCmdList.UNITSCAN('info Nobody Here'); equal(string.find(wow.chat[#wow.chat], 'No info about') ~= nil, true)
	wow.spawn('0x1', elite('Azuregos', 63)); wow.target = '0x1'
	SlashCmdList.UNITSCAN('info'); equal(string.find(info_text(), 'Extremely strong', 1, true) ~= nil, true)
	SlashCmdList.UNITSCAN('INFO fenros'); equal(_G.unitscan_info.name.text_value, 'Fenros')
end)
test('the Gilneas City dungeon has mob info, though no zone page lists it', function()
	start()
	local genn = unitscan.info.find('Genn Greymane'); equal(genn[5], 49); equal(genn[2], 'elite')
	equal(string.find(unitscan.info.dangers(unitscan.info.find('Packmaster Ragetooth')), 'fear', 1, true) ~= nil, true)
	equal(unitscan.info.find('Greymane Worker'), nil) -- normal mobs stay out, as everywhere
end)
test('draining health counts as a heal, reducing healing does not', function()
	start()
	for id, tags in pairs { [21551] = 'less healing', [17620] = 'heal', [7651] = 'heal', [10963] = 'heal', [6789] = 'fear, heal' } do
		equal(unitscan_spells[id][4], tags)
	end
end)
test('abilities the database misses can be added by hand', function()
	start()
	equal(unitscan.info.dangers(unitscan.info.find('Genn Greymane')), 'heal, less healing, fear')
	SlashCmdList.UNITSCAN('info Genn Greymane')
	equal(string.find(_G.unitscan_info.body.text_value, 'not in the OctoWoW database', 1, true) ~= nil, true)
end)
test('every mob in the data opens without errors', function()
	start()
	for _, data in pairs(unitscan_mobinfo) do
		for _, id in ipairs(data[14]) do assert(unitscan_spells[id], data[1] .. ' uses a missing spell ' .. id) end
		unitscan.info.describe(data)
	end
end)
test('the info window shrinks to short text and scrolls only long text', function()
	start()
	unitscan_mobinfo[999001] = { 'Short Mob', 'elite', '', 10, 10, 100, 100, 5, 5, 0, 1, 1, '', {} }
	local many = {}
	for id in pairs(unitscan_spells) do tinsert(many, id); if table.getn(many) == 30 then break end end
	unitscan_mobinfo[999002] = { 'Long Mob', 'elite', '', 10, 10, 100, 100, 5, 5, 0, 1, 1, '', many }
	unitscan.info.open('Short Mob')
	local short = _G.unitscan_info.height
	equal(short < 430, true); equal(_G.unitscan_info_scrollScrollBar.shown, false)
	unitscan.info.open('Long Mob')
	equal(_G.unitscan_info.height, 430); equal(_G.unitscan_info_scrollScrollBar.shown, true)
	unitscan.info.open('Short Mob')
	equal(_G.unitscan_info.height, short); equal(_G.unitscan_info_scrollScrollBar.shown, false)
end)
test('every page of the settings window opens and test alerts show', function()
	start()
	SlashCmdList.UNITSCAN('config')
	for _, tab in ipairs { 'Sounds', 'Display', 'Muted', 'Profile', 'Alerts' } do wow.click(tab) end
	wow.click('Sounds'); wow.click('Play'); equal(#wow.sounds, 1)
	wow.click('Display'); wow.click('Show test alert'); wow.run(1)
	equal(wow.alerts(), 'Test rare, Test elite')
	SlashCmdList.UNITSCAN(''); SlashCmdList.UNITSCAN('debug')
end)

test('the settings are grouped into five tabs', function()
	start { nampower = false }
	SlashCmdList.UNITSCAN('config')
	for _, tab in ipairs { 'Alerts', 'Sounds', 'Display', 'Muted', 'Profile' } do wow.click(tab) end
	wow.click('Sounds'); equal(wow.has_text('Sound when I hover a dangerous mob'), true)
	equal(wow.has_text('Needs ClassicAPI: install it from the OctoWoW launcher.'), true)
	wow.click('Play'); equal(#wow.sounds, 1)
	wow.click('Display'); equal(wow.count_text('Needs Nampower: install it from the OctoWoW launcher.'), 3)
	wow.click('Show test alert'); wow.run(1); equal(wow.alerts(), 'Test rare, Test elite')
	wow.click('Alerts'); equal(wow.has_text('Sound when I hover a dangerous mob'), false)
end)
test('the alarm volume slider sets the volume', function()
	start()
	SlashCmdList.UNITSCAN('config'); wow.click('Sounds')
	_G.unitscan_menu_alarm_volume:SetValue(.5); equal(unitscan.settings.alarm_volume, .5)
	equal(wow.has_text('Alarm volume: 50%'), true)
end)

test('optional mods are detected, a broken UnitXP counts as missing', function()
	start { unitxp = true, classicapi = true }
	equal(unitscan.mods.nampower, true); equal(unitscan.mods.unitxp, true); equal(unitscan.mods.classicapi, true)
	equal(unitscan.mods.missing_text('classicapi'), 'Needs ClassicAPI: install it from the OctoWoW launcher.')
	start { nampower = false, broken_unitxp = true }
	equal(unitscan.mods.nampower, false); equal(unitscan.mods.unitxp, false); equal(unitscan.mods.classicapi, false)
end)

test('cards show the distance, colored by how close the mob is', function()
	start { unitxp = true }
	wow.spawn('0x1', { name = 'Far', level = 55, rank = 'rare', x = 100, y = 0, z = 0 }); wow.run(1)
	equal(distance_text('Far'), '100 yd')
	wow.units['0x1'].x = 45; wow.run(1); equal(distance_color('Far'), '1,0.6,0.18')
	wow.units['0x1'].x = 20; wow.run(1); equal(distance_color('Far'), '1,0.25,0.2')
	wow.despawn('0x1'); wow.run(1)
	equal(distance_text('Far'), '20 yd'); equal(distance_color('Far'), '0.5,0.5,0.5')
end)
test('without UnitXP there is no distance and the setting is greyed out', function()
	start { db = { characters = { ['Tester - OctoWoW'] = { distance = true } } } }
	wow.spawn('0x1', rare('Near')); wow.run(1); equal(distance_text('Near'), nil)
	SlashCmdList.UNITSCAN('config'); wow.click('Display')
	equal(wow.has_text('Needs UnitXP: install it from the OctoWoW launcher.'), true)
end)
test('distance also needs Nampower', function()
	start { nampower = false, unitxp = true }
	SlashCmdList.UNITSCAN('config'); wow.click('Display')
	-- distance, arrow (ClassicAPI is missing too, but Nampower is named first) and the nameplate symbol
	equal(wow.count_text('Needs Nampower: install it from the OctoWoW launcher.'), 3)
end)
test('rows show the distance too', function()
	start { unitxp = true }; unitscan.settings.layout = 'rows'
	wow.spawn('0x1', { name = 'Row', level = 55, rank = 'rare', x = 10, y = 0, z = 0 }); wow.run(1)
	equal(distance_text('Row'), '10 yd')
end)
test('a reused card shows the distance of its new mob at once', function()
	start { unitxp = true }
	wow.spawn('0x1', { name = 'First', level = 55, rank = 'rare', x = 100, y = 0, z = 0 }); wow.run(1)
	unitscan.alert.close('First')
	wow.units['0x2'] = { name = 'Second', level = 55, rank = 'rare', x = 70, y = 0, z = 0 }
	unitscan.alert.show({ name = 'Second', kind = 'rare', real_level = 55 }, '0x2')
	equal(distance_text('Second'), '70 yd')
end)

test('bearing: ahead, left, behind and right', function()
	start()
	local b = unitscan.distance.bearing
	-- Positions as C_PlayerInfo.UnitPosition returns them: west first, north second.
	near(b(0, 0, 0, 10, 0), 0); near(b(0, 0, 10, 0, 0), math.pi / 2)
	near(b(0, 0, 0, -10, 0), math.pi); near(b(0, 0, -10, 0, 0), 3 * math.pi / 2)
	near(b(0, 0, 0, 10, math.pi / 2), 3 * math.pi / 2) -- facing west, mob north: to the right
	-- Measured in the game: facing 228 degrees with the mob ahead, at these positions.
	local px, py, mx, my = 0, 0, -math.sin(math.rad(48)), -math.cos(math.rad(48))
	near(b(px, py, mx, my, math.rad(228)), 0)
end)
test('the arrow follows the mob and ignores a replaced UnitPosition', function()
	start { unitxp = true, classicapi = true }
	UnitPosition = function() return 'broken' end -- SuperWoW's version has another shape
	wow.spawn('0x1', { name = 'North', level = 55, rank = 'rare', x = 50, y = 0, z = 0 }); wow.run(1)
	near(arrow_rotation('North'), 0)
	wow.facing = math.pi / 2; wow.run(1); near(arrow_rotation('North'), 3 * math.pi / 2)
	equal(table.concat(wow.widget('North').arrow.color, ','), '1,1,1')
	wow.despawn('0x1'); wow.run(1); near(arrow_rotation('North'), 3 * math.pi / 2)
	equal(table.concat(wow.widget('North').arrow.color, ','), '0.5,0.5,0.5')
end)
test('the arrow works in rows and without UnitXP, and the setting turns it off', function()
	start { classicapi = true }; unitscan.settings.layout = 'rows'
	wow.spawn('0x1', { name = 'Row', level = 55, rank = 'rare', x = 0, y = 50, z = 0 }); wow.run(1)
	near(arrow_rotation('Row'), math.pi / 2)
	unitscan.settings.arrow = false; wow.run(1); equal(arrow_rotation('Row'), nil)
end)
test('no facing keeps the last arrow direction instead of failing', function()
	start { classicapi = true }
	wow.spawn('0x1', { name = 'North', level = 55, rank = 'rare', x = 50, y = 0, z = 0 }); wow.run(1)
	GetPlayerFacing = function() end
	wow.run(1); near(arrow_rotation('North'), 0)
end)
test('without ClassicAPI only the distance shows and the arrow setting is greyed out', function()
	start { unitxp = true }
	wow.spawn('0x1', { name = 'North', level = 55, rank = 'rare', x = 50, y = 0, z = 0 }); wow.run(1)
	equal(arrow_rotation('North'), nil); equal(distance_text('North'), '50 yd')
	SlashCmdList.UNITSCAN('config'); wow.click('Display')
	equal(wow.count_text('Needs ClassicAPI: install it from the OctoWoW launcher.'), 1)
end)

test('hovering a dangerous mob plays the soft sound once per 30 seconds', function()
	start()
	wow.spawn('0x1', elite('Hovered')); wow.run(1); local before = #wow.sounds
	wow.hover('0x1'); equal(#wow.sounds, before + 1); equal(string.find(wow.sounds[#wow.sounds], 'uChatScrollButton') ~= nil, true)
	wow.hover('0x1'); wow.run(20); wow.hover('0x1'); equal(#wow.sounds, before + 1)
	wow.run(11); wow.hover('0x1'); equal(#wow.sounds, before + 2)
end)
test('hover follows mutes, level limit and dungeon rule, not the alert repeat', function()
	start()
	wow.spawn('0x1', elite('Muted')); wow.spawn('0x2', elite('Low', 40)); wow.spawn('0x3', { name = 'Boar', level = 55 })
	wow.spawn('0x5', { name = 'Friend', level = 55, rank = 'elite', friendly = true }); wow.run(1)
	unitscan.mute('Muted'); local before = #wow.sounds
	for _, guid in ipairs { '0x1', '0x2', '0x3', '0x5' } do wow.hover(guid) end
	equal(#wow.sounds, before)
	wow.instance = true; wow.spawn('0x4', elite('Trash')); wow.run(1); wow.hover('0x4'); equal(#wow.sounds, before)
end)
test('no hover sound in combat or when switched off', function()
	start()
	wow.spawn('0x1', elite('Fight')); wow.run(1); local before = #wow.sounds
	wow.combat = true; wow.hover('0x1'); equal(#wow.sounds, before)
	wow.combat = nil; unitscan.settings.hover = false; wow.hover('0x1'); equal(#wow.sounds, before)
end)
test('with ClassicAPI the hover sound uses the volume setting', function()
	start { classicapi = true }
	wow.spawn('0x1', elite('Quiet')); wow.run(1); unitscan.settings.hover_volume = .25
	wow.hover('0x1'); equal(wow.played[1].kit, 1115); equal(wow.played[1].volume, .25)
end)
test('hover falls back to the sound file when the kit plays nothing', function()
	start { classicapi = true, sound_fails = true }
	wow.spawn('0x1', elite('Quiet')); wow.run(1)
	local before = #wow.sounds
	wow.hover('0x1'); equal(#wow.sounds, before + 1)
end)
test('hover works with a partial ClassicAPI build', function()
	start { classicapi = true }
	C_Sound = nil
	wow.spawn('0x1', elite('Quiet')); wow.run(1)
	local before = #wow.sounds
	wow.hover('0x1'); equal(#wow.sounds, before + 1)
end)
test('without Nampower hover is limited by name', function()
	start { nampower = false }
	wow.units['0x1'] = elite('Named'); local before = #wow.sounds
	wow.hover('0x1'); wow.hover('0x1'); equal(#wow.sounds, before + 1)
end)
test('hover never touches the sound effects setting and has its own sound choice', function()
	start()
	wow.spawn('0x1', elite('Pinged')); wow.run(1) -- the alarm itself restarts the effects
	local touched
	function SetCVar() touched = true end
	unitscan.settings.hover_sound = 'ping'; wow.hover('0x1')
	equal(touched, nil); equal(string.find(wow.sounds[#wow.sounds], 'MapPing') ~= nil, true)
	unitscan.settings.hover_sound = 'none'; wow.run(31); local count = #wow.sounds; wow.hover('0x1'); equal(#wow.sounds, count)
end)
test('hover settings: volume slider is greyed out without ClassicAPI', function()
	start()
	SlashCmdList.UNITSCAN('config'); wow.click('Sounds')
	equal(wow.has_text('Needs ClassicAPI: install it from the OctoWoW launcher.'), true)
	equal(wow.has_text('Sound when I hover a dangerous mob'), true)
end)

test('nameplates of dangerous mobs get a colored symbol that follows plate reuse', function()
	start()
	wow.spawn('0x1', rare('Rare One')); wow.spawn('0x2', { name = 'Boar', level = 55 }); wow.run(1)
	local plate = wow.nameplate('0x1'); local other = wow.nameplate('0x2'); wow.run(1)
	equal(plate.unitscan_symbol.shown, true); equal(other.unitscan_symbol == nil or not other.unitscan_symbol.shown, true)
	plate.guid = '0x2'; wow.run(1); equal(plate.unitscan_symbol.shown, false)
	plate.guid = '0x1'; wow.run(1); equal(plate.unitscan_symbol.shown, true)
	unitscan.mute('Rare One'); wow.run(1); equal(plate.unitscan_symbol.shown, false)
end)
test('symbols are hidden when the setting is turned off', function()
	start()
	wow.spawn('0x1', rare('Rare One')); wow.run(1)
	local plate = wow.nameplate('0x1'); wow.run(1); equal(plate.unitscan_symbol.shown, true)
	unitscan.settings.nameplate = false; wow.run(1); equal(plate.unitscan_symbol.shown, false)
end)
test('without Nampower there are no symbols and the setting is greyed out', function()
	start { nampower = false }
	SlashCmdList.UNITSCAN('config'); wow.click('Display')
	equal(wow.has_text('Needs Nampower: install it from the OctoWoW launcher.'), true)
	local plate = wow.nameplate('0x1'); wow.run(1); equal(plate.unitscan_symbol, nil)
end)

test('the modern look uses flat boxes, also after switching while alerts show', function()
	start()
	wow.spawn('0x1', rare('Look')); wow.run(1)
	equal(visible_widget('Look').backdrop.edgeSize, 16)
	unitscan.settings.look = 'modern'; unitscan.alert.refresh()
	equal(visible_widget('Look').backdrop.edgeFile, [[Interface\BUTTONS\WHITE8X8]]); equal(wow.alerts(), 'Look')
	wow.spawn('0x2', elite('Pulse')); wow.run(2) -- a new alert pulses its border
	unitscan.settings.layout = 'rows'; unitscan.alert.refresh()
	equal(visible_widget('Pulse').backdrop.edgeFile, [[Interface\BUTTONS\WHITE8X8]]); equal(wow.alerts(), 'Look, Pulse')
	unitscan.settings.look = 'classic'; unitscan.alert.refresh()
	equal(visible_widget('Look').backdrop.edgeSize, 16); equal(wow.alerts(), 'Look, Pulse')
end)
test('every window opens in the modern look', function()
	start { db = { characters = { ['Tester - OctoWoW'] = { look = 'modern' } } } }
	SlashCmdList.UNITSCAN('config')
	for _, tab in ipairs { 'Sounds', 'Display', 'Muted', 'Profile', 'Alerts' } do wow.click(tab) end
	equal(_G.unitscan_settings.backdrop.edgeFile, [[Interface\BUTTONS\WHITE8X8]])
	SlashCmdList.UNITSCAN('info Fenros'); equal(_G.unitscan_info.backdrop.edgeFile, [[Interface\BUTTONS\WHITE8X8]])
	wow.click('Display'); wow.click('Show test alert'); wow.run(2); equal(wow.alerts(), 'Test rare, Test elite')
end)
test('the classic look leaves the templates alone', function()
	start()
	SlashCmdList.UNITSCAN('config'); wow.click('Display')
	equal(_G.unitscan_settings.backdrop.edgeSize, 32)
	equal(_G.unitscan_settingsTab1.backdrop, nil); equal(_G.unitscan_menu_layout.unitscan_bg, nil)
end)
test('changing the look asks for a reload of the windows', function()
	start()
	SlashCmdList.UNITSCAN('config'); wow.click('Display')
	equal(wow.has_text('Windows change after a reload.'), false)
	wow.open_menu(_G.unitscan_menu_look); wow.choose('Modern')
	equal(unitscan.settings.look, 'modern'); equal(wow.has_text('Windows change after a reload.'), true)
	wow.click('Reload'); equal(wow.reloads, 1)
	wow.open_menu(_G.unitscan_menu_look); wow.choose('Classic')
	equal(wow.has_text('Windows change after a reload.'), false)
end)

local MODERN_EDGE = [[Interface\BUTTONS\WHITE8X8]]
local function menu_labels()
	local labels = {}
	for _, item in ipairs(wow.menu) do tinsert(labels, item.text) end
	return table.concat(labels, ', ')
end
test('the look is automatic by default: modern with pfUI, classic without', function()
	start(); equal(unitscan.settings.look, 'auto'); equal(unitscan.style.modern(), false)
	start { loaded = 'pfUI' }; equal(unitscan.settings.look, 'auto'); equal(unitscan.style.modern(), true)
	SlashCmdList.UNITSCAN('config'); equal(_G.unitscan_settings.backdrop.edgeFile, MODERN_EDGE)
end)
test('a stored classic look becomes automatic once; a later choice sticks', function()
	start { db = { characters = { ['Tester - OctoWoW'] = { look = 'classic' }, ['Other - OctoWoW'] = { look = 'modern' } },
		use_shared = {}, shared = { look = 'classic' } } }
	equal(unitscan.settings.look, 'auto'); equal(UnitscanDB.characters['Other - OctoWoW'].look, 'modern')
	equal(UnitscanDB.shared.look, 'auto'); equal(UnitscanDB.look_migrated, true)
	start { db = { look_migrated = true, characters = { ['Tester - OctoWoW'] = { look = 'classic' } } }, loaded = 'pfUI' }
	equal(unitscan.settings.look, 'classic'); equal(unitscan.style.modern(), false)
	start(); equal(UnitscanDB.look_migrated, true) -- a new install never migrates later choices
end)
test('the look dropdown offers automatic, classic and modern', function()
	start(); SlashCmdList.UNITSCAN('config'); wow.click('Display')
	wow.open_menu(_G.unitscan_menu_look)
	equal(menu_labels(), 'Automatic (matches your UI), Classic, Modern')
	equal(_G.unitscan_menu_look.text_value, 'Automatic (matches your UI)')
end)
test('the reload notice follows the resolved look', function()
	start(); SlashCmdList.UNITSCAN('config'); wow.click('Display')
	wow.open_menu(_G.unitscan_menu_look); wow.choose('Classic')
	equal(wow.has_text('Windows change after a reload.'), false)
	wow.open_menu(_G.unitscan_menu_look); wow.choose('Modern')
	equal(wow.has_text('Windows change after a reload.'), true)
	wow.open_menu(_G.unitscan_menu_look); wow.choose('Automatic (matches your UI)')
	equal(wow.has_text('Windows change after a reload.'), false)
	start { loaded = 'pfUI' }; SlashCmdList.UNITSCAN('config'); wow.click('Display')
	wow.open_menu(_G.unitscan_menu_look); wow.choose('Classic')
	equal(wow.has_text('Windows change after a reload.'), true)
end)

local GOLD, RED = '1,0.82,0', '1,0.25,0.2'
local function target_button() return _G.unitscan_target_info end
local function label_color() local c = target_button().label.color; return c[1] .. ',' .. c[2] .. ',' .. c[3] end
test('the target info button opens the info window and is red for a dangerous ability', function()
	start()
	wow.spawn('0xF1300019F6000001', { name = 'Monnos the Elder', level = 54, rank = 'rareelite' }); TargetUnit('0xF1300019F6000001')
	equal(target_button():IsVisible(), true); equal(target_button().parent, TargetFrame); equal(label_color(), RED)
	wow.call(target_button(), 'OnEnter'); equal(GameTooltip.text_value, 'Mob info'); equal(GameTooltip.shown, true)
	wow.call(target_button(), 'OnLeave'); equal(GameTooltip.shown, false)
	wow.call(target_button(), 'OnClick')
	equal(_G.unitscan_info.name.text_value, 'Monnos the Elder'); equal(_G.unitscan_info.model.unit_value, 'target')
end)
test('the target info button is gold, never green, without a known danger', function()
	start(); wow.spawn('0x1', elite('7:XT', 50)); TargetUnit('0x1')
	equal(target_button():IsVisible(), true); equal(label_color(), GOLD)
end)
test('no button for players, pets, mobs without data or no target', function()
	start()
	wow.spawn('0x1', { name = 'Fenros', level = 60, player = true }); TargetUnit('0x1'); equal(target_button():IsVisible(), false)
	wow.spawn('0x2', { name = 'Fenros', level = 30, pet = true }); TargetUnit('0x2'); equal(target_button():IsVisible(), false)
	wow.spawn('0x3', { name = 'Boar', level = 55 }); TargetUnit('0x3'); equal(target_button():IsVisible(), false)
	wow.spawn('0x4', elite('Fenros', 32)); TargetUnit('0x4'); equal(target_button():IsVisible(), true)
	ClearTarget(); equal(target_button():IsVisible(), false)
end)
test('without Nampower the target info button finds the mob by name', function()
	start { nampower = false }
	wow.zone = 'Duskwood'; wow.spawn('0x1', elite('Fenros', 32), true); TargetUnit('0x1')
	equal(target_button():IsVisible(), true)
	wow.call(target_button(), 'OnClick'); equal(_G.unitscan_info.name.text_value, 'Fenros')
end)
test('the button follows the restored target after a backup scan', function()
	start()
	wow.spawn('0x1', elite('Fenros', 32)); TargetUnit('0x1')
	wow.spawn('0x2', rare('Magister Hawkhelm', 52), true); wow.run(7)
	equal(string.find(wow.alerts(), 'Magister Hawkhelm', 1, true) ~= nil, true); equal(wow.target, '0x1')
	equal(target_button():IsVisible(), true); equal(label_color(), RED) -- Fenros has a root
	wow.call(target_button(), 'OnClick'); equal(_G.unitscan_info.name.text_value, 'Fenros')
end)
test('with pfUI the button sits on pfTarget in the modern look, even when pfTarget comes late', function()
	start { loaded = 'pfUI', pftarget = true }
	wow.spawn('0x1', elite('Fenros', 32)); TargetUnit('0x1')
	equal(target_button().parent, pfTarget); equal(target_button().backdrop.edgeFile, MODERN_EDGE)
end)
test('pfUI without its target frame puts the button on Blizzard\'s frame, still modern', function()
	start { loaded = 'pfUI' }
	wow.spawn('0x1', elite('Fenros', 32)); TargetUnit('0x1')
	equal(target_button().parent, TargetFrame); equal(target_button().backdrop.edgeFile, MODERN_EDGE)
end)
local function textures_of(frame)
	local found = {}
	for _, o in ipairs(wow.all(function(o) return o.parent == frame and o.texture end)) do found[o.texture] = true end
	return found
end
test('the classic button is a gold ring on the left end of the name bar', function()
	start(); wow.spawn('0x1', elite('Fenros', 32)); TargetUnit('0x1')
	local button = target_button()
	equal(button.backdrop, nil)
	local textures = textures_of(button)
	equal(textures['Interface\\Minimap\\MiniMap-TrackingBorder'], true)
	equal(textures['Interface\\AddOns\\unitscan-octo-hc-plus\\disc'], true)
	equal(button.anchor[1], 'RIGHT'); equal(button.anchor[2], TargetFrameNameBackground); equal(button.anchor[3], 'LEFT')
	assert(io.open('disc.tga'), 'disc.tga is missing'):close()
end)
test('without the name bar the button falls back to the top left of the frame', function()
	start { no_name_bar = true }
	wow.spawn('0x1', elite('Fenros', 32)); TargetUnit('0x1')
	equal(target_button().anchor[2], TargetFrame); equal(target_button().anchor[1], 'TOPLEFT')
end)
test('pfUI installed as pfUI-master also picks the modern look', function()
	start { loaded = 'pfUI-master' }; equal(unitscan.style.modern(), true)
end)
test('on pfTarget the button stays clear of the combo points at its top right', function()
	start { loaded = 'pfUI', pftarget = true }
	wow.spawn('0x1', elite('Fenros', 32)); TargetUnit('0x1')
	local anchor = target_button().anchor
	equal(anchor[2], pfTarget); equal(anchor[1], 'TOPRIGHT'); equal(anchor[3], 'TOPLEFT')
end)
test('the button takes the strata of the frame it sits on', function()
	start(); wow.spawn('0x1', elite('Fenros', 32)); TargetUnit('0x1')
	equal(target_button().strata, 'LOW')
	start { loaded = 'pfUI', pftarget = true }; wow.spawn('0x1', elite('Fenros', 32)); TargetUnit('0x1')
	equal(target_button().strata, 'BACKGROUND')
end)
test('the target info setting is on the Display tab and hides the button at once', function()
	start()
	wow.spawn('0x1', elite('Fenros', 32)); TargetUnit('0x1')
	SlashCmdList.UNITSCAN('config'); wow.click('Display')
	equal(wow.has_text('Info button on the target frame'), true); equal(unitscan.settings.target_info, true)
	unitscan.settings.target_info = false; unitscan.targetinfo.update()
	equal(target_button():IsVisible(), false)
end)

local function glow() return _G.unitscan_target_glow end
local function glowing() return glow() ~= nil and glow():IsVisible() end
local function monnos(guid)
	wow.spawn(guid or '0xF1300019F6000001', { name = 'Monnos the Elder', level = 54, rank = 'rareelite' })
	return guid or '0xF1300019F6000001'
end
test('targeting a dangerous mob makes the target frame glow red twice', function()
	start(); TargetUnit(monnos())
	equal(glowing(), true); equal(glow().parent, TargetFrame); equal(glow().texture.color[1], 1)
	wow.run(.4); equal(glow().alpha > .9, true)
	wow.run(.35); equal(glow().alpha < .3, true) -- the dip between the pulses, sampled in 0.1 s steps
	wow.run(.4); equal(glow().alpha > .9, true)
	wow.run(.5); equal(glowing(), false)
end)
test('no glow for mobs without a known danger, players, or with the setting off', function()
	start(); wow.spawn('0x1', elite('7:XT', 50)); TargetUnit('0x1'); equal(glowing(), false)
	wow.spawn('0x2', { name = 'Monnos the Elder', level = 60, player = true }); TargetUnit('0x2'); equal(glowing(), false)
	unitscan.settings.target_glow = false; TargetUnit(monnos()); equal(glowing(), false)
end)
test('the glow works with the info button turned off', function()
	start(); unitscan.settings.target_info = false; TargetUnit(monnos()); equal(glowing(), true)
end)
test('no glow in combat, and none after it', function()
	start(); wow.combat = true; TargetUnit(monnos()); equal(glowing(), false)
	wow.combat = nil; wow.run(2); equal(glowing(), false)
end)
test('the same name glows once per 30 seconds', function()
	start(); TargetUnit(monnos()); wow.run(2); ClearTarget()
	TargetUnit(monnos('0xF1300019F6000002')); equal(glowing(), false)
	ClearTarget(); wow.run(29)
	TargetUnit(monnos()); equal(glowing(), true)
end)
test('the backup scan and repeated target events never glow', function()
	start(); TargetUnit(monnos()); wow.run(31) -- past the 30 seconds, so only the guards stop a second glow
	wow.spawn('0x2', rare('Magister Hawkhelm', 52), true)
	wow.run(7) -- the scan switches to Hawkhelm and back to Monnos
	equal(string.find(wow.alerts(), 'Magister Hawkhelm', 1, true) ~= nil, true); equal(wow.target, '0xF1300019F6000001')
	wow.fire('PLAYER_TARGET_CHANGED') -- a late event for the same target
	equal(glow().show_count, 1)
end)
test('the glow stops when the target changes', function()
	start(); TargetUnit(monnos()); wow.run(.3)
	wow.spawn('0x1', elite('7:XT', 50)); TargetUnit('0x1'); equal(glowing(), false)
end)
test('the glow stops when combat starts', function()
	start(); TargetUnit(monnos()); wow.run(.2); equal(glowing(), true)
	wow.combat = true; wow.run(.1); equal(glowing(), false)
end)
test('the glow sits behind the target frame', function()
	start(); TargetUnit(monnos())
	equal(glow().strata, 'BACKGROUND'); equal(glow().level, 0)
end)
test('the glow sits on pfTarget with pfUI', function()
	start { loaded = 'pfUI', pftarget = true }; TargetUnit(monnos())
	equal(glow().parent, pfTarget); equal(glowing(), true)
end)
test('the glow setting is on the Display tab', function()
	start(); SlashCmdList.UNITSCAN('config'); wow.click('Display')
	equal(wow.has_text('Glow on the target frame for dangerous mobs'), true); equal(unitscan.settings.target_glow, true)
end)

local function mm() return _G.unitscan_minimap_button end
local function drag_to(x, y)
	wow.call(mm(), 'OnDragStart'); wow.cursor_x, wow.cursor_y = x, y; wow.run(.1); wow.call(mm(), 'OnDragStop')
end
test('the minimap button opens and closes the settings', function()
	start(); equal(mm().parent, Minimap); equal(mm():IsVisible(), true)
	equal(mm().icon.texture, 'Interface\\Icons\\Ability_Hunter_SniperShot')
	wow.call(mm(), 'OnClick'); equal(_G.unitscan_settings:IsShown(), true)
	wow.call(mm(), 'OnClick'); equal(_G.unitscan_settings:IsShown(), false)
	SlashCmdList.UNITSCAN('config'); wow.call(mm(), 'OnClick'); equal(_G.unitscan_settings:IsShown(), false)
	wow.call(mm(), 'OnEnter'); equal(GameTooltip.text_value, 'unitscan'); equal(GameTooltip.shown, true)
	wow.call(mm(), 'OnLeave'); equal(GameTooltip.shown, false)
end)
test('dragging moves the button along the rim and saves the spot', function()
	start(); drag_to(600, 500)
	equal(unitscan.settings.minimap_angle, 0); near(mm().anchor[4], 80); near(mm().anchor[5], 0)
	wow.call(mm(), 'OnClick'); equal(_G.unitscan_settings == nil or not _G.unitscan_settings:IsShown(), true)
	drag_to(500, 600); equal(unitscan.settings.minimap_angle, 90)
	drag_to(500, 400); equal(unitscan.settings.minimap_angle, 270)
end)
test('a drag never opens the settings, whichever order the client reports it in', function()
	start()
	wow.call(mm(), 'OnMouseDown'); wow.call(mm(), 'OnDragStart'); wow.run(1) -- a slow drag
	wow.call(mm(), 'OnClick'); wow.call(mm(), 'OnDragStop') -- click before the drag ends
	equal(_G.unitscan_settings == nil or not _G.unitscan_settings:IsShown(), true)
	wow.call(mm(), 'OnMouseDown'); wow.call(mm(), 'OnClick'); equal(_G.unitscan_settings:IsShown(), true)
end)
test('a button taken by pfUI\'s button panel stays there', function()
	start(); local panel = CreateFrame('Frame', 'pfMinimapButtons', UIParent)
	mm():SetParent(panel); mm():ClearAllPoints(); mm():SetPoint('TOPLEFT', panel, 'TOPLEFT', 2, -2)
	wow.fire('PLAYER_ENTERING_WORLD')
	equal(mm().anchor[2], panel)
end)
test('on a square minimap the button follows the edge', function()
	start(); GetMinimapShape = function() return 'SQUARE' end
	unitscan.settings.minimap_angle = 45; unitscan.minimap.update()
	near(mm().anchor[4], 80); near(mm().anchor[5], 80)
	GetMinimapShape = nil; unitscan.minimap.update()
	near(mm().anchor[4], 80 * math.sqrt(.5))
end)
test('the minimap button can be turned off', function()
	start(); SlashCmdList.UNITSCAN('config'); wow.click('Display')
	equal(wow.has_text('Show minimap button'), true); equal(unitscan.settings.minimap_button, true)
	unitscan.settings.minimap_button = false; unitscan.minimap.update(); equal(mm():IsVisible(), false)
	SlashCmdList.UNITSCAN('config'); equal(_G.unitscan_settings:IsShown(), true)
end)
test('a profile switch moves the button', function()
	start { db = { characters = { ['Tester - OctoWoW'] = { minimap_angle = 0 } }, use_shared = {}, shared = { minimap_angle = 90 } } }
	near(mm().anchor[4], 80)
	unitscan.set_shared(true); unitscan.minimap.update(); near(mm().anchor[5], 80)
end)

local function border(name) return table.concat(wow.widget(name).border_color, ',') end
local function kind_color(kind) return table.concat(unitscan.KIND_INFO[kind].color, ',') end
test('the modern border pulses and ends in its own type color, also when cards shift', function()
	start { db = { characters = { ['Tester - OctoWoW'] = { look = 'modern' } } } }
	wow.spawn('0x1', elite('Below')); wow.run(2); equal(border('Below'), kind_color('elite'))
	wow.spawn('0x2', rare('Fresh')); wow.run(.3)
	equal(border('Fresh') ~= kind_color('rare'), true) -- lighter during the pulse
	unitscan.alert.close('Fresh'); wow.run(2)
	equal(border('Below'), kind_color('elite'))
	wow.spawn('0x3', rare('Again')); wow.run(2); equal(border('Again'), kind_color('rare'))
end)

test('neutral mobs alert only as rares, the own list always', function()
	start()
	SlashCmdList.UNITSCAN('Azuregos')
	wow.spawn('0x1', { name = 'Thrall', level = -1, rank = 'elite', neutral = true })
	wow.spawn('0x2', { name = 'Target Dummy', level = 55, rank = 'elite', neutral = true })
	wow.spawn('0x6', elite('Hostile Elite'))
	wow.run(1)
	equal(wow.alerts(), 'Hostile Elite') -- the card list is capped, so check the plain elites first
	wow.spawn('0x3', { name = 'Zebrian the Mad', level = 40, rank = 'rare', neutral = true })
	wow.spawn('0x4', { name = 'Neutral Rare-Elite', level = 55, rank = 'rareelite', neutral = true })
	wow.spawn('0x5', { name = 'Azuregos', level = -1, rank = 'worldboss', neutral = true })
	wow.run(1)
	equal(wow.alerts(), 'Azuregos, Neutral Rare-Elite, Zebrian the Mad')
end)
test('hover and nameplates follow the neutral rule', function()
	start()
	wow.spawn('0x1', { name = 'Grunt', level = 55, rank = 'elite', neutral = true })
	wow.spawn('0x2', { name = 'Zebrian the Mad', level = 40, rank = 'rare', neutral = true }); wow.run(1)
	local before = #wow.sounds
	wow.hover('0x1'); equal(#wow.sounds, before)
	wow.hover('0x2'); equal(#wow.sounds, before + 1)
	local grunt, rare = wow.nameplate('0x1'), wow.nameplate('0x2'); wow.run(1)
	equal(grunt.unitscan_symbol == nil or not grunt.unitscan_symbol.shown, true); equal(rare.unitscan_symbol.shown, true)
end)

test('the alarm volume picks a quieter copy of the horns, not of game sounds', function()
	start()
	unitscan.settings.alarm_volume = .3 + 1e-12 -- slider floats
	unitscan.alert.play('wardrum'); equal(string.find(wow.sounds[#wow.sounds], [[sounds\Event_wardrum_ogre_30.ogg]], 1, true) ~= nil, true)
	unitscan.alert.play('raidwarning'); equal(wow.sounds[#wow.sounds], [[Sound\Interface\RaidWarning.wav]])
	unitscan.settings.alarm_volume = 1
	unitscan.alert.play('wardrum'); equal(string.find(wow.sounds[#wow.sounds], 'sounds', 1, true), nil)
end)
test('out-of-range or unreadable alarm volumes are clamped or fall back to full volume', function()
	start()
	local horn
	for _, sound in ipairs(unitscan.alert.SOUNDS) do
		if sound.key == 'wardrum' then horn = sound end
	end
	equal(string.find(unitscan.alert.sound_file(horn, 0), '_10.ogg', 1, true) ~= nil, true)
	equal(string.find(unitscan.alert.sound_file(horn, .04), '_10.ogg', 1, true) ~= nil, true)
	equal(unitscan.alert.sound_file(horn, 1.5), horn.file)
	equal(unitscan.alert.sound_file(horn, 'loud'), horn.file)
end)
test('an old profile without a volume plays the original horns', function()
	start { db = { characters = { ['Tester - OctoWoW'] = { flash = true } } } }
	equal(unitscan.settings.alarm_volume, 1)
end)
test('every quieter copy the volume can pick exists', function()
	start()
	for _, sound in ipairs(unitscan.alert.SOUNDS) do
		for step = 1, 10 do
			local path = unitscan.alert.sound_file(sound, step / 10)
			if path and string.find(path, 'AddOns', 1, true) then
				local file = string.gsub(string.gsub(path, '^.-unitscan%-octo%-hc%-plus\\', ''), '\\', '/')
				assert(io.open(file), 'missing ' .. file)
			end
		end
	end
end)

test('the screen flash edges are 27 pixels deep', function()
	start()
	local flash = wow.all(function(o) return o.strata == 'FULLSCREEN_DIALOG' end)[1]
	local edges = wow.all(function(o) return o.parent == flash end)
	equal(table.getn(edges), 4)
	for _, edge in ipairs(edges) do
		-- top and bottom edges set the height, left and right set the width
		equal(edge.height or edge.width, 27)
	end
end)

if arg[1] then
	tests[arg[1]]()
	return
end
local failed = 0
for _, name in ipairs(order) do
	local pipe = io.popen(string.format('"%s" tests/run.lua "%s" 2>&1', arg[-1], name))
	local output = pipe:read('a')
	local ok = pipe:close()
	print((ok and 'ok    ' or 'FAIL  ') .. name)
	if not ok then failed = failed + 1; print(output) end
end
print(failed == 0 and #order .. ' tests passed' or failed .. ' of ' .. #order .. ' tests failed')
os.exit(failed == 0)

