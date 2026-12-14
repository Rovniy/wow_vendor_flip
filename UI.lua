-- Панель VendorFlip справа от окна аукциона: статус, кнопки, список сделок.
local _, VF = ...
local L = VF.L
local Money = VF.Money
local S = VF.STATE

local UI = { userHidden = false }
VF.UI = UI

local PANEL_W, PANEL_H = 470, 540
local ROW_H = 22
local LIST_TOP = -178

local COLUMNS = {
	{ key = "name",   title = L.COL_ITEM,   x = 24,  w = 160, justify = "LEFT" },
	{ key = "qty",    title = L.COL_QTY,    x = 186, w = 38,  justify = "RIGHT" },
	{ key = "cost",   title = L.COL_COST,   x = 228, w = 64,  justify = "RIGHT" },
	{ key = "vendor", title = L.COL_VENDOR, x = 296, w = 64,  justify = "RIGHT" },
	{ key = "profit", title = L.COL_PROFIT, x = 364, w = 62,  justify = "RIGHT" },
}

local function CreateButton(parent, text, width, height, name)
	local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
	b:SetSize(width, height or 22)
	b:SetText(text)
	return b
end

local function HideTooltip()
	GameTooltip:Hide()
end

function UI:Create()
	if self.frame then
		return self.frame
	end
	local f = CreateFrame("Frame", "VendorFlipFrame", UIParent, "BasicFrameTemplateWithInset")
	self.frame = f
	f:SetSize(PANEL_W, PANEL_H)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	if f.SetDontSavePosition then
		f:SetDontSavePosition(true)
	end
	f:SetScript("OnDragStart", function(frame)
		frame:StartMoving()
	end)
	f:SetScript("OnDragStop", function(frame)
		frame:StopMovingOrSizing()
		UI:SavePosition()
	end)
	f:SetScript("OnShow", function()
		UI:RefreshList()
		if not UI.ticker then
			UI.ticker = C_Timer.NewTicker(2, function()
				VF.Buyer:Tick()
			end)
		end
	end)
	f:SetScript("OnHide", function()
		if UI.ticker then
			UI.ticker:Cancel()
			UI.ticker = nil
		end
	end)
	f:Hide()

	local title = f.TitleText
	if not title then
		title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		title:SetPoint("TOP", 0, -5)
	end
	title:SetText(L.TITLE)
	if f.CloseButton then
		f.CloseButton:SetScript("OnClick", function()
			UI:Hide()
		end)
	end

	-- Статус и бюджет
	f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	f.status:SetPoint("TOPLEFT", 14, -32)
	f.status:SetPoint("TOPRIGHT", -14, -32)
	f.status:SetJustifyH("LEFT")
	f.status:SetWordWrap(false)

	f.budget = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	f.budget:SetPoint("TOPLEFT", f.status, "BOTTOMLEFT", 0, -6)
	f.budget:SetPoint("TOPRIGHT", f.status, "BOTTOMRIGHT", 0, -6)
	f.budget:SetJustifyH("LEFT")
	f.budget:SetWordWrap(false)

	-- Кнопки
	f.scanBtn = CreateButton(f, L.BTN_SCAN, 120)
	f.scanBtn:SetPoint("TOPLEFT", 12, -72)
	f.scanBtn:SetScript("OnClick", function()
		VF.Buyer:Touch()
		VF.Scanner:Start()
	end)

	f.stopBtn = CreateButton(f, L.BTN_STOP, 80)
	f.stopBtn:SetPoint("LEFT", f.scanBtn, "RIGHT", 6, 0)
	f.stopBtn:SetScript("OnClick", function()
		VF:StopAll()
	end)

	f.settingsBtn = CreateButton(f, L.BTN_SETTINGS, 110)
	f.settingsBtn:SetPoint("TOPRIGHT", -12, -72)
	f.settingsBtn:SetScript("OnClick", function()
		VF.Options:Toggle()
	end)

	-- Главная кнопка. Имя глобальное, чтобы работал и макрос /click VendorFlipBuyButton.
	local buy = CreateButton(f, L.BTN_BUY, PANEL_W - 24 - 106, 36, "VendorFlipBuyButton")
	buy:SetPoint("TOPLEFT", f.scanBtn, "BOTTOMLEFT", 0, -8)
	buy:SetScript("OnClick", function()
		VF.Buyer:OnBuyClick()
	end)
	local fs = buy:GetFontString()
	if fs then
		fs:SetWidth(buy:GetWidth() - 16)
		fs:SetWordWrap(false)
	end
	buy:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
		GameTooltip:SetText(btn.fullText or L.BTN_BUY, 1, 1, 1, 1, true)
		GameTooltip:AddLine(L.TT_BUY_HINT, 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	buy:SetScript("OnLeave", HideTooltip)
	f.buyBtn = buy

	f.skipBtn = CreateButton(f, L.BTN_SKIP, 100, 36)
	f.skipBtn:SetPoint("LEFT", buy, "RIGHT", 6, 0)
	f.skipBtn:SetScript("OnClick", function()
		VF.Buyer:Skip()
	end)

	-- Заголовки колонок
	for _, c in ipairs(COLUMNS) do
		local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		h:SetPoint("TOPLEFT", 12 + c.x, LIST_TOP + 16)
		h:SetWidth(c.w)
		h:SetJustifyH(c.justify)
		h:SetText(c.title)
	end

	-- Список сделок
	local list = CreateFrame("Frame", nil, f, "WowScrollBoxList")
	list:SetPoint("TOPLEFT", 12, LIST_TOP)
	list:SetPoint("BOTTOMRIGHT", -30, 44)
	local bar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
	bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
	bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 0)
	local view = CreateScrollBoxListLinearView()
	view:SetElementExtent(ROW_H)
	view:SetElementInitializer("Button", function(row, deal)
		UI:InitRow(row, deal)
	end)
	ScrollUtil.InitScrollBoxListWithScrollBar(list, bar, view)
	f.list = list

	f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	f.empty:SetPoint("CENTER", list, "CENTER")
	f.empty:SetText(L.LIST_EMPTY)

	-- Итог сессии
	f.summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.summary:SetPoint("BOTTOMLEFT", 14, 12)
	f.summary:SetPoint("BOTTOMRIGHT", -14, 12)
	f.summary:SetJustifyH("LEFT")

	return f
