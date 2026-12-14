-- VendorFlip: interface strings, English (default). Other languages override them in Locale_*.lua.
local _, VF = ...

-- Missing strings show their key, so a typo is visible instead of an error.
local L = setmetatable({}, { __index = function(_, key) return key end })
VF.L = L

-- Key Bindings menu, "AddOns" section.
BINDING_HEADER_VENDORFLIP = "XPLOIT / Vendor"
BINDING_NAME_VENDORFLIP_BUYNEXT = "XPLOIT / Vendor: buy next"

L.TITLE = "XPLOIT / Vendor"
L.LOADED = "loaded. /vf - panel, /vf scan - scan, /vf config - settings."
L.HELP = "commands: /vf - show or hide the panel, /vf scan - scan, /vf stop - stop, /vf config - settings, /vf craft - known recipes, /vf reset - reset stats and panel position (/vf reset all - settings too)."

-- Coins
L.COIN_GOLD = "g"
L.COIN_SILVER = "s"
L.COIN_COPPER = "c"

-- Buttons
L.BTN_SCAN = "Scan"
L.BTN_BUY = "Buy next"
L.BTN_SKIP = "Skip"
L.BTN_STOP = "Stop"
L.BTN_SETTINGS = "Settings"
L.BTN_SELL = "Sell purchases"

-- List columns
L.COL_ITEM = "Item"
L.COL_QTY = "Qty"
L.COL_COST = "Cost"
L.COL_VENDOR = "Vendor"
L.COL_PROFIT = "Profit"
L.LIST_EMPTY = "No deals"

-- Status line
L.STATUS_NEED_AH = "Open the auction house."
L.STATUS_IDLE = "Press \"Scan\"."
L.STATUS_SCANNING = "Scanning... items: %d, candidates: %d"
L.STATUS_LOADING = "Loading item data: %d left"
L.STATUS_REFINING = "Checking candidates: %d of %d, deals: %d"
L.STATUS_FOUND = "Deals found: %d, profit up to %s"
L.STATUS_NO_DEALS = "No profitable deals."
L.STATUS_BUDGET = "Budget left: %s"
L.STATUS_BUDGET_EMPTY = "Budget spent"
L.SUMMARY = "Lots bought: %d, spent %s, revenue %s, profit %s"

-- Buy button
L.BUY_DEAL = "Buy: %s x%d for %s (+%s)"
L.BUY_CONFIRM = "Confirm: %s x%d for %s (profit %s)"
L.BUY_VERIFYING = "Checking the lot..."
L.BUY_REFRESH = "Refresh lot: %s"
L.BUY_QUOTE = "Requesting price..."
L.BUY_WAIT = "Buying..."
L.BUY_NO_DEALS = "No deals"
L.BUY_BUDGET = "Budget spent"

-- Tooltips
L.TT_COST = "Cost"
L.TT_VENDOR = "Vendor price"
L.TT_PROFIT = "Profit"
L.TT_COMMODITY = "Commodity: the cheapest lots are bought in a row"
L.TT_ROW_HINT = "Left-click - buy next\nRight-click - skip\nShift+Right-click - blacklist"
L.TT_BUY_HINT = "One click, one purchase. You can bind a key in Key Bindings, \"AddOns\" section."
L.TT_AH_BUTTON = "Show or hide the XPLOIT / Vendor panel"
L.TT_AH_BUTTON_HINT = "The /vf command does the same."
L.TT_SELL_HINT = "Sells items bought or crafted with XPLOIT / Vendor, up to %d stacks per click. Stacks that also hold your older items are left alone."

-- Chat messages
L.MSG_NEED_AH = "Open the auction house first."
L.MSG_BUSY = "Wait for the current purchase to finish."
L.MSG_SCAN_START = "Scanning the auction house..."
L.MSG_SCAN_DONE = "Browse done, items: %d, candidates: %d. Checking lots..."
L.MSG_SCAN_RETRY = "The server did not answer the browse query, retrying..."
L.MSG_SCAN_FAILED = "Could not get the auction list. Going on with what was loaded."
L.MSG_ITEMS_NOT_LOADED = "Could not load data for %d item(s), skipped them."
L.MSG_REFINE_DONE = "Done. Deals found: %d."
L.MSG_STOPPED = "Stopped."
L.MSG_BOUGHT = "Bought: %s x%d for %s (profit %s)."
L.MSG_BUY_ERROR = "Could not buy %s: %s."
L.MSG_PRICE_CHANGED = "The price of %s changed: expected %s, the server asks %s. Purchase cancelled, recalculating."
L.MSG_PRICE_UNAVAILABLE = "No price for %s, the lots are already gone. Recalculating."
L.MSG_SELF_FOUND = "Some of the cheap lots of %s are yours and cannot be bought. Deal skipped."
L.MSG_COMMODITY_FAILED = "The purchase of %s failed. Recalculating."
L.MSG_QUOTE_EXPIRED = "Time to confirm the purchase of %s ran out, purchase cancelled."
L.MSG_TIMEOUT = "No answer from the server in %d s. The lot will be checked again."
L.MSG_VERIFY_FAILED = "Could not recheck %s, deal removed."
L.MSG_SKIPPED = "Skipped: %s."
L.MSG_BLACKLISTED = "%s added to the blacklist."
L.MSG_BUDGET_DONE = "Budget spent."
L.MSG_ALL_DONE = "No more deals."
L.MSG_NO_DEALS = "No profitable deals found."
L.MSG_SUMMARY = "Total: lots bought: %d, spent %s, expected revenue %s, profit %s."
L.MSG_MAIL_HINT = "Purchases arrive by mail: collect them before you visit a vendor."
L.MSG_BAGS_FULL = "Your bags are full: free some space to collect purchases from the mail."
L.MSG_RESET = "Session stats and panel position reset."
L.MSG_RESET_ALL = "Stats, panel position and settings reset."
L.MSG_SETTINGS_SAVED = "Settings saved."
L.MSG_SOLD = "Stacks sold: %d, for about %s."
L.MSG_SELL_NOTHING = "No items bought or crafted with XPLOIT / Vendor in your bags."
L.MSG_SELL_MIXED = "Some stacks are mixed with your older items, sell them by hand."

