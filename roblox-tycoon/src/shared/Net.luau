--!strict
--[[
	Net
	Duenne Schicht ueber RemoteEvent/RemoteFunction. Der Server legt die
	Remotes beim Start an, der Client wartet auf sie -- niemand muss sich
	merken, wer zuerst da war.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local IS_SERVER = RunService:IsServer()
local FOLDER_NAME = "Remotes"

local Net = {}

-- Als Map mit Indexer, damit die Aufzaehlung unten iterierbar bleibt.
local EVENTS: { [string]: string } = {
	StateChanged = "StateChanged",       -- Server -> Client: kompletter Spielerstand
	Notify = "Notify",                   -- Server -> Client: Toast
	OfflineEarnings = "OfflineEarnings", -- Server -> Client: Popup nach dem Join
	RushHour = "RushHour",               -- Server -> alle: Event an/aus
	ClaimDaily = "ClaimDaily",           -- Client -> Server
	ClaimQuest = "ClaimQuest",           -- Client -> Server
	RequestRebirth = "RequestRebirth",   -- Client -> Server
	Leaderboard = "Leaderboard",         -- Server -> Client
}

Net.Events = EVENTS

local FUNCTIONS: { [string]: string } = {
	GetState = "GetState",
}

Net.Functions = FUNCTIONS

local function container(): Instance
	if IS_SERVER then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end
		return folder
	end

	return ReplicatedStorage:WaitForChild(FOLDER_NAME, 30) or ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

local function get(className: string, name: string): Instance
	local folder = container()

	if IS_SERVER then
		local existing = folder:FindFirstChild(name)
		if existing then
			return existing
		end

		local remote = Instance.new(className)
		remote.Name = name
		remote.Parent = folder
		return remote
	end

	return folder:WaitForChild(name)
end

function Net.event(name: string): RemoteEvent
	return get("RemoteEvent", name) :: RemoteEvent
end

function Net.func(name: string): RemoteFunction
	return get("RemoteFunction", name) :: RemoteFunction
end

-- Legt auf dem Server alle Remotes vorab an, damit der Client nie ins
-- WaitForChild-Timeout laeuft.
function Net.init()
	assert(IS_SERVER, "Net.init darf nur auf dem Server laufen")

	for _, name in EVENTS do
		Net.event(name)
	end
	for _, name in FUNCTIONS do
		Net.func(name)
	end
end

return Net
