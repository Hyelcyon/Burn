--!strict

const RunService = game:GetService("RunService")
const Players = game:GetService("Players")

const Constants = require(script.Parent.Parent.Constants)
const Types = require(script.Parent.Parent.Types)
const ByteBuffer = require(script.Parent.Parent.Buffer.ByteBuffer)
const Channel = require(script.Parent.Channel)
const InstanceCodec = require(script.Parent.Parent.DataTypes.Instance)

type PriorityQueues = {
	totalSize: number,
	instances: { Instance },
	[number]: ByteBuffer.ByteBuffer,
}

const OutgoingQueue = {}

const isServer = RunService:IsServer()

const function createPriorityQueues(): PriorityQueues
	return {
		totalSize = 0,
		instances = {},
		[1] = ByteBuffer.create(Constants.DEFAULT_BUFFER_CAPACITY),
		[2] = ByteBuffer.create(Constants.DEFAULT_BUFFER_CAPACITY),
		[3] = ByteBuffer.create(Constants.DEFAULT_BUFFER_CAPACITY),
		[4] = ByteBuffer.create(Constants.DEFAULT_BUFFER_CAPACITY),
	}
end

local clientReliable = createPriorityQueues()
local clientUnreliable = createPriorityQueues()

local playerReliable: { [Player]: PriorityQueues? } =
	setmetatable({} :: { [Player]: PriorityQueues? }, { __mode = "k" })
local playerUnreliable: { [Player]: PriorityQueues? } =
	setmetatable({} :: { [Player]: PriorityQueues? }, { __mode = "k" })
local broadcastReliable = createPriorityQueues()
local broadcastUnreliable = createPriorityQueues()

local activeReliablePlayers: { Player } = {}
local isReliablePlayerDirty: { [Player]: boolean? } = setmetatable({} :: { [Player]: boolean? }, { __mode = "k" })
local activeUnreliablePlayers: { Player } = {}
local isUnreliablePlayerDirty: { [Player]: boolean? } = setmetatable({} :: { [Player]: boolean? }, { __mode = "k" })

local removingPlayers = setmetatable({} :: { [Player]: boolean? }, { __mode = "k" })
local isInitialized = false

const function isPlayerActive(player: Player): boolean
	return not removingPlayers[player] and player.Parent == Players
end

const function markPlayerDirty(player: Player, isUnreliable: boolean)
	if isUnreliable then
		if not isUnreliablePlayerDirty[player] then
			isUnreliablePlayerDirty[player] = true
			table.insert(activeUnreliablePlayers, player)
		end
	else
		if not isReliablePlayerDirty[player] then
			isReliablePlayerDirty[player] = true
			table.insert(activeReliablePlayers, player)
		end
	end
end

@native
const function fireServerFlush(isUnreliable: boolean, buf: buffer, instances: { Instance }?)
	const event = if isUnreliable then Channel.getUnreliableEvent() else Channel.getReliableEvent()
	if instances ~= nil then
		(event :: RemoteEvent):FireServer(buf, instances)
	else
		(event :: RemoteEvent):FireServer(buf)
	end
end

@native
const function fireClientFlush(player: Player, isUnreliable: boolean, buf: buffer, instances: { Instance }?)
	const event = if isUnreliable then Channel.getUnreliableEvent() else Channel.getReliableEvent()
	if instances ~= nil then
		(event :: RemoteEvent):FireClient(player, buf, instances)
	else
		(event :: RemoteEvent):FireClient(player, buf)
	end
end

@native
const function fireAllClientsFlush(isUnreliable: boolean, buf: buffer, instances: { Instance }?)
	const event = if isUnreliable then Channel.getUnreliableEvent() else Channel.getReliableEvent()
	if instances ~= nil then
		(event :: RemoteEvent):FireAllClients(buf, instances)
	else
		(event :: RemoteEvent):FireAllClients(buf)
	end
end

@native
const function dispatchFlush(isUnreliable: boolean, buf: buffer, instances: { Instance }?, targetPlayer: Player?)
	if not isServer then
		fireServerFlush(isUnreliable, buf, instances)
	elseif targetPlayer ~= nil then
		fireClientFlush(targetPlayer, isUnreliable, buf, instances)
	else
		fireAllClientsFlush(isUnreliable, buf, instances)
	end
end

