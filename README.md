# XPLOIT / Vendor

A World of Warcraft addon that finds auction house listings priced below what a vendor pays for them and helps you buy them within a budget. You then sell what you bought to any NPC vendor at a profit.

The second mode is crafting. The addon knows your professions' recipes and checks which of them can be made from auction house reagents for less than the result sells for, either to a vendor or on the auction house. It shows what to buy, how many times to craft, where to sell and how much you make.

The addon never buys anything on its own. Blizzard only allows auction house purchases from a mouse click or a key press, so every purchase is your click. The addon finds the deals, keeps track of the budget and puts the next lot on the buy button.

The UI is in English and Russian and follows the game client's language.

## Features

- A full auction house scan, then a separate search for each item it found.
- A deal list: cost, vendor price, profit. Sort by profit or by percentage.
- Buying with a button or a key. Commodities (cloth, herbs, ore and anything else sold without separate lots) take two clicks: the first requests a price, the second confirms it. If the price went up in between, the purchase is cancelled.
- Before buying a regular item, the addon rechecks the lot if its data is more than 30 seconds old.
- A session budget, a reserve the addon never spends, minimum profit in money and as a percentage, a limit on units of one item, a blacklist.
- No bids, buyouts only.
- Crafting for vendor and auction house sale: a "Crafting" tab with profitable recipes, how many times to craft each, what to buy on the auction house and from vendors, how much it costs and what profit to expect. Reagents are bought with the same button, one click per reagent.
- A "Sell purchases" button at merchants. It sells only what was bought through the addon and items crafted from the crafting plan.

## Compatibility

Built for WoW Forever: a retail client (Midnight), `## Interface: 16001`. It uses the retail auction house API, `C_AuctionHouse`.

Not tested on regular retail or Classic. If the game marks the addon as out of date, get the interface number with `/dump select(4, GetBuildInfo())` and update the `## Interface` line in `VendorFlip/VendorFlip.toc`.

## Installation

**From a release.** Download `VendorFlip-vX.Y.Z.zip` from [Releases](../../releases/latest) and extract it into the client's `Interface/AddOns` folder. You should end up with `Interface/AddOns/VendorFlip/VendorFlip.toc`.

**From source.** The addon itself is the `VendorFlip/` folder of the repository. Clone the repository anywhere and copy that folder into `Interface/AddOns`:

```bash
git clone https://github.com/Rovniy/wow_vendor_flip.git
```

If you work on the code, link the folder instead of copying it, so changes show up in game after `/reload`. On Windows (in cmd):

```bat
mklink /J "<game folder>\Interface\AddOns\VendorFlip" "<repository folder>\VendorFlip"
```

On macOS and Linux, `ln -s` does the same.

The folder in `AddOns` must have the same name as the `.toc` file, `VendorFlip`, or the game won't see the addon.

## Usage

1. Open the auction house. The addon panel appears to the right of its window. If you close the panel with its X, it won't come back by itself: bring it back with the "XPLOIT / Vendor" button in the auction house title bar, next to the close button, or with `/vf`.
2. Click "Scan". The addon first pages through the whole auction house, then checks each matching item. The server rate-limits searches, so on a large auction house the second part takes a few minutes. The status line shows the progress.
3. Click the buy button. It shows which lot it will buy, for how much and at what profit. One click, one purchase. When the budget runs out or no profitable lots are left, the button says so.
4. Purchases arrive by mail. Collect them, open any merchant and click "Sell purchases" below the merchant window. One click sells up to 10 stacks.

In the deal list:

| Click | Action |
|---|---|
| Left-click | buy this lot next |
| Right-click | skip the lot |
| Shift+Right-click | add the item to the blacklist |
| Shift+Left-click, Ctrl+Left-click | link to chat, dress up |

### Crafting

