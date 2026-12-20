-- Info button on the target frame: opens the mob info with one click, red for a dangerous ability.
-- Out of combat, the frame also glows red twice when such a mob becomes the target.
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
local GLOW_PULSE, GLOW_PULSES = .75, 2 -- seconds per pulse
local GLOW_AGAIN = 30 -- seconds before the same name glows again

local button, glow, attached
local last_target -- GUID, or name without Nampower, of the last target the player picked
local glowed = {} -- upper case name -> time of its last glow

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

	glow = CreateFrame('Frame', 'unitscan_target_glow', UIParent)
	glow:Hide()
	glow.texture = glow:CreateTexture(nil, 'OVERLAY')
	glow.texture:SetTexture(style.GLOW)
	glow.texture:SetTexCoord(0, .78125, 0, .66796875)
	glow.texture:SetBlendMode('ADD')
	glow.texture:SetVertexColor(unpack(RED))
	glow.texture:SetAllPoints(glow)
	glow:SetScript('OnUpdate', function()
		local t = GetTime() - this.start
		if t >= GLOW_PULSE * GLOW_PULSES or UnitAffectingCombat('player') then -- never in combat
			this:Hide()
			return
		end
		this:SetAlpha(math.sin(math.pi * math.mod(t, GLOW_PULSE) / GLOW_PULSE))
	end)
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
	-- The glow has the proportions of the alert cards' glow. Like pfUI's own aggro glow, it sits in
	-- the lowest strata at level 0, so it shines out from behind the frame instead of tinting it.
	glow:SetParent(frame)
	glow:ClearAllPoints()
	glow:SetPoint('CENTER', frame, 'CENTER', 0, 0)
	glow:SetWidth(frame:GetWidth() * 1.33)
	glow:SetHeight(frame:GetHeight() * 2.2)
	glow:SetFrameStrata('BACKGROUND')
	glow:SetFrameLevel(0)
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

-- Only a target the player picked counts: not the backup scan's brief switches, and not a
-- repeated event for the same target (the client may send it after the scan is done).
local function target_changed()
	if unitscan.detection.scanning then return end
	local key = target_guid() or UnitName('target')
	if key == last_target then return end
	last_target = key
	glow:Hide()
	local data = unitscan.settings.target_glow and not UnitAffectingCombat('player') and target_data()
	if not data or info.dangers(data) == '' then return end
	local name, now = strupper(UnitName('target')), GetTime()
	if glowed[name] and now - glowed[name] < GLOW_AGAIN then return end
	glowed[name] = now
	glow.start = now
	glow:SetAlpha(0)
	glow:Show()
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_TARGET_CHANGED')
events:RegisterEvent('PLAYER_ENTERING_WORLD')
events:SetScript('OnEvent', function()
	targetinfo.update()
	if event == 'PLAYER_TARGET_CHANGED' and unitscan.settings then target_changed() end
end)
