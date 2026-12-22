--!strict
--[[
	Config.MachineProgression
	Owner: Person 4 (Economy and Progression)

	When each machine (Config.LootPools id) unlocks, and the production line. Cost, odds, luck and pity
	stay in Config.LootPools; Core rolls and grants every part (MachineService).

	A pool that isn't listed here is LOCKED, so a new machine can't go live without a decision.
	  Order      position in the machine ladder (the next locked one is shown as a goal)
	  Requires   { { Metric, Count } } (metrics: Progression.Metrics); all must be reached
	  Season     true = only during a season (also needs LootPools Enabled = true)
]]

return {
	Machines = {
		ScrapHeap = { Order = 1, Requires = {} }, -- tier 1, "Scrap Crate" in the design
		Foundry = { Order = 2, Requires = { { Metric = "MachinesOpened", Count = 5 } } }, -- tier 2, "Industrial Press"
		CoreVault = { Order = 3, Requires = { { Metric = "PveCleared", Count = 10 } } }, -- tier 3, "Quantum Extractor"
		LimitedPress = { Order = 4, Requires = { { Metric = "PveCleared", Count = 5 } } },
		EventCrate = { Order = 5, Requires = {}, Season = true },
	} :: { [string]: any },

	-- The production line opens one chosen machine again and again, paying its normal price each time.
	-- Unlocked by Machine Efficiency level 1 or the Auto-Open pass. It stops when something goes wrong
	-- (not enough currency, full inventory...) and never runs machines marked PaidRandom.
	Production = {
		BaseSeconds = 20, -- per open, before Machine Efficiency (Config.Upgrades)
		MinSeconds = 3, -- never faster than this, whatever upgrades and passes say
	},
}
