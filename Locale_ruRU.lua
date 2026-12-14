-- VendorFlip: все строки интерфейса (ruRU).
local _, VF = ...

local L = setmetatable({}, { __index = function(_, key) return key end })
VF.L = L

-- Меню «Назначение клавиш» → «Модификации».
BINDING_HEADER_VENDORFLIP = "XPLOIT / Vendor"
BINDING_NAME_VENDORFLIP_BUYNEXT = "XPLOIT / Vendor: купить следующий"

-- Только обычные символы: многоточия, «x», «·» и стрелок может не быть в кириллическом шрифте игры.
L.TITLE = "XPLOIT / Vendor"
L.LOADED = "загружен. /vf — панель, /vf scan — скан, /vf config — настройки."
L.HELP = "команды: /vf — показать или скрыть панель, /vf scan — сканировать, /vf stop — остановить, /vf config — настройки, /vf reset — сбросить статистику и позицию панели (/vf reset all — ещё и настройки)."

-- Кнопки
L.BTN_SCAN = "Сканировать"
L.BTN_BUY = "Купить следующий"
L.BTN_SKIP = "Пропустить"
L.BTN_STOP = "Стоп"
L.BTN_SETTINGS = "Настройки"
L.BTN_SELL = "Продать купленное"

-- Колонки списка
L.COL_ITEM = "Предмет"
L.COL_QTY = "Кол-во"
L.COL_COST = "Выкуп"
L.COL_VENDOR = "Торговцу"
L.COL_PROFIT = "Прибыль"
L.LIST_EMPTY = "Список сделок пуст"

-- Строка статуса
L.STATUS_NEED_AH = "Откройте аукцион."
L.STATUS_IDLE = "Нажмите «Сканировать»."
L.STATUS_SCANNING = "Сканирование... %d предметов, кандидатов: %d"
L.STATUS_LOADING = "Загрузка данных о предметах: осталось %d"
L.STATUS_REFINING = "Проверка кандидатов: %d из %d, сделок: %d"
L.STATUS_FOUND = "Найдено сделок: %d, прибыль до %s"
L.STATUS_NO_DEALS = "Выгодных сделок нет."
L.STATUS_BUDGET = "Бюджет: осталось %s"
L.STATUS_BUDGET_EMPTY = "Бюджет исчерпан"
L.SUMMARY = "Куплено лотов: %d, потрачено %s, у торговца %s, прибыль %s"

-- Кнопка покупки
L.BUY_DEAL = "Купить: %s x%d за %s (+%s)"
L.BUY_CONFIRM = "Подтвердить: %s x%d за %s (прибыль %s)"
L.BUY_VERIFYING = "Проверка лота..."
L.BUY_REFRESH = "Обновить лот: %s"
L.BUY_QUOTE = "Запрос цены..."
L.BUY_WAIT = "Покупка..."
L.BUY_NO_DEALS = "Нет сделок"
L.BUY_BUDGET = "Бюджет исчерпан"

-- Подсказки
L.TT_COST = "Выкуп"
L.TT_VENDOR = "Цена торговцу"
L.TT_PROFIT = "Прибыль"
L.TT_COMMODITY = "Товар: покупаются самые дешёвые лоты подряд"
L.TT_ROW_HINT = "ЛКМ — купить следующим\nПКМ — пропустить\nShift+ПКМ — в чёрный список"
L.TT_BUY_HINT = "Один клик — одна покупка. Клавишу можно назначить в меню «Назначение клавиш», раздел «Модификации»."
L.TT_SELL_HINT = "Продаёт предметы, купленные через XPLOIT / Vendor, до %d пачек за клик. Пачки, в которых есть и ваши старые предметы, не трогает."

