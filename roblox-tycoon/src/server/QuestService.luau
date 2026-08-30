--!strict
--[[
	QuestService
	Drei taegliche Aufgaben pro Spieler. Der Wuerfel haengt an UserId und
	Kalendertag, also bekommt derselbe Spieler auf jedem Server dieselben
	Quests -- Serverhopping bringt keine neuen.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Quests = require(ReplicatedStorage.Shared.Quests)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local Notify = require(script.Parent.Notify)

local QuestService = {}

local function dayNumber(): number
	return math.floor(os.time() / Config.Retention.Quests.RerollAfterSeconds)
end

local function rewardAmount(player: Player): number
	local income = EconomyService.incomePerSecond(player, false)
	return math.max(
		Config.Retention.Quests.MinimumReward,
		math.floor(income * Config.Retention.Quests.SecondsOfIncomeReward)
	)
end

function QuestService.ensure(player: Player): { Quests.Quest }
	local profile = DataService.get(player)
	if not profile or not Config.Retention.Quests.Enabled then
		return {}
	end

	local today = dayNumber()
	if profile.Quests.RolledAt ~= today or #profile.Quests.List == 0 then
		local seed = player.UserId % 1000000 + today * 7919
		profile.Quests.List = Quests.roll(
			seed,
			Config.Retention.Quests.Count,
			EconomyService.incomePerSecond(player, false),
			rewardAmount(player)
		) :: any
		profile.Quests.RolledAt = today
	end

	return profile.Quests.List :: any
end

function QuestService.list(player: Player): { Quests.Quest }
	return QuestService.ensure(player)
end

-- Fortschritt melden. `kind` entspricht Quests.QuestKind.
function QuestService.report(player: Player, kind: string, amount: number)
	if amount <= 0 then
		return
	end

	local profile = DataService.get(player)
	if not profile then
		return
	end

	for _, quest in QuestService.ensure(player) do
		if quest.Kind ~= kind or quest.Claimed then
			continue
		end

		local before = quest.Progress
		quest.Progress = math.min(quest.Target, quest.Progress + amount)

		if before < quest.Target and quest.Progress >= quest.Target then
			Notify.send(player, string.format("Aufgabe fertig: %s", quest.Description), "good")
		end
	end
end

-- Fuer "playtime": absoluter Wert statt Zuwachs, damit ein Reconnect
-- innerhalb derselben Session nicht doppelt zaehlt.
function QuestService.setProgress(player: Player, kind: string, value: number)
	for _, quest in QuestService.ensure(player) do
		if quest.Kind == kind and not quest.Claimed then
			local before = quest.Progress
			quest.Progress = math.min(quest.Target, math.max(quest.Progress, value))

			if before < quest.Target and quest.Progress >= quest.Target then
				Notify.send(player, string.format("Aufgabe fertig: %s", quest.Description), "good")
			end
		end
	end
end

function QuestService.claim(player: Player, questId: string): (boolean, string)
	local list = QuestService.ensure(player)

	for _, quest in list do
		if quest.Id ~= questId then
			continue
		end
		if quest.Claimed then
			return false, "Schon abgeholt."
		end
		if quest.Progress < quest.Target then
			return false, "Noch nicht fertig."
		end

		quest.Claimed = true
		EconomyService.addCash(player, quest.Reward)
		Notify.send(player, string.format("+%s fuer %s", Format.cash(quest.Reward), quest.Title), "good")
		return true, "ok"
	end

	return false, "Unbekannte Aufgabe."
end

function QuestService.start()
	DataService.onLoaded(function(player)
		QuestService.ensure(player)
	end)
end

return QuestService
