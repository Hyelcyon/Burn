--!strict

const RunService = game:GetService("RunService")

const Types = require(script.Types)
const Constants = require(script.Constants)
const Buffer = require(script.Buffer)
const DataTypes = require(script.DataTypes)
const Packet = require(script.Packet)
const Network = require(script.Network)

export type TypeDescriptor<T> = Types.TypeDescriptor<T>
export type AnyTypeDescriptor = Types.AnyTypeDescriptor
export type ErasedTypeDescriptor = Types.ErasedTypeDescriptor
export type PacketType = Types.PacketType
export type PacketPriority = Types.PacketPriority
export type PacketOptions = Types.PacketOptions
export type PacketDefinition<T> = Types.PacketDefinition<T>
export type PacketHandle<T> = Types.PacketHandle<T>
export type AnyPacketDefinition = Types.AnyPacketDefinition
export type ErasedPacketDefinition = Types.ErasedPacketDefinition
export type Connection = Types.Connection
export type NetworkContext = Types.NetworkContext
export type ByteBuffer = Buffer.ByteBuffer
export type Cursor = Buffer.Cursor
export type StructDescriptor<F> = DataTypes.StructDescriptor<F>
export type InferStruct<F> = DataTypes.InferStruct<F>
export type BitfieldDescriptor<F> = DataTypes.BitfieldDescriptor<F>
export type InferBitfield<F> = DataTypes.InferBitfield<F>
export type ArrayDescriptor<T> = DataTypes.ArrayDescriptor<T>
export type MapDescriptor<K, V> = DataTypes.MapDescriptor<K, V>
export type OptionalDescriptor<T> = DataTypes.OptionalDescriptor<T>
export type EnumDescriptor<E> = DataTypes.EnumDescriptor<E>
export type InstanceDescriptor<T = Instance?> = DataTypes.InstanceDescriptor<T>
export type DataTypes = DataTypes.DataTypes
export type Infer<D> = Types.Infer<D>
export type TypeOf<D> = Types.TypeOf<D>
export type InferPacket<P> = Types.InferPacket<P>

const isServer = RunService:IsServer()
const isClient = RunService:IsClient()

export type ServerListener<T> = (Player, T) -> ()
export type ClientListener<T> = (T) -> ()
export type Listener<T> = ServerListener<T> | ClientListener<T>

const on: Types.OnDispatcher = (
	function(packet: Types.ErasedPacketDefinition, listener: unknown): Types.Connection
		if isServer then
			return Network.Server.on(packet, listener :: ServerListener<unknown>)
		else
			return Network.Client.on(packet, listener :: ClientListener<unknown>)
		end
	end
) :: Types.OnDispatcher

const once: Types.OnceDispatcher = (
	function(packet: Types.ErasedPacketDefinition, listener: unknown): Types.Connection
		if isServer then
			const serverListener = listener :: ServerListener<unknown>
			local conn: Types.Connection
			conn = Network.Server.on(packet, function(player: Player, data: unknown)
				conn:disconnect()
				serverListener(player, data)
			end)
			return conn
		else
			const clientListener = listener :: ClientListener<unknown>
			local conn: Types.Connection
			conn = Network.Client.on(packet, function(data: unknown)
				conn:disconnect()
				clientListener(data)
			end)
			return conn
		end
	end
) :: Types.OnceDispatcher

const function wait<P>(packet: P & Types.ErasedPacketDefinition): (Player?, Types.InferType<P>)
	const thread = coroutine.running()
	const handle: Types.ErasedPacketDefinition = packet
	if isServer then
		local conn: Types.Connection
		conn = Network.Server.on(handle, function(player: Player, data: unknown)
			conn:disconnect()
			if coroutine.status(thread) == "suspended" then
				task.spawn(thread, player, data)
			end
		end)
		local player: Player?, data: unknown = coroutine.yield()
		return player, data :: Types.InferType<P>
	else
		local conn: Types.Connection
		conn = Network.Client.on(handle, function(data: unknown)
			conn:disconnect()
			if coroutine.status(thread) == "suspended" then
				task.spawn(thread, data)
			end
		end)
		local data: unknown = coroutine.yield()
		return nil, data :: Types.InferType<P>
	end
end

const function dispatchSend(isImmediate: boolean, ...: unknown)
	const argCount = select("#", ...)
	if isServer then
		if argCount >= 3 then
			const target, packet, data = ...
			const handle = packet :: Types.ErasedPacketDefinition
			if isImmediate then
				Network.Server.sendImmediate(target :: Player | { Player }, handle, data)
			else
				Network.Server.send(target :: Player | { Player }, handle, data)
			end
		else
			const packet, data = ...
			const handle = packet :: Types.ErasedPacketDefinition
			if isImmediate then
				Network.Server.broadcastImmediate(handle, data)
			else
				Network.Server.broadcast(handle, data)
			end
		end
	else
		local packet: unknown
		local data: unknown
		if argCount >= 3 then
			local _ignored: unknown
			_ignored, packet, data = ...
		else
			packet, data = ...
		end
		const handle = packet :: Types.ErasedPacketDefinition
		if isImmediate then
			Network.Client.sendImmediate(handle, data)
		else
			Network.Client.send(handle, data)
		end
	end
end

const send: Types.SendDispatcher = (function(...: unknown)
	dispatchSend(false, ...)
end) :: Types.SendDispatcher

const sendImmediate: Types.SendImmediateDispatcher = (
	function(...: unknown)
		dispatchSend(true, ...)
	end
) :: Types.SendImmediateDispatcher

