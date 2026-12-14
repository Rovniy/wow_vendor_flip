-- Очередь сделок, бюджет и машина состояний покупки.
-- Покупка (PlaceBid, StartCommoditiesPurchase) вызывается только из OnBuyClick,
-- а он только из OnClick кнопки или биндинга: это защищённые функции.
local _, VF = ...
local L = VF.L
local Money = VF.Money
local S = VF.STATE

local Buyer = {
	deals = {},          -- отсортированный список сделок
	nextId = 0,
	skipped = {},        -- [DealKey] = true, пропущено игроком в этом скане
	selectedKey = nil,   -- сделка, выбранная кликом по строке
	pending = nil,       -- текущая покупка
	autoVerify = false,  -- перепроверять следующий лот заранее, без клика
	doneAnnounced = {},  -- [mode] = true: уже сообщили, что покупать нечего
	mode = "vendor",     -- "vendor" — перепродажа, "craft" — ингредиенты для крафта
	bagWarned = false,
}
VF.Buyer = Buyer

local SERVER_TIMEOUT = 10 -- с
local FRESH_TTL = 30      -- с, сколько считаем результаты поиска лота свежими
local QUOTE_TICK = 0.5
local ACTIVE_WINDOW = 180 -- с после последнего действия игрока, пока устаревший лот обновляется сам

local BUSY = {
	[S.BUYING_ITEM] = true,
	[S.COMMODITY_QUOTE] = true,
	[S.COMMODITY_CONFIRM] = true,
	[S.COMMODITY_PURCHASE] = true,
}

local function DealKey(d)
	if d.type == "item" then
		return "a" .. d.auctionID
	end
	return "c" .. d.itemID
end
Buyer.DealKey = DealKey

local function DealName(d)
	return d.link or d.name or ("item:" .. d.itemID)
end

function Buyer:IsBusy()
	return BUSY[VF.state] == true
end

---------------------------------------------------------------------------
-- Список сделок

function Buyer:NewDeal(d)
	self.nextId = self.nextId + 1
	d.id = self.nextId
	local cand = d.cand
	d.itemID, d.itemKey, d.keyStr = cand.itemID, cand.itemKey, cand.keyStr
	local data = VF.Scanner:GetItemData(d.itemID)
	if data then
		d.name, d.quality, d.icon = data.name, data.quality, data.icon
		d.link = d.link or data.link
	end
	if d.link then
		d.name = d.link:match("%[(.-)%]") or d.name
	end
	d.name = d.name or ("item:" .. d.itemID)
	d.profit = d.sellPrice * d.quantity - d.cost
	return d
end

function Buyer:SortDeals()
	local byPercent = VF:Settings().sortBy == "percent"
	table.sort(self.deals, function(a, b)
		if byPercent then
			-- a.profit / a.cost > b.profit / b.cost без деления
			local pa, pb = a.profit * b.cost, b.profit * a.cost
			if pa ~= pb then
				return pa > pb
			end
		end
		if a.profit ~= b.profit then
			return a.profit > b.profit
		end
		return a.id < b.id
	end)
end