@native
const function flushPriorityQueues(queues: PriorityQueues): (buffer?, { Instance }?)
	const total = queues.totalSize
	if total == 0 then
		return nil, nil
	end
	queues.totalSize = 0

	local outInstances: { Instance }? = nil
	if #queues.instances > 0 then
		outInstances = queues.instances
		queues.instances = {}
	end

	const s4 = queues[4].size
	const s3 = queues[3].size
	const s2 = queues[2].size
	const s1 = queues[1].size

	if s4 == total then
		const compacted = ByteBuffer.compact(queues[4])
		ByteBuffer.reset(queues[4])
		return compacted, outInstances
	elseif s3 == total then
		const compacted = ByteBuffer.compact(queues[3])
		ByteBuffer.reset(queues[3])
		return compacted, outInstances
	elseif s2 == total then
		const compacted = ByteBuffer.compact(queues[2])
		ByteBuffer.reset(queues[2])
		return compacted, outInstances
	elseif s1 == total then
		const compacted = ByteBuffer.compact(queues[1])
		ByteBuffer.reset(queues[1])
		return compacted, outInstances
	end

	const out = buffer.create(total)
	local offset = 0
	for priority = 4, 1, -1 do
		const q = queues[priority]
		const qSize = q.size
		if qSize > 0 then
			buffer.copy(out, offset, q.raw, 0, qSize)
			offset += qSize
			ByteBuffer.reset(q)
		end
	end

	return out, outInstances
end

@native
const function serializeToScratch<T>(packetDef: Types.PacketHandle<T>, data: T): (buffer, number)
	if packetDef.packetType ~= "Reliable" and packetDef.packetType ~= "Unreliable" then
		error(`Packet '{packetDef.name}' has type '{packetDef.packetType}' and cannot be sent as an event`)
	end

	const scratchRaw = ByteBuffer.getScratchRaw()
	const payloadLen = packetDef.schema.write(scratchRaw, 0, data)
	if payloadLen < 0 or payloadLen > Constants.MAX_PAYLOAD_SIZE then
		error(
			`Packet '{packetDef.name}' payload ({payloadLen} bytes) exceeds limit ({Constants.MAX_PAYLOAD_SIZE} bytes)`
		)
	end
	const schemaSize = packetDef.schema.size
	if typeof(schemaSize) == "number" and payloadLen ~= schemaSize then
		error(`Packet '{packetDef.name}' wrote {payloadLen} bytes, expected fixed size {schemaSize}`)
	end

	return scratchRaw, payloadLen
end

@native
const function writeFixedToBuffer<T>(
	queues: PriorityQueues,
	priorityIndex: number,
	packetDef: Types.PacketHandle<T>,
	schemaSize: number,
	data: T
)
	const target = queues[priorityIndex]
	const packetTotal = Constants.HEADER_SIZE + schemaSize
	const targetOffset = target.size
	const totalNeeded = targetOffset + packetTotal
	ByteBuffer.ensureCapacity(target, totalNeeded)

	buffer.writeu8(target.raw, targetOffset, packetDef.id)
	buffer.writeu16(target.raw, targetOffset + 1, schemaSize)
	const payloadStart = targetOffset + Constants.HEADER_SIZE
	const nextOffset = packetDef.schema.write(target.raw, payloadStart, data)
	const writtenLen = nextOffset - payloadStart
	if writtenLen ~= schemaSize then
		error(`Packet '{packetDef.name}' wrote {writtenLen} bytes, expected fixed size {schemaSize}`)
	end

	target.size = totalNeeded
	queues.totalSize += packetTotal
end

@native
const function writeSerializedToBuffer(
	queues: PriorityQueues,
	priorityIndex: number,
	packetId: number,
	payloadBuf: buffer,
	payloadLen: number
)
	const target = queues[priorityIndex]
	const packetTotal = Constants.HEADER_SIZE + payloadLen
	const targetOffset = target.size
	const totalNeeded = targetOffset + packetTotal
	ByteBuffer.ensureCapacity(target, totalNeeded)

	buffer.writeu8(target.raw, targetOffset, packetId)
	buffer.writeu16(target.raw, targetOffset + 1, payloadLen)
	if payloadLen > 0 then
		buffer.copy(target.raw, targetOffset + Constants.HEADER_SIZE, payloadBuf, 0, payloadLen)
	end

	target.size = totalNeeded
	queues.totalSize += packetTotal
end

