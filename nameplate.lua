-- A small colored symbol to the left of the nameplate of each dangerous mob.
-- Left side, because the space above a plate belongs to raid markers.
unitscan.nameplate = {}
local nameplate = unitscan.nameplate

local INTERVAL = .2 -- seconds between scans
local SIZE = 10

local marked = {} -- plates that got a symbol, so they can be hidden when the setting goes off

-- Symbol anchored to the plate frame itself, so it works with restyled plates too.
local function symbol_of(plate)
	local symbol = plate.unitscan_symbol
	if not symbol then
		symbol = plate:CreateTexture(nil, 'OVERLAY')
		symbol:SetTexture([[Interface\BUTTONS\WHITE8X8]])
		symbol:SetWidth(SIZE)
		symbol:SetHeight(SIZE)
		symbol:SetPoint('RIGHT', plate, 'LEFT', -2, 0)
		plate.unitscan_symbol = symbol
		tinsert(marked, plate)
	end
	return symbol
end

function nameplate.scan()
	local plates = { WorldFrame:GetChildren() }
	for i = 1, table.getn(plates) do
		local plate = plates[i]
		-- Only nameplates return a GUID. The plate is reused, so read it again every time.
		local guid = plate:GetName(1)
		if guid and plate:IsVisible() then
			local kind = unitscan.rules.danger(guid)
			if kind then
				local symbol = symbol_of(plate)
				symbol:SetVertexColor(unpack(unitscan.KIND_INFO[kind].color))
				symbol:Show()
			elseif plate.unitscan_symbol then
				plate.unitscan_symbol:Hide()
			end
		elseif plate.unitscan_symbol then
			plate.unitscan_symbol:Hide()
		end
	end
end

local function hide_all()
	for i = 1, table.getn(marked) do marked[i].unitscan_symbol:Hide() end
end

local frame = CreateFrame('Frame')
local next_scan, active = 0, false
frame:SetScript('OnUpdate', function()
	if not unitscan.settings or GetTime() < next_scan then return end -- settings load with VARIABLES_LOADED
	next_scan = GetTime() + INTERVAL
	if unitscan.settings.nameplate and unitscan.mods.nampower then
		active = true
		nameplate.scan()
	elseif active then
		active = false
		hide_all()
	end
end)
