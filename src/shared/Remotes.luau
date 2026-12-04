-- RemoteEvent-үүдийг сервер үүсгэж, клиент хүлээж авна.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	"Action", -- клиент -> сервер: товчлуурын үйлдэл
	"Notify", -- сервер -> клиент: мэдэгдэл
	"Shagai", -- сервер -> клиент: шагайн үр дүн
	"Note", -- сервер -> клиент: тэмдэглэл унших
	"Reveal", -- сервер -> клиент: мангас тодруулах
	"Ping", -- сервер -> клиент: хөтчийн тэмдэг
	"Jumpscare", -- сервер -> нэг клиент
	"WormVision", -- сервер -> клиент: хорхойн байрлал (4 ижил зөн)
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
