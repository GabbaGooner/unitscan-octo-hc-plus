-- Looks shared by the alert and the windows: Classic (the game's own) or Modern (flat, like pfUI).
-- The setting 'auto' picks Modern when pfUI is loaded, Classic otherwise.
unitscan.style = {}
local style = unitscan.style

local ADDON = [[Interface\AddOns\unitscan-octo-hc-plus\]]
style.GLOW = ADDON .. 'UI-Achievement-Alert-Glow'
local PARCHMENT = ADDON .. 'UI-Achievement-Parchment-Horizontal'
local ARROW = ADDON .. 'arrow' -- points up
local DISC = ADDON .. 'disc' -- dark round background
local RING = [[Interface\Minimap\MiniMap-TrackingBorder]] -- the gold ring of minimap buttons

-- Modern values from pfUI's defaults.
local WHITE = [[Interface\BUTTONS\WHITE8X8]]
local FLAT = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 0, right = 0, top = 0, bottom = 0 } }
local BORDER, HOVER = { .2, .2, .2, 1 }, { .6, .6, .6, 1 }

-- The folder names pfUI itself accepts (pfUI-master is GitHub's zip). Not the global pfUI:
-- pfQuest and pfExtend create a stub of it without pfUI.
local PFUI_FOLDERS = { 'pfUI', 'pfUI-master', 'pfUI-tbc', 'pfUI-wotlk' }

local function pfui_loaded()
	for _, folder in ipairs(PFUI_FOLDERS) do
		if IsAddOnLoaded(folder) then return true end
	end
	return false
end

function style.modern()
	local look = unitscan.settings and unitscan.settings.look
	return look == 'modern' or look == 'auto' and pfui_loaded()
end

local function flat(frame, alpha)
	frame:SetBackdrop(FLAT)
	frame:SetBackdropColor(0, 0, 0, alpha or 1)
	frame:SetBackdropBorderColor(unpack(BORDER))
end

-- A flat box behind a template frame, one level below it so its text and check mark stay on top.
local function backdrop_frame(frame)
	local box = CreateFrame('Frame', nil, frame)
	box:SetFrameLevel(math.max(frame:GetFrameLevel() - 1, 0))
	flat(box)
	return box
end

-- The border lights up while the mouse is over it. Template scripts are kept.
local function hover(frame, box)
	if frame:GetScript('OnEnter') or frame:GetScript('OnLeave') then return end
	frame:SetScript('OnEnter', function() box:SetBackdropBorderColor(unpack(HOVER)) end)
	frame:SetScript('OnLeave', function() box:SetBackdropBorderColor(unpack(BORDER)) end)
end

local function clear_button(button)
	if not button then return end
	button:SetNormalTexture('')
	button:SetPushedTexture('')
	button:SetHighlightTexture('')
	button:SetDisabledTexture('')
end

-- Clears the template's textures: all regions, and the named ones in case GetRegions misses some.
local function strip(frame, parts)
	for _, region in ipairs { frame:GetRegions() } do
		if region.SetTexture then region:SetTexture(nil) end
	end
	local name = frame:GetName()
	for _, part in ipairs(parts or {}) do
		local texture = name and getglobal(name .. part)
		if texture then texture:SetTexture(nil) end
	end
end

local function outline(target, font)
	local object = getglobal(font)
	if not object then return end
	local file, size = object:GetFont()
	if file then target:SetFont(file, size, 'OUTLINE') end
end

-- Our arrow texture, pointing down unless up is given.
local function arrow(parent, up)
	local texture = parent:CreateTexture(nil, 'OVERLAY')
	texture:SetTexture(ARROW)
	if not up then texture:SetTexCoord(0, 1, 1, 0) end
	texture:SetVertexColor(.8, .8, .8)
	texture:SetWidth(10)
	texture:SetHeight(10)
	return texture
end

function style.text(parent, font, layer)
	font = font or 'GameFontHighlightSmall'
	local text = parent:CreateFontString(nil, layer or 'OVERLAY', font)
	text:SetJustifyH('LEFT')
	if style.modern() then outline(text, font) end
	return text
end

function style.window(frame, title)
	if style.modern() then
		flat(frame)
		local text = style.text(frame, 'GameFontNormal')
		text:SetPoint('TOP', 0, -10)
		text:SetText(title)
		return
	end
	frame:SetBackdrop {
		bgFile = [[Interface\DialogFrame\UI-DialogBox-Background]],
		edgeFile = [[Interface\DialogFrame\UI-DialogBox-Border]],
		tile = true, tileSize = 32, edgeSize = 32,
		insets = { left = 11, right = 12, top = 12, bottom = 11 },
	}
	local header = frame:CreateTexture(nil, 'ARTWORK')
	header:SetTexture([[Interface\DialogFrame\UI-DialogBox-Header]])
	header:SetWidth(300)
	header:SetHeight(64)
	header:SetPoint('TOP', 0, 12)
	local text = frame:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
	text:SetPoint('TOP', header, 'TOP', 0, -14)
	text:SetText(title)
end

local function border(frame)
	if style.modern() then
		flat(frame, .85) -- the caller colors the border by mob type
		return
	end
	frame:SetBackdrop {
		bgFile = [[Interface\Tooltips\UI-Tooltip-Background]],
		edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]],
		tile = true, tileSize = 16, edgeSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	}
	frame:SetBackdropColor(.05, .05, .07, .92)
