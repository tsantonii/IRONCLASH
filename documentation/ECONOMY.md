# Economy and progression

Owner: Person 4. Code: `src/ServerScriptService/Progression`. Every number lives in `src/ReplicatedStorage/Config`; `EconomyValidator` checks all of it at startup and in the tests.

**Status:** built and unit tested with combat, leaderboards and Roblox purchases faked. A first session was also played through in Studio. Not tested yet: tournaments with several real players, real DataStore leaderboards, and real purchases (passes and products exist since 2026-12-21; none bought yet). All prices are first guesses for playtesting.

## 1. The loop

Weld for Scrap → open machines → upgrade → build a robot → fight for Credits and Cores → unlock better machines → repeat. `Progression_GetOverview` always returns the next machine and the closest upgrade.

Measured in one scripted Studio session (an automated clicker, so treat it as a best case): first reward after 2 s, first machine and a complete robot at 15 s, first win at 35 s.

## 2. Currencies

| | Comes from | Goes to |
|---|---|---|
| **Scrap** | welding, Auto-Scavenger, PvE, salvage, season shop | Scrap Heap (250), Scrap upgrades, welding station levels, part repairs |
| **Credits** | PvE, PvP, tournaments, selling parts, first finds | Foundry (50), Credit upgrades, part upgrades, cup fees, parts shop |
| **Cores** | first boss clears, one per repeat boss win (up to 4 a day), cups, season shop, Robux packs | Core Vault (10), Collection Bonus |
| **Event Tokens** | fights in a season (6 per PvE win, 12 per PvP win, 300 a day), Season Cup | season shop, Season Forge |

Brakes on inflation: upgrade prices grow 12% to 150% per level and stop at a maximum; PvP pays at most 40 battles a day and 5 against one opponent; sponsored cup money is paid 12 times a day; 10% of cup fees leave the game. Every change is sent to Roblox's economy analytics (Creator Dashboard), summed per minute. Use that, not opinions, to tune.

## 3. Upgrade prices

Price of level *L* + 1 = floor(Base × Growth^L). Levels can't be skipped or forged: the server compares the level the player saw with the real one.

| Upgrade | Currency | Level 1 | Level 5 | Level 10 | Max level | At max | Needs |
|---|---|---|---|---|---|---|---|
| Click Power | Scrap | 40 | 62 | 110 | 100 | +100 per click | |
| Critical Click (chance) | Scrap | 300 | 1,326 | 8,500 | 20 | +20% | |
| Critical Click (power) | Credits | 15 | 42 | 159 | 20 | +200% | |
| Combo | Scrap | 400 | 2,621 | 27,487 | 10 | +20% Scrap in a combo of 10+ | |
| Overcharge | Credits | 40 | 202 | 1,537 | 10 | +50% Scrap while overcharged | |
| Click Multiplier | Credits | 20 | 32 | 60 | 50 | +250% | |
| Auto-Scavenger | Scrap | 100 | 207 | 515 | 50 | +50 per tick | |
| Luck | Credits | 40 | 107 | 368 | 25 | +1.0 | 5 machines |
| Machine Efficiency | Scrap | 600 | 1,992 | 8,936 | 20 | 8 s per open (from 20 s) | 5 machines |
| Credit Bonus | Credits | 60 | 199 | 893 | 20 | +20% battle Credits | 3 wins |
| Inventory Space | Scrap | 500 | 2,531 | 19,221 | 20 | +2,000 | |
| Loadout Slots | Credits | 100 | | | 4 | +4 | |
| Collection Bonus | Cores | 2 | 6 | 29 | 10 | +0.05% click Scrap per entry | 10 finds |

## 4. Machines and luck

| Machine | Design name | Cost | Opens after |
|---|---|---|---|
| Scrap Heap | Scrap Crate | 250 Scrap | always |
| Foundry | Industrial Press | 50 Credits | 5 machines opened |
| Core Vault | Quantum Extractor | 10 Cores | PvE level 10 |
| Event Crate | seasonal | 100 Tokens | only in a season, and still off in `LootPools` |