-- Результаты поиска по ключу предмета заменяют все его прежние сделки.
function Buyer:SetDealsForKey(cand, newDeals)
	local now = GetTime()
	local ks = cand.keyStr
	self:RemoveWhere(function(d) return d.keyStr == ks end, true)
	for _, d in ipairs(newDeals) do
		if not self.skipped[DealKey(d)] and not VF:IsBlacklisted(d.itemID) then
			d.verifiedAt = now
			self.deals[#self.deals + 1] = d
		end
	end
	self:SortDeals()
	self:OnDealsChanged()
end

function Buyer:RemoveWhere(pred, silent)
	local removed = false
	for i = #self.deals, 1, -1 do
		if pred(self.deals[i]) then
			table.remove(self.deals, i)
			removed = true
		end
	end
	if removed and not silent then
		self:OnDealsChanged()
	end
	return removed
end

function Buyer:RemoveDeal(d, silent)
	local key = DealKey(d)
	return self:RemoveWhere(function(x) return DealKey(x) == key end, silent)
end

function Buyer:ClearDeals()
	wipe(self.deals)
	wipe(self.skipped)
	self.selectedKey = nil
	wipe(self.doneAnnounced)
	self.bagWarned = false
	VF:RefreshList()
end

function Buyer:SetMode(mode)
	mode = mode == "craft" and "craft" or "vendor"
	if VF.db then
		VF.db.mode = mode
	end
	if self.mode == mode then
		return
	end
	self.mode = mode
	self:Touch()
	VF:RefreshList()
	self:UpdateReadyState()
end

function Buyer:OnDealsChanged()
	VF:RefreshList()
	self:UpdateReadyState()
end

-- После смены настроек: убрать то, что больше не проходит фильтры, и пересортировать.
function Buyer:Revalidate()
	self:RemoveWhere(function(d)
		return VF:IsBlacklisted(d.itemID) or not VF:IsProfitable(d.profit, d.cost)
	end, true)
	self:SortDeals()
	VF.Craft:Rebuild()
	VF:RefreshList()
	self:UpdateReadyState()
end

function Buyer:Touch()
	self.lastActivity = GetTime()
end

function Buyer:Select(d)
	self:Touch()
	self.selectedKey = DealKey(d)
	VF:RefreshList()
	self:UpdateReadyState()
end

function Buyer:IsSelected(d)
	return self.selectedKey ~= nil and DealKey(d) == self.selectedKey
end

function Buyer:GetSelected()
	if not self.selectedKey then
		return nil
	end
	for _, d in ipairs(self.deals) do
		if DealKey(d) == self.selectedKey then
			return d
		end
	end
	self.selectedKey = nil
	return nil
end

function Buyer:SkipDeal(d)
	self.skipped[DealKey(d)] = true
	if self.selectedKey == DealKey(d) then
		self.selectedKey = nil
	end
	self:RemoveDeal(d, true)
	VF:Print(L.MSG_SKIPPED, DealName(d))
	VF:RefreshList()
	self:UpdateReadyState()
end

function Buyer:Blacklist(d)
	VF:Settings().blacklist[d.itemID] = true
	self:RemoveWhere(function(x) return x.itemID == d.itemID end, true)
	VF:Print(L.MSG_BLACKLISTED, DealName(d))
	VF:RefreshList()
	self:UpdateReadyState()
	if VF.Options then
		VF.Options:Load()
	end
end

---------------------------------------------------------------------------
-- Бюджет

-- План покупки сделки с учётом бюджета и лимита штук. nil и причина ("budget" | "limit"), если купить нельзя.
function Buyer:MakePlan(d, budgetLeft)
	local settings = VF:Settings()
	local room = settings.maxPerItem - (VF.session.bought[d.itemID] or 0)
	if room <= 0 then
		return nil, "limit"
	end
	if d.type == "item" then
		if d.quantity > room then
			return nil, "limit"
		end
		if d.cost > budgetLeft then
			return nil, "budget"
		end
		return { deal = d, quantity = d.quantity, cost = d.cost, profit = d.profit }
	end

	-- Товар: если на всё не хватает, урезаем количество, идя по строкам от дешёвых.
	local qty, cost, limitedBy = 0, 0, nil
	for _, row in ipairs(d.rows) do
		local take = math.min(row.quantity, room - qty)
		local affordable = math.floor((budgetLeft - cost) / row.unitPrice)
		if affordable < take then
			take = affordable
			limitedBy = "budget"
		end
		if take > 0 then
			qty = qty + take
			cost = cost + take * row.unitPrice
		end
		if limitedBy or qty >= room then
			break
		end
	end
	if qty <= 0 then
		return nil, limitedBy or "limit"
	end
	local profit = d.sellPrice * qty - cost
	if not VF:IsProfitable(profit, cost) then
		return nil, limitedBy or "limit"
	end
	return { deal = d, quantity = qty, cost = cost, profit = profit }
end

-- Следующая покупка: выбранная строка, если она по карману, иначе первая подходящая по сортировке.
function Buyer:GetNext()
	if self.mode == "craft" then
		return VF.Craft:GetNextPurchase()
	end
	local budgetLeft = VF:GetBudgetLeft()
	local selected = self:GetSelected()
	if selected then
		local plan = self:MakePlan(selected, budgetLeft)
		if plan then
			return plan
		end
	end
	local reason
	for _, d in ipairs(self.deals) do
		local plan, why = self:MakePlan(d, budgetLeft)
		if plan then
			return plan
		end
		if why == "budget" or not reason then
			reason = why
		end
	end
	return nil, reason
end

---------------------------------------------------------------------------
-- Состояние READY / VERIFYING / DONE

-- Лот обычного предмета покупаем, только если его недавно видели в результатах поиска,
-- и эти результаты сейчас загружены в клиенте.
function Buyer:IsFresh(d)
	if d.type ~= "item" then
		return true
	end
	return d.verifiedAt ~= nil and GetTime() - d.verifiedAt < FRESH_TTL
		and VF.Refiner.lastResultKey == d.keyStr
end

function Buyer:UpdateReadyState()
	local st = VF.state
	if st ~= S.READY and st ~= S.DONE then
		VF:Refresh()
		return
	end
	local plan, reason = self:GetNext()
	if not plan then
		VF.state = S.DONE
		if reason ~= "wait" and not self.doneAnnounced[self.mode] then
			self.doneAnnounced[self.mode] = true
			self:AnnounceDone(reason)
		end
		VF:Refresh()
		return
	end
	self.doneAnnounced[self.mode] = nil
	VF.state = S.READY
	if self.autoVerify and VF.ahOpen and not self:IsFresh(plan.deal) then
		self:Verify(plan.deal)
		return
	end
	VF:Refresh()
end

function Buyer:Verify(d)
	VF.state = S.VERIFYING
	VF:Refresh()
	local ks = d.keyStr
	-- В конец очереди: поиск-перепроверка должен быть последним, тогда его результаты останутся текущими.
	VF.Refiner:Enqueue(d.cand, false, function(ok)
		if VF.state ~= S.VERIFYING then
			return
		end
		if not ok then
			self:RemoveWhere(function(x) return x.keyStr == ks end, true)
			VF:Print(L.MSG_VERIFY_FAILED, DealName(d))
			VF:RefreshList()
		end
		VF.state = S.READY
		self:UpdateReadyState()
	end)
end

-- Раз в пару секунд, пока панель открыта: устаревший следующий лот перепроверяем заранее,
-- чтобы клик по кнопке сразу покупал. Только пока игрок недавно что-то делал.
function Buyer:Tick()
	if VF.state == S.READY and VF.ahOpen and self.autoVerify
		and GetTime() - (self.lastActivity or 0) < ACTIVE_WINDOW then
		local plan = self:GetNext()
		if plan and not self:IsFresh(plan.deal) then
			self:Verify(plan.deal)
			return
		end
	end
	VF:Refresh()
end

function Buyer:OnRefineComplete()
	if #self.deals > 0 then
		VF:Print(L.MSG_REFINE_DONE, #self.deals)
	end
	VF.Craft:OnRefineComplete()
	self:Touch()
	self.autoVerify = true
	wipe(self.doneAnnounced)
	VF.state = S.READY
	self:UpdateReadyState()
end

function Buyer:AnnounceDone(reason)
	local s = VF.session
	if reason == "budget" then
		VF:Print(L.MSG_BUDGET_DONE)
	elseif self.mode == "craft" then
		if reason ~= "craft_done" then
			return -- о том, что выгодного крафта нет, уже сказал Craft:OnRefineComplete
		end
		VF:Print(L.MSG_CRAFT_ALL_BOUGHT)
	elseif #self.deals == 0 and s.count == 0 then
		VF:Print(L.MSG_NO_DEALS)
	else
		VF:Print(L.MSG_ALL_DONE)
	end
	if s.count > 0 then
		self:PrintSummary()
	end
end

function Buyer:PrintSummary()
	local s = VF.session
	VF:Print(L.MSG_SUMMARY, s.count, Money.Format(s.spent), Money.Format(s.expectedVendor),
		Money.Format(s.expectedVendor - s.spent))
	if s.count > 0 then
		VF:Print(L.MSG_MAIL_HINT)
	end
end

function Buyer:WarnBagsOnce()
	if not self.bagWarned and VF:GetFreeBagSlots() < 1 then
		self.bagWarned = true
		VF:Print(L.MSG_BAGS_FULL)
	end
end

---------------------------------------------------------------------------
-- Покупка. Один клик = одна покупка.

function Buyer:OnBuyClick()
	local st = VF.state
	if st == S.COMMODITY_CONFIRM then
		self:ConfirmCommodity()
		return
	end
	if st ~= S.READY then
		return
	end
	if not VF.ahOpen then
		VF:Print(L.MSG_NEED_AH)
		return
	end
	self:Touch()
	self.autoVerify = true
	local plan = self:GetNext()
	if not plan then
		self:UpdateReadyState()
		return
	end
	local d = plan.deal
	if not self:IsFresh(d) then
		self:Verify(d) -- клик уходит на перепроверку, покупка следующим кликом
		return
	end
	self:WarnBagsOnce()
	if d.type == "item" then
		self:BuyItem(plan)
	else
		self:StartCommodity(plan)
	end
end

function Buyer:BuyItem(plan)
	local d = plan.deal
	local p = {
		kind = "item",
		deal = d,
		quantity = plan.quantity,
		cost = plan.cost,
		auctionID = d.auctionID,
		purchase = plan,
		moneyBefore = GetMoney(),
	}
	self.pending = p
	VF.state = S.BUYING_ITEM
	C_AuctionHouse.PlaceBid(d.auctionID, d.cost)
	if self.pending == p then
		self:ArmTimeout(p)
	end
	VF:Refresh()
end

function Buyer:StartCommodity(plan)
	local d = plan.deal
	local p = {
		kind = "commodity",
		deal = d,
		itemID = d.itemID,
		quantity = plan.quantity,
		expectedTotal = plan.cost,
		purchase = plan,
		moneyBefore = GetMoney(),
	}
	self.pending = p
	VF.state = S.COMMODITY_QUOTE
	C_AuctionHouse.StartCommoditiesPurchase(d.itemID, plan.quantity)
	if self.pending == p and VF.state == S.COMMODITY_QUOTE then
		self:ArmTimeout(p)
	end
	VF:Refresh()
end

function Buyer:ConfirmCommodity()
	local p = self.pending
	if not p or p.kind ~= "commodity" then
		VF.state = S.READY
		self:UpdateReadyState()
		return
	end
	self:StopQuoteWatch()
	VF.state = S.COMMODITY_PURCHASE
	p.moneyBefore = GetMoney()
	C_AuctionHouse.ConfirmCommoditiesPurchase(p.itemID, p.quantity)
	if self.pending == p and VF.state == S.COMMODITY_PURCHASE then
		self:ArmTimeout(p)
	end
	VF:Refresh()
end

-- Сервер назвал цену товара: если она хуже ожидаемой или прибыль ниже порогов, отменяем.
function Buyer:OnCommodityPrice(unitPrice, totalPrice)
	local p = self.pending
	local st = VF.state
	if not p or p.kind ~= "commodity" or (st ~= S.COMMODITY_QUOTE and st ~= S.COMMODITY_CONFIRM) then
		return
	end
	local d = p.deal
	local profit, ok
	if d.reagent then
		-- Ингредиент: выгодность считается для всего рецепта, здесь достаточно, что цена не выросла.
		profit = p.purchase.profit + p.expectedTotal - totalPrice
		ok = totalPrice <= p.expectedTotal
	else
		profit = d.sellPrice * p.quantity - totalPrice
		ok = totalPrice <= p.expectedTotal and VF:IsProfitable(profit, totalPrice)
	end
	if not ok then
		C_AuctionHouse.CancelCommoditiesPurchase()
		self:Fail(true, L.MSG_PRICE_CHANGED, DealName(d), Money.Format(p.expectedTotal), Money.Format(totalPrice))
		return
	end
	p.quoteTotal, p.quoteProfit = totalPrice, profit
	self:CancelTimeout()
	VF.state = S.COMMODITY_CONFIRM
	self:StartQuoteWatch(p)
	VF:Refresh()
end

function Buyer:OnCommodityUnavailable(selfFound)
	local p = self.pending
	local st = VF.state
	if not p or p.kind ~= "commodity" or not BUSY[st] then
		return
	end
	C_AuctionHouse.CancelCommoditiesPurchase()
	if selfFound and not p.deal.reagent then
		self.skipped[DealKey(p.deal)] = true
		self:Fail(false, L.MSG_SELF_FOUND, DealName(p.deal))
	else
		self:Fail(true, L.MSG_PRICE_UNAVAILABLE, DealName(p.deal))
	end
end

function Buyer:OnAuctionError(err)
	local p = self.pending
	local st = VF.state
	if not p or (st ~= S.BUYING_ITEM and st ~= S.COMMODITY_QUOTE and st ~= S.COMMODITY_PURCHASE) then
		return
	end
	if st == S.COMMODITY_QUOTE then
		C_AuctionHouse.CancelCommoditiesPurchase()
	end
	self:Fail(p.kind == "commodity", L.MSG_BUY_ERROR, DealName(p.deal), self:ErrorText(err))
end

function Buyer:ErrorText(err)
	local name
	for k, v in pairs(Enum.AuctionHouseError or {}) do
		if v == err then
			name = k
			break
		end
	end
	if name and L.AH_ERRORS[name] then
		return L.AH_ERRORS[name]
	end
	if AuctionHouseUtil and AuctionHouseUtil.GetErrorText then
		local text = AuctionHouseUtil.GetErrorText(err)
		if text and text ~= "" then
			return text
		end
	end
	return L.AH_ERROR_UNKNOWN:format(name or tostring(err))
end

-- Запасной признак успеха: деньги списались на сумму покупки.
function Buyer:OnMoneyChanged()
	local p = self.pending
	if p then
		local spent = p.moneyBefore - GetMoney()
		if VF.state == S.BUYING_ITEM and spent >= p.cost then
			self:Success(p.cost)
			return
		elseif VF.state == S.COMMODITY_PURCHASE and p.quoteTotal and spent >= p.quoteTotal then
			self:Success(p.quoteTotal)
			return
		end
	end
	if VF.state == S.READY or VF.state == S.DONE then
		self:UpdateReadyState()
	else
		VF:Refresh()
	end
end

function Buyer:Success(cost)
	local p = self.pending
	if not p then
		return
	end
	self:Finish()
	local d = p.deal
	local qty = p.quantity
	local s = VF.session
	if d.reagent then
		self:ReagentBought(p, cost)
		return
	end
	local vendor = d.sellPrice * qty
	s.spent = s.spent + cost
	s.expectedVendor = s.expectedVendor + vendor
	s.count = s.count + 1
	s.bought[d.itemID] = (s.bought[d.itemID] or 0) + qty
	local toSell = VF.db.stats.toSell
	toSell[d.itemID] = (toSell[d.itemID] or 0) + qty
	VF:Print(L.MSG_BOUGHT, DealName(d), qty, Money.Format(cost), Money.Format(vendor - cost))
	if PlaySound and SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND then
		PlaySound(SOUNDKIT.LOOT_WINDOW_COIN_SOUND)
	end
	VF.state = S.READY
	self:RemoveDeal(d, true)
	if p.kind == "commodity" then
		VF.Refiner:Enqueue(d.cand, false) -- остаток дешёвых лотов пересчитаем
	end
	VF:RefreshList()
	self:UpdateReadyState()
end

-- Ингредиент для крафта куплен. Выручку у торговца засчитываем долей от плана рецепта.
function Buyer:ReagentBought(p, cost)
	local d, s = p.deal, VF.session
	local plan = p.purchase and p.purchase.craftPlan
	local value = cost
	if plan and plan.cost > 0 then
		value = math.floor(cost * plan.revenue / plan.cost)
	end
	s.spent = s.spent + cost
	s.expectedVendor = s.expectedVendor + value
	s.count = s.count + 1
	VF:Print(L.MSG_BOUGHT_REAGENT, p.purchase and p.purchase.recipeName or "?", DealName(d), p.quantity, Money.Format(cost))
	if PlaySound and SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND then
		PlaySound(SOUNDKIT.LOOT_WINDOW_COIN_SOUND)
	end
	VF.state = S.READY
	VF.Craft:OnPurchased(d, p.quantity, p.purchase)
	VF:RefreshList()
	self:UpdateReadyState()
end

-- Пересчитать сделку после неудачной покупки: новый поиск по предмету.
function Buyer:Rerefine(d)
	if d.reagent then
		VF.Craft:MarkStale(d.itemID)
	else
		VF.Refiner:Enqueue(d.cand, false)
	end
end

function Buyer:Fail(rerefine, msg, ...)
	local p = self.pending
	self:Finish()
	VF.state = S.READY
	if msg then
		VF:Print(msg, ...)
	end
	if p then
		self:RemoveDeal(p.deal, true)
		if rerefine then
			self:Rerefine(p.deal)
		end
	end
	VF:RefreshList()
	self:UpdateReadyState()
end

function Buyer:ArmTimeout(p)
	self:CancelTimeout()
	self.timer = C_Timer.NewTimer(SERVER_TIMEOUT, function()
		self.timer = nil
		if self.pending ~= p then
			return
		end
		if VF.state == S.COMMODITY_QUOTE then
			C_AuctionHouse.CancelCommoditiesPurchase()
		end
		self:Finish()
		VF.state = S.READY
		VF:Print(L.MSG_TIMEOUT, SERVER_TIMEOUT)
		if p.kind == "commodity" then
			self:RemoveDeal(p.deal, true)
			self:Rerefine(p.deal)
		else
			p.deal.verifiedAt = nil -- перед повторной попыткой лот перепроверим
		end
		VF:RefreshList()
		self:UpdateReadyState()
	end)
end

function Buyer:CancelTimeout()
	if self.timer then
		self.timer:Cancel()
		self.timer = nil
	end
end

-- Цена товара держится ограниченное время (как в стандартном окне покупки).
function Buyer:StartQuoteWatch(p)
	self:StopQuoteWatch()
	if not C_AuctionHouse.GetQuoteDurationRemaining then
		return
	end
	self.quoteTicker = C_Timer.NewTicker(QUOTE_TICK, function()
		if self.pending ~= p or VF.state ~= S.COMMODITY_CONFIRM then
			self:StopQuoteWatch()
			return
		end
		local remaining = C_AuctionHouse.GetQuoteDurationRemaining() or 0
		if remaining > 0 then
			p.quoteSeen = true
			VF:Refresh()
		elseif p.quoteSeen then
			C_AuctionHouse.CancelCommoditiesPurchase()
			self:Finish()
			VF.state = S.READY
			VF:Print(L.MSG_QUOTE_EXPIRED, DealName(p.deal))
			self:UpdateReadyState()
		end
	end)
end

function Buyer:StopQuoteWatch()
	if self.quoteTicker then
		self.quoteTicker:Cancel()
		self.quoteTicker = nil
	end
end

function Buyer:Finish()
	self:CancelTimeout()
	self:StopQuoteWatch()
	self.pending = nil
end

-- Стоп, новый скан или закрытие аукциона.
function Buyer:Abort()
	local st = VF.state
	if self.pending and (st == S.COMMODITY_QUOTE or st == S.COMMODITY_CONFIRM) then
		C_AuctionHouse.CancelCommoditiesPurchase()
	end
	self:Finish()
	self.autoVerify = false
	if BUSY[st] or st == S.VERIFYING then
		VF.state = S.READY
	end
end

-- Кнопка «Пропустить»: убрать следующую сделку (или отменить подтверждение товара).
-- В режиме крафта пропускается весь рецепт.
function Buyer:Skip()
	self:Touch()
	local st = VF.state
	local target
	if (st == S.COMMODITY_QUOTE or st == S.COMMODITY_CONFIRM) and self.pending then
		target = self.pending.purchase or { deal = self.pending.deal }
		C_AuctionHouse.CancelCommoditiesPurchase()
		self:Finish()
	elseif st == S.READY or st == S.VERIFYING then
		target = self:GetNext()
	else
		return
	end
	VF.state = S.READY
	if target and target.recipe then
		VF.Craft:SkipRecipe(target.recipe)
	elseif target and target.deal then
		self:SkipDeal(target.deal)
	else
		self:UpdateReadyState()
	end
end

-- Текст и доступность главной кнопки.
function Buyer:GetButtonState()
	local st = VF.state
	local p = self.pending
	if st == S.COMMODITY_CONFIRM and p then
		local text = L.BUY_CONFIRM:format(p.deal.name, p.quantity, Money.FormatShort(p.quoteTotal),
			Money.FormatShort(p.quoteProfit))
		local remaining = C_AuctionHouse.GetQuoteDurationRemaining and C_AuctionHouse.GetQuoteDurationRemaining()
		if remaining and remaining > 0 then
			text = ("%s [%d]"):format(text, math.floor(remaining))
		end
		return text, true
	elseif st == S.VERIFYING then
		return L.BUY_VERIFYING, false
	elseif st == S.COMMODITY_QUOTE then
		return L.BUY_QUOTE, false
	elseif st == S.BUYING_ITEM or st == S.COMMODITY_PURCHASE then
		return L.BUY_WAIT, false
	elseif st == S.READY or st == S.DONE then
		local plan, reason = self:GetNext()
		if plan and plan.recipe then
			return L.BUY_REAGENT:format(plan.deal.name, plan.quantity, Money.FormatShort(plan.cost),
				plan.recipeName or "?"), VF.ahOpen
		elseif plan and not self:IsFresh(plan.deal) then
			return L.BUY_REFRESH:format(plan.deal.name), VF.ahOpen
		elseif plan then
			return L.BUY_DEAL:format(plan.deal.name, plan.quantity, Money.FormatShort(plan.cost),
				Money.FormatShort(plan.profit)), VF.ahOpen
		end
		if reason == "budget" then
			return L.BUY_BUDGET, false
		elseif reason == "wait" then
			return L.BUY_REFRESHING, false
		elseif self.mode == "craft" then
			return reason == "craft_done" and L.BUY_CRAFT_DONE or L.BUY_NO_CRAFT, false
		end
		return L.BUY_NO_DEALS, false
	end
	return L.BTN_BUY, false
end

---------------------------------------------------------------------------
-- События

VF:On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(_, auctionID)
	local p = Buyer.pending
	if p and p.kind == "item" and VF.state == S.BUYING_ITEM and p.auctionID == auctionID then
		Buyer:Success(p.cost)
	end
end)

VF:On("AUCTION_HOUSE_SHOW_ERROR", function(_, err)
	Buyer:OnAuctionError(err)
end)

VF:On("COMMODITY_PRICE_UPDATED", function(_, unitPrice, totalPrice)
	Buyer:OnCommodityPrice(unitPrice, totalPrice)
end)

VF:On("COMMODITY_PRICE_UNAVAILABLE", function()
	Buyer:OnCommodityUnavailable(false)
end)

VF:On("COMMODITY_PRICE_UNAVAILABLE_SELF_FOUND", function()
	Buyer:OnCommodityUnavailable(true)
end)

VF:On("COMMODITY_PURCHASE_SUCCEEDED", function()
	local p = Buyer.pending
	if p and p.kind == "commodity" and VF.state == S.COMMODITY_PURCHASE then
		Buyer:Success(p.quoteTotal or p.expectedTotal)
	end
end)

VF:On("COMMODITY_PURCHASE_FAILED", function()
	local p = Buyer.pending
	if p and p.kind == "commodity" and VF.state == S.COMMODITY_PURCHASE then
		Buyer:Fail(true, L.MSG_COMMODITY_FAILED, DealName(p.deal))
	end
end)

VF:On("PLAYER_MONEY", function()
	Buyer:OnMoneyChanged()
end)
