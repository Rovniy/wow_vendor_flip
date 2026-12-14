-- Форматирование денег. Все суммы в меди.
local _, VF = ...

local Money = {}
VF.Money = Money

local floor = math.floor
local GOLD, SILVER = 10000, 100

local function Split(copper)
	return floor(copper / GOLD), floor(copper % GOLD / SILVER), copper % SILVER
end

-- Текст без иконок: «1з 20с 5м».
function Money.FormatText(copper)
	copper = floor(tonumber(copper) or 0)
	local sign = ""
	if copper < 0 then
		sign, copper = "-", -copper
	end
	local g, s, c = Split(copper)
	local parts = {}
	if g > 0 then parts[#parts + 1] = g .. "з" end
	if s > 0 then parts[#parts + 1] = s .. "с" end
	if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "м" end
	return sign .. table.concat(parts, " ")
end

local COLOR_G, COLOR_S, COLOR_C = "|cffffd100", "|cffd8d8d8", "|cffd0723a"

local function Thousands(n)
	if FormatLargeNumber then
		return FormatLargeNumber(n)
	end
	return tostring(n)
end

-- Короткая цветная запись для списка и кнопок: «12з 40с», «35с 10м», «7м».
function Money.FormatShort(copper)
	copper = floor(tonumber(copper) or 0)
	local sign = ""
	if copper < 0 then
		sign, copper = "-", -copper
	end
	local g, s, c = Split(copper)
	local out
	if g > 0 then
		out = Thousands(g) .. COLOR_G .. "з|r"
		if s > 0 then out = out .. " " .. s .. COLOR_S .. "с|r" end
	elseif s > 0 then
		out = s .. COLOR_S .. "с|r"
		if c > 0 then out = out .. " " .. c .. COLOR_C .. "м|r" end
	else
		out = c .. COLOR_C .. "м|r"
	end
	return sign .. out
end

-- Сумма с иконками монет (для чата и статуса).
function Money.Format(copper)
	copper = floor(tonumber(copper) or 0)
	if copper < 0 then
		return "-" .. Money.Format(-copper)
	end
	if copper == 0 then
		return Money.FormatShort(0)
	end
	if GetMoneyString then
		return GetMoneyString(copper, true)
	end
	if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
		return C_CurrencyInfo.GetCoinTextureString(copper)
	end
	return Money.FormatText(copper)
end
