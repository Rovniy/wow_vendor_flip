-- Фаза 2: SendSearchQuery по кандидатам, точный расчёт сделок, очередь запросов.
-- Этот же модуль перепроверяет лоты перед покупкой и пересчитывает сделки после неудач.
local _, VF = ...
local S = VF.STATE

local Refiner = {
	queue = {},     -- запросы { cand, counted, callbacks, retries, pages, inFlight, timer }
	current = nil,  -- запрос, ответ на который ждём
	total = 0,      -- кандидатов в текущем проходе
	done = 0,
	refining = false,
	lastSend = 0,
	lastResultKey = nil, -- keyStr последнего поиска, результаты которого есть у клиента
}
VF.Refiner = Refiner

local MIN_INTERVAL = 0.7  -- с; документация: не больше 100 SendSearchQuery в минуту
local RESULT_TIMEOUT = 8  -- с
local MAX_EXTRA_PAGES = 5 -- сколько раз дозагружать результаты по одному предмету
local MAX_RETRIES = 1

-- Один и тот же предмет может быть и сделкой на перепродажу, и ингредиентом крафта.
local function SameRequest(a, b)
	return a.keyStr == b.keyStr and not a.reagent == not b.reagent
end

-- Те же сортировки, что использует стандартный интерфейс для поиска по предмету.
local function SearchSorts()
	local order = Enum.AuctionHouseSortOrder
	return {
		{ sortOrder = order.Buyout, reverseSort = false },
		{ sortOrder = order.Bid, reverseSort = false },
	}
end

