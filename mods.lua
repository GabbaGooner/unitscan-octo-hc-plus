-- Which optional client mods are installed. Checked once, when the addon loads.
local mods = {
	LABELS = { nampower = 'Nampower', unitxp = 'UnitXP', classicapi = 'ClassicAPI' },
}
unitscan.mods = mods

mods.nampower = GetNampowerVersion ~= nil and GetUnitGUID ~= nil
-- A UnitXP that errors on a harmless call is as good as missing.
mods.unitxp = UnitXP ~= nil and pcall(UnitXP, 'nop', 'nop') and true or false
mods.classicapi = C_PlayerInfo ~= nil and C_PlayerInfo.UnitPosition ~= nil and GetPlayerFacing ~= nil

function mods.missing_text(key)
	return 'Needs ' .. mods.LABELS[key] .. ': install it from the OctoWoW launcher.'
end