@native
const function enqueueToQueues<T>(
	targetQueues: PriorityQueues,
	packetDef: Types.PacketHandle<T>,
	data: T,
	canFlushNow: boolean,
	targetPlayer: Player?
)
	if packetDef.packetType ~= "Reliable" and packetDef.packetType ~= "Unreliable" then
		error(`Packet '{packetDef.name}' has type '{packetDef.packetType}' and cannot be sent as an event`)
	end

	const isUnreliable = packetDef.packetType == "Unreliable"
	const maxLimit = if isUnreliable then Constants.MAX_UNRELIABLE_BYTES else Constants.MAX_PACKET_SIZE
	const priorityIndex = packetDef.priorityIndex
	const schemaSize = packetDef.schema.size

	if typeof(schemaSize) == "number" then
		const packetTotal = Constants.HEADER_SIZE + schemaSize
		if packetTotal > maxLimit then
			error(`Packet '{packetDef.name}' ({packetTotal} bytes) exceeds limit ({maxLimit} bytes)`)
		end
		const totalQueued = targetQueues.totalSize
		if canFlushNow and totalQueued > 0 and totalQueued + packetTotal > maxLimit then
			const flushed, flushedInst = flushPriorityQueues(targetQueues)
			if flushed ~= nil then
				dispatchFlush(isUnreliable, flushed, flushedInst, targetPlayer)
			end
		end

		InstanceCodec.setOutgoingInstances(targetQueues.instances)
		const ok, err = pcall(writeFixedToBuffer, targetQueues, priorityIndex, packetDef, schemaSize, data)
		InstanceCodec.setOutgoingInstances(nil)
		if not ok then
			error(err)
		end
		return
	end

	InstanceCodec.setOutgoingInstances(targetQueues.instances)
	const ok, scratchOrErr, payloadLen = pcall(serializeToScratch, packetDef, data)
	InstanceCodec.setOutgoingInstances(nil)
	if not ok then
		error(scratchOrErr)
	end

	const scratchRaw = scratchOrErr :: buffer
	const packetTotal = Constants.HEADER_SIZE + payloadLen
	if packetTotal > maxLimit then
		error(`Packet '{packetDef.name}' ({packetTotal} bytes) exceeds limit ({maxLimit} bytes)`)
	end
	const totalQueued = targetQueues.totalSize
	if canFlushNow and totalQueued > 0 and totalQueued + packetTotal > maxLimit then
		const flushed, flushedInst = flushPriorityQueues(targetQueues)
		if flushed ~= nil then
			dispatchFlush(isUnreliable, flushed, flushedInst, targetPlayer)
		end
	end

	writeSerializedToBuffer(targetQueues, priorityIndex, packetDef.id, scratchRaw, payloadLen)
end

@native
const function buildImmediateBuffer<T>(packetDef: Types.PacketHandle<T>, data: T): (buffer, { Instance }?)
	if packetDef.packetType ~= "Reliable" and packetDef.packetType ~= "Unreliable" then
		error(`Packet '{packetDef.name}' has type '{packetDef.packetType}' and cannot be sent as an event`)
	end

	local instances: { Instance } = {}
	InstanceCodec.setOutgoingInstances(instances)

	local resBuf: buffer? = nil
	local resErr: unknown? = nil
	const schemaSize = packetDef.schema.size

	if typeof(schemaSize) == "number" then
		const packetTotal = Constants.HEADER_SIZE + schemaSize
		if packetDef.packetType == "Unreliable" and packetTotal > Constants.MAX_UNRELIABLE_BYTES then
			InstanceCodec.setOutgoingInstances(nil)
			error(
				`Unreliable packet '{packetDef.name}' ({packetTotal} bytes) exceeds {Constants.MAX_UNRELIABLE_BYTES} bytes`
			)
		end

		const out = buffer.create(packetTotal)
		buffer.writeu8(out, 0, packetDef.id)
		buffer.writeu16(out, 1, schemaSize)
		const payloadStart = Constants.HEADER_SIZE
		const ok, nextOffsetOrErr = pcall(packetDef.schema.write, out, payloadStart, data)
		if ok then
			const writtenLen = (nextOffsetOrErr :: number) - payloadStart
			if writtenLen ~= schemaSize then
				resErr = `Packet '{packetDef.name}' wrote {writtenLen} bytes, expected fixed size {schemaSize}`
			else
				resBuf = out
			end
		else
			resErr = nextOffsetOrErr
		end
	else
		const ok, scratchOrErr, payloadLen = pcall(serializeToScratch, packetDef, data)
		if ok then
			const scratchRaw = scratchOrErr :: buffer
			const packetTotal = Constants.HEADER_SIZE + payloadLen
			if packetDef.packetType == "Unreliable" and packetTotal > Constants.MAX_UNRELIABLE_BYTES then
				resErr =
					`Unreliable packet '{packetDef.name}' ({packetTotal} bytes) exceeds {Constants.MAX_UNRELIABLE_BYTES} bytes`
			else
				const out = buffer.create(packetTotal)
				buffer.writeu8(out, 0, packetDef.id)
				buffer.writeu16(out, 1, payloadLen)
				if payloadLen > 0 then
					buffer.copy(out, Constants.HEADER_SIZE, scratchRaw, 0, payloadLen)
				end
				resBuf = out
			end
		else
			resErr = scratchOrErr
		end
	end

	InstanceCodec.setOutgoingInstances(nil)
	if resBuf == nil then
		error(resErr)
	end

	return resBuf, if #instances > 0 then instances else nil
