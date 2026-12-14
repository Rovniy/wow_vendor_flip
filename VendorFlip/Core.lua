-- Инициализация, события, БД, слэш-команды, общие утилиты.
local ADDON_NAME, VF = ...
local L = VF.L

VendorFlip = VF -- глобальная ссылка для отладки: /dump VendorFlip.state

VF.STATE = {
	IDLE = "IDLE",
	SCANNING = "SCANNING",
	REFINING = "REFINING",
	READY = "READY",
	VERIFYING = "VERIFYING",                 -- перепроверка лота перед покупкой
	BUYING_ITEM = "BUYING_ITEM",
	COMMODITY_QUOTE = "COMMODITY_QUOTE",     -- ждём цену от сервера
	COMMODITY_CONFIRM = "COMMODITY_CONFIRM", -- ждём клик «Подтвердить»
	COMMODITY_PURCHASE = "COMMODITY_PURCHASE",
	DONE = "DONE",
}
local S = VF.STATE

VF.state = S.IDLE
VF.gen = 0          -- растёт при каждой остановке; отложенные вызовы старого поколения игнорируются
VF.ahOpen = false

VF.DEFAULTS = {
	budget = 1000000,  -- 100з
	reserve = 100000,  -- 10з
	minProfit = 1000,  -- 10с
	minProfitPct = 5,
	maxPerItem = 200,
	maxCrafts = 20,    -- сколько раз создавать один предмет за скан
	craftSellAH = true, -- созданное можно продавать на аукционе, если там дороже, чем у торговца
	sortBy = "profit", -- "profit" | "percent"
	blacklist = {},    -- [itemID] = true
}

local function CopyDefaults(src, dst)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then
				dst[k] = {}
			end
			CopyDefaults(v, dst[k])
		elseif dst[k] == nil or type(dst[k]) ~= type(v) then
			dst[k] = v
		end
	end
	return dst
end
VF.CopyDefaults = CopyDefaults

---------------------------------------------------------------------------
-- События

local eventFrame = CreateFrame("Frame")
local handlers = {}

-- Подписка на событие. Событие, которого нет в клиенте, пропускается без ошибки.
function VF:On(event, fn)
	local list = handlers[event]
	if not list then
		if not pcall(eventFrame.RegisterEvent, eventFrame, event) then
			return false
		end
		list = {}
		handlers[event] = list
	end
	list[#list + 1] = fn
	return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if not list then
		return
	end
	for i = 1, #list do
		list[i](event, ...)
	end
end)

---------------------------------------------------------------------------
-- Утилиты

function VF:Print(msg, ...)
	if select("#", ...) > 0 then
		msg = msg:format(...)
	end
	local text = "|cff33ff99" .. L.TITLE .. "|r: " .. tostring(msg)
	if DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage(text)
	else
		print(text)
	end
end

function VF.KeyStr(key)
	return ("%d:%d:%d:%d"):format(key.itemID or 0, key.itemLevel or 0, key.itemSuffix or 0, key.battlePetSpeciesID or 0)
end

function VF:Settings()
	return self.db.settings
end

function VF:IsBlacklisted(itemID)
	return self.db ~= nil and self.db.settings.blacklist[itemID] == true
end

-- Сделка выгодна, если прибыль проходит оба порога: в меди и в процентах от цены покупки.
function VF:IsProfitable(profit, cost)
	local s = self.db.settings
	return profit >= 1 and profit >= s.minProfit and profit * 100 >= cost * s.minProfitPct
end

-- Сколько ещё можно потратить: min(остаток бюджета сессии, деньги − неприкосновенный запас).
function VF:GetBudgetLeft()
	local s = self.db.settings
	local left = math.min(s.budget - self.session.spent, GetMoney() - s.reserve)
	return left > 0 and left or 0
end

function VF:GetFreeBagSlots()
	local free = 0
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local n, family = C_Container.GetContainerNumFreeSlots(bag)
		if n and (family == nil or family == 0) then
			free = free + n
		end
	end
	return free
end

function VF:NewSession()
	local s = self.session
	s.spent, s.expectedVendor, s.count = 0, 0, 0
	wipe(s.bought)
end

function VF:SetState(state)
	self.state = state
	self:Refresh()
end

function VF:Refresh()
	if self.UI then
		self.UI:Refresh()
	end
end

function VF:RefreshList()
	if self.UI then
		self.UI:RefreshList()
	end
end

---------------------------------------------------------------------------
-- Запросы к аукциону с учётом троттлинга (IsThrottledMessageSystemReady)

local throttleQueue = {}
local throttleTimer

