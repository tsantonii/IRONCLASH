--!strict
--[[
	Config.DailyRewards
	Owner: Person 4 (Economy and Progression). First version written by Person 1 for Person 4 to tune.

	The daily reward a player collects at the giant tree (Person 3 builds the tree and its prompt).

	  * One claim per UTC day. The day changes at 00:00 UTC for everyone.
	  * Claiming on the next day continues the streak; missing a day starts it again at day 1.
	  * The streak walks through the active set's Days and then loops back to day 1.
	  * The set comes from the active season's LoginRewardsId (Config.World.Seasons), e.g.
	    "WinterAdvent" during the Winter season. No season, or an id not listed here: Default.

	Reward kinds:
	  { Kind = "Currency", Currency = <Config.Currencies id>, Amount = <whole number> }
	  { Kind = "Part", Choices = { <Config.Components definition id>, ... }, Rarity = <rarity> }
	      one of Choices at random; the rarity must be within each choice's MinRarity..MaxRarity.
	      Use rarities that aren't serialized (Divine and below), so claiming never waits on a DataStore.

	DailyRewardService checks this file when the server starts and refuses to run with a bad entry.
]]

local MK1_PARTS = { "Skeleton_Mk1", "Systems_Mk1", "Neuroptics_Mk1", "Wiring_Mk1", "Shell_Mk1" }

return {
	Default = {
		DisplayName = "Daily Supply Drop",
		Days = {
			{ Kind = "Currency", Currency = "Scrap", Amount = 300 },
			{ Kind = "Currency", Currency = "Scrap", Amount = 600 },
			{ Kind = "Currency", Currency = "Credits", Amount = 40 },
			{ Kind = "Currency", Currency = "Scrap", Amount = 1200 },
			{ Kind = "Currency", Currency = "Credits", Amount = 80 },
			{ Kind = "Currency", Currency = "Scrap", Amount = 2000 },
			{ Kind = "Part", Choices = MK1_PARTS, Rarity = "Rare" },
		},
	},

	Sets = {
		-- Winter season (Config.World.Seasons, LoginRewardsId = "WinterAdvent"): the Christmas tree.
		-- EventTokens open the Event Crate (100 each).
		WinterAdvent = {
			DisplayName = "Gifts Under the Tree",
			Days = {
				{ Kind = "Currency", Currency = "EventTokens", Amount = 50 },
				{ Kind = "Currency", Currency = "Scrap", Amount = 800 },
				{ Kind = "Currency", Currency = "EventTokens", Amount = 100 },
				{ Kind = "Currency", Currency = "Credits", Amount = 100 },
				{ Kind = "Currency", Currency = "EventTokens", Amount = 150 },
				{ Kind = "Currency", Currency = "Scrap", Amount = 2500 },
				{ Kind = "Part", Choices = MK1_PARTS, Rarity = "Epic" },
			},
		},
	},
}