end

---------------------------------------------------------------------------
-- Строки списка

function UI:InitRow(row, deal)
	if not row.vfCols then
		row:SetHeight(ROW_H)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

		row.selected = row:CreateTexture(nil, "BACKGROUND")
		row.selected:SetAllPoints()
		row.selected:SetColorTexture(0.2, 0.55, 1, 0.25)

		local hl = row:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.1)

		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(ROW_H - 4, ROW_H - 4)
		row.icon:SetPoint("LEFT", 2, 0)

		row.vfCols = {}
		for _, c in ipairs(COLUMNS) do
			local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			text:SetPoint("LEFT", c.x, 0)
			text:SetWidth(c.w)
			text:SetJustifyH(c.justify)
			text:SetWordWrap(false)
			row.vfCols[c.key] = text
		end

		row:SetScript("OnEnter", function(r)
			UI:ShowRowTooltip(r)
		end)
		row:SetScript("OnLeave", HideTooltip)
		row:SetScript("OnClick", function(r, button)
			UI:OnRowClick(r, button)
		end)
	end

	row.deal = deal
	row.icon:SetTexture(deal.icon or 134400) -- знак вопроса, если иконки нет
	local cols = row.vfCols
	cols.name:SetText(deal.name)
	local color = ITEM_QUALITY_COLORS and deal.quality and ITEM_QUALITY_COLORS[deal.quality]
	if color then
		cols.name:SetTextColor(color.r, color.g, color.b)
	else
		cols.name:SetTextColor(1, 1, 1)
	end
	cols.qty:SetText(deal.quantity)
	cols.cost:SetText(Money.FormatShort(deal.cost))
	cols.vendor:SetText(Money.FormatShort(deal.sellPrice * deal.quantity))
	cols.profit:SetText(Money.FormatShort(deal.profit))
	row.selected:SetShown(VF.Buyer:IsSelected(deal))
	-- Сделки, которые сейчас не по карману (бюджет, лимит штук), приглушены.
	row:SetAlpha(VF.Buyer:MakePlan(deal, VF:GetBudgetLeft()) and 1 or 0.45)
end

function UI:ShowRowTooltip(row)
	local d = row.deal
	if not d then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	if d.link then
		GameTooltip:SetHyperlink(d.link)
	else
		GameTooltip:SetItemByID(d.itemID)
	end
	GameTooltip:AddLine(" ")
	if d.type == "commodity" then
		GameTooltip:AddLine(L.TT_COMMODITY, 0.6, 0.8, 1, true)
	end
	GameTooltip:AddDoubleLine(L.TT_COST, Money.Format(d.cost), 1, 0.82, 0, 1, 1, 1)
	GameTooltip:AddDoubleLine(L.TT_VENDOR, Money.Format(d.sellPrice * d.quantity), 1, 0.82, 0, 1, 1, 1)
	GameTooltip:AddDoubleLine(L.TT_PROFIT, ("%s (%d%%)"):format(Money.Format(d.profit), math.floor(d.profit * 100 / d.cost)),
		1, 0.82, 0, 0.3, 1, 0.3)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.TT_ROW_HINT, 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