end

function style.row(frame)
	border(frame)
end

function style.card(frame)
	border(frame)
	if style.modern() then return end
	local parchment = frame:CreateTexture(nil, 'BORDER')
	parchment:SetTexture(PARCHMENT)
	parchment:SetTexCoord(0, 1, 0, .25)
	parchment:SetVertexColor(.55, .5, .45)
	parchment:SetPoint('TOPLEFT', 4, -4)
	parchment:SetPoint('BOTTOMRIGHT', -4, 4)
end

function style.button(parent, label, width, on_click)
	local button = CreateFrame('Button', nil, parent, 'UIPanelButtonTemplate')
	button:SetWidth(width)
	button:SetHeight(20)
	button:SetText(label)
	button:SetScript('OnClick', on_click)
	if style.modern() then
		clear_button(button)
		flat(button)
		hover(button, button)
		outline(button, 'GameFontNormal')
	end
	return button
end

function style.close_button(parent, on_click)
	local button
	if style.modern() then
		button = CreateFrame('Button', nil, parent)
		button:SetWidth(18)
		button:SetHeight(18)
		flat(button)
		hover(button, button)
		-- A plain x: we could not check that the game font has the multiplication sign.
		local text = style.text(button, 'GameFontNormal')
		text:SetPoint('CENTER', 0, 1)
		text:SetTextColor(1, .25, .25)
		button:SetFontString(text)
		button:SetText('x')
	else
		button = CreateFrame('Button', nil, parent, 'UIPanelCloseButton')
	end
	button:SetScript('OnClick', on_click)
	return button
end

-- The gold ring of a minimap button, scaled to a button of this size. The ring texture holds
-- the ring in its top left part; the proportions are those of LibDBIcon's 31 px buttons.
-- Returns where the ring's middle is, from the button's top left.
function style.ring(button, size)
	local k = size / 31
	local border = button:CreateTexture(nil, 'OVERLAY')
	border:SetTexture(RING)
	border:SetWidth(53 * k)
	border:SetHeight(53 * k)
	border:SetPoint('TOPLEFT', 0, 0)
	local disc = button:CreateTexture(nil, 'BACKGROUND')
	disc:SetTexture(DISC)
	disc:SetWidth(20 * k)
	disc:SetHeight(20 * k)
	disc:SetPoint('TOPLEFT', 7 * k, -5 * k)
	return 17 * k, -15 * k
end

-- A small button with one character, such as the "i" on the target frame: a flat box in
-- the modern look, a gold ring like the game's minimap buttons in the classic one.
-- Set button.tooltip for a tooltip; the modern border also lights up under the mouse.
function style.icon_button(parent, label, size, on_click, name)
	local button = CreateFrame('Button', name, parent)
	button:SetWidth(size)
	button:SetHeight(size)
	local modern = style.modern()
	button.label = style.text(button, 'GameFontNormalSmall')
	if modern then
		flat(button, .85)
		button.label:SetPoint('CENTER', 0, 0)
	else
		local x, y = style.ring(button, size)
		button.label:SetPoint('CENTER', button, 'TOPLEFT', x, y)
	end
	button.label:SetText(label)
	button:SetScript('OnClick', on_click)
	button:SetScript('OnEnter', function()
		if modern then this:SetBackdropBorderColor(unpack(HOVER)) end
		if this.tooltip then
			GameTooltip:SetOwner(this, 'ANCHOR_RIGHT')
			GameTooltip:SetText(this.tooltip)
			GameTooltip:Show()
		end
	end)
	button:SetScript('OnLeave', function()
		if modern then this:SetBackdropBorderColor(unpack(BORDER)) end
		GameTooltip:Hide()
	end)
	return button
end