end

const function getPlayerQueues(dict: { [Player]: PriorityQueues? }, player: Player): PriorityQueues
	const existing = dict[player]
	if existing ~= nil then
		return existing
	end
	const created = createPriorityQueues()
	dict[player] = created
	return created
end

const function flushActivePlayers(
	activePlayers: { Player },
	playerDict: { [Player]: PriorityQueues? },
	dirtyDict: { [Player]: boolean? },
	isUnreliable: boolean
)
	for _, player in activePlayers do
		const pQueues = playerDict[player]
		if not isPlayerActive(player) then
			playerDict[player] = nil
		elseif pQueues ~= nil then
			const buf, inst = flushPriorityQueues(pQueues)
			if buf ~= nil then
				fireClientFlush(player, isUnreliable, buf, inst)
			end
		end
	end
	table.clear(dirtyDict)
	table.clear(activePlayers)
end

function OutgoingQueue.init()
	if isInitialized then
		return
	end
	isInitialized = true

	Channel.init()

	if isServer then
		Players.PlayerRemoving:Connect(function(player)
			removingPlayers[player] = true
			playerReliable[player] = nil
			playerUnreliable[player] = nil
			isReliablePlayerDirty[player] = nil
			isUnreliablePlayerDirty[player] = nil
		end)

		RunService.Heartbeat:Connect(function()
			const bRel, bRelInst = flushPriorityQueues(broadcastReliable)
			if bRel ~= nil then
				fireAllClientsFlush(false, bRel, bRelInst)
			end

			const bUnrel, bUnrelInst = flushPriorityQueues(broadcastUnreliable)
			if bUnrel ~= nil then
				fireAllClientsFlush(true, bUnrel, bUnrelInst)
			end

			flushActivePlayers(activeReliablePlayers, playerReliable, isReliablePlayerDirty, false)
			flushActivePlayers(activeUnreliablePlayers, playerUnreliable, isUnreliablePlayerDirty, true)
		end)
	else
		RunService.Heartbeat:Connect(function()
			if not Channel.isReady() then
				return
			end

			const cRel, cRelInst = flushPriorityQueues(clientReliable)
			if cRel ~= nil then
				fireServerFlush(false, cRel, cRelInst)
			end

			const cUnrel, cUnrelInst = flushPriorityQueues(clientUnreliable)
			if cUnrel ~= nil then
				fireServerFlush(true, cUnrel, cUnrelInst)
			end
		end)
	end
end

@native
function OutgoingQueue.clientEnqueue<T>(packetDef: Types.PacketHandle<T>, data: T)
	if not isInitialized then
		OutgoingQueue.init()
	end

	const isUnreliable = packetDef.packetType == "Unreliable"
	const targetQueues = if isUnreliable then clientUnreliable else clientReliable
	enqueueToQueues(targetQueues, packetDef, data, Channel.isReady(), nil)
end

@native
function OutgoingQueue.clientSendImmediate<T>(packetDef: Types.PacketHandle<T>, data: T)
	if not isInitialized then
		OutgoingQueue.init()
	end
	const buf, insts = buildImmediateBuffer(packetDef, data)
	fireServerFlush(packetDef.packetType == "Unreliable", buf, insts)
end

@native
function OutgoingQueue.serverEnqueue<T>(player: Player, packetDef: Types.PacketHandle<T>, data: T)
	if not isPlayerActive(player) then
		return
	end
	if not isInitialized then
		OutgoingQueue.init()
	end

	const isUnreliable = packetDef.packetType == "Unreliable"
	const pQueues = if isUnreliable
		then getPlayerQueues(playerUnreliable, player)
		else getPlayerQueues(playerReliable, player)
	enqueueToQueues(pQueues, packetDef, data, true, player)
	markPlayerDirty(player, isUnreliable)
end