**This changes the live game:** the Foundry and Core Vault used to be open to everyone.

A new machine (Cyber Forge, Nuclear Reactor, Omega Machine) = an entry in `LootPools` and one in `MachineProgression`. Without the second it stays locked. The production line opens one chosen machine by itself at its normal price; it never uses a paid random machine.

Core rolls everything. Person 4 only adds luck through one modifier source: the 2x Luck pass. The upgrade, boosts, weather, events and collection luck are Core's. The overview shows each part. Core caps luck at 10. Luck for one machine only is now possible (contracts 15.5 and section 8): a boost or event modifier with a `Pool`, or a source that returns a bonus only for one pool. Nothing in the store uses it yet.

**Parts shop** (`Config.PartShop`): six parts for Credits, new ones every 5 minutes. About one restock in six has a Mythic or better, one in twenty a Divine or better, one in a hundred a Celestial or better. Base prices: Uncommon 100, Rare 190, Epic 500, Legendary 1,800, Exotic 4,500, Mythic 10,000, Divine 40,000, Celestial 130,000, Ascendant 350,000; condition, mutation, look and special parts change them. A test checks that no part sells for more than it costs, first-find reward included.

**Welding station** (`Config.Weld`): twelve levels, instant. A level multiplies the whole weld, on top of every other bonus: x1, 2, 4, 7, 12, 20, 35, 60, 100, 170, 280, 450. Prices from level 2: 300, 2K, 12K, 75K, 400K, 2M, 9M, 35M, 130M, 450M, 1.5B Scrap. Tests and `ConfigValidator` keep every level at least 1.5 times the one before.

**Scrap Heap parts can be salvaged, not sold** (`LootPools.ScrapHeap.SalvageOnly`). A good station makes Scrap without end, so selling those parts would pay hundreds of times what fights do. A trade or a sale on the market doesn't change it. Every machine paid with Scrap must have the rule (`ConfigValidator`). Credits spent on upgrading such a part still refund half.

## 5. Tournaments

Every server opens a registration at :00, :05, :10 and so on, for two minutes. 2 to 16 players, single elimination, fought by Person 2's combat with evened-out stats.

- Types: Standard and Featherweight (power 700 or less) are free; Heavyweight and Mutation cost 20 Credits, Rare Parts 40; Season Cup in a season; Special when started with `Economy.Tournaments:SetNextType("Special")`.
- Pool = 90% of fees + 15 Credits per entrant. 1st 60%, 2nd 25%, both semi-finalists 7.5%.
- Championships, Cores and weekly points need at least 4 entrants.
- The fee is taken at the draw, so a cancelled cup costs nothing. A server shutdown gives it back.
- Not ready within 60 s: you lose the match. Two draws are replayed, then a coin decides. Leaving forfeits, and the prize with it.
- Four friends could still farm small prizes together; the daily limit caps it at 12 sponsored prizes each.

## 6. Leaderboards

Weekly (resets Monday 00:00 UTC, prizes 15 minutes later or on the next visit), Season and five all-time boards: PvP wins, championships, collection, rarest finds, win streak. Scores come only from server code. The weekly reset never touches lifetime stats.

| Weekly rank | Prize |
|---|---|
| 1 | 25 Cores, 1,000 Credits, title and trophy |
| 2–3 | 15 Cores, 600 Credits, title |
| 4–10 | 8 Cores, 400 Credits, title |
| 11–50 | 3 Cores, 200 Credits |
| others with 30+ points | 75 Credits |

