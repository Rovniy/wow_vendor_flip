-- Фаза 1: обзор аукциона, кэш цен торговцу, грубый фильтр кандидатов.
local _, VF = ...
local L = VF.L
local S = VF.STATE

local Scanner = {
	priceCache = {},  -- [itemID] = { sellPrice, name, link, quality, icon } | false (нельзя продать торговцу)
	pending = {},     -- [itemID] = { browse-результаты, ждущие загрузки данных о предмете }
	candidates = {},  -- [keyStr] = кандидат
	seen = {},        -- [keyStr] = true, уже обработанные результаты обзора
	numSeen = 0,
	numCandidates = 0,
	numPending = 0,
	active = false,
	browseDone = false,
}
VF.Scanner = Scanner

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local BIND_ON_ACQUIRE, BIND_QUEST = 1, 4
local BROWSE_TIMEOUT = 20    -- с, ожидание ответа на запрос обзора
local ITEM_LOAD_TIMEOUT = 10 -- с без новых данных о предметах после конца обзора
local MAX_FAILURES = 3
local QUALITY_FILTERS = { "PoorQuality", "CommonQuality", "UncommonQuality", "RareQuality",
	"EpicQuality", "LegendaryQuality", "ArtifactQuality" }

-- Данные о предмете из кэша клиента. nil — ещё не загружены, false — не продаётся торговцу.
function Scanner:GetItemData(itemID)
	local cached = self.priceCache[itemID]
	if cached ~= nil then
		return cached
	end
	local name, link, quality, _, _, _, _, _, _, icon, sellPrice, _, _, bindType = GetItemInfo(itemID)
	if not name then
		return nil
	end
	local data = false
	if sellPrice and sellPrice > 0 and bindType ~= BIND_ON_ACQUIRE and bindType ~= BIND_QUEST then
		data = { itemID = itemID, name = name, link = link, quality = quality, icon = icon, sellPrice = sellPrice }
	end
	self.priceCache[itemID] = data
	return data
end

-- Цена торговцу конкретного экземпляра (у экипировки она зависит от уровня предмета).
function Scanner:GetSellPriceForLink(link)
	if not link then
		return nil
	end
	local sellPrice = select(11, GetItemInfo(link))
	if sellPrice and sellPrice > 0 then
		return sellPrice
	end
	return nil
end

