--!strict

const Types = require(script.Parent.Parent.Types)

export type PacketType = Types.PacketType
export type PacketPriority = Types.PacketPriority
export type PacketDefinition<T> = Types.PacketDefinition<T>
export type NetworkBindings = Types.NetworkBindings

local networkBindings: NetworkBindings? = nil

const function priorityToIndex(priority: PacketPriority?): (PacketPriority, number)
	if priority == "Max" then
		return "Max", 4
	elseif priority == "High" then
		return "High", 3
	elseif priority == "Low" then
		return "Low", 1
	else
		return "Medium", 2
	end
end

const function requireBindings(): NetworkBindings
	if networkBindings == nil then
		error("[Burn] Network bindings not initialized; require Burn root first")
	end
	return networkBindings
end

local PacketMethods = {}
PacketMethods.__index = PacketMethods

function PacketMethods.send<T>(self: Types.PacketDefinition<T>, ...: unknown)
	const bindings = requireBindings()
	if select("#", ...) >= 2 then
		const target, data = ...
		bindings.send(target :: Player | { Player }, self, data :: T)
	else
		const data = ...
		bindings.send(self, data :: T)
	end
end

function PacketMethods.sendImmediate<T>(self: Types.PacketDefinition<T>, ...: unknown)
	const bindings = requireBindings()
	if select("#", ...) >= 2 then
		const target, data = ...
		bindings.sendImmediate(target :: Player | { Player }, self, data :: T)
	else
		const data = ...
		bindings.sendImmediate(self, data :: T)
	end
end

function PacketMethods.broadcast<T>(self: Types.PacketDefinition<T>, data: T)
	requireBindings().broadcast(self, data)
end

function PacketMethods.broadcastExcept<T>(self: Types.PacketDefinition<T>, excludedPlayer: Player, data: T)
	requireBindings().broadcastExcept(excludedPlayer, self, data)
end

function PacketMethods.broadcastImmediate<T>(self: Types.PacketDefinition<T>, data: T)
	requireBindings().broadcastImmediate(self, data)
end

function PacketMethods.on<T>(
	self: Types.PacketDefinition<T>,
	listener: ((T) -> ()) | ((Player, T) -> ())
): Types.Connection
	return requireBindings().on(self, listener :: (Player, T) -> ())
end

function PacketMethods.once<T>(
	self: Types.PacketDefinition<T>,
	listener: ((T) -> ()) | ((Player, T) -> ())
): Types.Connection
	return requireBindings().once(self, listener :: (Player, T) -> ())
end

function PacketMethods.wait<T>(self: Types.PacketDefinition<T>): (Player?, T)
	return requireBindings().wait(self)
end

function PacketMethods.invoke<T, Res>(self: Types.PacketDefinition<T>, responseSchema: Types.TypeDescriptor<Res>, data: T): Res?
	return requireBindings().invoke(self, responseSchema, data)
end

function PacketMethods.handleRequest<T, Res>(
	self: Types.PacketDefinition<T>,
	responseSchema: Types.TypeDescriptor<Res>,
	handler: (Player, T) -> Res
)
	requireBindings().handleRequest(self, responseSchema, handler)
end

const function definePacket<D>(
	id: number,
	name: string,
	packetType: PacketType,
	schema: D & Types.AnyTypeDescriptor,
	priority: PacketPriority?
): PacketDefinition<Types.InferType<D>>
	type T = Types.InferType<D>

	assert(typeof(id) == "number" and id % 1 == 0, "Packet ID must be an integer")
	assert(typeof(name) == "string" and #name > 0, "Packet name must be a non-empty string")
	const resolvedPacketType: PacketType = packetType
	assert(
		packetType == "Reliable" or packetType == "Unreliable" or packetType == "Request",
		"Invalid packetType; must be 'Reliable', 'Unreliable', or 'Request'"
	)
	const schemaDesc = schema :: Types.AnyTypeDescriptor
	assert(
		typeof(schemaDesc) == "table"
			and typeof(schemaDesc.write) == "function"
			and typeof(schemaDesc.read) == "function"
			and typeof(schemaDesc.skip) == "function",
		"Invalid schema; must have write, read, and skip functions"
	)

	const resolvedPriority, priorityIndex = priorityToIndex(priority)

	return table.freeze(setmetatable({
		id = id,
		name = name,
		packetType = resolvedPacketType,
		priority = resolvedPriority,
		priorityIndex = priorityIndex,
		schema = schemaDesc :: Types.TypeDescriptor<T>,
	}, PacketMethods)) :: PacketDefinition<T>
end

local ExportDefinition = setmetatable({
	setNetworkBindings = function(bindings: NetworkBindings)
		networkBindings = bindings
	end,
}, {
	__call = function<D>(
		_self: unknown,
		id: number,
		name: string,
		packetType: PacketType,
		schema: D & Types.AnyTypeDescriptor,
		priority: PacketPriority?
	): PacketDefinition<Types.InferType<D>>
		return definePacket(id, name, packetType, schema, priority)
	end,
})

return ExportDefinition
