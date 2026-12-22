--!strict
--[[
	Progression remote definitions
	Owner: Person 4 (Economy and Progression). Merged into Remotes.Definitions (Person 1's file), the single
	list Core creates remotes from. Same format and rules as Definitions (SHARED_CONTRACTS section 4).
	Handlers: ServerScriptService.Progression.ProgressionBootstrap, bound through Core's RemoteGuard.
	Clients call these through Shared.ProgressionClient and Shared.DailyRewardsClient.

	Every function replies { ok = true, Value } or { ok = false, err }. No remote takes a price, an amount or a result.
]]

local ID = { Type = "string", MaxLength = 40 }

local function get(args: { any }?)
	return { Kind = "Function", From = "Client", Args = args or {}, Rate = { Capacity = 5, PerSecond = 1 } }
end

-- Something that changes data. Exclusive: a second request while one is running is dropped.
local function act(args: { any }?, perSecond: number?)
	return { Kind = "Function", From = "Client", Args = args or {}, Rate = { Capacity = 6, PerSecond = perSecond or 2 }, Exclusive = true }
end

return {
	-- () -> DailyRewardService State
	Progression_GetDailyReward = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 5, PerSecond = 1 } },
	-- () -> ClaimResult   err = "not_loaded" | "already_claimed" | "full" | "failed"
	Progression_ClaimDailyReward = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 0.5 }, Exclusive = true },

	-- (goal: 1..#State.Month.Goals) -> { Goal, Reward, Granted, State }   err also "not_reached"
	Progression_ClaimMonthReward = { Kind = "Function", From = "Client", Args = { { Type = "integer", Min = 1, Max = 31 } }, Rate = { Capacity = 3, PerSecond = 1 }, Exclusive = true },

	-- () -> goals, milestones, machines, production line and active bonuses (ProgressionRoot:GetOverview)
	Progression_GetOverview = get(),
	-- (titleId?) -> true   nil takes the title off
	Progression_EquipTitle = act({ { Type = "string", MaxLength = 40, Optional = true } }),

	-- () -> the upgrade shop (UpgradeService:GetShop)
	Progression_GetUpgrades = get(),
	-- (upgradeId, the level the player is looking at) -> { Id, Level }
	Progression_BuyUpgrade = act({ ID, { Type = "integer", Min = 0, Max = 1000 } }, 5),
	-- (poolId?) -> Production   nil stops the production line
	Progression_SetProduction = act({ { Type = "string", MaxLength = 40, Optional = true } }),

	-- () -> the running season's shop, quests and balance (SeasonService:GetState)
	Progression_GetSeason = get(),
	-- (itemId) -> { Id, Bought, Granted }
	Progression_BuySeasonItem = act({ ID }),

	-- () -> daily, weekly and event missions with progress (MissionService:GetState)
	Progression_GetMissions = get(),
	-- (groupId, missionId) -> { Group, Id, Granted }
	Progression_ClaimMission = act({ { Type = "enum", Values = { "Daily", "Weekly", "Event" } }, ID }),

	-- () -> the Achievement Book (AchievementService:GetState)
	Progression_GetAchievements = get(),
	-- (achievementId) -> { Id, Granted }
	Progression_ClaimAchievement = act({ ID }, 3),

	-- () -> emotes, KO finishers and victory cutscenes: owned, equipped, crates (CosmeticService:GetState)
	Progression_GetCosmetics = get(),
	-- (cosmeticId) -> State   a KO finisher or a victory cutscene
	Progression_EquipCosmetic = act({ ID }, 3),
	-- (slot, emoteId?) -> State   nil empties the slot
	Progression_SetEmoteSlot = act({ { Type = "integer", Min = 1, Max = 8 }, { Type = "string", MaxLength = 40, Optional = true } }, 3),
	-- (crateId) -> { Id, New, Refund, State }
	Progression_OpenCosmeticCrate = act({ ID }, 1),
	-- (emoteId) -> true   dance in the hub; everybody sees the player attribute "Emote"
	Progression_Emote = act({ ID }, 1),
	-- () -> true   stop dancing
	Progression_StopEmote = act({}, 2),

	-- (boardId: a Config.Leaderboards board or "Global") -> entries
	Progression_GetLeaderboard = get({ ID }),

	-- (userId) -> the player's public stats card (PlayerStatsService), wherever they are
	Progression_GetPlayerStats = { Kind = "Function", From = "Client", Args = { { Type = "integer", Min = -(2 ^ 53), Max = 2 ^ 53 } }, Rate = { Capacity = 6, PerSecond = 1 } },
	-- (username) -> the same card   err = "no_player" | "no_stats" | "bad_name" | "unavailable"
	Progression_FindPlayer = { Kind = "Function", From = "Client", Args = { { Type = "string", MaxLength = 40 } }, Rate = { Capacity = 4, PerSecond = 0.5 }, Exclusive = true },

	-- () -> { View, Me } (TournamentService:GetView, :GetPlayer)
	Progression_GetTournaments = get(),
	Progression_JoinTournament = act(),
	Progression_LeaveTournament = act(),

	-- () -> { Passes, Products } that may be offered to this player
	Progression_GetStore = get(),
	-- (kind, key) -> true   opens Roblox's own purchase window
	Progression_BuyStoreItem = act({ { Type = "enum", Values = { "Pass", "Product" } }, ID }, 0.5),

	-- Trading (TradeService; closed until Config.Trading says otherwise)
	Progression_TradeInvite = act({ { Type = "integer", Min = -(2 ^ 53), Max = 2 ^ 53 } }, 0.5), -- (userId); negative = Studio test players
	Progression_TradeRespond = act({ { Type = "integer", Min = -(2 ^ 53), Max = 2 ^ 53 }, { Type = "boolean" } }, 1), -- (fromUserId, accept)
	Progression_TradeSetItem = act({ { Type = "string", MaxLength = 64 }, { Type = "boolean" } }, 5), -- (uid, offered)
	Progression_TradeConfirm = act({ { Type = "integer", Min = 1, Max = 2 ^ 31 } }), -- (the revision the player is looking at)
	Progression_TradeCancel = act(),

	-- Player market across servers (MarketService). Prices come from the server's own records.
	-- (rarity?, slot?) -> { Listings, Mine, FeePercent, Currency }   filters; nil = everything
	Progression_MarketBrowse = {
		Kind = "Function", From = "Client", Rate = { Capacity = 4, PerSecond = 0.5 },
		Args = { { Type = "string", MaxLength = 20, Optional = true }, { Type = "string", MaxLength = 20, Optional = true } },
	},
	-- () -> Mine: your own listings, purchases waiting and history (no shared read)
	Progression_MarketMine = get(),
	-- (uid, price) -> { Id, Price, ExpiresAt, Payout }
	Progression_MarketList = act({ { Type = "string", MaxLength = 64 }, { Type = "integer", Min = 1, Max = 1000000 } }, 0.5),
	-- (listingId) -> true   the part comes back
	Progression_MarketCancel = act({ { Type = "string", MaxLength = 64 } }, 0.5),
	-- (listingId, the price the player saw) -> the part
	Progression_MarketBuy = act({ { Type = "string", MaxLength = 64 }, { Type = "integer", Min = 1, Max = 1000000 } }, 0.5),

	-- Server -> client
	-- ({ Type, ... }): something good happened or something stopped. Types are listed in Shared.ProgressionClient.
	Progression_Notice = { Kind = "Event", From = "Server" },
	-- ({ View, Event? }): to everyone in the server when a tournament changes
	Progression_TournamentUpdate = { Kind = "Event", From = "Server" },
	-- (View?): the player's open trade changed
	Progression_TradeUpdate = { Kind = "Event", From = "Server" },
}
