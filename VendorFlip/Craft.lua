-- Крафт на продажу: какие рецепты знает персонаж, сколько стоят ингредиенты на аукционе
-- и у торговцев, что выгодно купить, создать и продать торговцу или на аукционе.
local _, VF = ...
local L = VF.L
local Money = VF.Money

local Craft = {
	market = {},     -- [itemID] = { minPrice, itemKey, keyStr, rows, stale, cand }: цены ингредиентов этого скана
	outputs = {},    -- [itemID] = { minPrice, quantity }: созданные предметы на аукционе в этом скане
	plans = {},      -- выгодные рецепты, отсортированные как сделки
	deals = {},      -- [itemID] = покупка ингредиента в формате сделки Buyer
	skipped = {},    -- [recipeID] = true, пропущено до следующего скана
	reagentSet = {}, -- [itemID] = true: ингредиенты известных рецептов
	outputSet = {},  -- [itemID] = true: что создают известные рецепты
	selected = nil,  -- recipeID строки, выбранной кликом
	scanned = false, -- цены ингредиентов собраны
}
VF.Craft = Craft

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local RECIPE_ITEM = Enum and Enum.TradeskillRecipeType and Enum.TradeskillRecipeType.Item or 1
local REAGENT_BASIC = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 1
local EMPTY = {}
local AH_CUT = 0.05 -- комиссия аукциона с продажи
-- На аукционе продаются только непривязанные предметы и привязываемые при надевании или использовании
-- (Enum.ItemBind: None = 0, OnEquip = 2, OnUse = 3).
local AH_BIND = { [0] = true, [2] = true, [3] = true }

---------------------------------------------------------------------------
-- Данные о предметах

local items = {}     -- [itemID] = { name, link, quality, icon, sellPrice }
local requested = {} -- [itemID] = true: данные уже запрошены у сервера

-- nil, пока клиент не загрузил данные о предмете.
function Craft:GetItem(itemID)
	local it = items[itemID]
	if it then
		return it
	end
	local name, link, quality, _, _, _, _, _, _, icon, sellPrice, _, _, bindType = GetItemInfo(itemID)
	if not name then
		if not requested[itemID] and C_Item and C_Item.RequestLoadItemDataByID then
			requested[itemID] = true
			C_Item.RequestLoadItemDataByID(itemID)
		end
		return nil
	end
	it = { itemID = itemID, name = name, link = link, quality = quality, icon = icon, sellPrice = sellPrice or 0, bindType = bindType }
	items[itemID] = it
	return it
end

function Craft:OnItemLoaded(itemID, success)
	if requested[itemID] and success ~= false then
		self:ScheduleRebuild()
	end
end

-- Сколько штук в сумках (и в банке материалов, если он есть).
function Craft:BagCount(itemID)
	if C_Item and C_Item.GetItemCount then
		return C_Item.GetItemCount(itemID, false, false, true) or 0
	end
	return 0
end

-- В сумках плюс купленное на аукционе, которое ещё лежит на почте.
function Craft:Owned(itemID)
	return self:BagCount(itemID) + (VF.charDB.incoming[itemID] or 0)
end

-- Во сколько оценивать уже имеющийся ингредиент: столько за него дадут на аукционе,
-- а если на аукционе его нет — торговец.
function Craft:OwnedValue(itemID)
	local m = self.market[itemID]
	if m then
		return m.minPrice
	end
	local it = self:GetItem(itemID)
	return it and it.sellPrice or 0
end

---------------------------------------------------------------------------
-- Рецепты: читаются, когда игрок открывает окно своей профессии

local function CanReadProfession()
	local ts = C_TradeSkillUI
	if not ts or not ts.GetRecipeInfo or not ts.GetRecipeSchematic or not ts.GetBaseProfessionInfo then
		return false
	end
	if ts.IsTradeSkillReady and not ts.IsTradeSkillReady() then
		return false
	end
	-- Чужая профессия по ссылке, гильдия, NPC: это не рецепты персонажа.
	for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting", "IsRuneforging" }) do
		if ts[name] and ts[name]() then
			return false
		end
	end
	return true
