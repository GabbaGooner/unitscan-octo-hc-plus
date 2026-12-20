-- Info button on the target frame: opens the mob info with one click, red for a dangerous ability.
unitscan.targetinfo = {}
local targetinfo = unitscan.targetinfo
local style, info = unitscan.style, unitscan.info

-- Gold without a known danger, never green: no red does not mean safe.
local GOLD, RED = { 1, .82, 0 }, { 1, .25, .2 }

-- Where the button sits: the frame or region it is anchored to, then the points and offsets.
-- pfUI puts the buffs above its frame, the raid marker at the top center and the combo points
-- down the outside of the right edge: outside the left edge, at the top (not seen in the game yet).
-- Blizzard's top-right corner is the elite dragon, the raid marker sits on the portrait and the buffs
-- are below the frame: the ring sits on the left end of the name bar, a little over it (asked for
-- in the game 2026-12-20, after a loose box above the name looked detached). Without the name bar
-- (another addon may remove it), above the name.
local SPOTS = {
	pfTarget = { 'pfTarget', 'TOPRIGHT', 'TOPLEFT', -3, 0 },
	TargetFrame = { 'TargetFrameNameBackground', 'RIGHT', 'LEFT', 4, 0 },
	fallback = { 'TargetFrame', 'TOPLEFT', 'TOPLEFT', 8, -4 },
}
local SIZE = 20

local button, attached

local function target_guid()
	return GetUnitGUID and GetUnitGUID('target')
end

-- Players and pets can carry a mob's name, so only creatures count.
local function target_data()
	if not UnitExists('target') or UnitPlayerControlled('target') then return end
	return info.find(UnitName('target'), target_guid())
end

local function create()
	button = style.icon_button(UIParent, 'i', SIZE, function()
		info.open(UnitName('target'), target_guid(), 'target')
	end, 'unitscan_target_info')
	button.tooltip = 'Mob info'
	button:Hide()
end

-- pfUI may create its frame after our addon loads, so this is checked on every update.
-- As a child of the frame, the button hides, scales and fades with it.
local function attach()
	local frame = getglobal('pfTarget') or TargetFrame
	if frame == attached then return end
	attached = frame
	local spot = SPOTS[frame == TargetFrame and 'TargetFrame' or 'pfTarget']
	if not getglobal(spot[1]) then spot = SPOTS.fallback end
	button:SetParent(frame)
	button:ClearAllPoints()
	button:SetPoint(spot[2], getglobal(spot[1]), spot[3], spot[4], spot[5])
	button:SetFrameStrata(frame:GetFrameStrata()) -- in case the parent's strata is not passed on
	button:SetFrameLevel(frame:GetFrameLevel() + 10)
end

function targetinfo.update()
	if not unitscan.settings then return end
	if not button then create() end
	attach()
	local data = unitscan.settings.target_info and target_data()
	if not data then
		button:Hide()
		return
	end
	button.label:SetTextColor(unpack(info.dangers(data) ~= '' and RED or GOLD))
	button:Show()
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_TARGET_CHANGED')
events:RegisterEvent('PLAYER_ENTERING_WORLD')
events:SetScript('OnEvent', function() targetinfo.update() end)
