-- Distance to each alerted mob, shown on its card or row (needs UnitXP).
unitscan.distance = {}
local distance = unitscan.distance

local RED, ORANGE, NORMAL, GONE = { 1, .25, .2 }, { 1, .6, .18 }, { 1, 1, 1 }, { .5, .5, .5 }

function distance.color(yards)
	if yards < 30 then return RED end
	if yards < 60 then return ORANGE end
	return NORMAL
end

-- Cards: bottom right, next to the Info button. Rows: on the info line, left of the buttons.
-- In both layouts the arrow sits directly left of the text (info text is cut short for it).
local ARROW = [[Interface\AddOns\unitscan-octo-hc-plus\arrow]] -- our own texture (tools/make_arrow.py), points up

-- Counter-clockwise angle of the mob from where the player faces. The positions are in the
-- order C_PlayerInfo.UnitPosition returns them: west first, north second (measured in the
-- game; ClassicAPI's docs say north first). The facing is 0 at north, counter-clockwise.
function distance.bearing(pwest, pnorth, mwest, mnorth, facing)
	local angle = math.atan2(mwest - pwest, mnorth - pnorth) - facing
	local full = 2 * math.pi
	return angle - full * math.floor(angle / full)
end

function distance.attach(frame, layout)
	frame.distance = unitscan.style.text(frame) -- outlined in the modern look
	frame.distance:SetJustifyH('RIGHT')
	if layout == 'cards' then
		frame.distance:SetPoint('BOTTOMRIGHT', -9, 13)
	else
		frame.distance:SetPoint('BOTTOMRIGHT', -118, 7) -- left of the Mute and i buttons
	end
	frame.arrow = frame:CreateTexture(nil, 'OVERLAY')
	frame.arrow:SetTexture(ARROW)
	frame.arrow:SetWidth(14)
	frame.arrow:SetHeight(14)
	frame.arrow:SetPoint('RIGHT', frame.distance, 'LEFT', -3, 0)
	frame.arrow:Hide()
end

-- Positions come from C_PlayerInfo: SuperWoW replaces the global UnitPosition with another shape.
local function update_arrow(frame)
	local entry, arrow = frame.entry, frame.arrow
	if not entry or not entry.unit or not unitscan.mods.classicapi or not unitscan.settings.arrow then
		arrow:Hide()
		return
	end
	local px, py
	if UnitExists(entry.unit) and not UnitIsDead(entry.unit) then
		px, py = C_PlayerInfo.UnitPosition('player')
		local mx, my = C_PlayerInfo.UnitPosition(entry.unit)
		local facing = GetPlayerFacing() -- returns nothing off-world
		if px and mx and facing then
			entry.bearing = distance.bearing(px, py, mx, my, facing)
			arrow:SetVertexColor(1, 1, 1)
		else
			px = nil
		end
	end
	if not px then
		if not entry.bearing then arrow:Hide() return end
		arrow:SetVertexColor(unpack(GONE)) -- the mob left: keep the last direction
	end
	arrow:SetRotation(entry.bearing)
	arrow:Show()
end

function distance.update(frame)
	update_arrow(frame)
	local entry = frame.entry
	local text = frame.distance
	if not entry or not entry.unit or not unitscan.mods.unitxp or not unitscan.settings.distance then
		text:SetText('')
		return
	end
	local yards
	if UnitExists(entry.unit) and not UnitIsDead(entry.unit) then
		-- UnitXP's default meter subtracts both combat reaches: big mobs read closer, as intended.
		yards = UnitXP('distanceBetween', 'player', entry.unit)
	end
	if yards then
		entry.yards = math.floor(yards + .5)
		text:SetTextColor(unpack(distance.color(entry.yards)))
	elseif entry.yards then
		text:SetTextColor(unpack(GONE)) -- the mob left: keep the last known distance
	else
		text:SetText('')
		return
	end
	text:SetText(entry.yards .. ' yd')
end
