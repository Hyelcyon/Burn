--!strict

const Definition = require(script.Definition)
const Registry = require(script.Registry)

export type PacketType = Definition.PacketType
export type PacketPriority = Definition.PacketPriority
export type PacketDefinition<T> = Definition.PacketDefinition<T>
export type PacketOptions = Registry.PacketOptions

return table.freeze({
	Definition = Definition,
	Registry = Registry,
})
