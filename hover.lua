-- A soft sound when the mouse moves over a dangerous mob.
unitscan.hover = {}
local hover = unitscan.hover

local DELAY = 30 -- seconds before the same mob can make the sound again

-- Quiet sounds, so they never compete with the alarm. The kit IDs are for ClassicAPI's volume.
hover.SOUNDS = {
	{ key = 'ping', label = 'Map ping', file = [[Sound\Interface\MapPing.wav]], kit = 3175 },
	{ key = 'whisper', label = 'Whisper', file = [[Sound\Interface\iTellMessage.wav]], kit = 3081 },
	{ key = 'click', label = 'Soft click', file = [[Sound\Interface\uChatScrollButton.wav]], kit = 1115 },
	{ key = 'none', label = 'No sound' },
}

local last = {} -- guid or upper case name -> GetTime()

-- Does not touch MasterSoundEffects: restarting the effects would cut off the alarm.
function hover.play(key)
	for _, sound in ipairs(hover.SOUNDS) do
		if sound.key == key and sound.file then
			if unitscan.mods.classicapi then
				C_Sound.PlaySoundWithOptions { soundKitID = sound.kit, volumeOverride = unitscan.settings.hover_volume }
			else
				PlaySoundFile(sound.file)
			end
		end
	end
end

local frame = CreateFrame('Frame')
frame:RegisterEvent('UPDATE_MOUSEOVER_UNIT')
frame:SetScript('OnEvent', function()
	local settings = unitscan.settings
	if not settings.hover or UnitAffectingCombat('player') then return end
	if not unitscan.rules.danger('mouseover') then return end
	local key = unitscan.mods.nampower and GetUnitGUID('mouseover') or strupper(UnitName('mouseover'))
	local now = GetTime()
	if last[key] and now - last[key] < DELAY then return end
	last[key] = now
	hover.play(settings.hover_sound)
end)
