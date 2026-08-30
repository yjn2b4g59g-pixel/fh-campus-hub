--!strict
--[[
	RetentionService
	Alles was den Spieler zurueckholt und im Server haelt:

	  * Offline-Einnahmen (gedeckelt -- der Deckel ist der eigentliche Grund
	    wiederzukommen)
	  * Taeglicher Streak mit steigender Belohnung
	  * Session-Belohnungen nach 5 / 15 / 30 / 60 Minuten
	  * Rush Hour: serverweiter Multiplikator im festen Takt

	Die Zahlen dazu stehen alle in Config.Retention.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Net = require(ReplicatedStorage.Shared.Net)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local Passes = require(script.Parent.Passes)
local QuestService = require(script.Parent.QuestService)
local Notify = require(script.Parent.Notify)

local RetentionService = {}

type Session = {
	StartedAt: number,
	Granted: { [number]: boolean },
}

local sessions: { [Player]: Session } = {}
local rushEndsAt = 0
local nextRushAt = 0

local DAY = 86400

--------------------------------------------------------------------------
-- Offline
--------------------------------------------------------------------------

local function grantOffline(player: Player, profile: DataService.Profile)
	local settings = Config.Retention.Offline
	if not settings.Enabled or profile.LastSeen <= 0 then
		return
	end

	local away = os.time() - profile.LastSeen
	if away < settings.MinSeconds then
		return
	end

	-- Der "Nachtschicht"-Pass hebt Effizienz und Deckel an.
	local efficiency, maxSeconds = Passes.offlineSettings(player)

	local counted = math.min(away, maxSeconds)
	local amount = math.floor(profile.LastIncomePerSecond * efficiency * counted)
	if amount <= 0 then
		return
	end

	EconomyService.addCash(player, amount)

	Net.event(Net.Events.OfflineEarnings):FireClient(player, {
		Amount = amount,
		AwaySeconds = away,
		CountedSeconds = counted,
		Capped = away > maxSeconds,
		CapSeconds = maxSeconds,
	})
end

--------------------------------------------------------------------------
-- Taeglicher Streak
--------------------------------------------------------------------------

local function dailyMultiplier(streak: number): number
	local table_ = Config.Retention.DailyStreak.Multipliers
	return table_[math.clamp(streak, 1, #table_)]
end

-- Zustand fuer die UI: ist heute schon abgeholt, und welcher Tag waere dran?
function RetentionService.dailyState(player: Player)
	local profile = DataService.get(player)
	local settings = Config.Retention.DailyStreak
	if not profile or not settings.Enabled then
		return { Available = false, Streak = 0, NextStreak = 1, SecondsUntil = 0, Reward = 0 }
	end

	local now = os.time()
	local lastDay = math.floor(profile.Daily.LastClaim / DAY)
	local today = math.floor(now / DAY)
	local available = profile.Daily.LastClaim == 0 or today > lastDay

	local nextStreak = 1
	if profile.Daily.LastClaim > 0 then
		if now - profile.Daily.LastClaim > settings.ResetAfterSeconds then
			nextStreak = 1
		elseif today > lastDay then
			nextStreak = math.min(profile.Daily.Streak + 1, #settings.Multipliers)
		else
			nextStreak = profile.Daily.Streak
		end
	end

	local income = EconomyService.incomePerSecond(player, false)
	local reward = math.max(
		settings.MinimumReward,
		math.floor(income * settings.SecondsOfIncome * dailyMultiplier(nextStreak))
	)

	return {
		Available = available,
		Streak = profile.Daily.Streak,
		NextStreak = nextStreak,
		SecondsUntil = math.max(0, (today + 1) * DAY - now),
		Reward = reward,
		BoostFromDay = settings.BoostFromDay,
	}
end

function RetentionService.claimDaily(player: Player): (boolean, string)
	local profile = DataService.get(player)
	local settings = Config.Retention.DailyStreak
	if not profile or not settings.Enabled then
		return false, "Nicht verfuegbar."
	end

	local state = RetentionService.dailyState(player)
	if not state.Available then
		return false, string.format("Naechster Bonus in %s.", Format.duration(state.SecondsUntil))
	end

	profile.Daily.Streak = state.NextStreak
	profile.Daily.LastClaim = os.time()

	EconomyService.addCash(player, state.Reward)

	local message = string.format("Tag %d: +%s", profile.Daily.Streak, Format.cash(state.Reward))

	if profile.Daily.Streak >= settings.BoostFromDay then
		EconomyService.addBoost(player, settings.BoostMultiplier, settings.BoostSeconds, "Streak-Boost")
		message ..= string.format("  ·  x%d fuer %s", settings.BoostMultiplier, Format.duration(settings.BoostSeconds))
	end

	Notify.send(player, message, "good")
	return true, "ok"
end

--------------------------------------------------------------------------
-- Session-Belohnungen
--------------------------------------------------------------------------

function RetentionService.sessionState(player: Player)
	local session = sessions[player]
	local settings = Config.Retention.Playtime
	if not session or not settings.Enabled then
		return { Seconds = 0, NextLabel = "", SecondsUntilNext = 0 }
	end

	local seconds = os.clock() - session.StartedAt

	for index, reward in settings.Rewards do
		if not session.Granted[index] then
			return {
				Seconds = seconds,
				NextLabel = reward.Label,
				SecondsUntilNext = math.max(0, reward.Minutes * 60 - seconds),
			}
		end
	end

	return { Seconds = seconds, NextLabel = "", SecondsUntilNext = 0 }
end

local function tickSession(player: Player)
	local session = sessions[player]
	local profile = DataService.get(player)
	local settings = Config.Retention.Playtime
	if not session or not profile then
		return
	end

	local seconds = os.clock() - session.StartedAt
	QuestService.setProgress(player, "playtime", seconds)

	if not settings.Enabled then
		return
	end

	for index, reward in settings.Rewards do
		if session.Granted[index] or seconds < reward.Minutes * 60 then
			continue
		end

		session.Granted[index] = true

		local income = EconomyService.incomePerSecond(player, false)
		local amount = math.max(settings.MinimumReward, math.floor(income * reward.SecondsOfIncome))

		EconomyService.addCash(player, amount)
		Notify.send(player, string.format("%s am Stueck gespielt: +%s", reward.Label, Format.cash(amount)), "good")
	end
end

--------------------------------------------------------------------------
-- Rush Hour
--------------------------------------------------------------------------

function RetentionService.rushState()
	local now = os.clock()

	if rushEndsAt > now then
		return { Active = true, SecondsLeft = rushEndsAt - now, Multiplier = Config.Retention.RushHour.Multiplier }
	end

	return { Active = false, SecondsLeft = math.max(0, nextRushAt - now), Multiplier = Config.Retention.RushHour.Multiplier }
end

local function runRushHour()
	local settings = Config.Retention.RushHour
	if not settings.Enabled then
		return
	end

	nextRushAt = os.clock() + settings.IntervalSeconds

	while true do
		task.wait(math.max(1, nextRushAt - os.clock()))

		rushEndsAt = os.clock() + settings.DurationSeconds
		EconomyService.setGlobalBoost(settings.Multiplier, settings.DurationSeconds, "Rush Hour")

		Net.event(Net.Events.RushHour):FireAllClients({
			Active = true,
			SecondsLeft = settings.DurationSeconds,
			Multiplier = settings.Multiplier,
		})
		Notify.broadcast(string.format("RUSH HOUR! x%d Einkommen fuer %s", settings.Multiplier, Format.duration(settings.DurationSeconds)), "good")

		task.wait(settings.DurationSeconds)

		nextRushAt = os.clock() + settings.IntervalSeconds
		Net.event(Net.Events.RushHour):FireAllClients({
			Active = false,
			SecondsLeft = settings.IntervalSeconds,
			Multiplier = settings.Multiplier,
		})
	end
end

--------------------------------------------------------------------------

function RetentionService.start()
	DataService.onLoaded(function(player, profile)
		sessions[player] = { StartedAt = os.clock(), Granted = {} }
		grantOffline(player, profile)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		local profile = DataService.get(player)

		if session and profile then
			profile.Stats.Playtime += os.clock() - session.StartedAt
		end

		sessions[player] = nil
	end)

	-- Einkommen mitschreiben, damit die Offline-Rechnung beim naechsten Join
	-- den letzten bekannten Stand benutzt.
	task.spawn(function()
		while true do
			task.wait(5)

			for _, player in Players:GetPlayers() do
				local profile = DataService.get(player)
				if profile then
					profile.LastIncomePerSecond = EconomyService.incomePerSecond(player, false)
					profile.LastSeen = os.time()
				end
				tickSession(player)
			end
		end
	end)

	task.spawn(runRushHour)
end

return RetentionService
