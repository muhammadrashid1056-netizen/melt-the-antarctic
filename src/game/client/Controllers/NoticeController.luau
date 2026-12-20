--!strict
-- NoticeController: shows the server's one-player messages (the Notice remote) as banners,
-- for example "Frozen Forest is locked" or "Frozen Forest unlocked!".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NotificationController = require(script.Parent.NotificationController)

local NoticeController = {}

function NoticeController.Start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notice") :: RemoteEvent
	remote.OnClientEvent:Connect(function(text: unknown)
		if type(text) == "string" then
			NotificationController.Show(text, 3.5)
		end
	end)
end

return NoticeController
