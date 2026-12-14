-- Панель VendorFlip справа от окна аукциона: статус, кнопки, список сделок.
local _, VF = ...
local L = VF.L
local Money = VF.Money
local S = VF.STATE

local UI = { userHidden = false }
VF.UI = UI

local PANEL_W, PANEL_H = 470, 570
local ROW_H = 22
local LIST_TOP = -206

-- craftTitle — заголовок колонки на вкладке «Крафт».
local COLUMNS = {
	{ key = "name",   title = L.COL_ITEM,   craftTitle = L.COL_ITEM,       x = 24,  w = 160, justify = "LEFT" },
	{ key = "qty",    title = L.COL_QTY,    craftTitle = L.COL_CRAFTS,     x = 186, w = 38,  justify = "RIGHT" },
	{ key = "cost",   title = L.COL_COST,   craftTitle = L.COL_CRAFT_COST, x = 228, w = 64,  justify = "RIGHT" },
	{ key = "vendor", title = L.COL_VENDOR, craftTitle = L.COL_REVENUE,    x = 296, w = 64,  justify = "RIGHT" },
	{ key = "profit", title = L.COL_PROFIT, craftTitle = L.COL_PROFIT,     x = 364, w = 62,  justify = "RIGHT" },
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

local function SetQualityColor(fs, quality)
	local color = ITEM_QUALITY_COLORS and quality and ITEM_QUALITY_COLORS[quality]
	if color then
		fs:SetTextColor(color.r, color.g, color.b)
	else
		fs:SetTextColor(1, 1, 1)
	end
end

local function IsCraft()
	return VF.Buyer.mode == "craft"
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
		UI:UpdateAHButton()
		UI:RefreshList()
		if not UI.ticker then
			UI.ticker = C_Timer.NewTicker(2, function()
				VF.Buyer:Tick()
			end)
		end
	end)
	f:SetScript("OnHide", function()
		UI:UpdateAHButton()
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

	-- Вкладки: перепродажа и крафт
	local tabW = (PANEL_W - 24 - 6) / 2
	f.tabVendor = CreateButton(f, L.TAB_VENDOR, tabW)
	f.tabVendor:SetPoint("TOPLEFT", buy, "BOTTOMLEFT", 0, -8)
	f.tabVendor:SetScript("OnClick", function()
		UI:SetMode("vendor")
	end)
	f.tabCraft = CreateButton(f, L.TAB_CRAFT, tabW)
	f.tabCraft:SetPoint("LEFT", f.tabVendor, "RIGHT", 6, 0)
	f.tabCraft:SetScript("OnClick", function()
		UI:SetMode("craft")
	end)

	-- Заголовки колонок
	f.headers = {}
	for _, c in ipairs(COLUMNS) do
		local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		h:SetPoint("TOPLEFT", 12 + c.x, LIST_TOP + 16)
		h:SetWidth(c.w)
		h:SetJustifyH(c.justify)
		h:SetText(c.title)
		f.headers[c.key] = h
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
	view:SetElementInitializer("Button", function(row, elem)
		UI:InitRow(row, elem)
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

-- Строка — сделка (перепродажа) или план рецепта (крафт).
function UI:InitRow(row, elem)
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

	local cols = row.vfCols
	row.icon:SetTexture(elem.icon or 134400) -- знак вопроса, если иконки нет
	cols.name:SetText(elem.name or "?")
	SetQualityColor(cols.name, elem.quality)
	if elem.recipe then
		row.deal, row.plan = nil, elem
		cols.qty:SetText(elem.crafts)
		cols.cost:SetText(Money.FormatShort(elem.cost))
		cols.vendor:SetText(Money.FormatShort(elem.revenue))
		cols.profit:SetText(Money.FormatShort(elem.profit))
		row.selected:SetShown(VF.Craft:IsSelected(elem))
		row:SetAlpha(elem.affordable and 1 or 0.45)
		return
	end

	local deal = elem
	row.deal, row.plan = deal, nil
	cols.qty:SetText(deal.quantity)
	cols.cost:SetText(Money.FormatShort(deal.cost))
	cols.vendor:SetText(Money.FormatShort(deal.sellPrice * deal.quantity))
	cols.profit:SetText(Money.FormatShort(deal.profit))
	row.selected:SetShown(VF.Buyer:IsSelected(deal))
	-- Сделки, которые сейчас не по карману (бюджет, лимит штук), приглушены.
	row:SetAlpha(VF.Buyer:MakePlan(deal, VF:GetBudgetLeft()) and 1 or 0.45)
end

function UI:ShowRowTooltip(row)
	if row.plan then
		self:ShowCraftTooltip(row)
		return
	end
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

function UI:ShowCraftTooltip(row)
	local plan = row.plan
	local r = plan.recipe
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	if plan.link then
		GameTooltip:SetHyperlink(plan.link)
	else
		GameTooltip:SetItemByID(r.output)
	end
	GameTooltip:AddLine(" ")
	local prof = VF.charDB.professions[r.profession]
	GameTooltip:AddLine(L.TT_RECIPE:format(r.name or "?", prof and prof.name or "?"), 0.6, 0.8, 1, true)
	GameTooltip:AddLine(L.TT_CRAFTS:format(plan.crafts, plan.crafts * r.outQty), 1, 1, 1, true)
	for _, slot in ipairs(r.slots) do
		for _, id in ipairs(slot.items) do
			local a = plan.alloc[id]
			if a then
				local it = VF.Craft:GetItem(id)
				local parts = {}
				if a.owned > 0 then
					parts[#parts + 1] = L.TT_SRC_BAGS:format(a.owned)
				end
				if a.ah > 0 then
					parts[#parts + 1] = L.TT_SRC_AH:format(a.ah, Money.FormatShort(a.ahCost))
				end
				if a.vendor > 0 then
					parts[#parts + 1] = L.TT_SRC_VENDOR:format(a.vendor, Money.FormatShort(math.ceil(a.vendorCost)))
				end
				GameTooltip:AddDoubleLine(("%s x%d"):format(it and it.name or ("item:" .. id), a.owned + a.ah + a.vendor),
					table.concat(parts, ", "), 1, 1, 1, 0.8, 0.8, 0.8)
			end
		end
	end
	GameTooltip:AddLine(" ")
	if plan.ahSpend > 0 then
		GameTooltip:AddDoubleLine(L.TT_SPEND_AH, Money.Format(plan.ahSpend), 1, 0.82, 0, 1, 1, 1)
	end
	if plan.vendorSpend > 0 then
		GameTooltip:AddDoubleLine(L.TT_SPEND_VENDOR, Money.Format(math.ceil(plan.vendorSpend)), 1, 0.82, 0, 1, 1, 1)
	end
	GameTooltip:AddDoubleLine(L.TT_CRAFT_COST, Money.Format(math.ceil(plan.cost)), 1, 0.82, 0, 1, 1, 1)
	GameTooltip:AddDoubleLine(L.TT_REVENUE, Money.Format(plan.revenue), 1, 0.82, 0, 1, 1, 1)
	local sale = plan.sale
	if plan.ahCrafts > 0 then
		local units = plan.ahCrafts * r.outQty
		GameTooltip:AddLine(L.TT_SELL_AH:format(units, Money.Format(sale.listPrice), Money.Format(units * sale.ah)), 1, 1, 1, true)
	end
	if plan.crafts > plan.ahCrafts then
		local units = (plan.crafts - plan.ahCrafts) * r.outQty
		GameTooltip:AddLine(L.TT_SELL_VENDOR:format(units, Money.Format(units * sale.vendor)), 1, 1, 1, true)
	end
	local pct = plan.cost > 0 and math.floor(plan.profit * 100 / plan.cost) or 0
	GameTooltip:AddDoubleLine(L.TT_PROFIT, ("%s (%d%%)"):format(Money.Format(math.floor(plan.profit)), pct),
		1, 0.82, 0, 0.3, 1, 0.3)
	if plan.ownedUsed > 0 then
		GameTooltip:AddLine(L.TT_CRAFT_COST_HINT, 0.6, 0.6, 0.6, true)
	end
	if plan.ahCrafts > 0 then
		GameTooltip:AddLine(L.TT_AH_SUPPLY:format(sale.supply, Money.Format(sale.listPrice)), 0.6, 0.6, 0.6, true)
	end
	GameTooltip:AddLine(L.TT_CRAFTABLE_NOW:format(plan.craftableNow), 1, 1, 1)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.TT_CRAFT_HINT, 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end

function UI:OnRowClick(row, button)
	local plan = row.plan
	if plan then
		if button == "RightButton" then
			if IsShiftKeyDown() then
				VF.Craft:Blacklist(plan)
			else
				VF.Craft:SkipRecipe(plan.recipe)
			end
		elseif plan.link and HandleModifiedItemClick and IsModifiedClick
			and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then
			HandleModifiedItemClick(plan.link)
		else
			VF.Craft:Select(plan)
		end
		return
	end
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
	if IsCraft() then
		local plans = VF.Craft.plans
		if #plans == 0 then
			return L.STATUS_NO_CRAFT
		end
		local total = 0
		for _, p in ipairs(plans) do
			total = total + p.profit
		end
		return L.STATUS_CRAFT_FOUND:format(#plans, Money.Format(math.floor(total)))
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
	self:UpdateTabs()
end

function UI:UpdateTabs()
	local f = self.frame
	local craft = IsCraft()
	for _, c in ipairs(COLUMNS) do
		f.headers[c.key]:SetText(craft and c.craftTitle or c.title)
	end
	f.tabVendor:SetText(L.TAB_COUNT:format(L.TAB_VENDOR, #VF.Buyer.deals))
	f.tabCraft:SetText(L.TAB_COUNT:format(L.TAB_CRAFT, #VF.Craft.plans))
	-- Активная вкладка подсвечена.
	if craft then
		f.tabCraft:LockHighlight()
		f.tabVendor:UnlockHighlight()
	else
		f.tabVendor:LockHighlight()
		f.tabCraft:UnlockHighlight()
	end
end

function UI:SetMode(mode)
	VF.Buyer:SetMode(mode)
	self:RefreshList()
end

function UI:RefreshList()
	local f = self.frame
	if not f then
		return
	end
	local craft = IsCraft()
	local elems = craft and VF.Craft.plans or VF.Buyer.deals
	local retain = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition
	f.list:SetDataProvider(CreateDataProvider(elems), retain)
	f.empty:SetText(craft and VF.Craft:GetEmptyText() or L.LIST_EMPTY)
	f.empty:SetShown(#elems == 0)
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

-- Кнопка в заголовке окна аукциона, слева от крестика: открывает панель, если её закрыли.
-- Кнопка — часть окна аукциона, поэтому показывается и прячется вместе с ним.
function UI:CreateAHButton()
	if self.ahButton or not AuctionHouseFrame then
		return
	end
	local ah = AuctionHouseFrame
	local b = CreateButton(ah, L.TITLE, 130, 22, "VendorFlipAHButton")
	local close = type(ah.CloseButton) == "table" and ah.CloseButton or nil
	if close then
		b:SetPoint("RIGHT", close, "LEFT", -2, 0)
	else
		b:SetPoint("TOPRIGHT", ah, "TOPRIGHT", -28, -1)
	end
	local level = (close or ah):GetFrameLevel()
	if level then
		b:SetFrameLevel(level + 1)
	end
	b:SetScript("OnClick", function()
		UI:Toggle()
	end)
	b:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L.TT_AH_BUTTON, 1, 1, 1, 1, true)
		GameTooltip:AddLine(L.TT_AH_BUTTON_HINT, 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", HideTooltip)
	self.ahButton = b
	self:UpdateAHButton()
end

-- Пока панель открыта, кнопка подсвечена.
function UI:UpdateAHButton()
	local b = self.ahButton
	if not b then
		return
	end
	if self.frame and self.frame:IsShown() then
		b:LockHighlight()
	else
		b:UnlockHighlight()
	end
end

-- Blizzard_AuctionHouseUI грузится по требованию: панель создаём, когда окно аукциона уже есть.
function UI:OnAuctionHouseShow()
	local function ShowPanel()
		if not VF.ahOpen then
			return
		end
		self:Create()
		self:CreateAHButton()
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