1. Open each of your profession windows once. The addon saves the learned recipes and prints `profession "…": recipes saved: N.` in chat. After learning a new recipe, open the profession again. Recipes are stored per character.
2. Reagents sold by vendors (thread, flux, vials) are picked up when you open such a vendor: their prices are saved automatically.
3. At the auction house, click "Scan". After the browse pass, the addon separately checks reagent prices for recipes that might pay off.
4. Open the "Crafting" tab. Each row shows the item, how many times it pays to craft it, the reagent cost, revenue and profit. The row tooltip breaks this down per reagent: how many to take from your bags, how many to buy on the auction house and how many from a vendor, and how many times you can craft the item right now from what you have. It also shows how many to sell on the auction house and at what price, and how many to a vendor.
5. The buy button on this tab buys reagents for the selected recipe or the most profitable one, one reagent per click. The scarcest reagent goes first.
6. Collect your mail, buy from a vendor what the auction house doesn't have, and craft the items. Post what sells better on the auction house yourself; sell the rest to a vendor with "Sell purchases".

How profit is calculated:

- Each additional craft has to pay for itself: reagents are taken from cheapest to most expensive, and the plan stops at the first craft that no longer meets the profit thresholds.
- Reagents already in your bags are used first, but they count at the auction house price: you could sell them instead, and the craft's profit has to cover that.
- An item's revenue is the larger of two: the vendor price, or the lowest auction house price for that item minus the 5% cut. The deposit isn't counted.
- The plan never expects to sell more units on the auction house than are already listed there, so it won't count on selling ten cloaks where people buy them one at a time. The rest goes to a vendor if that still pays. There's no guarantee that listed items sell, or sell at that price: a vendor always pays, the auction house doesn't.
- Only items that can be sold on the auction house go there: unbound, bind on equip and bind on use. You can turn off auction house sales in the settings.
- Items with a higher item level or quality can be worth more than the base item, so the actual profit can be higher.
- Only required reagents are counted. The addon doesn't buy reagents that the auction house sells as separate lots rather than as commodities: recipes that need them show up only if you have those reagents in your bags or a vendor sells them.

**Buy key.** Bind it in Key Bindings, "AddOns" section, "XPLOIT / Vendor: buy next". You can also make a `/click VendorFlipBuyButton` macro and put it on an action bar.

## Commands

| Command | Action |
|---|---|
| `/vf` | show or hide the panel |
| `/vf scan` | start a scan |
| `/vf stop` | stop the scan |
| `/vf config` | open the settings |
| `/vf craft` | which professions and how many recipes the addon knows |
| `/vf reset` | reset session stats, the list of purchases to sell and the panel position |
| `/vf reset all` | the same, plus default settings |
| `/vf help` | list the commands |

`/vendorflip` works in place of `/vf`.

## Settings

| Setting | Default | Meaning |
|---|---|---|
| Session budget | 100g | how much can be spent in one scan |
| Always keep | 10g | the addon never leaves the character with less money than this |
| Min. profit per lot | 10s | lots with less profit are hidden |
| Min. profit, % | 5 | profit as a percentage of the buyout price |
| Max. units of one item | 200 | how many units of one item to buy per session |
| Max. crafts of one recipe | 20 | how many times to craft one item per scan |
| Sell crafted items | AH and vendor | "vendor only" ignores auction house prices for crafted items |
| Sort | by profit | or by profit % |
| Skip items | empty | item IDs, comma-separated; you can paste item links |

A lot is listed only if it passes both profit thresholds, money and percentage. For crafting, the percentage applies to each craft and the money threshold to the whole recipe.

The budget and the reserve are shared by both tabs.

## How it works

