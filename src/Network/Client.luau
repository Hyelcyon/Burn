--!strict

const RunService = game:GetService("RunService")

const Constants = require(script.Parent.Parent.Constants)
const Types = require(script.Parent.Parent.Types)
const Registry = require(script.Parent.Parent.Packet.Registry)
const ByteBuffer = require(script.Parent.Parent.Buffer.ByteBuffer)
const Channel = require(script.Parent.Channel)
const OutgoingQueue = require(script.Parent.OutgoingQueue)
const InstanceCodec = require(script.Parent.Parent.DataTypes.Instance)

export type Connection = Types.Connection

type ListenerNode = {
	callback: ((unknown) -> ())?,
	connected: boolean,
	next: ListenerNode?,
	prev: ListenerNode?,
}

const Client = {}

local listenerHeads: { [number]: ListenerNode? } = {}
local listenerTails: { [number]: ListenerNode? } = {}
local isListening = false

const packetsById = Registry.rawById

@native
const function decodeAndDispatch(rawBuf: buffer, rawInstances: { Instance }?, expectedType: Types.PacketType)
	local offset = 0
	const bufLen = buffer.len(rawBuf)
	InstanceCodec.setIncomingInstances(rawInstances)

	while offset + Constants.HEADER_SIZE <= bufLen do
		const packetId = buffer.readu8(rawBuf, offset)
		const payloadLen = buffer.readu16(rawBuf, offset + 1)
		const payloadStart = offset + Constants.HEADER_SIZE
		const nextOffset = payloadStart + payloadLen

		if nextOffset > bufLen then
			break
		end

		local current = listenerHeads[packetId]
		if current ~= nil then
			const packetDef = packetsById[packetId]
			if packetDef ~= nil and packetDef.packetType == expectedType then
				const fixedSize = packetDef.schema.size
				if typeof(fixedSize) == "number" and payloadLen ~= fixedSize then
					offset = nextOffset
					continue
				end

				local success: boolean, res1: unknown, res2: unknown =
					pcall(packetDef.schema.read, rawBuf, payloadStart)
				if not success then
					warn(`[Burn] Failed to decode incoming packet '{packetDef.name}' (id {packetId}): {res1}`)
					offset = nextOffset
					continue
				end

				const data = res1
				const readEndOffset = res2

				if typeof(readEndOffset) == "number" and readEndOffset ~= nextOffset then
					warn(
						`[Burn] Packet '{packetDef.name}' payload desync: read end {readEndOffset}, expected {nextOffset}`
					)
					offset = nextOffset
					continue
				end

				while current ~= nil do
					if current.connected and current.callback ~= nil then
						task.spawn(current.callback, data)
					end
					current = current.next
				end
			end
		end

		offset = nextOffset
	end

	InstanceCodec.setIncomingInstances(nil)
end

const function ensureListening()
	if isListening then
		return
	end
	isListening = true

	if not RunService:IsClient() then
		return
	end

	Channel.onReady(function()
		Channel.getReliableEvent().OnClientEvent:Connect(function(rawBuf, rawInstances)
			if typeof(rawBuf) == "buffer" then
				const instances = if typeof(rawInstances) == "table" and #rawInstances <= 65535
					then rawInstances
					else nil
				decodeAndDispatch(rawBuf, instances, "Reliable")
			end
		end)

		Channel.getUnreliableEvent().OnClientEvent:Connect(function(rawBuf, rawInstances)
			if typeof(rawBuf) == "buffer" then
				const instances = if typeof(rawInstances) == "table" and #rawInstances <= 65535
					then rawInstances
					else nil
				decodeAndDispatch(rawBuf, instances, "Unreliable")
			end
		end)
	end)
end

function Client.send<P>(packetDef: P & Types.ErasedPacketDefinition, data: Types.InferType<P>)
	OutgoingQueue.clientEnqueue(packetDef :: Types.PacketHandle<Types.InferType<P>>, data)
end

function Client.sendImmediate<P>(packetDef: P & Types.ErasedPacketDefinition, data: Types.InferType<P>)
	OutgoingQueue.clientSendImmediate(packetDef :: Types.PacketHandle<Types.InferType<P>>, data)
end