-- Сообщения в чат
L.MSG_NEED_AH = "Сначала откройте аукцион."
L.MSG_BUSY = "Дождитесь завершения текущей покупки."
L.MSG_SCAN_START = "Сканирую аукцион..."
L.MSG_SCAN_DONE = "Обзор завершён: %d предметов, кандидатов: %d. Проверяю лоты..."
L.MSG_SCAN_RETRY = "Сервер не ответил на запрос обзора, повторяю..."
L.MSG_SCAN_FAILED = "Не удалось получить список аукциона. Продолжаю с тем, что успел загрузить."
L.MSG_ITEMS_NOT_LOADED = "Не удалось загрузить данные о %d предметах, они пропущены."
L.MSG_REFINE_DONE = "Готово. Найдено сделок: %d."
L.MSG_STOPPED = "Остановлено."
L.MSG_BOUGHT = "Куплено: %s x%d за %s (прибыль %s)."
L.MSG_BUY_ERROR = "Не удалось купить %s: %s."
L.MSG_PRICE_CHANGED = "Цена на %s изменилась: ожидали %s, сервер просит %s. Покупка отменена, пересчитываю."
L.MSG_PRICE_UNAVAILABLE = "Цена на %s недоступна, лоты уже купили. Пересчитываю."
L.MSG_SELF_FOUND = "Среди дешёвых лотов %s есть ваши, купить их нельзя. Сделка пропущена."
L.MSG_COMMODITY_FAILED = "Покупка %s не прошла. Пересчитываю."
L.MSG_QUOTE_EXPIRED = "Время на подтверждение покупки %s вышло, покупка отменена."
L.MSG_TIMEOUT = "Сервер не ответил за %d с. Лот будет перепроверен."
L.MSG_VERIFY_FAILED = "Не удалось перепроверить %s, сделка убрана."
L.MSG_SKIPPED = "Пропущено: %s."
L.MSG_BLACKLISTED = "%s добавлен в чёрный список."
L.MSG_BUDGET_DONE = "Бюджет исчерпан."
L.MSG_ALL_DONE = "Сделок больше нет."
L.MSG_NO_DEALS = "Выгодных сделок не найдено."
L.MSG_SUMMARY = "Итог: куплено лотов %d, потрачено %s, ожидаемая выручка у торговца %s, прибыль %s."
L.MSG_MAIL_HINT = "Купленное приходит на почту: заберите его перед походом к торговцу."
L.MSG_BAGS_FULL = "В сумках нет свободного места: освободите его, чтобы забрать покупки с почты."
L.MSG_RESET = "Статистика сессии и позиция панели сброшены."
L.MSG_RESET_ALL = "Статистика, позиция панели и настройки сброшены."
L.MSG_SETTINGS_SAVED = "Настройки сохранены."
L.MSG_SOLD = "Продано пачек: %d, выручка около %s."
L.MSG_SELL_NOTHING = "В сумках нет предметов, купленных через XPLOIT / Vendor."
L.MSG_SELL_MIXED = "Некоторые пачки смешаны с вашими старыми предметами, их нужно продать вручную."

-- Ошибки аукциона по имени из Enum.AuctionHouseError
L.AH_ERRORS = {
	NotEnoughMoney = "не хватает денег",
	ItemNotFound = "лот уже купили или сняли с торгов",
	HigherBid = "есть более высокая ставка",
	BidOwn = "это ваш лот",
	IsBusy = "аукцион занят, попробуйте ещё раз",
	Unavailable = "аукцион недоступен",
	ItemHasQuote = "по предмету уже идёт другая покупка",
	DatabaseError = "ошибка сервера",
	NotEnoughItems = "лотов уже не хватает",
	ItemNotAvailable = "лот недоступен",
}
L.AH_ERROR_UNKNOWN = "ошибка аукциона %s"

-- Настройки
L.OPT_TITLE = "XPLOIT / Vendor: настройки"
L.OPT_BUDGET = "Бюджет на сессию"
L.OPT_RESERVE = "Неприкосновенный запас"
L.OPT_MIN_PROFIT = "Мин. прибыль за лот"
L.OPT_MIN_PCT = "Мин. прибыль, %"
L.OPT_MAX_PER_ITEM = "Макс. штук одного предмета"
L.OPT_SORT = "Сортировка"
L.OPT_SORT_PROFIT = "по прибыли"
L.OPT_SORT_PERCENT = "по % прибыли"
L.OPT_BLACKLIST = "Пропускать предметы (itemID через запятую)"
L.OPT_GOLD = "Золото"
L.OPT_SILVER = "Серебро"
L.OPT_BLACKLIST_HINT = "Shift+ПКМ по строке в списке сделок тоже добавляет предмет в чёрный список."
L.OPT_SAVE = "Сохранить"
L.OPT_DEFAULTS = "По умолчанию"
L.OPT_CLOSE = "Закрыть"
L.OPT_INVALID = "Неверное значение: %s"