1. **Browse.** An empty search query returns every item with its minimum price, page by page. The addon gets the vendor price from `C_Item.GetItemInfo` and keeps items whose minimum price is lower. Items that can't be sold to a vendor, as well as personal and quest items, are skipped.
2. **Refine.** A separate search for each candidate (no more than once every 0.7 s) returns all its lots. Deals are built from them, applying the profit thresholds and the per-item limit.
3. **Buy.** Items use `PlaceBid`. Commodities use `StartCommoditiesPurchase`, then the `COMMODITY_PRICE_UPDATED` event with the final price, and `ConfirmCommoditiesPurchase` on the second click. Protected functions are only called from a click or key press handler.
4. **Craft.** Recipes are read through `C_TradeSkillUI` (`GetAllRecipeIDs`, `GetRecipeInfo`, `GetRecipeSchematic`) while a profession window is open. Reagent prices come from the same browse pass and, for recipes that might pay off, from a separate search for each reagent.

Data is kept in SavedVariables. `VendorFlipDB` holds account-wide settings, last session stats, unsold purchases and vendor prices. `VendorFlipCharDB` holds each character's recipes and the reagents that were bought and are still in the mail.

## Development

Requires Node.js 20 or newer.

```bash
npm ci
npm test          # syntax, globals, translations and scenario tests
npm run package   # build dist/VendorFlip-vX.Y.Z.zip
```

| Path | Contents |
|---|---|
| `VendorFlip/` | the addon; this folder goes into `Interface/AddOns` |
| `tests/` | code checks and scenario tests |
| `scripts/` | release archive build |
| `.github/workflows/` | CI and releases |

`tests/lint.js` parses the files as Lua 5.1 (the WoW dialect), checks them against the list in `.toc` and fails on unknown globals. If you start using a new WoW API function, add its name to the list in that file.

`tests/scenarios.lua` runs the addon in Lua 5.4 through [wasmoon](https://github.com/ceifa/wasmoon) with a WoW API emulator (`tests/wow_mock.lua`). The emulator models an auction house with paged results, server delays, search rate limits and errors, and checks that protected functions are only called from a click. `node tests/run.js --verbose` prints every check and the addon's chat messages.

`tests/scenarios_en.lua` goes through the same screens on an English client and fails if a Cyrillic letter is left anywhere on screen, in a tooltip or in chat.

The emulator doesn't replace the game: test changes to searching and buying on a real auction house.

### Translations

English is the base language: all strings live in `VendorFlip/Locale_enUS.lua`, which loads first. Other languages override strings only when the game client runs in that language. A string with no translation shows in English.

To add a language, copy `Locale_ruRU.lua` to `Locale_xxXX.lua` using the code from `GetLocale()` (for example, `deDE`), change the locale check at the top of the file, translate the strings and add the file to `VendorFlip.toc` after `Locale_enUS.lua`. `npm test` checks that every string is translated and has the same placeholders (`%s`, `%d`) in the same order as the English one.

Addon files in `VendorFlip/`:

| File | Contents |
|---|---|
| `Core.lua` | shared state, events, slash commands, default settings |
| `Scanner.lua` | auction house browse |
| `Refiner.lua` | per-candidate search, request queue |
| `Craft.lua` | recipes, reagent prices, crafting plan |
| `Buyer.lua` | deal list, budget, buying |
| `UI.lua` | auction house panel |
| `Options.lua` | settings window |
| `Seller.lua` | selling at merchants |
| `Money.lua` | money formatting |
| `Locale_enUS.lua` | all UI strings in English |
| `Locale_ruRU.lua` | Russian translation |

### Releasing a version

1. Update `## Version` in `VendorFlip/VendorFlip.toc` and add a section for that version to `CHANGELOG.md`.
2. Create and push a tag: `git tag v1.1.0 && git push origin v1.1.0`.
3. GitHub Actions runs the tests, builds the archive and publishes a release with notes from `CHANGELOG.md`. If the tag doesn't match the version in `.toc`, the release fails.

## Reporting bugs

Open an issue with your client version (`/dump GetBuildInfo()`), the addon version, what you did and what happened. If there was a Lua error, include its text. To make the game show errors, run `/console scriptErrors 1`.

## License

[MIT](LICENSE).

World of Warcraft is a trademark of Blizzard Entertainment. This project is not affiliated with Blizzard.
