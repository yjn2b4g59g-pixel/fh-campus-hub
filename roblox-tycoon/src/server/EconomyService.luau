--!strict
--[[
	EconomyService
	Einzige Stelle, an der Geld entsteht oder verschwindet. Kennt ausserdem
	alle aktiven Multiplikatoren (Rebirth, Kassen-Upgrades, Boosts, Rush Hour).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local DataService = require(script.Parent.DataService)
local Passes = require(script.Parent.Passes)

export type Boost = {
	Label: string,
	Multiplier: number,
	ExpiresAt: number,
}

local EconomyService = {}

local boosts: { [Player]: { Boost } } = {}
local globalBoost: Boost? = nil
local earnedListeners: { (Player, number) -> () } = {}

local function leaderstat(player: Player, name: string): IntValue?
	local folder = player:FindFirstChild("leaderstats")
	return folder and folder:FindFirstChild(name) :: IntValue?
end

local function refreshLeaderstats(player: Player)
	local profile = DataService.get(player)
	if not profile then
		return
	end

	local cash = leaderstat(player, "Cash")
	if cash then
		-- IntValue ist auf 2^31 begrenzt; die Tafel zeigt sowieso nur grob an.
		cash.Value = math.clamp(math.floor(profile.Cash), 0, 2 ^ 31 - 1)
	end

	local rebirths = leaderstat(player, "Rebirths")
	if rebirths then
		rebirths.Value = profile.Rebirths
	end
end

local function pruneBoosts(player: Player)
	local list = boosts[player]
	if not list then
		return
	end

	local now = os.clock()
	for index = #list, 1, -1 do
		if list[index].ExpiresAt <= now then
			table.remove(list, index)
		end
	end
end

function EconomyService.getBoosts(player: Player): { Boost }
	pruneBoosts(player)

	local list = table.clone(boosts[player] or {})
	if globalBoost and globalBoost.ExpiresAt > os.clock() then
		table.insert(list, globalBoost)
	end

	return list
end

function EconomyService.addBoost(player: Player, multiplier: number, seconds: number, label: string)
	local list = boosts[player]
	if not list then
		list = {}
		boosts[player] = list
	end

	-- Gleiches Label laeuft nicht doppelt, sondern verlaengert sich.
	for _, boost in list do
		if boost.Label == label then
			boost.ExpiresAt = math.max(boost.ExpiresAt, os.clock()) + seconds
			boost.Multiplier = math.max(boost.Multiplier, multiplier)
			return
		end
	end

	table.insert(list, { Label = label, Multiplier = multiplier, ExpiresAt = os.clock() + seconds })
end

function EconomyService.setGlobalBoost(multiplier: number, seconds: number, label: string)
	globalBoost = { Label = label, Multiplier = multiplier, ExpiresAt = os.clock() + seconds }
end

function EconomyService.getGlobalBoost(): Boost?
	if globalBoost and globalBoost.ExpiresAt > os.clock() then
		return globalBoost
	end
	return nil
end

function EconomyService.rebirthMultiplier(player: Player): number
	local profile = DataService.get(player)
	if not profile then
		return 1
	end
	return 1 + profile.Rebirths * Config.Rebirth.MultiplierPerRebirth
end

function EconomyService.collectorMultiplier(player: Player): number
	local profile = DataService.get(player)
	if not profile then
		return 1
	end

	local multiplier = 1
	for id, owned in profile.Owned do
		if not owned then
			continue
		end
		local buyable = Config.getBuyable(id)
		if buyable and buyable.Kind == "Collector" and buyable.ValueMultiplier then
			multiplier *= buyable.ValueMultiplier
		end
	end

	return multiplier
end

-- Dauerhafter Anteil: Rebirths, Kassen-Upgrades und gekaufte Gamepasses.
-- Absichtlich eine Funktion, damit Einkommen und Auszahlung nie
-- auseinanderlaufen koennen.
function EconomyService.permanentMultiplier(player: Player): number
	return EconomyService.rebirthMultiplier(player)
		* EconomyService.collectorMultiplier(player)
		* Passes.incomeMultiplier(player)
end

function EconomyService.boostMultiplier(player: Player): number
	local multiplier = 1
	for _, boost in EconomyService.getBoosts(player) do
		multiplier *= boost.Multiplier
	end
	return multiplier
end

-- Gesamtfaktor auf jedes eingesammelte Erz.
function EconomyService.totalMultiplier(player: Player): number
	return EconomyService.permanentMultiplier(player) * EconomyService.boostMultiplier(player)
end

-- Theoretischer Ertrag pro Sekunde. Basis fuer alle Belohnungen, die in
-- "so viele Sekunden Produktion" ausgedrueckt sind.
function EconomyService.incomePerSecond(player: Player, includeBoosts: boolean?): number
	local profile = DataService.get(player)
	if not profile then
		return 0
	end

	local raw = 0
	for id, owned in profile.Owned do
		if not owned then
			continue
		end
		local buyable = Config.getBuyable(id)
		if buyable and buyable.Kind == "Dropper" and buyable.OreValue and buyable.DropRate then
			raw += buyable.OreValue / buyable.DropRate
		end
	end

	local multiplier = EconomyService.permanentMultiplier(player)
	if includeBoosts then
		multiplier *= EconomyService.boostMultiplier(player)
	end

	return raw * multiplier
end

function EconomyService.getCash(player: Player): number
	local profile = DataService.get(player)
	return profile and profile.Cash or 0
end

function EconomyService.onEarned(callback: (Player, number) -> ())
	table.insert(earnedListeners, callback)
end

function EconomyService.addCash(player: Player, amount: number)
	local profile = DataService.get(player)
	if not profile or amount == 0 then
		return
	end

	profile.Cash = math.max(0, profile.Cash + amount)

	if amount > 0 then
		profile.Stats.TotalEarned += amount
		for _, callback in earnedListeners do
			task.spawn(callback, player, amount)
		end
	end

	refreshLeaderstats(player)
end

function EconomyService.canAfford(player: Player, cost: number): boolean
	return EconomyService.getCash(player) >= cost
end

function EconomyService.trySpend(player: Player, cost: number): boolean
	local profile = DataService.get(player)
	if not profile or profile.Cash < cost then
		return false
	end

	profile.Cash -= cost
	refreshLeaderstats(player)
	return true
end

-- Netto-Vermoegen fuer die globale Bestenliste: Rebirths wiegen schwerer als
-- Bargeld, sonst gewinnt wer nur hortet.
function EconomyService.networth(player: Player): number
	local profile = DataService.get(player)
	if not profile then
		return 0
	end

	return math.floor(profile.Stats.TotalEarned + profile.Rebirths * Config.Rebirth.BaseCost)
end

function EconomyService.describeIncome(player: Player): string
	return Format.cash(EconomyService.incomePerSecond(player, true)) .. " / Sek."
end

function EconomyService.start()
	local function setup(player: Player)
		local folder = Instance.new("Folder")
		folder.Name = "leaderstats"

		local cash = Instance.new("IntValue")
		cash.Name = "Cash"
		cash.Parent = folder

		local rebirths = Instance.new("IntValue")
		rebirths.Name = "Rebirths"
		rebirths.Parent = folder

		folder.Parent = player
	end

	for _, player in Players:GetPlayers() do
		if not player:FindFirstChild("leaderstats") then
			setup(player)
		end
	end
	Players.PlayerAdded:Connect(setup)

	Players.PlayerRemoving:Connect(function(player)
		boosts[player] = nil
	end)

	DataService.onLoaded(function(player)
		refreshLeaderstats(player)
	end)

	-- Leaderstats aktuell halten, ohne bei jedem Erz einen Property-Write.
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				refreshLeaderstats(player)
			end
		end
	end)
end

return EconomyService
