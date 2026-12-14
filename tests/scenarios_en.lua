-- Английский интерфейс: клиент enUS. Проходит основные экраны (покупка, крафт, настройки, продажа)
-- и проверяет, что на экран, в подсказки и в чат не попадает ни одной русской буквы.
M.locale = "enUS"
M.prof.name = "Blacksmithing"

local results = {}
local function check(cond, name, detail)
  results[#results + 1] = (cond and "PASS " or "FAIL ") .. name .. ((not cond and detail ~= nil) and (" -- " .. tostring(detail)) or "")
end
local function chatHas(pat) for _, m in ipairs(M.chat) do if m:find(pat, 1, true) then return true end end return false end
local function lastChat(n)
  local out = {}
  for i = math.max(1, #M.chat - (n or 3) + 1), #M.chat do out[#out + 1] = M.chat[i] end
  return table.concat(out, " || ")
end
local function key(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end
local function hover(obj) local f = obj and obj:GetScript("OnEnter"); if f then f(obj) end end

local VF = M.LoadAddon(ADDON_DIR, ADDON_FILES)
check(VF.L.BTN_SCAN == "Scan" and VF.L.TITLE == "XPLOIT / Vendor", "english strings loaded", VF.L.BTN_SCAN)
check(VF.Money.FormatText(12005) == "1g 20s 5c", "money in english", VF.Money.FormatText(12005))
check(BINDING_NAME_VENDORFLIP_BUYNEXT == "XPLOIT / Vendor: buy next", "key binding name", BINDING_NAME_VENDORFLIP_BUYNEXT)

-------------------------------------------------------------- resale
M.items = {
  [1001] = { name = "Rusty Sword", sellPrice = 5000, cached = true, quality = 2 },
  [1002] = { name = "Wool Cloth", sellPrice = 100, cached = true, quality = 1 },
  [3001] = { name = "Iron Ore", sellPrice = 5, cached = true, quality = 1 },
  [3003] = { name = "Iron Blade", sellPrice = 200, cached = true, quality = 2 },
}
M.ah.browse = {
  { itemKey = key(1001), totalQuantity = 1, minPrice = 2000 },
  { itemKey = key(1002), totalQuantity = 50, minPrice = 50 },
  { itemKey = key(3001), totalQuantity = 100, minPrice = 10 },
}
M.ah.items["1001:0:0:0"] = { { auctionID = 11, quantity = 1, buyout = 2000 } }
M.ah.commodities[1002] = { { unitPrice = 50, quantity = 50 } }
M.ah.commodities[3001] = { { unitPrice = 10, quantity = 100 } }

AuctionHouseFrame = M.NewObj("Frame")
M.Fire("AUCTION_HOUSE_SHOW")
check(VendorFlipFrame and VendorFlipFrame:IsShown(), "panel shown")
check(VendorFlipFrame.scanBtn:GetText() == "Scan", "scan button", VendorFlipFrame.scanBtn:GetText())
check(VendorFlipFrame.headers.qty:GetText() == "Qty", "column title", VendorFlipFrame.headers.qty:GetText())
check(VendorFlipAHButton ~= nil, "button on the AH window")
hover(VendorFlipAHButton)
check(M.tooltipLines[#M.tooltipLines] == "The /vf command does the same.", "AH button tooltip", M.tooltipLines[#M.tooltipLines])
M.Click(VendorFlipFrame.scanBtn)
M.Run(30)
check(VF.state == "READY" and #VF.Buyer.deals == 2, "two deals found", VF.state .. " " .. #VF.Buyer.deals)
check(chatHas("Done. Deals found: 2."), "scan result in chat", lastChat(3))
check(VendorFlipFrame.tabVendor:GetText() == "Resale (2)", "resale tab", VendorFlipFrame.tabVendor:GetText())
local buy = VendorFlipBuyButton
check(tostring(buy:GetText()):find("^Buy: ") ~= nil, "buy button text", buy:GetText())
for _, row in ipairs(VendorFlipFrame.list._rows or {}) do VF.UI:ShowRowTooltip(row) end
hover(buy)
for _ = 1, 8 do
  if not buy:IsEnabled() then break end
  M.Click(buy)
  M.Run(1)
end
check(chatHas("Bought: ") and chatHas("No more deals."), "purchases reported", lastChat(4))
check(chatHas("Total: lots bought: 2"), "session summary", lastChat(4))

-------------------------------------------------------------- crafting
M.prof.recipes = {
  [9001] = {
    info = { recipeID = 9001, name = "Iron Blade", learned = true },
    schematic = { recipeID = 9001, name = "Iron Blade", recipeType = 1, outputItemID = 3003, quantityMin = 1, quantityMax = 1,
      reagentSlotSchematics = { { reagents = { { itemID = 3001 } }, reagentType = 1, quantityRequired = 5, required = true } } },
  },
}
M.Click(VendorFlipFrame.tabCraft)
check(tostring(VendorFlipFrame.empty:GetText()):find("Open each of your profession windows", 1, true) ~= nil,
  "craft tab hint", VendorFlipFrame.empty:GetText())
M.prof.open = true
M.Fire("TRADE_SKILL_SHOW")
M.Fire("TRADE_SKILL_LIST_UPDATE")
M.Run(2)
M.prof.open = false
M.Fire("TRADE_SKILL_CLOSE")
check(chatHas('profession "Blacksmithing": recipes saved: 1.'), "recipes saved message", lastChat(2))
M.Click(VendorFlipFrame.scanBtn)
M.Run(30)
check(#VF.Craft.plans == 1, "profitable craft found", #VF.Craft.plans)
check(VendorFlipFrame.tabCraft:GetText() == "Crafting (1)", "crafting tab", VendorFlipFrame.tabCraft:GetText())
check(VendorFlipFrame.headers.qty:GetText() == "Crafts" and VendorFlipFrame.headers.vendor:GetText() == "Revenue", "craft column titles")
for _, row in ipairs(VendorFlipFrame.list._rows or {}) do VF.UI:ShowRowTooltip(row) end
check(tostring(buy:GetText()):find('(to craft "Iron Blade")', 1, true) ~= nil, "reagent buy button", buy:GetText())
for _ = 1, 4 do
  if not buy:IsEnabled() then break end
  M.Click(buy)
  M.Run(1)
end
check(chatHas('Bought to craft "Iron Blade"'), "reagent purchase reported", lastChat(3))
check(chatHas("everything needed from the auction house is bought"), "all reagents bought", lastChat(2))
SlashCmdList.VENDORFLIP("craft")
check(chatHas("Blacksmithing: recipes: 1."), "craft command", lastChat(1))
M.Fire("TRADE_SKILL_ITEM_CRAFTED_RESULT", { itemID = 3003, quantity = 1 })

-------------------------------------------------------------- settings and commands
SlashCmdList.VENDORFLIP("help")
check(chatHas("commands: /vf"), "help text", lastChat(1))
SlashCmdList.VENDORFLIP("config")
check(VendorFlipOptionsFrame and VendorFlipOptionsFrame:IsShown(), "settings open")
VF.Options.inputs.maxPerItem.value:SetText("0")
check(VF.Options:Save() == false and tostring(VendorFlipOptionsFrame.error:GetText()):find("Invalid value", 1, true) ~= nil,
  "invalid value message", VendorFlipOptionsFrame.error:GetText())
VF.Options:Load()
check(VF.Options:Save() == true and chatHas("Settings saved."), "settings saved")
VendorFlipOptionsFrame:Hide()
M.Fire("AUCTION_HOUSE_CLOSED")

-------------------------------------------------------------- selling
M.bags[0] = { [1] = { itemID = 1002, count = 50 }, [2] = { itemID = 1001, count = 1 }, [3] = { itemID = 3003, count = 1 } }
MerchantFrame = M.NewObj("Frame")
M.Fire("MERCHANT_SHOW")
check(VendorFlipSellButton and tostring(VendorFlipSellButton:GetText()):find("Sell purchases", 1, true) ~= nil,
  "sell button", VendorFlipSellButton and VendorFlipSellButton:GetText())
hover(VendorFlipSellButton)
M.Click(VendorFlipSellButton)
check(chatHas("Stacks sold: 3"), "items sold", lastChat(2))
M.Run(1)
M.Fire("MERCHANT_CLOSED")
SlashCmdList.VENDORFLIP("reset")

-------------------------------------------------------------- no Russian text anywhere
local function cyr(s) return type(s) == "string" and s:find("[\208\209][\128-\191]") ~= nil end
local bad = {}
local function scan(where, s) if cyr(s) then bad[#bad + 1] = where .. ": " .. s end end
for k, v in pairs(VF.L) do
  if type(v) == "table" then for k2, v2 in pairs(v) do scan("L." .. k .. "." .. k2, v2) end else scan("L." .. k, v) end
end
for _, o in ipairs(M.objects) do scan(o._kind, o._text) end
for _, t in ipairs(M.tooltipLines) do scan("tooltip", t) end
for _, m in ipairs(M.chat) do scan("chat", m) end
check(#M.tooltipLines > 20, "tooltips were shown", #M.tooltipLines)
check(#bad == 0, "no Russian text in strings, frames, tooltips or chat", bad[1])
check(#M.violations == 0, "no API violations", M.violations[1])
check(#M.errors == 0, "no Lua errors", M.errors[1])

return table.concat(results, "\n") .. "\n\nEVENTS: \n\nCHAT:\n" .. table.concat(M.chat, "\n")
