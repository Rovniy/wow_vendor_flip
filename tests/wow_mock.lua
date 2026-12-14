-- Эмулятор API WoW для сценарных тестов: фреймы, таймеры с ручными часами, события,
-- аукцион с постраничной выдачей и задержками, проверка вызовов защищённых функций.
-- Minimal WoW API mock for VendorFlip scenario tests (runs on Lua 5.4 via wasmoon).
M = { now = 0, timers = {}, chat = {}, errors = {}, violations = {}, calls = {}, hw = false, events = {}, shift = false,
  objects = {}, tooltipLines = {}, locale = "ruRU" }

function GetLocale() return M.locale end

local function count(name) M.calls[name] = (M.calls[name] or 0) + 1 end
local function violation(msg) table.insert(M.violations, msg .. "\n" .. debug.traceback()) end

function GetTime() return M.now end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end

-- timers
local function addTimer(delay, fn, interval)
  local t = { at = M.now + (delay or 0), fn = fn, cancelled = false, interval = interval }
  function t:Cancel() self.cancelled = true end
  function t:IsCancelled() return self.cancelled end
  table.insert(M.timers, t)
  return t
end
C_Timer = {
  After = function(d, fn) addTimer(d, fn) end,
  NewTimer = function(d, fn) return addTimer(d, fn) end,
  NewTicker = function(d, fn) return addTimer(d, fn, d) end,
}
function M.Advance(dt)
  local target = M.now + dt
  local guard = 0
  while true do
    guard = guard + 1
    if guard > 20000 then
      local info = {}
      for _, t in ipairs(M.timers) do
        if not t.cancelled and t.at <= target + 1e-9 then
          local di = debug.getinfo(t.fn, "S")
          info[#info + 1] = di.short_src .. ":" .. di.linedefined .. " at=" .. t.at .. " iv=" .. tostring(t.interval)
        end
      end
      error("timer loop at now=" .. M.now .. ": " .. table.concat(info, " | "))
    end
    local best, bi
    for i, t in ipairs(M.timers) do
      if not t.cancelled and t.at <= target + 1e-9 and (not best or t.at < best.at) then best, bi = t, i end
    end
    if not best then break end
    if best.at > M.now then M.now = best.at end
    if best.interval then best.at = best.at + best.interval else table.remove(M.timers, bi) end
    local ok, err = xpcall(best.fn, debug.traceback, best)
    if not ok then table.insert(M.errors, err) end
  end
  for i = #M.timers, 1, -1 do if M.timers[i].cancelled then table.remove(M.timers, i) end end
  M.now = target
end
function M.Run(seconds, step)
  step = step or 0.1
  local n = math.floor(seconds / step + 0.5)
  for _ = 1, n do M.Advance(step) end
end
function M.Later(d, fn) addTimer(d, fn) end

-- frames
local KNOWN_TEMPLATES = { BasicFrameTemplateWithInset = true, UIPanelButtonTemplate = true, InputBoxTemplate = true,
  WowScrollBoxList = true, MinimalScrollBar = true }
local Methods = {}
local ObjMT = { __index = function(self, k)
  local m = Methods[k]
  if m then return m end
  if type(k) == "string" and k:match("^%u") then return function() end end
  return nil
end }
local function NewObj(kind)
  local o = setmetatable({ _kind = kind, _scripts = {}, _events = {}, _shown = true, _enabled = true, _w = 100, _h = 20 }, ObjMT)
  M.objects[#M.objects + 1] = o
  return o
end
M.NewObj = NewObj
M.eventFrames = {}
function Methods:SetScript(name, fn) self._scripts[name] = fn end
function Methods:GetScript(name) return self._scripts[name] end
function Methods:HookScript(name, fn) local old = self._scripts[name]; self._scripts[name] = function(...) if old then old(...) end fn(...) end end
function Methods:RegisterEvent(ev) self._events[ev] = true; M.eventFrames[self] = true; M.events[ev] = true end
function Methods:UnregisterEvent(ev) self._events[ev] = nil end
function Methods:Show() local was = self._shown; self._shown = true; if not was and self._scripts.OnShow then self._scripts.OnShow(self) end end
function Methods:Hide() local was = self._shown; self._shown = false; if was and self._scripts.OnHide then self._scripts.OnHide(self) end end
function Methods:IsShown() return self._shown end
function Methods:IsVisible() return self._shown end
function Methods:SetShown(v) if v then self:Show() else self:Hide() end end
function Methods:SetText(t) if t ~= nil and type(t) ~= "string" and type(t) ~= "number" then violation("SetText with " .. type(t)) end self._text = t end
function Methods:GetText() return self._text end
-- строки подсказок запоминаются, чтобы тесты могли проверить их текст
function Methods:AddLine(t) M.tooltipLines[#M.tooltipLines + 1] = tostring(t) end
function Methods:AddDoubleLine(a, b) M.tooltipLines[#M.tooltipLines + 1] = tostring(a) .. " | " .. tostring(b) end
function Methods:SetEnabled(v) self._enabled = not not v end
function Methods:Enable() self._enabled = true end
function Methods:Disable() self._enabled = false end
function Methods:IsEnabled() return self._enabled end
function Methods:SetSize(w, h) self._w, self._h = w, h end
function Methods:SetWidth(w) self._w = w end
function Methods:SetHeight(h) self._h = h end
function Methods:GetWidth() return self._w end
function Methods:GetHeight() return self._h end
function Methods:GetLeft() return 300 end
function Methods:GetTop() return 700 end
function Methods:CreateFontString() return NewObj("FontString") end
function Methods:CreateTexture() return NewObj("Texture") end
function Methods:GetFontString() self._fs = self._fs or NewObj("FontString"); return self._fs end
function Methods:SetAlpha(a) self._alpha = a end
function Methods:LockHighlight() self._highlight = true end
function Methods:UnlockHighlight() self._highlight = false end
function Methods:GetFrameLevel() return self._level or 1 end
function Methods:SetFrameLevel(l) self._level = l end
function Methods:SetPoint(...) self._points = (self._points or 0) + 1 end
function Methods:SetFocus() M.focus = self end
function Methods:ClearFocus() if M.focus == self then M.focus = nil end end
function Methods:SetDataProvider(dp)
  self._dp = dp
  local view = self._view
  if not view or not view._init then return end
  self._rows = self._rows or {}
  for i, item in ipairs(dp.items) do
    local row = self._rows[i]
    if not row then row = NewObj("Button"); self._rows[i] = row end
    view._init(row, item)
  end
  for i = #dp.items + 1, #self._rows do self._rows[i] = nil end
end

function CreateFrame(kind, name, parent, template)
  local f = NewObj(kind)
  if template then
    for t in template:gmatch("[^,%s]+") do
      if not KNOWN_TEMPLATES[t] then violation("unknown template " .. t) end
    end
    if template:find("BasicFrameTemplate") then
      f.TitleText = NewObj("FontString")
      f.CloseButton = NewObj("Button")
    end
  end
  if name then _G[name] = f end
  return f
end

function M.Fire(event, ...)
  if not M.events[event] then return end
  for f in pairs(M.eventFrames) do
    if f._events[event] and f._scripts.OnEvent then
      local ok, err = xpcall(f._scripts.OnEvent, debug.traceback, f, event, ...)
      if not ok then table.insert(M.errors, err) end
    end
  end
end

-- hardware click
function M.Click(btn, mouse)
  if not btn then error("no button", 2) end
  if btn._enabled == false then return false end
  M.hw = true
  local ok, err = xpcall(btn._scripts.OnClick, debug.traceback, btn, mouse or "LeftButton")
  M.hw = false
  if not ok then table.insert(M.errors, err) end
  return true
end
function M.Key()
  M.hw = true
  local ok, err = xpcall(VendorFlip_BuyNext, debug.traceback)
  M.hw = false
  if not ok then table.insert(M.errors, err) end
end
local function requireHW(name) if not M.hw then violation("ADDON_ACTION_BLOCKED " .. name) end end

-- misc globals
UIParent = NewObj("Frame")
GameTooltip = NewObj("GameTooltip")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(M.chat, msg) end }
SlashCmdList = {}
UISpecialFrames = {}
NUM_BAG_SLOTS = 4
SOUNDKIT = { LOOT_WINDOW_COIN_SOUND = 1 }
function PlaySound() end
function IsShiftKeyDown() return M.shift end
function IsModifiedClick() return false end
function GetMoneyString(c) return "<" .. tostring(c) .. ">" end
function FormatLargeNumber(n) return tostring(n) end
ITEM_QUALITY_COLORS = {}
for q = 0, 7 do ITEM_QUALITY_COLORS[q] = { r = 1, g = 1, b = 1 } end
ScrollBoxConstants = { RetainScrollPosition = true }
function CreateDataProvider(t) local items = {}; for i, v in ipairs(t or {}) do items[i] = v end; return { items = items } end
function CreateScrollBoxListLinearView()
  local v = {}
  function v:SetElementExtent(e) self._extent = e end
  function v:SetElementInitializer(tpl, fn) self._tpl = tpl; self._init = fn end
  return v
end
ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, bar, view) box._view = view end }

Enum = {
  AuctionHouseSortOrder = { Price = 0, Name = 1, Level = 2, Bid = 3, Buyout = 4, TimeRemaining = 5 },
  AuctionHouseFilter = { UncollectedOnly = 0, UsableOnly = 1, CurrentExpansionOnly = 2, UpgradesOnly = 3, ExactMatch = 4,
    PoorQuality = 5, CommonQuality = 6, UncommonQuality = 7, RareQuality = 8, EpicQuality = 9, LegendaryQuality = 10,
    ArtifactQuality = 11, LegendaryCraftedItemOnly = 12 },
  AuctionHouseError = { NotEnoughMoney = 0, HigherBid = 1, BidIncrement = 2, BidOwn = 3, ItemNotFound = 4, IsBusy = 7 },
  TradeskillRecipeType = { Item = 1, Salvage = 2, Enchant = 3, Gathering = 4 },
  CraftingReagentType = { Modifying = 0, Basic = 1, Finishing = 2, Automatic = 3 },
}

-- money / items
M.money = 5000000
function GetMoney() return M.money end
M.items = {}
function M.Link(id) local it = M.items[id]; return ("|cffffffff|Hitem:%d::::::::|h[%s]|h|r"):format(id, it and it.name or "?") end
local function resolveID(x)
  if type(x) == "number" then return x end
  if type(x) == "string" then return tonumber(x:match("item:(%d+)")) end
end
local function GetItemInfoMock(x)
  local id = resolveID(x)
  local it = id and M.items[id]
  if not it or not it.cached then return nil end
  return it.name, M.Link(id), it.quality or 1, 10, 1, "Type", "Sub", 20, "", 1000 + id, it.sellPrice, 0, 0, it.bindType or 0
end
C_Item = {
  GetItemInfo = GetItemInfoMock,
  RequestLoadItemDataByID = function(id)
    count("RequestLoadItemDataByID")
    M.Later(0.3, function() if M.items[id] then M.items[id].cached = true end; M.Fire("ITEM_DATA_LOAD_RESULT", id, M.items[id] ~= nil) end)
  end,
}

-- bags
M.bags = {}  -- [bag] = { [slot] = { itemID, count } }
C_Container = {
  GetContainerNumFreeSlots = function(bag) return 5, 0 end,
  GetContainerNumSlots = function(bag) return 16 end,
  GetContainerItemInfo = function(bag, slot)
    local s = M.bags[bag] and M.bags[bag][slot]
    if not s then return nil end
    return { itemID = s.itemID, stackCount = s.count, hyperlink = M.Link(s.itemID), isLocked = false, hasNoValue = false }
  end,
  UseContainerItem = function(bag, slot)
    requireHW("UseContainerItem"); count("UseContainerItem")
    local s = M.bags[bag][slot]
    M.money = M.money + M.items[s.itemID].sellPrice * s.count
    M.bags[bag][slot] = nil
  end,
}

C_Item.GetItemCount = function(id)
  local n = 0
  for _, bag in pairs(M.bags) do for _, s in pairs(bag) do if s.itemID == id then n = n + s.count end end end
  return n
end

-- professions: M.prof.recipes[recipeID] = { info = TradeSkillRecipeInfo, schematic = CraftingRecipeSchematic }
M.prof = { open = false, id = 164, name = "Кузнечное дело", recipes = {} }
C_TradeSkillUI = {
  IsTradeSkillReady = function() return M.prof.open end,
  IsTradeSkillLinked = function() return false end,
  IsTradeSkillGuild = function() return false end,
  IsNPCCrafting = function() return false end,
  GetBaseProfessionInfo = function() return { professionID = M.prof.id, professionName = M.prof.name } end,
  GetAllRecipeIDs = function()
    local ids = {}
    for id in pairs(M.prof.recipes) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
  end,
  GetRecipeInfo = function(id) local r = M.prof.recipes[id]; return r and r.info end,
  GetRecipeSchematic = function(id, isRecraft) local r = M.prof.recipes[id]; return r and r.schematic end,
}

-- merchant: M.merchant[i] = { itemID, price, stack, available }
M.merchant = {}
function GetMerchantNumItems() return #M.merchant end
function GetMerchantItemID(i) return M.merchant[i] and M.merchant[i].itemID end
C_MerchantFrame = {
  GetItemInfo = function(i)
    local m = M.merchant[i]
    if not m then return nil end
    return { name = "x", price = m.price, stackCount = m.stack or 1, numAvailable = m.available or -1,
      isPurchasable = true, isUsable = true, hasExtendedCost = false }
  end,
}

-- auction house server
M.ah = { browse = {}, pageSize = 3, loaded = 0, items = {}, commodities = {}, ready = true, lastSearch = -100,
  current = nil, requireCurrentSearch = true, delay = 0.25, drop = {}, failBrowse = 0 }
local function dropped(name) local n = M.ah.drop[name] or 0; if n > 0 then M.ah.drop[name] = n - 1; return true end return false end
local function KS(k) return ("%d:%d:%d:%d"):format(k.itemID or 0, k.itemLevel or 0, k.itemSuffix or 0, k.battlePetSpeciesID or 0) end
local function copyBrowse(i) local b = M.ah.browse[i]; return { itemKey = b.itemKey, totalQuantity = b.totalQuantity, minPrice = b.minPrice, containsOwnerItem = b.containsOwnerItem } end
local function sortedRows(id)
  local rows = M.ah.commodities[id] or {}
  table.sort(rows, function(a, b) return a.unitPrice < b.unitPrice end)
  return rows
end
C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return M.ah.ready end,
  SendBrowseQuery = function(q)
    count("SendBrowseQuery")
    if not M.ah.ready then violation("browse while throttled") end
    if q.searchString ~= "" or type(q.sorts) ~= "table" or type(q.filters) ~= "table" or #q.filters ~= 7 then violation("bad browse query") end
    M.Later(M.ah.delay, function()
      if M.ah.failBrowse > 0 then M.ah.failBrowse = M.ah.failBrowse - 1; M.Fire("AUCTION_HOUSE_BROWSE_FAILURE") return end
      M.ah.loaded = math.min(M.ah.pageSize, #M.ah.browse)
      M.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    end)
  end,
  GetBrowseResults = function() local out = {}; for i = 1, M.ah.loaded do out[i] = copyBrowse(i) end; return out end,
  HasFullBrowseResults = function() return M.ah.loaded >= #M.ah.browse end,
  RequestMoreBrowseResults = function()
    count("RequestMoreBrowseResults")
    if not M.ah.ready then violation("more while throttled") end
    M.Later(M.ah.delay, function()
      local from = M.ah.loaded + 1
      M.ah.loaded = math.min(M.ah.loaded + M.ah.pageSize, #M.ah.browse)
      local added = {}
      for i = from, M.ah.loaded do added[#added + 1] = copyBrowse(i) end
      M.Fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", added)
      M.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") -- duplicate signal on purpose
    end)
  end,
  SendSearchQuery = function(key, sorts, sep)
    count("SendSearchQuery")
    if not M.ah.ready then violation("search while throttled") end
    if M.now - M.ah.lastSearch < 0.69 then violation(("search interval %.2f"):format(M.now - M.ah.lastSearch)) end
    if type(sorts) ~= "table" or sep ~= true then violation("bad search args") end
    M.ah.lastSearch = M.now
    local id = key.itemID
    if dropped("SendSearchQuery") then return end
    M.Later(M.ah.delay, function()
      if M.ah.commodities[id] then
        M.ah.current = "c" .. id
        M.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", id)
      else
        M.ah.current = KS(key)
        M.Fire("ITEM_SEARCH_RESULTS_UPDATED", key)
        M.Fire("ITEM_SEARCH_RESULTS_ADDED", key) -- duplicate on purpose
      end
    end)
  end,
  GetNumItemSearchResults = function(key) return #(M.ah.items[KS(key)] or {}) end,
  GetItemSearchResultInfo = function(key, i)
    local a = (M.ah.items[KS(key)] or {})[i]
    if not a then return nil end
    return { itemKey = key, auctionID = a.auctionID, quantity = a.quantity, buyoutAmount = a.buyout,
      containsOwnerItem = a.own or false, containsAccountItem = false, itemLink = M.Link(key.itemID) }
  end,
  HasFullItemSearchResults = function() return true end,
  RequestMoreItemSearchResults = function() return true end,
  GetNumCommoditySearchResults = function(id) return #sortedRows(id) end,
  GetCommoditySearchResultInfo = function(id, i)
    local r = sortedRows(id)[i]
    if not r then return nil end
    return { itemID = id, quantity = r.quantity, unitPrice = r.unitPrice, numOwnerItems = r.own or 0, containsOwnerItem = (r.own or 0) > 0 }
  end,
  HasFullCommoditySearchResults = function() return true end,
  RequestMoreCommoditySearchResults = function() return true end,
  PlaceBid = function(auctionID, amount)
    requireHW("PlaceBid"); count("PlaceBid")
    if dropped("PlaceBid") then return end
    M.Later(M.ah.delay, function()
      for ks, list in pairs(M.ah.items) do
        for i, a in ipairs(list) do
          if a.auctionID == auctionID then
            if M.ah.requireCurrentSearch and M.ah.current ~= ks then
              violation("PlaceBid without current search for " .. ks .. " (current " .. tostring(M.ah.current) .. ")")
            end
            if a.buyout ~= amount then violation("PlaceBid wrong amount") end
            table.remove(list, i)
            M.money = M.money - amount
            M.Fire("PLAYER_MONEY")
            if not M.ah.noCompleteEvent then M.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", auctionID) end
            return
          end
        end
      end
      M.Fire("AUCTION_HOUSE_SHOW_ERROR", Enum.AuctionHouseError.ItemNotFound)
    end)
  end,
  StartCommoditiesPurchase = function(id, qty)
    requireHW("StartCommoditiesPurchase"); count("StartCommoditiesPurchase")
    M.Later(M.ah.delay, function()
      local need, total = qty, 0
      for _, r in ipairs(sortedRows(id)) do
        local take = math.min(need, r.quantity - (r.own or 0))
        total = total + take * r.unitPrice
        need = need - take
        if need == 0 then break end
      end
      if need > 0 then M.Fire("COMMODITY_PRICE_UNAVAILABLE") return end
      M.ah.quote = { id = id, qty = qty, total = total, expires = M.now + (M.ah.quoteTime or 30) }
      M.Fire("COMMODITY_PRICE_UPDATED", math.ceil(total / qty), total)
    end)
  end,
  GetQuoteDurationRemaining = function() local q = M.ah.quote; return q and math.max(0, math.floor(q.expires - M.now)) or 0 end,
  ConfirmCommoditiesPurchase = function(id, qty)
    count("ConfirmCommoditiesPurchase")
    if not M.hw then M.calls.ConfirmOutsideHW = (M.calls.ConfirmOutsideHW or 0) + 1 end
    M.Later(M.ah.delay, function()
      local q = M.ah.quote
      if not q or q.id ~= id or q.qty ~= qty or M.now > q.expires then M.Fire("COMMODITY_PURCHASE_FAILED") return end
      local need = qty
      for _, r in ipairs(sortedRows(id)) do
        local take = math.min(need, r.quantity - (r.own or 0))
        r.quantity = r.quantity - take
        need = need - take
        if need == 0 then break end
      end
      for i = #M.ah.commodities[id], 1, -1 do if M.ah.commodities[id][i].quantity <= 0 then table.remove(M.ah.commodities[id], i) end end
      M.money = M.money - q.total
      M.ah.quote = nil
      M.Fire("PLAYER_MONEY")
      M.Fire("COMMODITY_PURCHASE_SUCCEEDED")
    end)
  end,
  CancelCommoditiesPurchase = function() count("CancelCommoditiesPurchase"); M.ah.quote = nil end,
}

function M.LoadAddon(dir, files)
  M.ns = {}
  for _, f in ipairs(files) do
    local chunk, err = loadfile(dir .. f)
    if not chunk then error(err) end
    chunk(ADDON_NAME, M.ns)
  end
  M.Fire("ADDON_LOADED", ADDON_NAME)
  return M.ns
end