const broadcast: Types.BroadcastDispatcher = function<P>(
	packet: P & Types.ErasedPacketDefinition,
	data: Types.InferType<P>
)
	assert(isServer, "Burn.broadcast can only be called on the server")
	Network.Server.broadcast(packet, data)
end

const broadcastExcept: Types.BroadcastExceptDispatcher = function<P>(
	excludedPlayer: Player,
	packet: P & Types.ErasedPacketDefinition,
	data: Types.InferType<P>
)
	assert(isServer, "Burn.broadcastExcept can only be called on the server")
	Network.Server.broadcastExcept(excludedPlayer, packet, data)
end

const broadcastImmediate: Types.BroadcastImmediateDispatcher = function<P>(
	packet: P & Types.ErasedPacketDefinition,
	data: Types.InferType<P>
)
	assert(isServer, "Burn.broadcastImmediate can only be called on the server")
	Network.Server.broadcastImmediate(packet, data)
end

const invoke: Types.InvokeDispatcher = function<P, ResD>(
	packet: P & Types.ErasedPacketDefinition,
	responseSchema: ResD & Types.AnyTypeDescriptor,
	data: Types.InferType<P>
): Types.InferType<ResD>?
	assert(isClient, "Burn.invoke can only be called on the client")
	return Network.Client.invoke(packet, responseSchema, data)
end

const function handleRequest<P, ResD>(
	packet: P & Types.ErasedPacketDefinition,
	responseSchema: ResD & Types.AnyTypeDescriptor,
	handler: (Player, Types.InferType<P>) -> Types.InferType<ResD>
)
	assert(isServer, "Burn.handleRequest can only be called on the server")
	Network.Server.handleRequest(packet, responseSchema, handler)
end

const function definePacket<D>(
	name: string,
	packetType: Types.PacketType,
	schema: D & Types.AnyTypeDescriptor,
	optionsOrId: (number | PacketOptions | Types.PacketPriority)?,
	maybePriority: Types.PacketPriority?
): Types.PacketDefinition<Types.InferType<D>>
	return Packet.Registry.register(name, packetType, schema, optionsOrId, maybePriority)
end

Packet.Definition.setNetworkBindings({
	send = send,
	sendImmediate = sendImmediate,
	broadcast = broadcast,
	broadcastExcept = broadcastExcept,
	broadcastImmediate = broadcastImmediate,
	on = on,
	once = once,
	wait = wait,
	invoke = invoke,
	handleRequest = handleRequest,
})

const Burn = table.freeze({
	Types = DataTypes,

	u8 = DataTypes.u8,
	u16 = DataTypes.u16,
	u24 = DataTypes.u24,
	u32 = DataTypes.u32,
	i8 = DataTypes.i8,
	i16 = DataTypes.i16,
	i24 = DataTypes.i24,
	i32 = DataTypes.i32,
	f32 = DataTypes.f32,
	f48 = DataTypes.f48,
	f64 = DataTypes.f64,
	boolean = DataTypes.boolean,
	string = DataTypes.string,
	buffer = DataTypes.buffer,
	varu32 = DataTypes.varu32,
	vari32 = DataTypes.vari32,

	Vector2 = DataTypes.Vector2,
	Vector3 = DataTypes.Vector3,
	Color2 = DataTypes.Color2,
	Color3 = DataTypes.Color3,
	CFrame = DataTypes.CFrame,
	EnumItem = DataTypes.EnumItem,
	Instance = DataTypes.Instance,

	Struct = DataTypes.Struct,
	Array = DataTypes.Array,
	Map = DataTypes.Map,
	Optional = DataTypes.Optional,
	Bitfield = DataTypes.Bitfield,
	Auto = DataTypes.Auto,

	U8 = DataTypes.U8,
	U16 = DataTypes.U16,
	U24 = DataTypes.U24,
	U32 = DataTypes.U32,
	I8 = DataTypes.I8,
	I16 = DataTypes.I16,
	I24 = DataTypes.I24,
	I32 = DataTypes.I32,
	F32 = DataTypes.F32,
	F48 = DataTypes.F48,
	F64 = DataTypes.F64,
	Boolean = DataTypes.Boolean,
	String = DataTypes.String,
	Buffer = Buffer.ByteBuffer,
	RawBuffer = DataTypes.RawBuffer,
	VarU32 = DataTypes.VarU32,
	VarI32 = DataTypes.VarI32,
	varint = DataTypes.varint,
	VarInt = DataTypes.VarInt,
	color2 = DataTypes.color2,
	vector2 = DataTypes.vector2,
	vector3 = DataTypes.vector3,
	color3 = DataTypes.color3,
	cframe = DataTypes.cframe,
	enumItem = DataTypes.enumItem,
	instance = DataTypes.instance,
	struct = DataTypes.struct,
	array = DataTypes.array,
	map = DataTypes.map,
	optional = DataTypes.optional,
	bitfield = DataTypes.bitfield,
	auto = DataTypes.auto,

	definePacket = definePacket,
	getPacketById = Packet.Registry.getById,
	getPacketByName = Packet.Registry.getByName,

	on = on,
	once = once,
	wait = wait,
	send = send,
	sendImmediate = sendImmediate,
	broadcast = broadcast,
	broadcastExcept = broadcastExcept,
	broadcastImmediate = broadcastImmediate,
	invoke = invoke,
	handleRequest = handleRequest,

	Cursor = Buffer.Cursor,
	Server = Network.Server,
	Client = Network.Client,
	isServer = isServer,
	isClient = isClient,
	Constants = Constants,
})

export type Burn = typeof(Burn)

return Burn