-- New-alert highlight: Classic shows a glow around the widget, Modern pulses its border.
function style.highlight(frame, width, height)
	if style.modern() then
		frame:SetScript('OnUpdate', function()
			if not this.highlight_start then return end
			local t = GetTime() - this.highlight_start
			local r, g, b = unpack(this.highlight_color)
			if t >= 1.2 then
				this.highlight_start = nil
				this:SetBackdropBorderColor(r, g, b)
				return
			end
			local light = .5 - .5 * math.cos(t / .6 * 2 * math.pi) -- two pulses towards white
			this:SetBackdropBorderColor(r + (1 - r) * light, g + (1 - g) * light, b + (1 - b) * light)
		end)
		return
	end
	frame.glow = frame:CreateTexture(nil, 'OVERLAY')
	frame.glow:SetTexture(style.GLOW)
	frame.glow:SetTexCoord(0, .78125, 0, .66796875)
	frame.glow:SetBlendMode('ADD')
	frame.glow:SetPoint('CENTER', 0, 0)
	frame.glow:SetWidth(width * 1.33)
	frame.glow:SetHeight(height * 2.2)
	frame.glow:SetAlpha(0)
	frame:SetScript('OnUpdate', function()
		if not this.highlight_start then return end
		local t = GetTime() - this.highlight_start
		if t < .2 then
			this.glow:SetAlpha(t * 5)
		elseif t < 1.2 then
			this.glow:SetAlpha(1.2 - t)
		else
			this.glow:SetAlpha(0)
			this.highlight_start = nil
		end
	end)
end

-- Ends a running highlight, for a widget that now shows another mob. The caller sets the border.
function style.stop_highlight(frame)
	frame.highlight_start = nil
	if frame.glow then frame.glow:SetAlpha(0) end
end

function style.start_highlight(frame, r, g, b)
	frame.highlight_color = { r, g, b }
	if frame.glow then frame.glow:SetVertexColor(r, g, b) end
	frame.highlight_start = GetTime()
end

-- Template skins. They do nothing in the classic look. The open dropdown lists
-- (DropDownList1/2) are shared by every addon and are never touched.

function style.checkbox(box)
	if not style.modern() then return end
	box:SetNormalTexture('')
	box:SetPushedTexture('')
	box:SetHighlightTexture('')
	local bg = backdrop_frame(box)
	bg:SetPoint('TOPLEFT', 4, -4)
	bg:SetPoint('BOTTOMRIGHT', -4, 4)
	hover(box, bg)
end

function style.slider(frame)
	if not style.modern() then return end
	flat(frame)
	frame:SetHeight(10)
	local thumb = frame:GetThumbTexture()
	if thumb then
		thumb:SetTexture(1, .82, 0)
		thumb:SetWidth(10)
		thumb:SetHeight(10)
	end
end

function style.dropdown(frame)
	if not style.modern() then return end
	strip(frame, { 'Left', 'Middle', 'Right' })
	local bg = backdrop_frame(frame)
	bg:SetPoint('TOPLEFT', 15, -1)
	bg:SetPoint('BOTTOMRIGHT', -15, 6)
	frame.unitscan_bg = bg
	local button = getglobal(frame:GetName() .. 'Button')
	if not button then return end
	clear_button(button)
	button:ClearAllPoints()
	button:SetAllPoints(bg) -- the whole box opens the list
	arrow(button):SetPoint('RIGHT', bg, 'RIGHT', -6, 0)
	hover(button, bg)
end

function style.tab(tab)
	if not style.modern() then return end
	strip(tab, { 'Left', 'Middle', 'Right', 'LeftDisabled', 'MiddleDisabled', 'RightDisabled' })
	tab:SetHighlightTexture('')
	tab:SetHeight(22)
	flat(tab)
	hover(tab, tab)
end

-- For UIPanelScrollFrameTemplate and FauxScrollFrameTemplate: their bar is <name>ScrollBar.
function style.scrollbar(scroll)
	if not style.modern() then return end
	strip(scroll)
	local name = scroll:GetName()
	local bar = name and getglobal(name .. 'ScrollBar')
	if not bar then return end
	local up = getglobal(name .. 'ScrollBarScrollUpButton')
	local down = getglobal(name .. 'ScrollBarScrollDownButton')
	for _, button in ipairs { up, down } do
		clear_button(button)
		flat(button)
		hover(button, button)
		arrow(button, button == up):SetPoint('CENTER', 0, 0)
	end
	local track = CreateFrame('Frame', nil, bar)
	if up and down then
		track:SetPoint('TOPLEFT', up, 'BOTTOMLEFT', 0, -2)
		track:SetPoint('BOTTOMRIGHT', down, 'TOPRIGHT', 0, 2)
	else
		track:SetAllPoints(bar)
	end
	flat(track)
	-- The template thumb is replaced by a flat one on the track, which is drawn above the bar.
	local thumb = bar:GetThumbTexture()
	if thumb then
		thumb:SetTexture(nil)
		local knob = track:CreateTexture(nil, 'ARTWORK')
		knob:SetTexture(.6, .6, .6, 1)
		knob:SetPoint('TOPLEFT', thumb, 'TOPLEFT', 3, -3)
		knob:SetPoint('BOTTOMRIGHT', thumb, 'BOTTOMRIGHT', -3, 3)
	end
end
