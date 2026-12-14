-- Фаза 2: кнопка «Продать купленное» у торговца. Одна пачка предметов = один UseContainerItem,
-- не больше BATCH пачек за клик.
local _, VF = ...
local L = VF.L
local Money = VF.Money

local Seller = { merchantOpen = false }
VF.Seller = Seller

local BATCH = 10
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function LastBag()
	return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

-- fn(bag, slot, info) для каждой пачки предмета, который мы купили и ещё не продали.
-- Если fn вернёт false, обход прекращается.
local function ForEachTracked(fn)
	local toSell = VF.db.stats.toSell
	for bag = 0, LastBag() do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID and toSell[info.itemID] and not info.hasNoValue then
				if fn(bag, slot, info) == false then
					return
				end
			end
		end
	end
end

function Seller:CountInBags()
	if not VF.db then
		return 0
	end
	local remaining, total = {}, 0
	for id, n in pairs(VF.db.stats.toSell) do
		remaining[id] = n
	end
	ForEachTracked(function(_, _, info)
		local left = remaining[info.itemID] or 0
		local n = math.min(left, info.stackCount or 1)
		remaining[info.itemID] = left - n
		total = total + n
	end)
	return total
end

function Seller:Create()
	if self.button then
		return
	end
	local b = CreateFrame("Button", "VendorFlipSellButton", UIParent, "UIPanelButtonTemplate")
	b:SetSize(220, 24)
	b:SetFrameStrata("HIGH")
	b:Hide()
	b:SetScript("OnClick", function()
		Seller:SellBatch()
	end)
	b:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.TT_SELL_HINT:format(BATCH), 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	self.button = b
end

function Seller:Update()
	local b = self.button
	if not b then
		return
	end
	if not self.merchantOpen or not MerchantFrame then
		b:Hide()
		return
	end
	local n = self:CountInBags()
	if n <= 0 then
		b:Hide()
		return
	end
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", MerchantFrame, "BOTTOMLEFT", 0, -4)
	b:SetText(("%s (%d)"):format(L.BTN_SELL, n))
	b:Show()
end

-- Вызывается из OnClick. Пачки, где штук больше, чем мы купили, не трогаем: там есть вещи игрока.
function Seller:SellBatch()
	if not self.merchantOpen then
		return
	end
	local toSell = VF.db.stats.toSell
	local sold, income, mixed = 0, 0, false
	ForEachTracked(function(bag, slot, info)
		local left = toSell[info.itemID]
		local count = info.stackCount or 1
		if not left or info.isLocked then
			return
		end
		if count > left then
			mixed = true
			return
		end
		C_Container.UseContainerItem(bag, slot)
		left = left - count
		toSell[info.itemID] = left > 0 and left or nil
		sold = sold + 1
		income = income + (select(11, GetItemInfo(info.hyperlink or info.itemID)) or 0) * count
		if sold >= BATCH then
			return false
		end
	end)
	if sold > 0 then
		VF:Print(L.MSG_SOLD, sold, Money.Format(income))
	elseif not mixed then
		VF:Print(L.MSG_SELL_NOTHING)
	end
	if mixed then
		VF:Print(L.MSG_SELL_MIXED)
	end
	C_Timer.After(0.5, function()
		Seller:Update()
	end)
end

VF:On("MERCHANT_SHOW", function()
	Seller.merchantOpen = true
	Seller:Create()
	Seller:Update()
end)

VF:On("MERCHANT_CLOSED", function()
	Seller.merchantOpen = false
	Seller:Update()
end)

VF:On("BAG_UPDATE_DELAYED", function()
	if Seller.merchantOpen then
		Seller:Update()
	end
end)
