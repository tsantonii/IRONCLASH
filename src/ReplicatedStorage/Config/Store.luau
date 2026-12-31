--!strict
--[[
	Config.Store
	Owner: Person 4 (Economy and Progression)

	Game passes and developer products. Robux prices are set on the Creator Dashboard, not here; the client
	shows the live price from MarketplaceService.

	An item with Id 0 doesn't exist on Roblox yet: it is hidden and can't be bought. Create the pass or product,
	then paste its id here. Keys ("DoubleLuck") are saved with receipts: never rename one.

	What players are told must be what they get. Keep Description in step with Modifiers and Rewards.

	Passes: every benefit is applied live while Roblox says the player has the pass, and nothing is saved, so a
	free trial or refund ends cleanly.
	  Modifiers     Core modifier kinds (Config.Inventory.ModifierKinds), Mode "Add" | "Multiply"
	  CreditBonus   extra share of battle Credits (0.1 = +10%)
	  Production    speed of the production line (2 = twice as fast)
	  UnlocksProduction  the production line works without Machine Efficiency
	  Cosmetics     Config.Cosmetics ids with Source = "Pass" and this pass: only for show, never random
	Products: Rewards use the same kinds as Progression.Rewards, but only "Currency", "Boost" and "InventorySpace"
	  (room for Amount more parts, saved and kept forever, up to Config.Inventory.MaxBonus.Capacity in all).
	  PlannedPrice  what the Robots screen shows until Roblox gives the live price; keep it equal to the dashboard's

	Anything that raises Luck or MutationChance changes random odds, so Roblox treats it as a paid random item:
	StoreService works this out from the entry and never offers it to players whose region restricts those.
	Such items must also stay UNLISTED on the dashboard, because Roblox can't apply our check in its own shop.

	Nothing here may raise robot stats: free players must stay competitive in PvP.
]]

return {
	Passes = {
		-- Pass 2129988556 exists but stays OFF SALE: an on-sale pass is listed in the experience's public Store tab,
		-- which can't apply the paid-random check above. Leave Id = 0 until the team decides how to sell it.
		DoubleLuck = {
			Order = 1, Id = 0, DisplayName = "2x Luck", Description = "Doubles your luck in every machine that uses luck, up to the x10 limit.",
			Modifiers = { { Kind = "Luck", Mode = "Multiply", Value = 2 } },
		},
		DoubleScrap = {
			Order = 2, Id = 2130312482, DisplayName = "2x Scrap", Description = "Doubles Scrap from welding.",
			Modifiers = { { Kind = "ClickScrap", Mode = "Multiply", Value = 2 } },
		},
		VipWorkshop = {
			Order = 3, Id = 2128882509, DisplayName = "VIP Workshop", Description = "+25% Scrap from welding, +10% battle Credits and the VIP title.",
			Modifiers = { { Kind = "ClickScrap", Mode = "Add", Value = 0.25 } }, CreditBonus = 0.1,
		},
		AutoScavenge = {
			Order = 4, Id = 2130420846, DisplayName = "Auto-Scavenge+", Description = "Your Auto-Scavenger collects twice as much while you play. Needs at least level 1.",
			Modifiers = { { Kind = "AutoScavenge", Mode = "Multiply", Value = 2 } },
		},
		AutoOpen = {
			Order = 5, Id = 2132166592, DisplayName = "Auto-Open", Description = "Use the production line right away, without Machine Efficiency.",
			Modifiers = {}, UnlocksProduction = true,
		},
		FasterProduction = {
			Order = 6, Id = 2129054477, DisplayName = "Faster Production", Description = "Your production line runs twice as fast, down to 3 seconds per part.",
			Modifiers = {}, Production = 2,
		},
		-- Show-only packs. Create each pass on the Creator Dashboard, then paste its id here to put it on sale.
		DanceFloorPack = {
			Order = 7, Id = 0, DisplayName = "Dance Floor Pack", Description = "3 exclusive emotes: Backflip, The Worm and Windmill. Only for show.",
			Modifiers = {}, Cosmetics = { "Emote_Backflip", "Emote_Worm", "Emote_Breakdance" },
		},
		FinisherPack = {
			Order = 8, Id = 0, DisplayName = "Finisher Pack", Description = "3 exclusive KO finishers: Black Hole, Meteor Strike and Gold Rush. Only for show.",
			Modifiers = {}, Cosmetics = { "KO_BlackHole", "KO_Meteor", "KO_GoldRush" },
		},
		ShowstopperPack = {
			Order = 9, Id = 0, DisplayName = "Showstopper Pack", Description = "3 exclusive cutscenes: Rocket Exit, Golden Throne and Inferno. Only for show.",
			Modifiers = {}, Cosmetics = { "Win_Rocket", "Win_Throne", "Win_Inferno" },
		},
	} :: { [string]: any },

	Products = {
		CoresSmall = { Order = 1, Id = 3749742194, DisplayName = "Pocket of Cores", Description = "20 Cores.", Rewards = { { Kind = "Currency", Currency = "Cores", Amount = 20 } } },
		CoresMedium = { Order = 2, Id = 3749742277, DisplayName = "Crate of Cores", Description = "110 Cores.", Rewards = { { Kind = "Currency", Currency = "Cores", Amount = 110 } } },
		CoresLarge = { Order = 3, Id = 3749742418, DisplayName = "Vault of Cores", Description = "600 Cores.", Rewards = { { Kind = "Currency", Currency = "Cores", Amount = 600 } } },
		LuckBoost = { Order = 4, Id = 3749742557, DisplayName = "Luck Boost", Description = "+1 luck for 30 minutes.", Rewards = { { Kind = "Boost", Id = "ShopLuck", Modifier = "Luck", Value = 1, Seconds = 1800 } } },
		ScrapBoost = { Order = 5, Id = 3749742639, DisplayName = "Scrap Boost", Description = "+100% Scrap from welding for 30 minutes.", Rewards = { { Kind = "Boost", Id = "ShopScrap", Modifier = "ClickScrap", Value = 1, Seconds = 1800 } } },
		-- Sold from the "+" beside the part count (Robots screen). Create the product at 49 Robux, then paste its id.
		InventorySpace = { Order = 6, Id = 0, PlannedPrice = 49, DisplayName = "+50 Inventory Space", Description = "Room for 50 more parts, forever.", Rewards = { { Kind = "InventorySpace", Amount = 50 } } },
	} :: { [string]: any },

	PassRefreshSeconds = 60, -- how often ownership is checked again (free trials end without an event)
	MaxReceipts = 200, -- handled receipts remembered per player
}
