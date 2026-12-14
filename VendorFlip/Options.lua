-- Окно настроек. Деньги вводятся в отдельные поля «Золото» и «Серебро», только цифры.
local _, VF = ...
local L = VF.L

local Options = {}
VF.Options = Options

local GOLD, SILVER = 10000, 100

local FIELDS = {
	{ key = "budget",       label = L.OPT_BUDGET,       kind = "money" },
	{ key = "reserve",      label = L.OPT_RESERVE,      kind = "money" },
	{ key = "minProfit",    label = L.OPT_MIN_PROFIT,   kind = "money" },
	{ key = "minProfitPct", label = L.OPT_MIN_PCT,      kind = "number", min = 0, max = 10000 },
	{ key = "maxPerItem",   label = L.OPT_MAX_PER_ITEM, kind = "number", min = 1, max = 1000000 },
	{ key = "maxCrafts",    label = L.OPT_MAX_CRAFTS,   kind = "number", min = 1, max = 1000 },
}

-- Пустое поле считается нулём.
local function BoxNumber(box)
	local text = box:GetText() or ""
	if text:find("^%s*$") then
		return 0
	end
	return tonumber(text)
end

-- «123, 456 789» или вставленные ссылки на предметы → { [123] = true, ... }. nil, если есть мусор.
local function ParseBlacklist(text)
	text = (text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	text = text:gsub("|Hitem:(%d+)[^|]*|h[^|]*|h", "%1")
	if text:gsub("[%d%s,;]", "") ~= "" then
		return nil
	end
	local list = {}
	for id in text:gmatch("%d+") do
		id = tonumber(id)
		if id and id > 0 then
			list[id] = true
		end
	end
	return list
end

local function FormatBlacklist(blacklist)
	local ids = {}
	for id in pairs(blacklist) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for i, id in ipairs(ids) do
		ids[i] = tostring(id)
	end
	return table.concat(ids, ", ")
end

local function CreateButton(parent, text, width)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	return b
end

function Options:Create()
	if self.frame then
		return self.frame
	end
	local f = CreateFrame("Frame", "VendorFlipOptionsFrame", UIParent, "BasicFrameTemplateWithInset")
	self.frame = f
	f:SetSize(440, 492)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(frame)
		frame:StartMoving()
	end)
	f:SetScript("OnDragStop", function(frame)
		frame:StopMovingOrSizing()
	end)
	f:SetScript("OnShow", function()
		Options:Load()
	end)
	f:Hide()
	if f.TitleText then
		f.TitleText:SetText(L.OPT_TITLE)
	end
	if f.CloseButton then
		f.CloseButton:SetScript("OnClick", function()
			f:Hide()
		end)
	end
	if UISpecialFrames then
		table.insert(UISpecialFrames, "VendorFlipOptionsFrame") -- закрытие по Esc
	end

	local boxes = {}
	local function NewBox(width, numeric, maxLetters)
		local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
		box:SetSize(width, 20)
		box:SetAutoFocus(false)
		if numeric then
			box:SetNumeric(true) -- только цифры
		end
		if maxLetters then
			box:SetMaxLetters(maxLetters)
		end
		box:SetScript("OnEnterPressed", function(eb)
			eb:ClearFocus()
			Options:Save()
		end)
		box:SetScript("OnEscapePressed", function(eb)
			eb:ClearFocus()
		end)
		box:SetScript("OnEditFocusGained", function(eb)
			eb:HighlightText()
		end)
		boxes[#boxes + 1] = box
		return box
	end

	local function NewLabel(text, y)
		local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		label:SetPoint("TOPLEFT", 18, y - 3)
		label:SetText(text)
		return label
	end

	-- Колонки «Золото | Серебро»
	local y = -52
	self.inputs = {}
	local firstGold, firstSilver
	for _, fld in ipairs(FIELDS) do
		NewLabel(fld.label, y)
		if fld.kind == "money" then
			local silver = NewBox(34, true, 2)
			silver:SetPoint("TOPRIGHT", -24, y)
			local gold = NewBox(84, true, 7)
			gold:SetPoint("RIGHT", silver, "LEFT", -14, 0)
			self.inputs[fld.key] = { gold = gold, silver = silver }
			firstGold, firstSilver = firstGold or gold, firstSilver or silver
		else
			local box = NewBox(84, true, 7)
			box:SetPoint("TOPRIGHT", -72, y)
			self.inputs[fld.key] = { value = box }
		end
		y = y - 32
	end

	local goldHeader = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	goldHeader:SetPoint("BOTTOM", firstGold, "TOP", -2, 4)
	goldHeader:SetText(L.OPT_GOLD)
	local silverHeader = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	silverHeader:SetPoint("BOTTOM", firstSilver, "TOP", -2, 4)
	silverHeader:SetText(L.OPT_SILVER)

	NewLabel(L.OPT_SORT, y)
	self.sortButton = CreateButton(f, L.OPT_SORT_PROFIT, 156)
	self.sortButton:SetPoint("TOPRIGHT", -20, y)
	self.sortButton:SetScript("OnClick", function()
		Options.sortBy = Options.sortBy == "percent" and "profit" or "percent"
		Options:UpdateSortButton()
	end)
	y = y - 40

	NewLabel(L.OPT_CRAFT_SELL, y)
	self.sellButton = CreateButton(f, L.OPT_CRAFT_SELL_AH, 156)
	self.sellButton:SetPoint("TOPRIGHT", -20, y)
	self.sellButton:SetScript("OnClick", function()
		Options.craftSellAH = not Options.craftSellAH
		Options:UpdateSortButton()
	end)
	y = y - 40

	NewLabel(L.OPT_BLACKLIST, y + 3)
	y = y - 20
	self.blacklistBox = NewBox(10, false)
	self.blacklistBox:SetPoint("TOPLEFT", 26, y)
	self.blacklistBox:SetPoint("TOPRIGHT", -24, y)
	y = y - 26

	local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("TOPLEFT", 18, y)
	hint:SetPoint("TOPRIGHT", -18, y)
	hint:SetJustifyH("LEFT")
	hint:SetText(L.OPT_BLACKLIST_HINT)
	y = y - 30

	f.error = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	f.error:SetPoint("TOPLEFT", 18, y)
	f.error:SetPoint("TOPRIGHT", -18, y)
	f.error:SetJustifyH("LEFT")
	f.error:SetTextColor(1, 0.3, 0.3)

	for i, box in ipairs(boxes) do
		box:SetScript("OnTabPressed", function()
			boxes[i % #boxes + 1]:SetFocus()
		end)
	end

	local save = CreateButton(f, L.OPT_SAVE, 120)
	save:SetPoint("BOTTOMLEFT", 16, 14)
	save:SetScript("OnClick", function()
		Options:Save()
	end)

	local defaults = CreateButton(f, L.OPT_DEFAULTS, 130)
	defaults:SetPoint("LEFT", save, "RIGHT", 8, 0)
	defaults:SetScript("OnClick", function()
		Options:Load(VF.DEFAULTS) -- только заполняет поля, применяет «Сохранить»
	end)

	local close = CreateButton(f, L.OPT_CLOSE, 110)
	close:SetPoint("BOTTOMRIGHT", -16, 14)
	close:SetScript("OnClick", function()
		f:Hide()
	end)

	return f
end

function Options:UpdateSortButton()
	if self.sortButton then
		self.sortButton:SetText(self.sortBy == "percent" and L.OPT_SORT_PERCENT or L.OPT_SORT_PROFIT)
	end
	if self.sellButton then
		self.sellButton:SetText(self.craftSellAH and L.OPT_CRAFT_SELL_AH or L.OPT_CRAFT_SELL_VENDOR)
	end
end

-- Заполнить поля из настроек (или из переданной таблицы, например значений по умолчанию).
function Options:Load(source)
	if not self.frame or not VF.db then
		return
	end
	local s = source or VF:Settings()
	for _, fld in ipairs(FIELDS) do
		local v = math.floor(tonumber(s[fld.key]) or 0)
		local input = self.inputs[fld.key]
		if fld.kind == "money" then
			input.gold:SetText(tostring(math.floor(v / GOLD)))
			input.silver:SetText(tostring(math.floor(v % GOLD / SILVER)))
		else
			input.value:SetText(tostring(v))
		end
	end
	self.sortBy = s.sortBy
	self.craftSellAH = s.craftSellAH ~= false
	self:UpdateSortButton()
	self.blacklistBox:SetText(FormatBlacklist(s.blacklist or {}))
	self.frame.error:SetText("")
end

function Options:Save()
	local values, bad = {}, {}
	for _, fld in ipairs(FIELDS) do
		local input = self.inputs[fld.key]
		local v
		if fld.kind == "money" then
			local gold, silver = BoxNumber(input.gold), BoxNumber(input.silver)
			if gold and silver and silver < 100 then
				v = math.floor(gold) * GOLD + math.floor(silver) * SILVER
			end
		else
			v = BoxNumber(input.value)
			if v and (v < fld.min or v > fld.max) then
				v = nil
			end
		end
		if v == nil then
			bad[#bad + 1] = fld.label
		else
			values[fld.key] = v
		end
	end
	local blacklist = ParseBlacklist(self.blacklistBox:GetText())
	if not blacklist then
		bad[#bad + 1] = L.OPT_BLACKLIST
	end
	if #bad > 0 then
		self.frame.error:SetText(L.OPT_INVALID:format(table.concat(bad, ", ")))
		return false
	end

	local s = VF:Settings()
	for k, v in pairs(values) do
		s[k] = v
	end
	s.sortBy = self.sortBy == "percent" and "percent" or "profit"
	s.craftSellAH = self.craftSellAH and true or false
	s.blacklist = blacklist
	VF:Print(L.MSG_SETTINGS_SAVED)
	VF:OnSettingsChanged()
	return true
end

function Options:Toggle()
	self:Create()
	if self.frame:IsShown() then
		self.frame:Hide()
	else
		self.frame:Show()
	end
end
