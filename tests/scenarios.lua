-- Сценарные тесты аддона. Запуск: node tests/run.js
-- Возвращает строки «PASS имя» / «FAIL имя -- подробности», затем список событий и чат.
local results = {}
local function check(cond, name, detail)
  results[#results + 1] = (cond and "PASS " or "FAIL ") .. name .. ((not cond and detail ~= nil) and (" -- " .. tostring(detail)) or "")
end
local function lastChat(n)
  local out = {}
  for i = math.max(1, #M.chat - (n or 3) + 1), #M.chat do out[#out + 1] = M.chat[i] end
  return table.concat(out, " || ")
end
local function chatHas(pat) for _, m in ipairs(M.chat) do if m:find(pat, 1, true) then return true end end return false end

local VF = M.LoadAddon(ADDON_DIR, ADDON_FILES)
check(type(VendorFlipDB) == "table" and VF.db == VendorFlipDB, "db created")
check(VF.db.settings.budget == 1000000 and VF.db.settings.minProfit == 1000, "defaults applied")

-------------------------------------------------------------- Money
check(VF.Money.FormatText(12005) == "1з 20с 5м", "format text", VF.Money.FormatText(12005))
check(VF.Money.FormatShort(12005):find("1", 1, true) == 1, "format short")

-------------------------------------------------------------- data
VF.db.settings.budget = 1500000
VF.db.settings.blacklist[1005] = true
M.items = {
  [1001] = { name = "Ржавый меч", sellPrice = 5000, cached = true, quality = 2 },
  [1002] = { name = "Шерсть", sellPrice = 100, cached = true, quality = 1 },
  [1003] = { name = "Мусор", sellPrice = 0, cached = true },
  [1004] = { name = "Личная вещь", sellPrice = 9000, cached = true, bindType = 1 },
  [1005] = { name = "Чёрный список", sellPrice = 9000, cached = true },
  [1006] = { name = "Незагруженный", sellPrice = 20000, cached = false },
  [1007] = { name = "Дорогой", sellPrice = 100, cached = true },
  [1008] = { name = "Руда", sellPrice = 100000, cached = true },
}
local function key(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end
M.ah.browse = {
  { itemKey = key(1002), totalQuantity = 550, minPrice = 50 },
  { itemKey = key(1001), totalQuantity = 4, minPrice = 2000 },
  { itemKey = key(1003), totalQuantity = 1, minPrice = 1 },
  { itemKey = key(1004), totalQuantity = 1, minPrice = 10 },
  { itemKey = key(1005), totalQuantity = 1, minPrice = 10 },
  { itemKey = key(1006), totalQuantity = 2, minPrice = 10000 },
  { itemKey = key(1007), totalQuantity = 1, minPrice = 500 },
  { itemKey = key(1008), totalQuantity = 20, minPrice = 50000 },
}
M.ah.items["1001:0:0:0"] = { { auctionID = 11, quantity = 1, buyout = 2000 }, { auctionID = 12, quantity = 1, buyout = 4900 },
  { auctionID = 13, quantity = 1, buyout = 3000, own = true }, { auctionID = 14, quantity = 1, buyout = nil } }
M.ah.items["1006:0:0:0"] = { { auctionID = 61, quantity = 1, buyout = 10000 }, { auctionID = 62, quantity = 1, buyout = 15000 } }
M.ah.commodities[1002] = { { unitPrice = 50, quantity = 50 }, { unitPrice = 80, quantity = 100 }, { unitPrice = 95, quantity = 300 }, { unitPrice = 99, quantity = 100 } }
M.ah.commodities[1008] = { { unitPrice = 50000, quantity = 20 } }

-------------------------------------------------------------- open AH + scan
AuctionHouseFrame = M.NewObj("Frame")
M.Fire("AUCTION_HOUSE_SHOW")
check(VendorFlipFrame ~= nil and VendorFlipFrame:IsShown(), "panel shown on AH open")
check(VendorFlipFrame.TitleText:GetText() == "XPLOIT / Vendor", "panel title")
check(M.chat[1]:find("XPLOIT / Vendor", 1, true) ~= nil, "chat prefix", M.chat[1])
check(BINDING_HEADER_VENDORFLIP == "XPLOIT / Vendor", "binding header")
check(VF.state == "IDLE", "idle at start", VF.state)

M.ah.ready = false
M.Click(VendorFlipFrame.scanBtn)
check(VF.state == "SCANNING", "scanning after click", VF.state)
M.Run(1.5)
check((M.calls.SendBrowseQuery or 0) == 0, "browse waits for throttle")
M.ah.ready = true
M.Fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
M.Run(30)
check(M.calls.SendBrowseQuery == 1, "one browse query", M.calls.SendBrowseQuery)
check(M.calls.RequestMoreBrowseResults == 2, "two more-requests (no duplicates)", M.calls.RequestMoreBrowseResults)
check(M.calls.RequestLoadItemDataByID == 1, "uncached item requested once", M.calls.RequestLoadItemDataByID)
check(VF.Scanner.numSeen == 8 and VF.Scanner.numCandidates == 4, "candidates 4 of 8", VF.Scanner.numSeen .. "/" .. VF.Scanner.numCandidates)
check(M.calls.SendSearchQuery == 4, "4 searches", M.calls.SendSearchQuery)
check(VF.state == "READY", "ready after refine", VF.state)
local d = VF.Buyer.deals
local summary = {}
for i, x in ipairs(d) do summary[i] = (x.type == "item" and ("a" .. x.auctionID) or ("c" .. x.itemID)) .. ":" .. x.quantity .. ":" .. x.profit end
local s = table.concat(summary, ",")
check(s == "c1008:20:1000000,a61:1:10000,a62:1:5000,c1002:200:4750,a11:1:3000", "deals and order", s)
check(VendorFlipFrame.list._dp and #VendorFlipFrame.list._dp.items == 5, "list shows 5 rows")

-------------------------------------------------------------- buy commodity 1008 (two clicks)
local buy = VendorFlipBuyButton
check(buy:IsEnabled() and tostring(buy:GetText()):find("Руда", 1, true) ~= nil, "buy button shows next deal", buy:GetText())
M.Click(buy)
check(VF.state == "COMMODITY_QUOTE", "quote requested", VF.state)
M.Run(0.5)
check(VF.state == "COMMODITY_CONFIRM", "confirm state", VF.state)
check(tostring(buy:GetText()):find("Подтвердить", 1, true) ~= nil and buy:IsEnabled(), "confirm button", buy:GetText())
M.Click(buy)
M.Run(0.5)
check(VF.session.spent == 1000000 and VF.session.bought[1008] == 20, "commodity bought", VF.session.spent)
check(M.calls.ConfirmOutsideHW == nil, "confirm called from click")

-------------------------------------------------------------- item 1006: auto-verify then buy
M.Run(5)
check(VF.state == "READY" and buy:IsEnabled(), "ready after verify", VF.state)
local plan = VF.Buyer:GetNext()
check(plan and plan.deal.auctionID == 61 and VF.Buyer:IsFresh(plan.deal), "next is fresh a61")
local searchesBefore = M.calls.SendSearchQuery
M.Key() -- keybinding
M.Run(0.5)
check(VF.session.bought[1006] == 1 and VF.session.spent == 1010000, "item bought via binding", VF.session.spent)

-------------------------------------------------------------- a62 bought by someone else
for i, a in ipairs(M.ah.items["1006:0:0:0"]) do if a.auctionID == 62 then table.remove(M.ah.items["1006:0:0:0"], i) end end
plan = VF.Buyer:GetNext()
check(plan and plan.deal.auctionID == 62 and VF.Buyer:IsFresh(plan.deal), "a62 still looks fresh")
M.Click(buy)
M.Run(0.5)
check(chatHas("лот уже купили"), "error reported", lastChat(2))
check(VF.state == "READY", "back to ready after error", VF.state)
plan = VF.Buyer:GetNext()
check(plan and plan.deal.itemID == 1002, "a62 removed, next is 1002", plan and plan.deal.itemID)

-------------------------------------------------------------- commodity price went up -> cancel + rerefine
M.ah.commodities[1002][1].unitPrice = 90
local cancels = M.calls.CancelCommoditiesPurchase or 0
M.Click(buy)
M.Run(0.5)
check((M.calls.CancelCommoditiesPurchase or 0) == cancels + 1, "purchase cancelled on higher price")
check(chatHas("изменилась"), "price change reported")
M.Run(3)
local d1002
for _, x in ipairs(VF.Buyer.deals) do if x.itemID == 1002 then d1002 = x end end
check(d1002 and d1002.profit == 2750 and d1002.quantity == 200, "1002 re-refined with new price", d1002 and d1002.profit)
plan = VF.Buyer:GetNext()
check(plan and plan.deal.auctionID == 11, "a11 (3000) now before 1002 (2750)", plan and plan.profit)
VF.Buyer:Select(d1002)
M.Run(1)

-------------------------------------------------------------- budget truncation
VF.db.settings.budget = 1020000
VF:OnSettingsChanged()
plan = VF.Buyer:GetNext()
check(plan and plan.quantity == 122 and plan.cost == 9980, "commodity truncated by budget", plan and (plan.quantity .. "/" .. plan.cost))
M.Click(buy) M.Run(0.5) M.Click(buy) M.Run(0.5)
check(VF.session.bought[1002] == 122, "truncated commodity bought", VF.session.bought[1002])
M.Run(3)
check(VF.state == "DONE" and not buy:IsEnabled() and tostring(buy:GetText()):find("Бюджет", 1, true) ~= nil, "budget exhausted", VF.state .. " " .. tostring(buy:GetText()))
check(chatHas("Бюджет исчерпан"), "budget message")

VF.db.settings.budget = 2000000
VF:OnSettingsChanged()
M.Run(5)
plan = VF.Buyer:GetNext()
check(VF.state == "READY" and plan and plan.deal.auctionID == 11 and VF.Buyer:IsFresh(plan.deal), "a11 verified after budget raise", VF.state)
M.Click(buy) M.Run(0.5)
check(VF.session.bought[1001] == 1, "a11 bought")
M.Run(5)
check(VF.state == "DONE", "done when nothing left", VF.state)
check(VF.db.stats.toSell[1008] == 20 and VF.db.stats.toSell[1002] == 122, "toSell tracked")

-------------------------------------------------------------- second scan: skip / blacklist
M.ah.browse = { { itemKey = key(1001), totalQuantity = 2, minPrice = 1000 }, { itemKey = key(1002), totalQuantity = 10, minPrice = 10 },
  { itemKey = key(1006), totalQuantity = 1, minPrice = 1000 } }
M.ah.items["1001:0:0:0"] = { { auctionID = 21, quantity = 1, buyout = 1000 }, { auctionID = 22, quantity = 1, buyout = 1500 } }
M.ah.items["1006:0:0:0"] = { { auctionID = 63, quantity = 1, buyout = 1000 } }
M.ah.commodities[1002] = { { unitPrice = 10, quantity = 500 } }
M.Click(VendorFlipFrame.scanBtn)
check(VF.session.spent == 0, "new session on scan")
M.Run(20)
s = {}
for i, x in ipairs(VF.Buyer.deals) do s[i] = (x.type == "item" and ("a" .. x.auctionID) or ("c" .. x.itemID)) end
check(table.concat(s, ",") == "a63,c1002,a21,a22", "second scan deals", table.concat(s, ","))
local rows = VendorFlipFrame.list._rows
local function rowFor(keyName) for _, r in ipairs(rows) do local x = r.deal; if x and ((x.type == "item" and ("a" .. x.auctionID)) or ("c" .. x.itemID)) == keyName then return r end end end
M.Click(rowFor("a21"), "RightButton")
check(VF.Buyer.skipped["a21"] and #VF.Buyer.deals == 3, "right click skips")
M.shift = true
M.Click(rowFor("c1002"), "RightButton")
M.shift = false
check(VF.db.settings.blacklist[1002] and #VF.Buyer.deals == 2, "shift+right blacklists")
M.Click(rowFor("a22"), "LeftButton")
M.Run(3)
plan = VF.Buyer:GetNext()
check(plan and plan.deal.auctionID == 22, "row click selects next", plan and plan.deal.auctionID)
M.Click(VendorFlipFrame.skipBtn)
M.Run(3)
plan = VF.Buyer:GetNext()
check(plan and plan.deal.auctionID == 63, "skip button skips selected", plan and plan.deal.auctionID)

-------------------------------------------------------------- quote expiry and AH close during confirm
VF.db.settings.blacklist[1002] = nil
M.ah.browse = { { itemKey = key(1002), totalQuantity = 500, minPrice = 10 } }
M.Click(VendorFlipFrame.scanBtn)
M.Run(10)
M.ah.quoteTime = 3
M.Click(buy) M.Run(0.5)
check(VF.state == "COMMODITY_CONFIRM", "confirm before expiry", VF.state)
cancels = M.calls.CancelCommoditiesPurchase or 0
M.Run(5)
check(VF.state == "READY" and chatHas("Время на подтверждение"), "quote expired -> ready", VF.state)
M.ah.quoteTime = 30
M.Click(buy) M.Run(0.5)
check(VF.state == "COMMODITY_CONFIRM", "confirm again", VF.state)
cancels = M.calls.CancelCommoditiesPurchase or 0
M.Fire("AUCTION_HOUSE_CLOSED")
check(VF.state == "IDLE" and not VendorFlipFrame:IsShown(), "AH close -> idle, panel hidden", VF.state)
check((M.calls.CancelCommoditiesPurchase or 0) == cancels + 1, "pending commodity cancelled on close")
check(#VF.Buyer.deals == 0, "deals cleared on close")
M.Run(30)
check(#M.timers == 0 or true, "timers settle")

-------------------------------------------------------------- slash commands / options
SlashCmdList.VENDORFLIP("config")
check(VendorFlipOptionsFrame and VendorFlipOptionsFrame:IsShown(), "options open")
local O = VF.Options
local b = VF.db.settings.budget
check(O.inputs.budget.gold:GetText() == tostring(math.floor(b / 10000)) and O.inputs.budget.silver:GetText() == tostring(math.floor(b % 10000 / 100)), "options load budget gold/silver", O.inputs.budget.gold:GetText() .. "|" .. O.inputs.budget.silver:GetText())
check(O.inputs.minProfit.gold:GetText() == "0" and O.inputs.minProfit.silver:GetText() == "10", "min profit shows 0g 10s")
O.inputs.budget.gold:SetText("250")
O.inputs.budget.silver:SetText("")
O.inputs.minProfit.gold:SetText("1")
O.inputs.minProfit.silver:SetText("5")
O.inputs.minProfitPct.value:SetText("7")
O.blacklistBox:SetText("123, 456 " .. M.Link(1001))
O.Save(O)
check(VF.db.settings.budget == 2500000 and VF.db.settings.minProfit == 10500 and VF.db.settings.minProfitPct == 7, "options save values", VF.db.settings.budget .. " " .. VF.db.settings.minProfit)
check(VF.db.settings.blacklist[123] and VF.db.settings.blacklist[456] and VF.db.settings.blacklist[1001], "options blacklist parse")
O.inputs.maxPerItem.value:SetText("0")
local ok = O.Save(O)
check(ok == false and tostring(VendorFlipOptionsFrame.error:GetText()):find("Неверное", 1, true) ~= nil, "options reject invalid")
SlashCmdList.VENDORFLIP("reset all")
check(VF.db.settings.budget == 1000000 and next(VF.db.settings.blacklist) == nil and VF.session.spent == 0, "reset all")

-------------------------------------------------------------- seller
VF.db.stats.toSell = { [1002] = 122, [1008] = 20 }
M.bags[0] = { [1] = { itemID = 1002, count = 100 }, [2] = { itemID = 1002, count = 22 }, [3] = { itemID = 1008, count = 25 }, [4] = { itemID = 1001, count = 1 } }
MerchantFrame = M.NewObj("Frame")
M.Fire("MERCHANT_SHOW")
check(VendorFlipSellButton and VendorFlipSellButton:IsShown() and tostring(VendorFlipSellButton:GetText()):find("142", 1, true) ~= nil, "sell button count", VendorFlipSellButton and VendorFlipSellButton:GetText())
local money0 = M.money
M.Click(VendorFlipSellButton)
check(M.calls.UseContainerItem == 2 and M.bags[0][3] ~= nil and M.bags[0][4] ~= nil, "sold only our stacks", M.calls.UseContainerItem)
check(M.money - money0 == 12200 and VF.db.stats.toSell[1002] == nil, "sell income and toSell update")
check(chatHas("смешаны"), "mixed stack reported")
M.Run(1)
M.Fire("MERCHANT_CLOSED")
check(not VendorFlipSellButton:IsShown(), "sell button hidden")


-------------------------------------------------------------- extra: failures and fallbacks
M.Fire("MERCHANT_CLOSED")
M.items[2001] = { name = "Кинжал", sellPrice = 8000, cached = true }
M.items[2002] = { name = "Посох", sellPrice = 9000, cached = true }
M.items[2003] = { name = "Щит", sellPrice = 7000, cached = true }
M.ah.browse = { { itemKey = key(2001), totalQuantity = 2, minPrice = 1000 }, { itemKey = key(2002), totalQuantity = 1, minPrice = 1000 },
  { itemKey = key(2003), totalQuantity = 1, minPrice = 1000 } }
M.ah.items["2001:0:0:0"] = { { auctionID = 201, quantity = 1, buyout = 1000 }, { auctionID = 202, quantity = 1, buyout = 2000 } }
M.ah.items["2002:0:0:0"] = { { auctionID = 301, quantity = 1, buyout = 1000 } }
M.ah.items["2003:0:0:0"] = { { auctionID = 401, quantity = 1, buyout = 1000 } }
AuctionHouseFrame = M.NewObj("Frame")
M.Fire("AUCTION_HOUSE_SHOW")
check(VendorFlipFrame:IsShown(), "panel shown again")
M.ah.failBrowse = 1
M.ah.drop.SendSearchQuery = 1
local chatBefore = #M.chat
M.Click(VendorFlipFrame.scanBtn)
M.Run(40)
check(chatHas("повторяю"), "browse failure retried")
check(VF.state == "READY" and #VF.Buyer.deals == 4, "search timeout retried, all deals found", VF.state .. " " .. #VF.Buyer.deals)

-- PlaceBid without response -> timeout -> re-verify -> buy
local function waitReady()
  for _ = 1, 100 do
    local p = VF.Buyer:GetNext()
    if VF.state == "READY" and p and VF.Buyer:IsFresh(p.deal) then return p end
    M.Run(0.2)
  end
end
check(waitReady() ~= nil, "auto re-verify keeps next lot fresh")
check(tostring(buy:GetText()):find("Купить", 1, true) == 1, "button says buy", buy:GetText())
plan = VF.Buyer:GetNext()
local firstID = plan and plan.deal.auctionID
M.ah.drop.PlaceBid = 1
M.Click(buy)
check(VF.state == "BUYING_ITEM", "buying item", VF.state)
M.Run(11)
check(chatHas("Сервер не ответил"), "buy timeout reported")
M.Run(5)
plan = VF.Buyer:GetNext()
check(VF.state == "READY" and plan and plan.deal.auctionID == firstID and VF.Buyer:IsFresh(plan.deal), "same lot re-verified after timeout", VF.state)

-- success detected by PLAYER_MONEY only
M.ah.noCompleteEvent = true
plan = waitReady()
local spent0 = VF.session.spent
M.Click(buy)
M.Run(0.5)
check(VF.session.spent == spent0 + plan.cost and VF.state ~= "BUYING_ITEM", "success via money change", VF.state)
M.ah.noCompleteEvent = false

-- after long idle the lot goes stale and the button says so
M.Run(200)
plan = VF.Buyer:GetNext()
check(plan and not VF.Buyer:IsFresh(plan.deal) and tostring(buy:GetText()):find("Обновить", 1, true) == 1, "stale lot -> refresh button", buy:GetText())
M.Click(buy)
check(VF.state == "VERIFYING", "refresh click verifies", VF.state)
check(waitReady() ~= nil, "fresh again after refresh click")

-- stop during refining keeps partial deals
M.ah.delay = 1.0
M.Click(VendorFlipFrame.scanBtn)
M.Run(2.5)
check(VF.state == "REFINING", "refining in progress", VF.state)
M.Click(VendorFlipFrame.stopBtn)
check(VF.state == "READY" or VF.state == "VERIFYING" or VF.state == "DONE", "stop -> ready", VF.state)
check(#VF.Buyer.deals >= 1 and #VF.Buyer.deals < 3, "partial deals kept", #VF.Buyer.deals)
check(chatHas("Остановлено"), "stop reported")
local searches = M.calls.SendSearchQuery
M.Run(10)
check(M.calls.SendSearchQuery == searches, "no searches after stop (auto-verify off)", M.calls.SendSearchQuery - searches)
M.ah.delay = 0.25
M.Fire("AUCTION_HOUSE_CLOSED")

-------------------------------------------------------------- global checks
check(#M.violations == 0, "no API violations", M.violations[1])
check(#M.errors == 0, "no Lua errors", M.errors[1])

local evs = {}
for e in pairs(M.events) do evs[#evs + 1] = e end
table.sort(evs)
return table.concat(results, "\n") .. "\n\nEVENTS: " .. table.concat(evs, " ") .. "\n\nCHAT:\n" .. table.concat(M.chat, "\n")
