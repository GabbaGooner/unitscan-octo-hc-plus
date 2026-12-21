-- Minimap button: opens and closes the settings, can be dragged along the minimap's edge.
-- pfUI's minimap button panel may collect it (it takes named buttons with a click script).
unitscan.minimap = {}
local minimap = unitscan.minimap

local ICON = [[Interface\Icons\Ability_Hunter_SniperShot]] -- Hunter's Mark
local SIZE = 31 -- the proportions of the 1.12 LibDBIcon
local OUTSIDE = 10 -- how far the button's center sits outside the minimap's edge

local button

-- angle in degrees, 0 = right, counter-clockwise. A square minimap keeps the button on its edge.
local function place(angle)
	local x, y = math.cos(math.rad(angle)), math.sin(math.rad(angle))
	if GetMinimapShape and GetMinimapShape() == 'SQUARE' then
		local edge = math.max(math.abs(x), math.abs(y))
		x, y = x / edge, y / edge
	end
	local radius = Minimap:GetWidth() / 2 + OUTSIDE
	button:ClearAllPoints()
	button:SetPoint('CENTER', Minimap, 'CENTER', x * radius, y * radius)
end

local function cursor_angle()
	local mx, my = Minimap:GetCenter()
	local px, py = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	local angle = math.deg(math.atan2(py / scale - my, px / scale - mx))
	return math.mod(math.floor(angle + .5) + 360, 360)
end

local function create()
	button = CreateFrame('Button', 'unitscan_minimap_button', Minimap)
	button:SetWidth(SIZE)
	button:SetHeight(SIZE)
	button:SetFrameStrata('MEDIUM')
	button:SetFrameLevel(8)
	button:RegisterForClicks('LeftButtonUp')
	button:RegisterForDrag('LeftButton')
	button:SetHighlightTexture([[Interface\Minimap\UI-Minimap-ZoomButton-Highlight]])
	unitscan.style.ring(button, SIZE)
	button.icon = button:CreateTexture(nil, 'ARTWORK')
	button.icon:SetTexture(ICON)
	button.icon:SetTexCoord(.05, .95, .05, .95)
	button.icon:SetWidth(17)
	button.icon:SetHeight(17)
	button.icon:SetPoint('TOPLEFT', 7, -6)

	-- The mouse button going up at the end of a drag is not a click, whether the client reports
	-- the click before or after the drag's end: a drag counts until the mouse goes down again.
	button:SetScript('OnMouseDown', function() this.dragging = nil end)
	button:SetScript('OnClick', function()
		if this.dragging then return end
		unitscan.menu.toggle()
	end)
	button:SetScript('OnDragStart', function()
		this.dragging = true
		this:SetScript('OnUpdate', function()
			unitscan.settings.minimap_angle = cursor_angle()
			place(unitscan.settings.minimap_angle)
		end)
	end)
	button:SetScript('OnDragStop', function() this:SetScript('OnUpdate', nil) end)
	button:SetScript('OnEnter', function()
		GameTooltip:SetOwner(this, 'ANCHOR_LEFT')
		GameTooltip:SetText('unitscan')
		GameTooltip:AddLine('Click: settings', 1, 1, 1)
		GameTooltip:AddLine('Drag: move', 1, 1, 1)
		GameTooltip:Show()
	end)
	button:SetScript('OnLeave', function() GameTooltip:Hide() end)
end

-- Shows or hides the button and puts it where the active profile wants it.
function minimap.update()
	if not unitscan.settings then return end
	if not button then create() end
	-- Once pfUI's button panel has taken the button, the panel decides where it goes.
	if button:GetParent() == Minimap then place(unitscan.settings.minimap_angle) end
	if unitscan.settings.minimap_button then button:Show() else button:Hide() end
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_ENTERING_WORLD')
events:SetScript('OnEvent', function() minimap.update() end)