function UI:OnRowClick(row, button)
	local d = row.deal
	if not d then
		return
	end
	if button == "RightButton" then
		if IsShiftKeyDown() then
			VF.Buyer:Blacklist(d)
		else
			VF.Buyer:SkipDeal(d)
		end
	elseif d.link and HandleModifiedItemClick and IsModifiedClick
		and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then
		HandleModifiedItemClick(d.link) -- Shift — ссылка в чат, Ctrl — примерка
	else
		VF.Buyer:Select(d)
	end
end

---------------------------------------------------------------------------
-- Обновление

function UI:GetStatusText()
	local st = VF.state
	if st == S.IDLE then
		return VF.ahOpen and L.STATUS_IDLE or L.STATUS_NEED_AH
	elseif st == S.SCANNING then
		local sc = VF.Scanner
		if sc.browseDone and sc.numPending > 0 then
			return L.STATUS_LOADING:format(sc.numPending)
		end
		return L.STATUS_SCANNING:format(sc.numSeen, sc.numCandidates)
	elseif st == S.REFINING then
		return L.STATUS_REFINING:format(VF.Refiner.done, VF.Refiner.total, #VF.Buyer.deals)
	end
	local deals = VF.Buyer.deals
	if #deals == 0 then
		return L.STATUS_NO_DEALS
	end
	local best = 0
	for _, d in ipairs(deals) do
		if d.profit > best then
			best = d.profit
		end
	end
	return L.STATUS_FOUND:format(#deals, Money.Format(best))
end

function UI:GetBudgetText()
	local left = VF:GetBudgetLeft()
	if left <= 0 then
		return "|cffff5050" .. L.STATUS_BUDGET_EMPTY .. "|r"
	end
	return L.STATUS_BUDGET:format(Money.Format(left))
end

function UI:Refresh()
	local f = self.frame
	if not f or not f:IsShown() or not VF.db then
		return
	end
	local st = VF.state
	local busy = VF.Buyer:IsBusy()
	local working = st == S.SCANNING or st == S.REFINING

	f.status:SetText(self:GetStatusText())
	f.budget:SetText(self:GetBudgetText())
	local s = VF.session
	f.summary:SetText(L.SUMMARY:format(s.count, Money.FormatShort(s.spent), Money.FormatShort(s.expectedVendor),
		Money.FormatShort(s.expectedVendor - s.spent)))

	f.scanBtn:SetEnabled(VF.ahOpen and not working and (not busy or st == S.COMMODITY_CONFIRM))
	f.stopBtn:SetEnabled(working or st == S.VERIFYING or st == S.COMMODITY_QUOTE or st == S.COMMODITY_CONFIRM)
	f.skipBtn:SetEnabled(st == S.READY or st == S.VERIFYING or st == S.COMMODITY_QUOTE or st == S.COMMODITY_CONFIRM)

	local text, enabled = VF.Buyer:GetButtonState()
	f.buyBtn.fullText = text
	f.buyBtn:SetText(text)
	f.buyBtn:SetEnabled(enabled)
end

function UI:RefreshList()
	local f = self.frame
	if not f then
		return
	end
	local deals = VF.Buyer.deals
	local retain = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition
	f.list:SetDataProvider(CreateDataProvider(deals), retain)
	f.empty:SetShown(#deals == 0)
	self:Refresh()
end

---------------------------------------------------------------------------
-- Показ и позиция

function UI:ApplyPosition()
	local f = self.frame
	if not f then
		return
	end
	f:ClearAllPoints()
	local pos = VF.db and VF.db.framePos
	if pos and pos.left and pos.top then
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.left, pos.top)
	elseif AuctionHouseFrame then
		f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, 0)
	else
		f:SetPoint("CENTER")
	end
end

function UI:SavePosition()
	local f = self.frame
	if f and VF.db then
		VF.db.framePos = { left = f:GetLeft(), top = f:GetTop() }
	end
end

function UI:Show()
	self:Create()
	self.userHidden = false
	if not self.frame:IsShown() then
		self:ApplyPosition()
		self.frame:Show()
	end
end

function UI:Hide()
	self.userHidden = true
	if self.frame then
		self.frame:Hide()
	end
end

function UI:Toggle()
	if self.frame and self.frame:IsShown() then
		self:Hide()
	else
		self:Show()
	end
end

-- Blizzard_AuctionHouseUI грузится по требованию: панель создаём, когда окно аукциона уже есть.
function UI:OnAuctionHouseShow()
	local function ShowPanel()
		if not VF.ahOpen then
			return
		end
		self:Create()
		self:ApplyPosition()
		if not self.userHidden then
			self.frame:Show()
		end
		self:RefreshList()
	end
	if AuctionHouseFrame then
		ShowPanel()
	elseif EventUtil and EventUtil.ContinueOnAddOnLoaded then
		EventUtil.ContinueOnAddOnLoaded("Blizzard_AuctionHouseUI", ShowPanel)
	else
		C_Timer.After(0, ShowPanel)
	end
end

function UI:OnAuctionHouseClosed()
	if self.frame then
		self.frame:Hide()
	end
end
