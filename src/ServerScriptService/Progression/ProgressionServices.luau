--!strict
-- ProgressionServices
-- Owner: Person 4. Filled in by ProgressionBootstrap once the services are running; empty before that.
--   ProgressionServices.DailyRewards : DailyRewardService instance (GetState(player), Claim(player))
--   ProgressionServices.Economy      : ProgressionRoot instance: .Upgrades, .Machines, .Milestones, .Battles, .Seasons,
--                                      .Boards, .Tournaments, .Trades, .Store. Missing if a config was invalid.
--     e.g. Economy.Tournaments:SetNextType("Special") before a live event
return {} :: { [string]: any }