-- Auction house errors by name from Enum.AuctionHouseError
L.AH_ERRORS = {
	NotEnoughMoney = "not enough money",
	ItemNotFound = "the lot was already bought or cancelled",
	HigherBid = "there is a higher bid",
	BidOwn = "this is your own lot",
	IsBusy = "the auction house is busy, try again",
	Unavailable = "the auction house is unavailable",
	ItemHasQuote = "another purchase of this item is in progress",
	DatabaseError = "server error",
	NotEnoughItems = "not enough lots left",
	ItemNotAvailable = "the lot is unavailable",
}
L.AH_ERROR_UNKNOWN = "auction house error %s"

-- Settings
L.OPT_TITLE = "XPLOIT / Vendor: settings"
L.OPT_BUDGET = "Session budget"
L.OPT_RESERVE = "Always keep"
L.OPT_MIN_PROFIT = "Min. profit per lot"
L.OPT_MIN_PCT = "Min. profit, %"
L.OPT_MAX_PER_ITEM = "Max. units of one item"
L.OPT_SORT = "Sort"
L.OPT_SORT_PROFIT = "by profit"
L.OPT_SORT_PERCENT = "by profit %"
L.OPT_BLACKLIST = "Skip items (itemIDs, comma-separated)"
L.OPT_GOLD = "Gold"
L.OPT_SILVER = "Silver"
L.OPT_BLACKLIST_HINT = "Shift+Right-click on a deal row also adds the item to the blacklist."
L.OPT_SAVE = "Save"
L.OPT_DEFAULTS = "Defaults"
L.OPT_CLOSE = "Close"
L.OPT_INVALID = "Invalid value: %s"

-- Crafting
L.TAB_VENDOR = "Resale"
L.TAB_CRAFT = "Crafting"
L.TAB_COUNT = "%s (%d)"
L.COL_CRAFTS = "Crafts"
L.COL_CRAFT_COST = "Cost"
L.CRAFT_NO_RECIPES = "No recipes known yet.\nOpen each of your profession windows\nand the addon will remember the recipes."
L.CRAFT_NOT_SCANNED = "Press \"Scan\": the addon will check\nreagent prices on the auction house."
L.CRAFT_EMPTY = "No profitable crafts found."
L.STATUS_CRAFT_FOUND = "Profitable recipes: %d, profit up to %s"
L.STATUS_NO_CRAFT = "No profitable crafts."
L.BUY_REAGENT = "Buy: %s x%d for %s (to craft \"%s\")"
L.BUY_CRAFT_DONE = "Reagents bought: craft the items"
L.BUY_NO_CRAFT = "No profitable crafts"
L.BUY_REFRESHING = "Refreshing prices..."
L.MSG_RECIPES_SAVED = "profession \"%s\": recipes saved: %d."
L.MSG_CRAFT_CHECK = "Crafting: checking reagent prices (%d)."
L.MSG_CRAFT_FOUND = "Crafting: profitable recipes: %d, profit up to %s. See the \"Crafting\" tab."
L.MSG_CRAFT_NO_RECIPES = "Crafting: no recipes known. Open your profession windows and the addon will remember them."
L.MSG_CRAFT_ALL_BOUGHT = "Crafting: everything needed from the auction house is bought. Collect your mail, buy from a vendor what the auction house does not have, and craft the items. Post what sells better on the auction house yourself, sell the rest with \"Sell purchases\"."
L.MSG_BOUGHT_REAGENT = "Bought to craft \"%s\": %s x%d for %s."
L.MSG_CRAFT_SKIPPED = "Recipe skipped until the next scan: %s."
L.MSG_CRAFT_LIST = "%s: recipes: %d."
L.MSG_CRAFT_LIST_EMPTY = "No recipes known. Open your profession windows."
L.TT_RECIPE = "Recipe: %s (%s)"
L.TT_CRAFTS = "Crafts: %d, items: %d"
L.TT_SRC_BAGS = "have %d"
L.TT_SRC_AH = "AH %d for %s"
L.TT_SRC_VENDOR = "vendor %d for %s"
L.TT_SPEND_AH = "Buy on the auction house"
L.TT_SPEND_VENDOR = "Buy from a vendor"
L.TT_CRAFT_COST = "Reagent cost"
L.TT_CRAFT_COST_HINT = "Reagents already in your bags are counted at the auction price: you could sell them instead."
L.TT_CRAFTABLE_NOW = "Can be crafted right now: %d"
L.TT_CRAFT_HINT = "Left-click - buy for this recipe\nRight-click - skip\nShift+Right-click - never suggest this item"
L.OPT_MAX_CRAFTS = "Max. crafts of one recipe"
L.OPT_CRAFT_SELL = "Sell crafted items"
L.OPT_CRAFT_SELL_AH = "AH and vendor"
L.OPT_CRAFT_SELL_VENDOR = "vendor only"
L.COL_REVENUE = "Revenue"
L.TT_REVENUE = "Revenue"
L.TT_SELL_AH = "To the AH: %d at %s each, after the 5%% cut: %s"
L.TT_SELL_VENDOR = "To a vendor: %d for %s"
L.TT_AH_SUPPLY = "On the auction house now: %d, the cheapest at %s. The plan sells no more than is already listed: it may not all sell at this price."
