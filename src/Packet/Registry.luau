--!strict

const Constants = require(script.Parent.Parent.Constants)
const Types = require(script.Parent.Parent.Types)
const Definition = require(script.Parent.Definition)

export type PacketOptions = Types.PacketOptions

const Registry = {}

local packetsById: { [number]: Types.ErasedPacketDefinition } = {}
local packetsByName: { [string]: Types.ErasedPacketDefinition } = {}
local nextAutoId = 1

Registry.rawById = packetsById

function Registry.register<D>(
	name: string,
	packetType: Types.PacketType,
	schema: D & Types.AnyTypeDescriptor,
	optionsOrId: (number | PacketOptions | Types.PacketPriority)?,
	maybePriority: Types.PacketPriority?
): Types.PacketDefinition<Types.InferType<D>>
	if packetsByName[name] ~= nil then
		error(`Packet '{name}' is already registered`)
	end

	local explicitId: number?
	local priority: Types.PacketPriority? = maybePriority

	if typeof(optionsOrId) == "table" then
		explicitId = optionsOrId.id
		if optionsOrId.priority ~= nil then
			priority = optionsOrId.priority
		end
	elseif typeof(optionsOrId) == "number" then
		explicitId = optionsOrId
	elseif typeof(optionsOrId) == "string" then
		priority = optionsOrId :: Types.PacketPriority
	end

	local id: number
	if explicitId == nil then
		while packetsById[nextAutoId] ~= nil do
			nextAutoId += 1
		end
		if nextAutoId > Constants.MAX_PACKET_ID then
			error(`Maximum packet ID limit reached ({Constants.MAX_PACKET_ID})`)
		end
		id = nextAutoId
		nextAutoId += 1
	else
		assert(typeof(explicitId) == "number" and explicitId % 1 == 0, "Explicit packet ID must be an integer")
		assert(
			explicitId >= 0 and explicitId <= Constants.MAX_PACKET_ID,
			`Packet ID must be between 0 and {Constants.MAX_PACKET_ID}`
		)
		const existing = packetsById[explicitId]
		if existing ~= nil then
			error(`Packet ID {explicitId} is already in use by '{existing.name}'`)
		end
		id = explicitId
	end

	const def = Definition(id, name, packetType, schema, priority)
	packetsById[id] = def
	packetsByName[name] = def

	return def
end

function Registry.getById(id: number): Types.ErasedPacketDefinition?
	return packetsById[id]
end

function Registry.getByName(name: string): Types.ErasedPacketDefinition?
	return packetsByName[name]
end

function Registry.clear()
	table.clear(packetsById)
	table.clear(packetsByName)
	nextAutoId = 1
end

return Registry