function VF:RunWhenReady(fn)
	throttleQueue[#throttleQueue + 1] = fn
	self:PumpThrottle()
end

function VF:PumpThrottle()
	if not self.ahOpen then
		wipe(throttleQueue)
		return
	end
	while #throttleQueue > 0 and C_AuctionHouse.IsThrottledMessageSystemReady() do
		local fn = table.remove(throttleQueue, 1)
		fn()
	end
	-- Подстраховка на случай, если AUCTION_HOUSE_THROTTLED_SYSTEM_READY не придёт.
	if #throttleQueue > 0 and not throttleTimer then
		throttleTimer = C_Timer.NewTimer(0.5, function()
			throttleTimer = nil
			VF:PumpThrottle()
		end)
	end
end

---------------------------------------------------------------------------
-- Остановка и сброс

function VF:StopAll(ahClosed)
	self.gen = self.gen + 1
	wipe(throttleQueue)
	local wasWorking = self.state == S.SCANNING or self.state == S.REFINING
	self.Scanner:Stop()
	self.Refiner:Stop()
	self.Buyer:Abort()

	if ahClosed then
		if self.session.count > 0 then
			self.Buyer:PrintSummary()
		end
		self.Buyer:ClearDeals()
		self.Craft:Clear()
		self:SetState(S.IDLE)
		return
	end

	if wasWorking then
		self:Print(L.MSG_STOPPED)
	end
	if self.state == S.IDLE then
		return
	end
	if wasWorking and #self.Buyer.deals == 0 and #self.Craft.plans == 0 then
		self:SetState(S.IDLE)
		return
	end
	self.state = S.READY
	self.Buyer:UpdateReadyState()
end

function VF:Reset(all)
	if self.Buyer:IsBusy() then
		self:Print(L.MSG_BUSY)
		return
	end
	self:StopAll()
	self:NewSession()
	wipe(self.db.stats.toSell)
	wipe(self.charDB.incoming)
	wipe(self.charDB.incomingBase)
	wipe(self.charDB.craftTargets)
	self.db.framePos = nil
	if all then
		self.db.settings = CopyDefaults(self.DEFAULTS, {})
	end
	self.UI:ApplyPosition()
	self:OnSettingsChanged()
	self:Print(all and L.MSG_RESET_ALL or L.MSG_RESET)
end

function VF:OnSettingsChanged()
	self.Buyer:Revalidate()
	if self.Options then
		self.Options:Load()
	end
	if self.Seller then
		self.Seller:Update()
	end
end

---------------------------------------------------------------------------
-- Загрузка и события аукциона

VF:On("ADDON_LOADED", function(_, name)
	if name ~= ADDON_NAME then
		return
	end
	if type(VendorFlipDB) ~= "table" then
		VendorFlipDB = {}
	end
	local db = VendorFlipDB
	db.settings = CopyDefaults(VF.DEFAULTS, type(db.settings) == "table" and db.settings or {})
	db.stats = type(db.stats) == "table" and db.stats or {}
	db.stats.lastSession = CopyDefaults({ spent = 0, expectedVendor = 0, count = 0, bought = {} },
		type(db.stats.lastSession) == "table" and db.stats.lastSession or {})
	-- Всё купленное и ещё не проданное (накопительно между сессиями), для кнопки у торговца.
	db.stats.toSell = type(db.stats.toSell) == "table" and db.stats.toSell or {}
	db.vendorPrices = type(db.vendorPrices) == "table" and db.vendorPrices or {} -- [itemID] = цена за штуку у торговца
	VF.db = db
	VF.session = db.stats.lastSession
	VF.Buyer.mode = db.mode == "craft" and "craft" or "vendor"

	-- Рецепты и купленные ингредиенты свои у каждого персонажа.
	if type(VendorFlipCharDB) ~= "table" then
		VendorFlipCharDB = {}
	end
	local cdb = VendorFlipCharDB
	for _, k in ipairs({ "recipes", "professions", "incoming", "incomingBase", "craftTargets" }) do
		if type(cdb[k]) ~= "table" then
			cdb[k] = {}
		end
	end
	VF.charDB = cdb
	VF.Craft:BuildIndex()
	VF:Print(L.LOADED)
end)

VF:On("AUCTION_HOUSE_SHOW", function()
	VF.ahOpen = true
	VF.UI:OnAuctionHouseShow()
end)

local function OnAuctionHouseClosed()
	if not VF.ahOpen then
		return -- событие может прийти дважды
	end
	VF.ahOpen = false
	VF:StopAll(true)
	VF.UI:OnAuctionHouseClosed()
end
VF:On("AUCTION_HOUSE_CLOSED", OnAuctionHouseClosed)
VF:On("AUCTION_HOUSE_DISABLED", OnAuctionHouseClosed)

VF:On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
	VF:PumpThrottle()
end)

---------------------------------------------------------------------------
-- Слэш-команды и биндинг

SLASH_VENDORFLIP1 = "/vf"
SLASH_VENDORFLIP2 = "/vendorflip"
SlashCmdList.VENDORFLIP = function(msg)
	local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = (cmd or ""):lower()
	if cmd == "" then
		VF.UI:Toggle()
	elseif cmd == "scan" then
		VF.UI:Show()
		VF.Scanner:Start()
	elseif cmd == "stop" then
		VF:StopAll()
	elseif cmd == "config" or cmd == "options" then
		VF.Options:Toggle()
	elseif cmd == "reset" then
		VF:Reset(arg == "all")
	elseif cmd == "craft" then
		VF.Craft:PrintRecipes()
	else
		VF:Print(L.HELP)
	end
end

-- Вызывается из Bindings.xml. Нажатие клавиши тоже аппаратное событие, поэтому покупка разрешена.
function VendorFlip_BuyNext()
	VF.Buyer:OnBuyClick()
end