@native
function OutgoingQueue.serverEnqueueList<T>(players: { Player }, packetDef: Types.PacketHandle<T>, data: T)
	const count = #players
	if count == 0 then
		return
	end
	if count == 1 then
		OutgoingQueue.serverEnqueue(players[1], packetDef, data)
		return
	end
	if not isInitialized then
		OutgoingQueue.init()
	end
	if packetDef.packetType ~= "Reliable" and packetDef.packetType ~= "Unreliable" then
		error(`Packet '{packetDef.name}' has type '{packetDef.packetType}' and cannot be sent as an event`)
	end

	local tempInstances: { Instance } = {}
	InstanceCodec.setOutgoingInstances(tempInstances)
	const ok, scratchOrErr, payloadLen = pcall(serializeToScratch, packetDef, data)
	InstanceCodec.setOutgoingInstances(nil)
	if not ok then
		error(scratchOrErr)
	end

	if #tempInstances > 0 then
		for _, player in players do
			if isPlayerActive(player) then
				OutgoingQueue.serverEnqueue(player, packetDef, data)
			end
		end
		return
	end

	const scratchRaw = scratchOrErr :: buffer
	const isUnreliable = packetDef.packetType == "Unreliable"
	const maxLimit = if isUnreliable then Constants.MAX_UNRELIABLE_BYTES else Constants.MAX_PACKET_SIZE
	const priorityIndex = packetDef.priorityIndex
	const packetTotal = Constants.HEADER_SIZE + payloadLen
	if packetTotal > maxLimit then
		error(`Packet '{packetDef.name}' ({packetTotal} bytes) exceeds limit ({maxLimit} bytes)`)
	end

	const playerDict = if isUnreliable then playerUnreliable else playerReliable
	for _, player in players do
		if isPlayerActive(player) then
			const pQueues = getPlayerQueues(playerDict, player)
			const totalQueued = pQueues.totalSize
			if totalQueued > 0 and totalQueued + packetTotal > maxLimit then
				const flushed, flushedInst = flushPriorityQueues(pQueues)
				if flushed ~= nil then
					fireClientFlush(player, isUnreliable, flushed, flushedInst)
				end
			end

			writeSerializedToBuffer(pQueues, priorityIndex, packetDef.id, scratchRaw, payloadLen)
			markPlayerDirty(player, isUnreliable)
		end
	end
end

@native
function OutgoingQueue.serverBroadcast<T>(packetDef: Types.PacketHandle<T>, data: T)
	if not isInitialized then
		OutgoingQueue.init()
	end

	const isUnreliable = packetDef.packetType == "Unreliable"
	const targetQueues = if isUnreliable then broadcastUnreliable else broadcastReliable
	enqueueToQueues(targetQueues, packetDef, data, true, nil)
end

@native
function OutgoingQueue.serverBroadcastExcept<T>(excludedPlayer: Player, packetDef: Types.PacketHandle<T>, data: T)
	if not isInitialized then
		OutgoingQueue.init()
	end
	const allPlayers = Players:GetPlayers()
	if #allPlayers == 0 or (#allPlayers == 1 and allPlayers[1] == excludedPlayer) then
		return
	end

	const recipients: { Player } = {}
	for _, player in allPlayers do
		if player ~= excludedPlayer and isPlayerActive(player) then
			table.insert(recipients, player)
		end
	end

	if #recipients > 0 then
		OutgoingQueue.serverEnqueueList(recipients, packetDef, data)
	end
end

@native
function OutgoingQueue.serverSendImmediate<T>(player: Player, packetDef: Types.PacketHandle<T>, data: T)
	if not isPlayerActive(player) then
		return
	end
	if not isInitialized then
		OutgoingQueue.init()
	end
	const buf, insts = buildImmediateBuffer(packetDef, data)
	fireClientFlush(player, packetDef.packetType == "Unreliable", buf, insts)
end

@native
function OutgoingQueue.serverSendImmediateList<T>(players: { Player }, packetDef: Types.PacketHandle<T>, data: T)
	if #players == 0 then
		return
	end
	if not isInitialized then
		OutgoingQueue.init()
	end
	const buf, insts = buildImmediateBuffer(packetDef, data)
	const isUnreliable = packetDef.packetType == "Unreliable"
	for _, player in players do
		if isPlayerActive(player) then
			fireClientFlush(player, isUnreliable, buf, insts)
		end
	end
end

@native
function OutgoingQueue.serverBroadcastImmediate<T>(packetDef: Types.PacketHandle<T>, data: T)
	if not isInitialized then
		OutgoingQueue.init()
	end
	const buf, insts = buildImmediateBuffer(packetDef, data)
	fireAllClientsFlush(packetDef.packetType == "Unreliable", buf, insts)
end

if isServer then
	OutgoingQueue.init()
end

return OutgoingQueue
