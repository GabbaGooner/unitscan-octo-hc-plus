-- Looks shared by the alert and the settings window, so a second style can be added in one place.
unitscan.style = {}
local style = unitscan.style

local ADDON = [[Interface\AddOns\unitscan-octo-hc-plus\]]
style.GLOW = ADDON .. 'UI-Achievement-Alert-Glow'
local PARCHMENT = ADDON .. 'UI-Achievement-Parchment-Horizontal'

function style.window(frame, title)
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
	local parchment = frame:CreateTexture(nil, 'BORDER')
	parchment:SetTexture(PARCHMENT)
	parchment:SetTexCoord(0, 1, 0, .25)
	parchment:SetVertexColor(.55, .5, .45)
	parchment:SetPoint('TOPLEFT', 4, -4)
	parchment:SetPoint('BOTTOMRIGHT', -4, 4)
end

function style.text(parent, font, layer)
	local text = parent:CreateFontString(nil, layer or 'OVERLAY', font or 'GameFontHighlightSmall')
	text:SetJustifyH('LEFT')
	return text
end

function style.button(parent, label, width, on_click)
	local button = CreateFrame('Button', nil, parent, 'UIPanelButtonTemplate')
	button:SetWidth(width)
	button:SetHeight(20)
	button:SetText(label)
	button:SetScript('OnClick', on_click)
	return button
end

function style.close_button(parent, on_click)
	local button = CreateFrame('Button', nil, parent, 'UIPanelCloseButton')
	button:SetScript('OnClick', on_click)
	return button
end
