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
-- The right end stays free of other things, so an arrow can sit left of the text.
function distance.attach(frame, layout)
	frame.distance = frame:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
	frame.distance:SetJustifyH('RIGHT')
	if layout == 'cards' then
		frame.distance:SetPoint('BOTTOMRIGHT', -9, 13)
	else
		frame.distance:SetPoint('BOTTOMRIGHT', -118, 7) -- left of the Mute and i buttons
	end
end

function distance.update(frame)
	local entry = frame.entry
	local text = frame.distance
	if not entry or not entry.unit or not unitscan.mods.unitxp or not unitscan.settings.distance then
		text:SetText('')
		return
	end
	local yards
	if UnitExists(entry.unit) and not UnitIsDead(entry.unit) then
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