end

-- Рецепт в компактном виде для SavedVariables. nil, если рецепт не создаёт предмет или цену не посчитать.
local function ReadRecipe(recipeID, professionID)
	local ts = C_TradeSkillUI
	local info = ts.GetRecipeInfo(recipeID)
	if not info or not info.learned or info.isRecraft or info.isDummyRecipe or info.isGatheringRecipe
		or info.isEnchantingRecipe or info.isSalvageRecipe then
		return nil
	end
	local sch = ts.GetRecipeSchematic(recipeID, false)
	if not sch or not sch.outputItemID or (sch.recipeType and sch.recipeType ~= RECIPE_ITEM) then
		return nil
	end
	local slots = {}
	for _, slot in ipairs(sch.reagentSlotSchematics or EMPTY) do
		local qty = slot.quantityRequired or 0
		-- Необязательные слоты (улучшения, финальные реагенты) не считаем.
		if qty > 0 and (slot.required or slot.reagentType == REAGENT_BASIC) then
			local options = {}
			for _, r in ipairs(slot.reagents or EMPTY) do
				if r.itemID then
					options[#options + 1] = r.itemID
				end
			end
			if #options == 0 then
				return nil -- валюта вместо предмета
			end
			slots[#slots + 1] = { qty = qty, items = options }
		end
	end
	if #slots == 0 then
		return nil
	end
	return {
		id = recipeID,
		name = info.name or sch.name,
		profession = professionID,
		output = sch.outputItemID,
		outQty = math.max(sch.quantityMin or 1, 1),
		slots = slots,
	}
end

function Craft:ReadProfession()
	local db = VF.charDB
	if not db or not CanReadProfession() then
		return
	end
	local ts = C_TradeSkillUI
	local prof = ts.GetBaseProfessionInfo()
	local pid = prof and prof.professionID
	if not pid or pid == 0 then
		return
	end
	-- GetFilteredRecipeIDs зависит от поиска и фильтров в окне профессии: по нему только дополняем список.
	local full = ts.GetAllRecipeIDs ~= nil
	local ids = full and ts.GetAllRecipeIDs() or (ts.GetFilteredRecipeIDs and ts.GetFilteredRecipeIDs())
	if not ids or #ids == 0 then
		return -- список ещё не загружен
	end
	if full then
		for id, r in pairs(db.recipes) do
			if r.profession == pid then
				db.recipes[id] = nil
			end
		end
	end
	for _, id in ipairs(ids) do
		local r = ReadRecipe(id, pid)
		if r then
			db.recipes[id] = r
		end
	end
	local count = 0
	for _, r in pairs(db.recipes) do
		if r.profession == pid then
			count = count + 1
		end
	end
	local name = prof.professionName or "?"
	local old = db.professions[pid]
	db.professions[pid] = { name = name, count = count }
	self:BuildIndex()
	if not old or old.count ~= count then
		VF:Print(L.MSG_RECIPES_SAVED, name, count)
	end
	self:ScheduleRebuild()
end

-- Список ингредиентов всех рецептов; заодно просим клиент загрузить данные о предметах.
function Craft:BuildIndex()
	wipe(self.reagentSet)
	wipe(self.outputSet)
	if not VF.charDB then
		return
	end
	for _, r in pairs(VF.charDB.recipes) do
		self:GetItem(r.output)
		self.outputSet[r.output] = true
		for _, slot in ipairs(r.slots) do
			for _, id in ipairs(slot.items) do
				self.reagentSet[id] = true
			end
		end
	end
end

function Craft:HasRecipes()
	return VF.charDB ~= nil and next(VF.charDB.recipes) ~= nil
end

function Craft:PrintRecipes()
	local db = VF.charDB
	if not db or not next(db.professions) then
		VF:Print(L.MSG_CRAFT_LIST_EMPTY)
		return
	end
	for _, prof in pairs(db.professions) do
		VF:Print(L.MSG_CRAFT_LIST, prof.name, prof.count)
	end
end

---------------------------------------------------------------------------
-- Цены у торговцев: запоминаем, когда игрок открывает торговца

function Craft:ReadMerchant()
	if not VF.db or not GetMerchantNumItems or not GetMerchantItemID then
		return
	end
	local prices = VF.db.vendorPrices
	for i = 1, GetMerchantNumItems() or 0 do
		local itemID = GetMerchantItemID(i)
		local price, stack, available, extended, purchasable
		if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
			local info = C_MerchantFrame.GetItemInfo(i)
			if info then
				price, stack, available = info.price, info.stackCount, info.numAvailable
				extended = info.hasExtendedCost or info.currencyID ~= nil
				purchasable = info.isPurchasable
			end
		elseif GetMerchantItemInfo then
			local _
			_, _, price, stack, available, purchasable, _, extended = GetMerchantItemInfo(i)
		end
		-- Только за золото и без ограничения количества.
		if itemID and price and price > 0 and not extended and purchasable ~= false
			and (available == nil or available < 0) then
			prices[itemID] = price / math.max(stack or 1, 1)
		end
	end
end

---------------------------------------------------------------------------
-- Купленное на аукционе приходит почтой: считаем его своим, пока не появится в сумках

function Craft:UpdateIncoming()
	local db = VF.charDB
	if not db then
		return
	end
	for id, n in pairs(db.incoming) do
		local now = self:BagCount(id)
		local base = db.incomingBase[id] or now
		if now > base then
			n = n - math.min(n, now - base)
		end
		if n > 0 then
			db.incoming[id] = n
			db.incomingBase[id] = now
		else
			db.incoming[id] = nil
			db.incomingBase[id] = nil
		end
	end
end

---------------------------------------------------------------------------
-- Скан: минимальные цены из обзора, затем подробные строки по нужным ингредиентам

function Craft:Clear()
	wipe(self.market)
	wipe(self.outputs)
	wipe(self.plans)
	wipe(self.deals)
	wipe(self.skipped)
	self.selected = nil
	self.scanned = false
end

function Craft:OnScanStart()
	self:Clear()
	self:BuildIndex()
end

function Craft:OnBrowseResult(key, ks, r)
	local itemID = key.itemID
	if not r.minPrice or r.minPrice <= 0 then
		return
	end
	-- Созданный предмет: самая низкая цена и сколько выставлено (по всем уровням предмета).
	if self.outputSet[itemID] then
		local o = self.outputs[itemID]
		if not o then
			self.outputs[itemID] = { minPrice = r.minPrice, quantity = r.totalQuantity or 0 }
		else
			o.minPrice = math.min(o.minPrice, r.minPrice)
			o.quantity = o.quantity + (r.totalQuantity or 0)
		end
	end
	if not self.reagentSet[itemID] then
		return
	end
	local m = self.market[itemID]
	if not m or r.minPrice < m.minPrice then
		self.market[itemID] = { minPrice = r.minPrice, itemKey = key, keyStr = ks }
	end
end

-- Почём продавать созданное. vendor — цена торговца за штуку; ah — сколько останется с продажи
-- на аукционе за штуку после комиссии (0, если аукцион не выгоднее торговца); ahCrafts — сколько
-- крафтов продавать на аукционе: не больше, чем там уже выставлено, чтобы не завалить рынок.
function Craft:SaleInfo(r)
	local out = self:GetItem(r.output)
	if not out then
		return nil
	end
	local info = { vendor = out.sellPrice or 0, ah = 0, ahCrafts = 0 }
	local o = self.outputs[r.output]
	if o and VF:Settings().craftSellAH and AH_BIND[out.bindType or 0] then
		local net = math.floor(o.minPrice * (1 - AH_CUT))
		if net > info.vendor then
			info.ah = net
			info.listPrice = o.minPrice
			info.supply = o.quantity
			info.ahCrafts = math.max(1, math.ceil(o.quantity / r.outQty))
		end
	end
	if info.vendor <= 0 and info.ah <= 0 then
		return nil
	end
	return info
end

-- Выручка с одного крафта по лучшей цене продажи.
local function BestRevenue(r, info)
	return math.max(info.vendor, info.ah) * r.outQty
end

-- Прибыль с одного крафта по лучшим известным ценам. nil, если рецепт заведомо невыгоден.
function Craft:Estimate(r)
	local info = self:SaleInfo(r)
	if not info then
		return nil
	end
	local cost = 0
	for _, slot in ipairs(r.slots) do
		local best
		for _, id in ipairs(slot.items) do
			local m = self.market[id]
			local prices = { m and m.minPrice or false, VF.db.vendorPrices[id] or false,
				self:Owned(id) >= slot.qty and self:OwnedValue(id) or false }
			for i = 1, 3 do
				local p = prices[i]
				if p and (not best or p < best) then
					best = p
				end
			end
		end
		if not best then
			return nil
		end
		cost = cost + best * slot.qty
	end
	local profit = BestRevenue(r, info) - cost
	return profit >= 1 and profit or nil
end

-- Конец обзора: какие ингредиенты проверить отдельным поиском. Возвращает список кандидатов для Refiner.
function Craft:OnBrowseDone()
	self.scanned = true
	local need = {}
	local maxCrafts = VF:Settings().maxCrafts
	for _, r in pairs(VF.charDB.recipes) do
		if not VF:IsBlacklisted(r.output) and self:Estimate(r) then
			local revenue = BestRevenue(r, self:SaleInfo(r))
			for _, slot in ipairs(r.slots) do
				for _, id in ipairs(slot.items) do
					if self.market[id] then
						local e = need[id] or { maxUnit = 0, maxQty = 0 }
						need[id] = e
						-- Дороже этой цены одна штука съедает всю выручку крафта.
						e.maxUnit = math.max(e.maxUnit, math.floor(revenue / slot.qty))
						e.maxQty = e.maxQty + slot.qty * maxCrafts
					end
				end
			end
		end
	end
	local list = {}
	for id, e in pairs(need) do
		local m = self.market[id]
		m.cand = { itemID = id, itemKey = m.itemKey, keyStr = m.keyStr, reagent = true, maxUnit = e.maxUnit, maxQty = e.maxQty }
		list[#list + 1] = m.cand
	end
	table.sort(list, function(a, b)
		return a.itemID < b.itemID
	end)
	self:ScheduleRebuild()
	return list
end

-- Ответ поиска по ингредиенту: строки по возрастанию цены без своих лотов. nil — купить нельзя.
function Craft:SetRows(cand, rows)
	local m = self.market[cand.itemID]
	if not m then
		return
	end
	m.rows = rows or {}
	m.stale = nil
	self:ScheduleRebuild()
end

-- Цена ингредиента разошлась с ожидаемой: не покупаем его, пока не придут свежие строки.
function Craft:MarkStale(itemID)
	local m = self.market[itemID]
	if not m then
		return
	end
	m.stale = true
	self:Rebuild()
	if m.cand then
		VF.Refiner:Enqueue(m.cand, false)
	end
end

function Craft:OnRefineComplete()
	self:Rebuild()
	if not self:HasRecipes() then
		if not self.hintShown then
			self.hintShown = true
			VF:Print(L.MSG_CRAFT_NO_RECIPES)
		end
		return
	end
	if #self.plans > 0 then
		local total = 0
		for _, p in ipairs(self.plans) do
			total = total + p.profit
		end
		VF:Print(L.MSG_CRAFT_FOUND, #self.plans, Money.Format(total))
	end
end

---------------------------------------------------------------------------
-- План: сколько раз выгодно создать предмет и откуда брать ингредиенты.
-- Каждая следующая штука ингредиента берётся из самого дешёвого источника:
-- сумки (по рыночной цене), аукцион (строки по возрастанию цены), торговец.

function Craft:NewPool(itemID)
	local m = self.market[itemID]
	return {
		itemID = itemID,
		owned = self:Owned(itemID),
		ownedValue = self:OwnedValue(itemID),
		rows = (m and not m.stale and m.rows) or EMPTY,
		row = 1,
		used = 0,
		vendor = VF.db.vendorPrices[itemID],
	}
end

local function NextSource(pools)
	local best, kind, price, avail
	for _, p in ipairs(pools) do
		if p.owned > 0 and (not best or p.ownedValue < price or (p.ownedValue == price and kind ~= "owned")) then
			best, kind, price, avail = p, "owned", p.ownedValue, p.owned
		end
		local row = p.rows[p.row]
		if row and (not best or row.unitPrice < price) then
			best, kind, price, avail = p, "ah", row.unitPrice, row.quantity - p.used
		end
		if p.vendor and (not best or p.vendor < price) then
			best, kind, price, avail = p, "vendor", p.vendor, math.huge
		end
	end
	return best, kind, price, avail
end

local function NewAlloc()
	return { owned = 0, ah = 0, ahCost = 0, vendor = 0, vendorCost = 0 }
end

-- Взять n штук для слота. Возвращает стоимость и траты (аукцион + торговец) или nil, если не хватает.
local function TakeUnits(pools, n, alloc)
	local cost, spend = 0, 0
	while n > 0 do
		local p, kind, price, avail = NextSource(pools)
		if not p then
			return nil
		end
		local take = math.min(n, avail)
		local a = alloc[p.itemID]
		if not a then
			a = NewAlloc()
			alloc[p.itemID] = a
		end
		if kind == "owned" then
			p.owned = p.owned - take
			a.owned = a.owned + take
		elseif kind == "ah" then
			p.used = p.used + take
			if p.used >= p.rows[p.row].quantity then
				p.row, p.used = p.row + 1, 0
			end
			a.ah = a.ah + take
			a.ahCost = a.ahCost + take * price
			spend = spend + take * price
		else
			a.vendor = a.vendor + take
			a.vendorCost = a.vendorCost + take * price
			spend = spend + take * price
		end
		cost = cost + take * price
		n = n - take
	end
	return cost, spend
end

local function Snapshot(pools)
	local s = {}
	for i, p in ipairs(pools) do
		s[i] = { p.owned, p.row, p.used }
	end
	return s
end

local function Restore(pools, s)
	for i, p in ipairs(pools) do
		p.owned, p.row, p.used = s[i][1], s[i][2], s[i][3]
	end
end

local function MergeAlloc(into, from)
	for id, a in pairs(from) do
		local t = into[id]
		if not t then
			t = NewAlloc()
			into[id] = t
		end
		for k, v in pairs(a) do
			t[k] = t[k] + v
		end
	end
end

-- pools — источники, общие для нескольких рецептов: что взял один рецепт, другому не достанется.
-- budget — сколько можно потратить на аукционе и у торговца.
function Craft:PlanRecipe(recipe, pools, budget)
	local sale = self:SaleInfo(recipe)
	if not sale then
		return nil
	end
	local out = self:GetItem(recipe.output)
	local settings = VF:Settings()
	local slotPools, involved, seen = {}, {}, {}
	for i, slot in ipairs(recipe.slots) do
		local list = {}
		for _, id in ipairs(slot.items) do
			local p = pools[id]
			if not p then
				p = self:NewPool(id)
				pools[id] = p
			end
			if not seen[p] then
				seen[p] = true
				involved[#involved + 1] = p
			end
			list[#list + 1] = p
		end
		slotPools[i] = list
	end

	local start = Snapshot(involved)
	local plan = { recipe = recipe, sale = sale, crafts = 0, ahCrafts = 0, revenue = 0, cost = 0, spend = 0, alloc = {} }
	for k = 1, settings.maxCrafts do
		-- Первые крафты — на аукцион (если там дороже), остальные — торговцу.
		local toAH = k <= sale.ahCrafts
		local revenueOne = (toAH and sale.ah or sale.vendor) * recipe.outQty
		local snap = Snapshot(involved)
		local alloc, cost, spend, ok = {}, 0, 0, true
		for i, slot in ipairs(recipe.slots) do
			local c, s = TakeUnits(slotPools[i], slot.qty, alloc)
			if not c then
				ok = false
				break
			end
			cost, spend = cost + c, spend + s
		end
		local profit = revenueOne - cost
		-- Каждый следующий крафт тоже должен окупаться: дальше ингредиенты только дороже.
		if not ok or profit < 1 or profit * 100 < cost * settings.minProfitPct or plan.spend + spend > budget then
			Restore(involved, snap)
			break
		end
		plan.crafts = plan.crafts + 1
		if toAH then
			plan.ahCrafts = plan.ahCrafts + 1
		end
		plan.revenue = plan.revenue + revenueOne
		plan.cost = plan.cost + cost
		plan.spend = plan.spend + spend
		MergeAlloc(plan.alloc, alloc)
	end
	plan.profit = plan.revenue - plan.cost
	if plan.crafts == 0 or not VF:IsProfitable(plan.profit, plan.cost) then
		Restore(involved, start)
		return nil
	end
	plan.ahSpend, plan.vendorSpend, plan.ownedUsed = 0, 0, 0
	for _, a in pairs(plan.alloc) do
		plan.ahSpend = plan.ahSpend + a.ahCost
		plan.vendorSpend = plan.vendorSpend + a.vendorCost
		plan.ownedUsed = plan.ownedUsed + a.owned
	end
	plan.name, plan.link, plan.icon, plan.quality = out.name, out.link, out.icon, out.quality
	return plan
end

-- Сколько раз можно создать предмет прямо сейчас из того, что лежит в сумках.
function Craft:CraftableNow(recipe)
	local n
	for _, slot in ipairs(recipe.slots) do
		local have = 0
		for _, id in ipairs(slot.items) do
			have = have + self:BagCount(id)
		end
		local k = math.floor(have / slot.qty)
		if not n or k < n then
			n = k
		end
	end
	return n or 0
end

function Craft:Sort()
	local byPercent = VF:Settings().sortBy == "percent"
	table.sort(self.plans, function(a, b)
		if byPercent then
			local pa, pb = a.profit * b.cost, b.profit * a.cost
			if pa ~= pb then
				return pa > pb
			end
		end
		if a.profit ~= b.profit then
			return a.profit > b.profit
		end
		return a.recipe.id < b.recipe.id
	end)
end

-- Пересчитать все планы. Рецепты с общими ингредиентами делят их: сначала самые выгодные.
function Craft:Rebuild()
	self.rebuildPending = false
	wipe(self.plans)
	if self.scanned and VF.charDB then
		local list = {}
		for _, r in pairs(VF.charDB.recipes) do
			if not self.skipped[r.id] and not VF:IsBlacklisted(r.output) then
				local est = self:Estimate(r)
				if est then
					list[#list + 1] = { recipe = r, est = est }
				end
			end
		end
		table.sort(list, function(a, b)
			if a.est ~= b.est then
				return a.est > b.est
			end
			return a.recipe.id < b.recipe.id
		end)
		local pools, budgetLeft = {}, VF:GetBudgetLeft()
		for _, e in ipairs(list) do
			local plan = self:PlanRecipe(e.recipe, pools, math.huge)
			if plan then
				plan.craftableNow = self:CraftableNow(e.recipe)
				plan.affordable = self:PlanRecipe(e.recipe, {}, budgetLeft) ~= nil
				self.plans[#self.plans + 1] = plan
			end
		end
		self:Sort()
	end
	VF:RefreshList()
	if VF.Buyer.mode == "craft" then
		VF.Buyer:UpdateReadyState()
	end
end

function Craft:ScheduleRebuild()
	if self.rebuildPending then
		return
	end
	self.rebuildPending = true
	C_Timer.After(0.2, function()
		if self.rebuildPending then
			self:Rebuild()
		end
	end)
end

---------------------------------------------------------------------------
-- Покупка ингредиентов: одна покупка = один ингредиент выбранного или самого выгодного рецепта

function Craft:ReagentDeal(itemID)
	local d = self.deals[itemID]
	if not d then
		local m = self.market[itemID]
		d = { type = "commodity", reagent = true, itemID = itemID, itemKey = m.itemKey, keyStr = m.keyStr,
			cand = m.cand, sellPrice = 0, quantity = 0, cost = 0, profit = 0 }
		self.deals[itemID] = d
	end
	local it = self:GetItem(itemID)
	d.name = it and it.name or ("item:" .. itemID)
	d.link, d.icon, d.quality = it and it.link, it and it.icon, it and it.quality
	return d
end

-- Из ингредиентов плана сначала покупаем самый дефицитный: его могут перекупить первым.
function Craft:PickReagent(plan)
	local best, bestScore
	for id, a in pairs(plan.alloc) do
		local m = self.market[id]
		if a.ah > 0 and m and m.rows and not m.stale then
			local supply = 0
			for _, row in ipairs(m.rows) do
				supply = supply + row.quantity
			end
			local score = a.ah / math.max(supply, 1)
			if not best or score > bestScore or (score == bestScore and id < best) then
				best, bestScore = id, score
			end
		end
	end
	if not best then
		return nil
	end
	local a = plan.alloc[best]
	return { deal = self:ReagentDeal(best), quantity = a.ah, cost = a.ahCost, profit = plan.profit,
		recipe = plan.recipe, recipeName = plan.name, craftPlan = plan }
end

-- Следующая покупка для Buyer или nil и причина: "budget", "wait" (обновляются цены),
-- "craft_done" (с аукциона всё куплено), "none".
function Craft:GetNextPurchase()
	if not self.scanned or #self.plans == 0 then
		return nil, "none"
	end
	local budgetLeft = VF:GetBudgetLeft()
	local selected = self:GetSelected()
	local order = {}
	if selected then
		order[1] = selected
	end
	for _, p in ipairs(self.plans) do
		if p ~= selected then
			order[#order + 1] = p
		end
	end
	local limited = false
	for _, plan in ipairs(order) do
		local bp = self:PlanRecipe(plan.recipe, {}, budgetLeft)
		if bp then
			local buy = self:PickReagent(bp)
			if buy then
				return buy
			end
		elseif plan.spend > 0 then
			limited = true
		end
	end
	for _, m in pairs(self.market) do
		if m.stale then
			return nil, "wait"
		end
	end
	return nil, limited and "budget" or "craft_done"
end

function Craft:OnPurchased(d, qty, purchase)
	local db = VF.charDB
	local id = d.itemID
	if not db.incoming[id] then
		db.incomingBase[id] = self:BagCount(id)
	end
	db.incoming[id] = (db.incoming[id] or 0) + qty
	-- Сколько созданного пойдёт торговцу: столько потом попадёт в «Продать купленное».
	-- То, что выгоднее продать на аукционе, игрок выставляет сам.
	local plan = purchase and purchase.craftPlan
	local vendorUnits = plan and (plan.crafts - plan.ahCrafts) * plan.recipe.outQty or 0
	if vendorUnits > 0 then
		local out = plan.recipe.output
		db.craftTargets[out] = math.max(db.craftTargets[out] or 0, vendorUnits)
	end
	-- Купленные штуки ушли с аукциона: убираем их из начала списка до прихода свежих строк.
	local m = self.market[id]
	if m and m.rows then
		local left = qty
		while left > 0 and m.rows[1] do
			local row = m.rows[1]
			local take = math.min(left, row.quantity)
			row.quantity = row.quantity - take
			left = left - take
			if row.quantity <= 0 then
				table.remove(m.rows, 1)
			end
		end
	end
	self:Rebuild()
	if m and m.cand then
		VF.Refiner:Enqueue(m.cand, false)
	end
end

---------------------------------------------------------------------------
-- Выбор и пропуск строк

function Craft:Select(plan)
	VF.Buyer:Touch()
	self.selected = plan.recipe.id
	VF:RefreshList()
	VF.Buyer:UpdateReadyState()
end

function Craft:IsSelected(plan)
	return self.selected == plan.recipe.id
end

function Craft:GetSelected()
	if not self.selected then
		return nil
	end
	for _, p in ipairs(self.plans) do
		if p.recipe.id == self.selected then
			return p
		end
	end
	return nil
end

function Craft:SkipRecipe(recipe)
	self.skipped[recipe.id] = true
	if self.selected == recipe.id then
		self.selected = nil
	end
	local it = self:GetItem(recipe.output)
	VF:Print(L.MSG_CRAFT_SKIPPED, it and it.link or recipe.name or "?")
	self:Rebuild()
	VF.Buyer:UpdateReadyState()
end

function Craft:Blacklist(plan)
	VF:Settings().blacklist[plan.recipe.output] = true
	VF:Print(L.MSG_BLACKLISTED, plan.link or plan.name or "?")
	VF.Buyer:Revalidate()
	if VF.Options then
		VF.Options:Load()
	end
end

function Craft:GetEmptyText()
	if not self:HasRecipes() then
		return L.CRAFT_NO_RECIPES
	elseif not self.scanned then
		return L.CRAFT_NOT_SCANNED
	end
	return L.CRAFT_EMPTY
end

---------------------------------------------------------------------------
-- События

local function Debounced(key, delay, fn)
	return function()
		if Craft[key] then
			return
		end
		Craft[key] = true
		C_Timer.After(delay, function()
			Craft[key] = false
			fn()
		end)
	end
end

local readProfession = Debounced("readPending", 0.5, function()
	Craft:ReadProfession()
end)
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED" }) do
	VF:On(event, readProfession)
end

local readMerchant = Debounced("merchantPending", 0.3, function()
	Craft:ReadMerchant()
end)
VF:On("MERCHANT_SHOW", readMerchant)
VF:On("MERCHANT_UPDATE", readMerchant)

VF:On("BAG_UPDATE_DELAYED", function()
	Craft:UpdateIncoming()
	if Craft.scanned then
		Craft:ScheduleRebuild()
	end
end)

VF:On("ITEM_DATA_LOAD_RESULT", function(_, itemID, success)
	Craft:OnItemLoaded(itemID, success)
end)

-- Созданное по плану попадает в список «Продать купленное», но не больше, чем запланировано:
-- то, что игрок создаёт для себя, кнопка продажи не тронет.
VF:On("TRADE_SKILL_ITEM_CRAFTED_RESULT", function(_, data)
	local db = VF.charDB
	local id = type(data) == "table" and data.itemID
	local target = db and id and tonumber(db.craftTargets[id])
	if not target or target <= 0 then
		return
	end
	local n = math.min(data.quantity or 1, target)
	local toSell = VF.db.stats.toSell
	toSell[id] = (toSell[id] or 0) + n
	db.craftTargets[id] = target > n and target - n or nil
	if VF.Seller then
		VF.Seller:Update()
	end
end)
