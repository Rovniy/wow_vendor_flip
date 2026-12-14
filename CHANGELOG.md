# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versioning: [SemVer](https://semver.org/).

## [1.4.0] - 2026-12-14

### Added

- An "XPLOIT / Vendor" button in the auction house title bar: shows and hides the addon panel if it was closed. The button is highlighted while the panel is open.

## [1.3.0] - 2026-12-14

### Added

- English UI. The language follows the game client: a Russian client gets everything in Russian, any other client gets English.
- Tests check that every translation has all the strings with the same placeholders as the English one, and that no Russian text is left anywhere on an English client.

### Changed

- The "nothing to sell" message mentions crafted items too.

## [1.2.0] - 2026-12-14

### Added

- Crafting for auction house sale: if a crafted item sells on the auction house for more than a vendor pays, revenue is counted at the lowest auction house price minus the 5% cut. The plan sells no more units on the auction house than are already listed there; the rest goes to a vendor.
- The recipe tooltip shows how many units to sell on the auction house and at what price, how many to a vendor, and how many of the item are listed right now.
- A "Sell crafted items" setting: "AH and vendor" or "vendor only".

### Changed

- The "Vendor" column on the "Crafting" tab is now called "Revenue". The session summary says "revenue" instead of "vendor".
- "Sell purchases" only sells crafted items that the plan sends to a vendor.

## [1.1.0] - 2026-12-14

### Added

- Crafting for vendor sale: a "Crafting" tab with profitable recipes, number of crafts, cost, vendor revenue and profit.
- Recipes are saved while a profession window is open, separately for each character. The `/vf craft` command shows what is known.
- Vendor prices of reagents are saved when you open a vendor.
- Reagents are bought with the buy button, one reagent per click. If the price went up, the purchase is cancelled and the reagent's prices are refreshed.
- The plan counts reagents in your bags and reagents that were bought but not yet collected from the mail.
- Items crafted from the plan are sold with "Sell purchases", but no more than planned.
- A "Max. crafts of one recipe" setting.

## [1.0.0] - 2026-12-14

First release.

### Added

- A scan of the whole auction house that finds lots priced below vendor price.
- A separate search for each item found: all its lots, profit thresholds, unit limit.
- A panel next to the auction house: deal list, session summary, buying with a button or a key, one purchase per click.
- Two-click commodity purchases, cancelled if the price went up.
- Settings: budget, reserve, minimum profit in money and as a percentage, unit limit, sorting, blacklist.
- A "Sell purchases" button at merchants.
- Commands `/vf`, `/vf scan`, `/vf stop`, `/vf config`, `/vf reset`.
