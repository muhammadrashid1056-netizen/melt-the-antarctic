--!strict
-- VipChat (client, both places): puts a gold [VIP] tag before the chat messages of players who own the VIP pass
-- (player attribute Pass_VIP). Uses TextChatService.OnIncomingMessage; the tag is display only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)

local VipChat = {}

local TAG = '<font color="#FFD060">[VIP]</font> '

function VipChat.Start()
	TextChatService.OnIncomingMessage = function(message: TextChatMessage): TextChatMessageProperties?
		local source = message.TextSource
		local speaker = if source then Players:GetPlayerByUserId(source.UserId) else nil
		if speaker and speaker:GetAttribute(MonetizationConfig.PassAttributePrefix .. "VIP") == true then
			local properties = Instance.new("TextChatMessageProperties")
			properties.PrefixText = TAG .. message.PrefixText
			return properties
		end
		return nil
	end
end

return VipChat
