-- The server creates the RemoteEvents; clients wait for them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	"Action", -- client -> server: key actions
	"Notify", -- server -> client: toast message
	"Shagai", -- server -> client: shagai roll result
	"Note", -- server -> client: open a journal page
	"Reveal", -- server -> client: highlight monsters
	"Ping", -- server -> client: navigator marker
	"Jumpscare", -- server -> one client
	"WormVision", -- server -> client: worm position (rare Vision prophecy)
	"House", -- merchant's house: keypad, scares (both directions; the server validates everything)
}

local Remotes = {}

local folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in ipairs(NAMES) do
		if not folder:FindFirstChild(name) then
			local ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes")
end

function Remotes.get(name)
	return folder:WaitForChild(name)
end

return Remotes