function Refiner:StartRefining(candidates)
	wipe(self.queue)
	self.total = #candidates
	self.done = 0
	self.refining = true
	for _, cand in ipairs(candidates) do
		self.queue[#self.queue + 1] = { cand = cand, counted = true }
	end
	VF:SetState(S.REFINING)
	self:CheckComplete()
	self:Pump()
end

-- Внеочередной (urgent) или фоновый поиск по одному предмету. onDone(ok) вызывается после ответа.
function Refiner:Enqueue(cand, urgent, onDone)
	local cur = self.current
	if cur and SameRequest(cur.cand, cand) then
		if onDone then
			cur.callbacks = cur.callbacks or {}
			table.insert(cur.callbacks, onDone)
		end
		return
	end
	for i, req in ipairs(self.queue) do
		if SameRequest(req.cand, cand) then
			if onDone then
				req.callbacks = req.callbacks or {}
				table.insert(req.callbacks, onDone)
			end
			if urgent and i > 1 then
				table.remove(self.queue, i)
				table.insert(self.queue, 1, req)
			end
			self:Pump()
			return
		end
	end
	local req = { cand = cand, callbacks = onDone and { onDone } or nil }
	if urgent then
		table.insert(self.queue, 1, req)
	else
		self.queue[#self.queue + 1] = req
	end
	self:Pump()
end

function Refiner:Stop()
	wipe(self.queue)
	if self.current and self.current.timer then
		self.current.timer:Cancel()
	end
	self.current = nil
	self.refining = false
end

function Refiner:IsIdle()
	return self.current == nil and #self.queue == 0
end

function Refiner:Pump()
	if self.current or #self.queue == 0 or not VF.ahOpen then
		return
	end
	local wait = MIN_INTERVAL - (GetTime() - self.lastSend)
	if wait > 0.01 then
		if not self.pumpScheduled then
			self.pumpScheduled = true
			C_Timer.After(wait, function()
				self.pumpScheduled = false
				self:Pump()
			end)
		end
		return
	end

	local req = table.remove(self.queue, 1)
	self.current = req
	req.pages = 0
	req.inFlight = true
	req.sentAt = nil
	VF:RunWhenReady(function()
		if self.current ~= req then
			return
		end
		self.lastSend = GetTime()
		req.sentAt = self.lastSend
		self:ArmTimeout(req)
		C_AuctionHouse.SendSearchQuery(req.cand.itemKey, SearchSorts(), true)
	end)
end

function Refiner:ArmTimeout(req)
	if req.timer then
		req.timer:Cancel()
	end
	req.timer = C_Timer.NewTimer(RESULT_TIMEOUT, function()
		req.timer = nil
		if self.current ~= req then
			return
		end
		self.current = nil
		req.retries = (req.retries or 0) + 1
		if req.retries <= MAX_RETRIES then
			table.insert(self.queue, 1, req)
			self:Pump()
		else
			self:Complete(req, false)
		end
	end)
end

function Refiner:OnResults(isCommodity, itemID, itemKey)
	local req = self.current
	if not req or itemID ~= req.cand.itemID then
		-- Чужой поиск (стандартный интерфейс или другой аддон) сменил текущие результаты клиента.
		if isCommodity then
			self.lastResultKey = nil
		elseif itemKey then
			self.lastResultKey = VF.KeyStr(itemKey)
		end
		return
	end
	-- Ответ приходит не раньше следующего кадра после запроса; повторы события на прошлый ответ отсекаем.
	if not req.inFlight or not req.sentAt or GetTime() <= req.sentAt then
		return
	end
	self:HandleResults(req, isCommodity)
end

function Refiner:HandleResults(req, isCommodity)
	req.inFlight = false
	if req.timer then
		req.timer:Cancel()
		req.timer = nil
	end

	local done, deals
	if isCommodity then
		done, deals = self:ProcessCommodity(req)
	else
		done, deals = self:ProcessItem(req)
	end
	if done then
		self:Complete(req, true, deals)
		return
	end

	-- Дешёвые лоты могут быть и на следующей странице результатов.
	req.pages = req.pages + 1
	req.inFlight = true
	req.sentAt = nil
	VF:RunWhenReady(function()
		if self.current ~= req then
			return
		end
		req.sentAt = GetTime()
		self:ArmTimeout(req)
		local full
		if isCommodity then
			full = C_AuctionHouse.RequestMoreCommoditySearchResults(req.cand.itemID)
		else
			full = C_AuctionHouse.RequestMoreItemSearchResults(req.cand.itemKey)
		end
		if full and self.current == req and req.inFlight then
			-- Грузить больше нечего, события может не быть: считаем по тому, что есть.
			req.pages = MAX_EXTRA_PAGES
			self:HandleResults(req, isCommodity)
		end
	end)
end

-- Обычные предметы: каждая строка с выкупом и без своих лотов = отдельная сделка.
function Refiner:ProcessItem(req)
	local cand = req.cand
	if cand.reagent then
		return true, nil -- ингредиент не «товар»: такие аддон не покупает
	end
	local key = cand.itemKey
	local settings = VF:Settings()
	local n = C_AuctionHouse.GetNumItemSearchResults(key) or 0
	local deals = {}
	local lastUnit
	for i = 1, n do
		local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
		if r and r.buyoutAmount and r.buyoutAmount > 0 then
			local qty = r.quantity or 1
			lastUnit = r.buyoutAmount / qty
			if r.auctionID and not r.containsOwnerItem and not r.containsAccountItem then
				local sell = VF.Scanner:GetSellPriceForLink(r.itemLink) or cand.sellPrice
				local profit = sell * qty - r.buyoutAmount
				if VF:IsProfitable(profit, r.buyoutAmount) then
					deals[#deals + 1] = VF.Buyer:NewDeal({
						type = "item",
						cand = cand,
						auctionID = r.auctionID,
						quantity = qty,
						cost = r.buyoutAmount,
						sellPrice = sell,
						link = r.itemLink,
					})
				end
			end
		end
	end

	if lastUnit and lastUnit < cand.sellPrice and req.pages < MAX_EXTRA_PAGES
		and not C_AuctionHouse.HasFullItemSearchResults(key) then
		return false
	end

	-- Лимит штук на предмет: оставляем самые дешёвые за штуку.
	table.sort(deals, function(a, b)
		return a.cost * b.quantity < b.cost * a.quantity
	end)
	local kept, units = {}, 0
	for _, d in ipairs(deals) do
		if units + d.quantity <= settings.maxPerItem then
			kept[#kept + 1] = d
			units = units + d.quantity
		end
	end
	return true, kept
end

-- Товары: идём по строкам по возрастанию цены, пока цена за штуку даёт нужный процент прибыли.
function Refiner:ProcessCommodity(req)
	local cand = req.cand
	if cand.reagent then
		return self:ProcessReagent(req)
	end
	local itemID = cand.itemID
	local settings = VF:Settings()
	local sell = cand.sellPrice
	local unitMax = math.min(sell - 1, math.floor(sell * 100 / (100 + settings.minProfitPct)))
	local n = C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0
	local rows, qty, cost = {}, 0, 0
	local wantMore = n > 0
	for i = 1, n do
		local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
		if r then
			if r.unitPrice > unitMax then
				wantMore = false
				break
			end
			local available = (r.quantity or 0) - (r.numOwnerItems or 0)
			local take = math.min(available, settings.maxPerItem - qty)
			if take > 0 then
				rows[#rows + 1] = { unitPrice = r.unitPrice, quantity = take }
				qty = qty + take
				cost = cost + take * r.unitPrice
			end
			if qty >= settings.maxPerItem then
				wantMore = false
				break
			end
		end
	end

	if wantMore and req.pages < MAX_EXTRA_PAGES and not C_AuctionHouse.HasFullCommoditySearchResults(itemID) then
		return false
	end
	if qty <= 0 or not VF:IsProfitable(sell * qty - cost, cost) then
		return true, {}
	end
	return true, {
		VF.Buyer:NewDeal({
			type = "commodity",
			cand = cand,
			quantity = qty,
			cost = cost,
			sellPrice = sell,
			rows = rows,
		}),
	}
end

-- Ингредиент крафта: строки по возрастанию цены, пока цена ещё может окупиться
-- и пока не набрали столько, сколько могут съесть все рецепты.
function Refiner:ProcessReagent(req)
	local cand = req.cand
	local itemID = cand.itemID
	local n = C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0
	local rows, qty = {}, 0
	local wantMore = n > 0
	for i = 1, n do
		local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
		if r then
			if r.unitPrice > cand.maxUnit then
				wantMore = false
				break
			end
			local available = (r.quantity or 0) - (r.numOwnerItems or 0)
			if available > 0 then
				rows[#rows + 1] = { unitPrice = r.unitPrice, quantity = available }
				qty = qty + available
			end
			if qty >= cand.maxQty then
				wantMore = false
				break
			end
		end
	end
	if wantMore and req.pages < MAX_EXTRA_PAGES and not C_AuctionHouse.HasFullCommoditySearchResults(itemID) then
		return false
	end
	return true, rows
end

function Refiner:Complete(req, ok, deals)
	if self.current == req then
		self.current = nil
	end
	if req.timer then
		req.timer:Cancel()
		req.timer = nil
	end
	if ok then
		self.lastResultKey = req.cand.keyStr
		if req.cand.reagent then
			VF.Craft:SetRows(req.cand, deals)
		else
			VF.Buyer:SetDealsForKey(req.cand, deals or {})
		end
	elseif req.cand.reagent then
		VF.Craft:SetRows(req.cand, nil)
	end
	if req.counted then
		self.done = self.done + 1
	end
	if req.callbacks then
		for _, cb in ipairs(req.callbacks) do
			cb(ok)
		end
	end
	self:CheckComplete()
	self:Pump()
	VF:Refresh()
end

function Refiner:CheckComplete()
	if self.refining and self.done >= self.total then
		self.refining = false
		VF.Buyer:OnRefineComplete()
	end
end

VF:On("ITEM_SEARCH_RESULTS_UPDATED", function(_, itemKey)
	if itemKey then
		Refiner:OnResults(false, itemKey.itemID, itemKey)
	end
end)

VF:On("ITEM_SEARCH_RESULTS_ADDED", function(_, itemKey)
	if itemKey then
		Refiner:OnResults(false, itemKey.itemID, itemKey)
	end
end)

VF:On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, itemID)
	Refiner:OnResults(true, itemID)
end)

VF:On("COMMODITY_SEARCH_RESULTS_ADDED", function(_, itemID)
	Refiner:OnResults(true, itemID)
end)
