--!strict

const RunService = game:GetService("RunService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Constants = require(script.Parent.Parent.Constants)

const Channel = {}

local cachedFolder: Folder? = nil
local cachedReliable: RemoteEvent? = nil
local cachedUnreliable: UnreliableRemoteEvent? = nil
local cachedRequest: RemoteFunction? = nil
local isReady = false
local isInitialized = false
local readyListeners: { () -> () }? = {}

const function resolveChild(parent: Instance, name: string, className: string): Instance
	if RunService:IsServer() then
		const existing = parent:FindFirstChild(name)
		if existing ~= nil then
			return existing
		end
		const created = Instance.new(className)
		created.Name = name
		created.Parent = parent
		return created
	end
	return parent:WaitForChild(name)
end

function Channel.isReady(): boolean
	return isReady
end

function Channel.onReady(callback: () -> ())
	if isReady then
		task.spawn(callback)
		return
	end
	const listeners = readyListeners
	if listeners ~= nil then
		table.insert(listeners, callback)
	else
		task.spawn(callback)
	end
end

function Channel.getFolder(): Folder
	if cachedFolder ~= nil then
		return cachedFolder
	end
	const folder = resolveChild(ReplicatedStorage, Constants.REMOTE_FOLDER_NAME, "Folder") :: Folder
	cachedFolder = folder
	return folder
end

function Channel.getReliableEvent(): RemoteEvent
	if cachedReliable ~= nil then
		return cachedReliable
	end
	const event = resolveChild(Channel.getFolder(), Constants.RELIABLE_EVENT_NAME, "RemoteEvent") :: RemoteEvent
	cachedReliable = event
	return event
end

function Channel.getUnreliableEvent(): UnreliableRemoteEvent
	if cachedUnreliable ~= nil then
		return cachedUnreliable
	end
	const event =
		resolveChild(Channel.getFolder(), Constants.UNRELIABLE_EVENT_NAME, "UnreliableRemoteEvent") :: UnreliableRemoteEvent
	cachedUnreliable = event
	return event
end

function Channel.getRequestFunction(): RemoteFunction
	if cachedRequest ~= nil then
		return cachedRequest
	end
	const func = resolveChild(Channel.getFolder(), Constants.REQUEST_FUNCTION_NAME, "RemoteFunction") :: RemoteFunction
	cachedRequest = func
	return func
end

function Channel.init()
	if isInitialized then
		return
	end
	isInitialized = true

	if RunService:IsServer() then
		Channel.getFolder()
		Channel.getReliableEvent()
		Channel.getUnreliableEvent()
		Channel.getRequestFunction()
		isReady = true
	else
		task.spawn(function()
			Channel.getFolder()
			Channel.getReliableEvent()
			Channel.getUnreliableEvent()
			Channel.getRequestFunction()
			isReady = true

			const listeners = readyListeners
			readyListeners = nil
			if listeners ~= nil then
				for _, cb in listeners do
					task.spawn(cb)
				end
			end
		end)
	end
end

Channel.init()

return Channel