function Scanner:BuildQuery()
	local filters = {}
	local enum = Enum.AuctionHouseFilter
	if enum then
		for _, name in ipairs(QUALITY_FILTERS) do
			if enum[name] then
				filters[#filters + 1] = enum[name]
			end
		end
	end
	local order = Enum.AuctionHouseSortOrder
	return {
		searchString = "",
		sorts = {
			{ sortOrder = order.Price, reverseSort = false },
			{ sortOrder = order.Name, reverseSort = false },
		},
		filters = filters,
		itemClassFilters = {},
	}
end

function Scanner:Start()
	if not VF.ahOpen then
		VF:Print(L.MSG_NEED_AH)
		return
	end
	if VF.Buyer:IsBusy() and VF.state ~= S.COMMODITY_CONFIRM then
		VF:Print(L.MSG_BUSY)
		return
	end
	VF:StopAll()
	VF:NewSession()
	VF.Buyer:ClearDeals()
	VF.Craft:OnScanStart()
	wipe(self.candidates)
	wipe(self.seen)
	wipe(self.pending)
	self.numSeen, self.numCandidates, self.numPending = 0, 0, 0
	self.browseIndex = 0
	self.lastAddedAt = nil
	self.browseDone = false
	self.awaiting = false
	self.failures = 0
	self.active = true
	self.gen = VF.gen
	VF:SetState(S.SCANNING)
	VF:Print(L.MSG_SCAN_START)
	self:Send(false)
end

function Scanner:Stop()
	self.active = false
	self.awaiting = false
	if self.timer then
		self.timer:Cancel()
		self.timer = nil
	end
	if self.loadTimer then
		self.loadTimer:Cancel()
		self.loadTimer = nil
	end
end

-- Отправить первый запрос обзора или запрос следующей страницы.
function Scanner:Send(more)
	local gen = self.gen
	self.awaiting = true
	self.sentAt = nil
	VF:RunWhenReady(function()
		if not self.active or gen ~= self.gen then
			return
		end
		self.sentAt = GetTime()
		self:ArmTimeout()
		if more then
			C_AuctionHouse.RequestMoreBrowseResults()
		else
			C_AuctionHouse.SendBrowseQuery(self:BuildQuery())
		end
	end)
end

function Scanner:ArmTimeout()
	if self.timer then
		self.timer:Cancel()
	end
	local gen = self.gen
	self.timer = C_Timer.NewTimer(BROWSE_TIMEOUT, function()
		self.timer = nil
		if self.active and gen == self.gen and not self.browseDone then
			self:OnFailure()
		end
	end)
end

function Scanner:OnFailure()
	if self.timer then
		self.timer:Cancel()
		self.timer = nil
	end
	self.failures = self.failures + 1
	if self.failures > MAX_FAILURES then
		VF:Print(L.MSG_SCAN_FAILED)
		self:FinishBrowse()
		return
	end
	VF:Print(L.MSG_SCAN_RETRY)
	local gen = self.gen
	C_Timer.After(2, function()
		if self.active and gen == self.gen and not self.browseDone then
			self:Send(self.numSeen > 0)
		end
	end)
end

function Scanner:OnBrowseResults(results, first)
	if not self.active or self.browseDone then
		return
	end
	if results then
		for i = first or 1, #results do
			self:ProcessResult(results[i])
		end
	end
	VF:Refresh()
	-- UPDATED и ADDED приходят на один ответ в одном кадре (GetTime() в кадре не меняется).
	-- Ответом на запрос считаем только событие из более позднего кадра, чем отправка.
	if not self.awaiting or not self.sentAt or GetTime() <= self.sentAt then
		return
	end
	self.awaiting = false
	if self.timer then
		self.timer:Cancel()
		self.timer = nil
	end
	if C_AuctionHouse.HasFullBrowseResults() then
		self:FinishBrowse()
	else
		self:Send(true)
	end
end

function Scanner:ProcessResult(r)
	local key = r and r.itemKey
	if not key then
		return
	end
	local ks = VF.KeyStr(key)
	if self.seen[ks] then
		return
	end
	self.seen[ks] = true
	self.numSeen = self.numSeen + 1

	local itemID = key.itemID
	VF.Craft:OnBrowseResult(key, ks, r)
	if VF:IsBlacklisted(itemID) then
		return
	end
	if r.containsOwnerItem and (r.totalQuantity or 0) <= 1 then
		return -- единственный лот и тот наш
	end
	if not r.minPrice or r.minPrice <= 0 then
		return
	end

	local data = self:GetItemData(itemID)
	if data == nil then
		local list = self.pending[itemID]
		if not list then
			list = {}
			self.pending[itemID] = list
			self.numPending = self.numPending + 1
			C_Item.RequestLoadItemDataByID(itemID)
		end
		list[#list + 1] = { key = key, ks = ks, minPrice = r.minPrice, totalQuantity = r.totalQuantity }
		return
	end
	self:Evaluate(data, key, ks, r.minPrice, r.totalQuantity)
end

-- Грубый фильтр: цена торговцу хотя бы на 1 медь выше минимальной цены на аукционе.
function Scanner:Evaluate(data, key, ks, minPrice, totalQuantity)
	if not data or self.candidates[ks] then
		return
	end
	if data.sellPrice - minPrice < 1 then
		return
	end
	local qty = math.min(totalQuantity or 1, VF:Settings().maxPerItem)
	self.candidates[ks] = {
		itemKey = key,
		keyStr = ks,
		itemID = data.itemID,
		sellPrice = data.sellPrice,
		minPrice = minPrice,
		potential = (data.sellPrice - minPrice) * math.max(qty, 1),
	}
	self.numCandidates = self.numCandidates + 1
end

function Scanner:OnItemLoaded(itemID, success)
	local list = self.pending[itemID]
	if not list then
		return
	end
	self.pending[itemID] = nil
	self.numPending = self.numPending - 1
	self.lastLoadAt = GetTime()
	if success ~= false then
		local data = self:GetItemData(itemID)
		if data ~= nil then
			for _, e in ipairs(list) do
				self:Evaluate(data, e.key, e.ks, e.minPrice, e.totalQuantity)
			end
		end
	end
	if self.active and self.browseDone and self.numPending <= 0 then
		self:FinishScan()
	end
end

function Scanner:FinishBrowse()
	self.browseDone = true
	self.awaiting = false
	if self.timer then
		self.timer:Cancel()
		self.timer = nil
	end
	if self.numPending <= 0 then
		self:FinishScan()
		return
	end
	-- Ждём, пока данные о предметах продолжают приходить; 10 с без прогресса — идём дальше.
	local gen = self.gen
	self.lastLoadAt = GetTime()
	self.loadTimer = C_Timer.NewTicker(1, function()
		if not self.active or gen ~= self.gen then
			if self.loadTimer then
				self.loadTimer:Cancel()
				self.loadTimer = nil
			end
			return
		end
		VF:Refresh()
		if GetTime() - self.lastLoadAt >= ITEM_LOAD_TIMEOUT then
			self:FinishScan()
		end
	end)
	VF:Refresh()
end

function Scanner:FinishScan()
	if not self.active then
		return
	end
	self.active = false
	if self.loadTimer then
		self.loadTimer:Cancel()
		self.loadTimer = nil
	end
	if self.numPending > 0 then
		VF:Print(L.MSG_ITEMS_NOT_LOADED, self.numPending)
	end
	wipe(self.pending)
	self.numPending = 0

	local list = {}
	for _, c in pairs(self.candidates) do
		list[#list + 1] = c
	end
	table.sort(list, function(a, b)
		return a.potential > b.potential
	end)
	VF:Print(L.MSG_SCAN_DONE, self.numSeen, #list)
	local reagents = VF.Craft:OnBrowseDone()
	if #reagents > 0 then
		VF:Print(L.MSG_CRAFT_CHECK, #reagents)
		for _, cand in ipairs(reagents) do
			list[#list + 1] = cand
		end
	end
	VF.Refiner:StartRefining(list)
end

VF:On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
	if not Scanner.active or Scanner.browseDone then
		return
	end
	if Scanner.lastAddedAt == GetTime() then
		return -- этот ответ уже разобран по ADDED в этом же кадре
	end
	-- Список при дозагрузке только растёт: разбираем лишь новые записи.
	local results = C_AuctionHouse.GetBrowseResults() or {}
	local first = Scanner.browseIndex + 1
	if #results < Scanner.browseIndex then
		first = 1 -- список заменили (новый запрос), начинаем сначала; повторы отсечёт seen
	end
	Scanner.browseIndex = #results
	Scanner:OnBrowseResults(results, first)
end)

VF:On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(_, added)
	if not Scanner.active or Scanner.browseDone then
		return
	end
	Scanner.lastAddedAt = GetTime()
	Scanner.browseIndex = Scanner.browseIndex + #(added or {})
	Scanner:OnBrowseResults(added)
end)

VF:On("AUCTION_HOUSE_BROWSE_FAILURE", function()
	if Scanner.active and not Scanner.browseDone then
		Scanner:OnFailure()
	end
end)

VF:On("ITEM_DATA_LOAD_RESULT", function(_, itemID, success)
	Scanner:OnItemLoaded(itemID, success)
end)

VF:On("GET_ITEM_INFO_RECEIVED", function(_, itemID, success)
	Scanner:OnItemLoaded(itemID, success)
end)