function Client.on<P>(packetDef: P & Types.ErasedPacketDefinition, listener: (Types.InferType<P>) -> ()): Connection
	const def: Types.ErasedPacketDefinition = packetDef
	if def.packetType ~= "Reliable" and def.packetType ~= "Unreliable" then
		error(`Cannot register event listener for Request packet '{def.name}'`)
	end

	const packetId = def.id
	const node: ListenerNode = {
		callback = listener :: (unknown) -> (),
		connected = true,
		next = nil,
		prev = listenerTails[packetId],
	}

	const tail = listenerTails[packetId]
	if tail ~= nil then
		tail.next = node
		listenerTails[packetId] = node
	else
		listenerHeads[packetId] = node
		listenerTails[packetId] = node
	end

	ensureListening()

	const function disconnectFn(_self: Connection)
		if not node.connected then
			return
		end
		node.connected = false

		if node.prev ~= nil then
			node.prev.next = node.next
		else
			listenerHeads[packetId] = node.next
		end

		if node.next ~= nil then
			node.next.prev = node.prev
		else
			listenerTails[packetId] = node.prev
		end

		node.prev = nil
		node.next = nil
		node.callback = nil
	end

	return {
		disconnect = disconnectFn,
		Disconnect = disconnectFn,
	}
end

function Client.invoke<P, ResD>(
	packetDef: P & Types.ErasedPacketDefinition,
	responseSchema: ResD & Types.AnyTypeDescriptor,
	data: Types.InferType<P>
): Types.InferType<ResD>?
	type Req = Types.InferType<P>
	type Res = Types.InferType<ResD>
	const def: Types.ErasedPacketDefinition = packetDef
	if def.packetType ~= "Request" then
		error(`Client.invoke requires a packet with packetType == 'Request' (got '{def.packetType}')`)
	end

	local reqInstances: { Instance } = {}
	InstanceCodec.setOutgoingInstances(reqInstances)

	local reqBuf: buffer
	const schemaSize = def.schema.size
	const writeFn = def.schema.write :: (buf: buffer, offset: number, value: Req) -> number
	if typeof(schemaSize) == "number" then
		if schemaSize > Constants.MAX_PAYLOAD_SIZE then
			InstanceCodec.setOutgoingInstances(nil)
			error(`Request payload ({schemaSize} bytes) exceeds limit ({Constants.MAX_PAYLOAD_SIZE} bytes)`)
		end
		reqBuf = buffer.create(Constants.HEADER_SIZE + schemaSize)
		buffer.writeu8(reqBuf, 0, def.id)
		buffer.writeu16(reqBuf, 1, schemaSize)
		const writtenEnd = writeFn(reqBuf, Constants.HEADER_SIZE, data)
		if writtenEnd ~= Constants.HEADER_SIZE + schemaSize then
			InstanceCodec.setOutgoingInstances(nil)
			error(
				`[Burn] Fixed-size schema '{def.name}' wrote {writtenEnd - Constants.HEADER_SIZE} bytes, expected {schemaSize}`
			)
		end
	else
		const scratchRaw = ByteBuffer.getScratchRaw()
		const reqLen = writeFn(scratchRaw, 0, data)
		if reqLen < 0 or reqLen > Constants.MAX_PAYLOAD_SIZE then
			InstanceCodec.setOutgoingInstances(nil)
			error(`Request payload ({reqLen} bytes) exceeds limit ({Constants.MAX_PAYLOAD_SIZE} bytes)`)
		end

		reqBuf = buffer.create(Constants.HEADER_SIZE + reqLen)
		buffer.writeu8(reqBuf, 0, def.id)
		buffer.writeu16(reqBuf, 1, reqLen)
		if reqLen > 0 then
			buffer.copy(reqBuf, Constants.HEADER_SIZE, scratchRaw, 0, reqLen)
		end
	end

	InstanceCodec.setOutgoingInstances(nil)

	const reqFn = Channel.getRequestFunction()
	const invokeOk, resBuf, resInstances =
		pcall(reqFn.InvokeServer, reqFn, reqBuf, if #reqInstances > 0 then reqInstances else nil)
	if not invokeOk or typeof(resBuf) ~= "buffer" then
		return nil
	end

	const resBufLen = buffer.len(resBuf)
	if resBufLen < Constants.HEADER_SIZE then
		return nil
	end

	const resPacketId = buffer.readu8(resBuf, 0)
	const resPayloadLen = buffer.readu16(resBuf, 1)
	const expectedEnd = Constants.HEADER_SIZE + resPayloadLen
	if resPacketId ~= def.id or expectedEnd ~= resBufLen then
		return nil
	end

	const incomingInstances = if typeof(resInstances) == "table" and #resInstances <= 65535 then resInstances else nil
	InstanceCodec.setIncomingInstances(incomingInstances)
	const responseDesc = responseSchema :: Types.AnyTypeDescriptor
	const readOk, res1, res2 = pcall(responseDesc.read, resBuf, Constants.HEADER_SIZE)
	InstanceCodec.setIncomingInstances(nil)
	if not readOk then
		return nil
	end

	const resData = res1
	const readEndOffset = res2
	if typeof(readEndOffset) == "number" and readEndOffset ~= expectedEnd then
		return nil
	end

	return resData :: Res
end

if RunService:IsClient() then
	ensureListening()
end

return Client