**Deleting a player's data** (right to erasure): besides Core's player data, remove the key `<UserId>` from the OrderedDataStores `Weekly_v1_<week>`, `Season_v1_<season key>`, `AllTimePvpWins_v1`, `AllTimeCups_v1`, `AllTimeFinds_v1`, `AllTimeRare_v1` , `AllTimeStreak_v1`, `AllTimeWorth_v1`, `AllTimePower_v1`, `AllTimeVictories_v1` and `AllTimeMinutes_v1`, and the key `<UserId>` from the DataStore `PublicStats_v1` (the public stats card). Trade history of other players also holds their UserId and name.

### Public stats and net worth

The Players screen shows anyone's card: fights, win rates, streaks, net worth, collection, robot and time played. Net worth is in Credits: money at the rates in `Config.PlayerStats`, parts at their sell value and controllers at half their price. Scrap doesn't count. It is only shown and ranked. Losses against challenges are counted from this update on, so older players' win rates start from what was already saved.

## 6b. Removed on 2026-12-31

The Achievement Book, the daily, weekly and monthly gifts, missions, milestones, season goals and the weekly leaderboard prizes are gone (the owner's call: a simpler game). Their income moved into fights: see `Config.BattleRewards`. Old save fields stay in the profile and are not read. $1 The tutorial fight pays `BattleRewards.Tutorial` (300 Scrap) once per player, enough for the first station upgrade; `Progression.FirstFight` remembers it.

## 6c. Controllers

`Config.Controllers`: eight, Common to the rarest, 15% to 25% on every fight stat but weight. Three are on sale at each five-minute restock, for Credits, and each can be bought once. One is equipped at a time.

## 7. Trading: switched on, live test still to do

`Config.Trading.Enabled = true` since 2026-12-21 (the user's call), with the trade screen (`UI/Screens/Trade`, from the Market's "Trade a player" tab). **Before the game is published with it on**, do the two-account test below on a published test place; if anything is off, set `Enabled = false` and publish.

- [x] Core has `PlayerDataService.SaveTogether` with its own crash tests (`PlayerDataJoint_Test`: server killed after the first write, before the commit and after it).
- [x] All `EconomyTrading` tests pass.
- [ ] Two accounts on a published test place: trade, cancel, leave during the countdown, full inventory, server shutdown during the countdown. Count every part before and after.
- [ ] Both accounts rejoin on another server and still have exactly the right parts.
- [x] Person 1 decided: a traded part adds no collection entry and pays no discovery Credits.
- [x] The trade screen shows the one-sided warning, the full part details and the countdown.

No price estimates are shown, because there is no real trade data to base them on.

## 7b. Player market: built, needs a live test

List a part for Cores; every server sees it; anyone buys it, even while the seller is offline. `Config.Market`, `MarketService`, screen `UI/Screens/Market` (HUD "Market", the hub's Trading Plaza).

- **Why Cores:** Roblox doesn't let one player pay another Robux. Cores are bought with Robux, so the market drives Robux sales. That makes it paid item trading: players whose region doesn't allow it (`IsPaidItemTradingAllowed`) don't get it.
- **Fee:** 10% of the price is removed from the game (a Cores sink, and less reason to sell parts for real money outside the game).
- **Gate:** same as trading (7-day-old account, 25 machines opened). Bought parts arrive as "Trade" parts: no collection entry, no discovery Credits, can't be listed again for a day.
- **Limits:** 10 listings per player, 3 days each (then the part goes back), 1 to 1,000,000 Cores.
- **What can be listed:** a part on a robot can be; listing takes it off every robot in the same change, after the player confirms. A part the player has locked never can (the server refuses it).
- **Finding things:** Browse, Sell and My listings share one filter column (search by name, ability or seller; sort; price, kind, rarity, look, level, condition). It works on the player's own device over what the server sent: the 200 cheapest listings.

How a part can't be copied or lost:

1. Listing takes the part out of the inventory and puts it in the seller's own data in one change, saves (`SaveNow`), and only then writes the shared record (DataStore `Market_v1`, one key per listing). The browse list is a MemoryStore sorted map (`MarketIndex_v1`, cheapest first); buying always checks the record, never the list.
2. Buying takes the Cores and records the purchase in the buyer's own data, saves, then claims the record (`UpdateAsync`, only while "Open"). Cancelling also changes the record only while "Open", so exactly one of buyer and seller wins.
3. Anything that stops halfway is finished by `Settle` (on join and every 30 seconds): the buyer gets the part if the record says Sold to them, otherwise the Cores back; the seller is paid once for a Sold record, or gets the part back for a Cancelled or expired one. A listing that never reached the store gets a "Cancelled" marker first, so a late write can't list it after the part came back.
4. Tested in `EconomyMarket_Test` with crashes at every step, lost answers, store outages, two buyers at once, and buy-versus-cancel.

Before players get it:

- [ ] Person 1 reviews `InventoryService.TakeOut` / `PutBack` (contracts 15.8).
- [ ] Two accounts on a published test place: list, buy from the other account on **another server**, cancel, let one expire (set `ListingSeconds` low for the test), seller offline during the sale. Count parts and Cores before and after.
- In Studio without published DataStores the market says "can't be reached" (expected).

## 8. Robux store: on sale

Created on the Creator Dashboard by KirkRevived on 2026-12-21. Prices are set there, not in code, with managed pricing off so Roblox doesn't change them.

| Item | Kind | Id | Robux |
|---|---|---|---|
| 2x Scrap | Pass | 2130312482 | 79 |
| VIP Workshop | Pass | 2128882509 | 99 |
| Auto-Scavenge+ | Pass | 2130420846 | 49 |
| Auto-Open | Pass | 2132166592 | 49 |
| Faster Production | Pass | 2129054477 | 79 |
| 2x Luck | Pass | 2129988556 | off sale, `Id = 0` in config |
| Pocket of Cores (20) | Product | 3749742194 | 25 |
| Crate of Cores (110) | Product | 3749742277 | 99 |
| Vault of Cores (600) | Product | 3749742418 | 449 |
| Luck Boost (30 min) | Product | 3749742557 | 19 |
| Scrap Boost (30 min) | Product | 3749742639 | 15 |
| +50 Inventory Space | Product | not created yet, `Id = 0` in config | 49 |

- **2x Luck stays off sale.** It changes random odds, and an on-sale pass is listed in the experience's public Store tab, where our regional check for paid random items can't run. Developer products aren't listed anywhere, so Luck Boost is fine: the server hides it in restricted regions.
- **Still to do:** buy each one with a test account on a live server. Check the benefit, rejoin, and check it wasn't paid twice. In Studio without API access `SaveNow` is always false, so test purchases there are never confirmed to Roblox.

Selling Cores makes the Core Vault a paid random item. Core already treats it as one and shows its exact odds.

Not built yet: Extra Loadouts and Premium Storage (Core's hooks now exist: `LoadoutService.SetBonusLoadouts` and `InventoryService.SetBonusCapacity`, contracts 15.5, so only the pass entries and StoreService wiring are left), and reroll or refinement tokens (still need Core). No pass raises robot stats.

## 8b. Cosmetics and titles

- **Cosmetics are only for show.** Emotes, KO finishers and victory cutscenes: `Config.Cosmetics`.
- **Crates** cost Credits: Dance 60, Knockout 90, Spotlight 120. One you already have pays 25, 40 or 50 back, and after three of those in a row the next is new for sure. Luck doesn't change them. Credits can't be bought with Robux, so they are not paid random items.
- **Robux packs**: Dance Floor, Finisher and Showstopper, three named exclusives each, never random. **To put them on sale** create the three passes on the Creator Dashboard and paste their ids into `Config.Store`; until then the store hides them.
- **Titles** (`Config.Titles`, `TitleService`) come from collecting, fights, cups and seasons. Titles of the old Achievement Book are retired: who has one keeps it. Players pick one on their own card in the Players screen.

## 9. Seasons

Dates, names and looks are Person 3's (`Config.World.Seasons`). `Config.SeasonalEconomy` holds what each season sells, found by the season's `ShopId`; no service mentions a season by name. Bought limits and the season board restart each run. Leftover tokens are kept.

New season: add it to Person 3's file, add its shop here, and optionally set a `TournamentId`.

## 10. For Person 3 (screens)

Use `Shared.ProgressionClient`; each call returns `{ ok, Value }` or `{ ok = false, err }`. Never calculate a price on the client.

| Screen | Call | `Value` |
|---|---|---|
| Home | `GetOverview()` | `Next = { Machine?, Upgrade? }`, `Machines`, `Production`, `Luck`, `Boosts`, `Week` |
| Upgrades | `GetUpgrades()`, `BuyUpgrade(id, level)` | list of `Id, DisplayName, Description, Unit, Level, MaxLevel, Value, NextValue?, Currency, Cost?, Unlocked, Requires, CanAfford` |
| Machines | `GetOverview().Machines`, `SetProduction(poolId?)` | `PoolId, Cost, Unlocked, Requires`; production `Unlocked, Seconds, PoolId, NextIn` |
| Titles | `GetTitles()`, `EquipTitle(id?)` | `Worn?, Titles = { { Id, DisplayName, Rarity? } }`, only what the player owns. Worn title: the player attribute `Title` |
| Cosmetics, emotes | `GetCosmetics()`, `EquipCosmetic(id)`, `SetEmoteSlot(slot, id?)`, `OpenCosmeticCrate(id)`, `Emote(id)`, `StopEmote()` | `Owned, Equipped, Wheel, Crates` |
| Season | `GetSeason()`, `BuySeasonItem(id)` | `Active, DisplayName, CurrencyName, EndsAt, Balance, Shop` |
| Leaderboards | `GetLeaderboard(id)` | `DisplayName, ValueName, Entries = { { Rank, UserId, Name, Value } }, EndsAt?` |
| Tournaments | `GetTournaments()`, `JoinTournament()`, `LeaveTournament()`, `OnTournament(fn)` | `View = { Registration?, NextOpensAt, Running, History }`, `Me`. Spectate with `CombatNet.Spectate(match.BattleId)` |
| Store | `GetStore()`, `BuyStoreItem(kind, key)`, `GetPrice(kind, id)` | `Passes`, `Products`. Show nothing when both are empty |
| Trade | `TradeInvite` … `TradeCancel`, `OnTrade(fn)` | `Mine, Theirs, MyConfirmed, TheirConfirmed, Revision, ReviewEndsAt?, OneSided` |
| Market | `MarketBrowse(rarity?, slot?)`, `MarketMine()`, `MarketList(uid, price)`, `MarketCancel(id)`, `MarketBuy(id, price)` | `Listings = { { Id, SellerName, Price, ExpiresAt, Part } }`, `Mine = { Listings, Pending, History, Max }`, `FeePercent` |

Person 4 built the Robux Store (`Screens/Store`; the parts shop is Person 3's `Screens/Shop`), Market and Trade screens and the shop pop-ups (`UI/Offers`) in this style; Person 3 is welcome to restyle them.

Show `OnNotice` as pop-ups (types are listed in `ProgressionClient`). "stale" means: reload the shop and let the player press again.

## 11. Data

In Core's `Progression` area: `DailyRewards`, `Milestones`, `Missions` (old, not read any more), `Mutations, Variants, Unlocks, Title, Counters, PvpDay, Weekly, Boards, Season, Trades, Market` (`Listings` = listed parts held for their seller, `Pending` = purchases being settled, `History`). In `Tournaments`: `Wins, Played, LastPaid, Day, Sponsored, History`. In `Entitlements`: `Receipts`. In `Upgrades`: five new ids. No schema change. Ids in configs are save data: never rename one.

## 12. Tests

`require(game.ServerStorage.UnitTest.RunUnitTest)("Economy", 15)` during Play. `tests/ProgressionTestKit.luau` builds the real wiring on an isolated Core.
