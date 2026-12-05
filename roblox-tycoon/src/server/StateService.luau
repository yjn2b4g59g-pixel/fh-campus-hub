--!strict
--[[
	StateService
	Schnuert einmal pro Sekunde ein kompaktes Zustandspaket pro Spieler und
	schickt es an dessen Client. Der Client rendert nur, er rechnet nichts --
	damit gibt es genau eine Wahrheit, und die steht auf dem Server.

	Ausserdem haengen hier die vier Remotes, die der Client ausloesen darf.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local Passes = require(script.Parent.Passes)
local QuestService = require(script.Parent.QuestService)
local RetentionService = require(script.Parent.RetentionService)
local TycoonService = require(script.Parent.TycoonService)
local Notify = require(script.Parent.Notify)

local StateService = {}

local function nextPurchase(profile: DataService.Profile)
	for _, buyable in Config.Buyables do
		if buyable.Cost > 0 and not profile.Owned[buyable.Id] then
			local requirementMet = not buyable.Requires or profile.Owned[buyable.Requires] == true
			if requirementMet then
				return { Id = buyable.Id, Name = buyable.Name, Cost = buyable.Cost }
			end
			return nil -- Kaufpfad ist linear: der naechste haengt am vorigen
		end
	end
	return nil
end

function StateService.build(player: Player)
	local profile = DataService.get(player)
	if not profile then
		return nil
	end

	local boosts = {}
	for _, boost in EconomyService.getBoosts(player) do
		table.insert(boosts, {
			Label = boost.Label,
			Multiplier = boost.Multiplier,
			SecondsLeft = math.max(0, boost.ExpiresAt - os.clock()),
		})
	end

	local ownedCount = 0
	for _, owned in profile.Owned do
		if owned then
			ownedCount += 1
		end
	end

	local last = Config.Buyables[#Config.Buyables]
	local rebirthCost = Config.rebirthCost(profile.Rebirths)

	return {
		Cash = profile.Cash,
		IncomePerSecond = EconomyService.incomePerSecond(player, true),
		BaseIncomePerSecond = EconomyService.incomePerSecond(player, false),
		Multiplier = EconomyService.totalMultiplier(player),
		Rebirths = profile.Rebirths,
		RebirthCost = rebirthCost,
		RebirthUnlocked = profile.Owned[last.Id] == true,
		RebirthReady = profile.Owned[last.Id] == true and profile.Cash >= rebirthCost,
		OwnedCount = ownedCount,
		TotalBuyables = #Config.Buyables,
		Next = nextPurchase(profile),
		Boosts = boosts,
		Daily = RetentionService.dailyState(player),
		Session = RetentionService.sessionState(player),
		Rush = RetentionService.rushState(),
		Quests = QuestService.list(player),
		Passes = Passes.list(player),
		Stats = {
			OreCollected = profile.Stats.OreCollected,
			TotalEarned = profile.Stats.TotalEarned,
		},
	}
end

function StateService.push(player: Player)
	local state = StateService.build(player)
	if state then
		Net.event(Net.Events.StateChanged):FireClient(player, state)
	end
end

function StateService.start()
	Net.func(Net.Functions.GetState).OnServerInvoke = function(player: Player)
		return StateService.build(player)
	end

	Net.event(Net.Events.ClaimDaily).OnServerEvent:Connect(function(player)
		local ok, message = RetentionService.claimDaily(player)
		if not ok then
			Notify.send(player, message, "warn")
		end
		StateService.push(player)
	end)

	Net.event(Net.Events.ClaimQuest).OnServerEvent:Connect(function(player, questId)
		if typeof(questId) ~= "string" then
			return
		end

		local ok, message = QuestService.claim(player, questId)
		if not ok then
			Notify.send(player, message, "warn")
		end
		StateService.push(player)
	end)

	Net.event(Net.Events.RequestRebirth).OnServerEvent:Connect(function(player)
		local ok, message = TycoonService.tryRebirth(player)
		if not ok then
			Notify.send(player, message, "warn")
		end
		StateService.push(player)
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				StateService.push(player)
			end
		end
	end)
end

return StateService
