--!strict

export type TypeDescriptor<T> = {
	read size: number?,
	read write: (buf: buffer, offset: number, value: T) -> number,
	read read: (buf: buffer, offset: number) -> (T, number),
	read skip: (buf: buffer, offset: number) -> number,
}

export type AnyTypeDescriptor = {
	read size: number?,
	read write: (buf: buffer, offset: number, value: never) -> number,
	read read: (buf: buffer, offset: number) -> (unknown, number),
	read skip: (buf: buffer, offset: number) -> number,
}

export type ErasedTypeDescriptor = AnyTypeDescriptor

export type function InferType(D: type)
	if D:is("intersection") then
		for _, comp in D:components() do
			if comp:is("table") then
				local target = comp
				const schemaProp = comp:readproperty(types.singleton("schema"))
				if schemaProp and schemaProp:is("table") then
					target = schemaProp
				end
				const readProp = target:readproperty(types.singleton("read"))
				if readProp and readProp:is("function") then
					const rets = readProp:returns().head
					if rets and #rets > 0 then
						return rets[1]
					end
				end
			end
		end
		return D
	end

	if not D:is("table") then
		return D
	end

	local target = D
	const schemaProp = D:readproperty(types.singleton("schema"))
	if schemaProp and schemaProp:is("table") then
		target = schemaProp
	end

	const readProp = target:readproperty(types.singleton("read"))
	if readProp and readProp:is("function") then
		const rets = readProp:returns().head
		if rets and #rets > 0 then
			return rets[1]
		end
	end

	return D
end

export type Infer<D> = InferType<D>
export type TypeOf<D> = InferType<D>
export type InferPacket<P> = InferType<P>

export type PacketType = "Reliable" | "Unreliable" | "Request"

export type PacketPriority = "Low" | "Medium" | "High" | "Max"

export type PacketOptions = {
	id: number?,
	priority: PacketPriority?,
}

export type CovariantPacketHandle<T> = {
	read id: number,
	read name: string,
	read packetType: PacketType,
	read priority: PacketPriority,
	read priorityIndex: number,
	read schema: {
		read size: number?,
		read read: (buf: buffer, offset: number) -> (T, number),
		read skip: (buf: buffer, offset: number) -> number,
	},
}

export type PacketDefinition<T> = {
	read id: number,
	read name: string,
	read packetType: PacketType,
	read priority: PacketPriority,
	read priorityIndex: number,
	read schema: TypeDescriptor<T>,

	read send: ((self: CovariantPacketHandle<T>, target: Player | { Player }, data: T) -> ())
		& ((self: CovariantPacketHandle<T>, data: T) -> ()),
	read sendImmediate: ((self: CovariantPacketHandle<T>, target: Player | { Player }, data: T) -> ())
		& ((self: CovariantPacketHandle<T>, data: T) -> ()),
	read broadcast: (self: CovariantPacketHandle<T>, data: T) -> (),
	read broadcastExcept: (self: CovariantPacketHandle<T>, excludedPlayer: Player, data: T) -> (),
	read broadcastImmediate: (self: CovariantPacketHandle<T>, data: T) -> (),
	read on: ((self: CovariantPacketHandle<T>, listener: (Player, T) -> ()) -> Connection)
		& ((self: CovariantPacketHandle<T>, listener: (T) -> ()) -> Connection),
	read once: ((self: CovariantPacketHandle<T>, listener: (Player, T) -> ()) -> Connection)
		& ((self: CovariantPacketHandle<T>, listener: (T) -> ()) -> Connection),
	read wait: (self: CovariantPacketHandle<T>) -> (Player?, T),
	read invoke: <Res>(self: CovariantPacketHandle<T>, responseSchema: TypeDescriptor<Res>, data: T) -> Res?,
	read handleRequest: <Res>(
		self: CovariantPacketHandle<T>,
		responseSchema: TypeDescriptor<Res>,
		handler: (Player, T) -> Res
	) -> (),
}

export type AnyPacketDefinition = {
	read id: number,
	read name: string,
	read packetType: PacketType,
	read priority: PacketPriority,
	read priorityIndex: number,
	read schema: AnyTypeDescriptor,

	read send: (self: AnyPacketDefinition, targetOrData: unknown, maybeData: unknown?) -> (),
	read sendImmediate: (self: AnyPacketDefinition, targetOrData: unknown, maybeData: unknown?) -> (),
	read broadcast: (self: AnyPacketDefinition, data: unknown) -> (),
	read broadcastExcept: (self: AnyPacketDefinition, excludedPlayer: Player, data: unknown) -> (),
	read broadcastImmediate: (self: AnyPacketDefinition, data: unknown) -> (),
	read on: (self: AnyPacketDefinition, listener: (unknown, unknown?) -> ()) -> Connection,
	read once: (self: AnyPacketDefinition, listener: (unknown, unknown?) -> ()) -> Connection,
	read wait: (self: AnyPacketDefinition) -> ...unknown,
	read invoke: (self: AnyPacketDefinition, responseSchema: AnyTypeDescriptor, data: unknown) -> unknown,
	read handleRequest: (
		self: AnyPacketDefinition,
		responseSchema: AnyTypeDescriptor,
		handler: (unknown, unknown) -> unknown
	) -> (),
}

export type ErasedPacketDefinition = {
	read id: number,
	read name: string,
	read packetType: PacketType,
	read priority: PacketPriority,
	read priorityIndex: number,
	read schema: AnyTypeDescriptor,
}

export type PacketHandle<T> = {
	read id: number,
	read name: string,
	read packetType: PacketType,
	read priority: PacketPriority,
	read priorityIndex: number,
	read schema: TypeDescriptor<T>,
}

export type Connection = {
	disconnect: (self: Connection) -> (),
	Disconnect: (self: Connection) -> (),
}

export type NetworkContext = {
	instances: { Instance }?,
}

export type SendDispatcher =
	(<P>(target: Player | { Player }, packet: P & ErasedPacketDefinition, data: InferType<P>) -> ())
	& (<P>(packet: P & ErasedPacketDefinition, data: InferType<P>) -> ())

export type SendImmediateDispatcher =
	(<P>(target: Player | { Player }, packet: P & ErasedPacketDefinition, data: InferType<P>) -> ())
	& (<P>(packet: P & ErasedPacketDefinition, data: InferType<P>) -> ())

export type BroadcastDispatcher = <P>(packet: P & ErasedPacketDefinition, data: InferType<P>) -> ()

export type BroadcastExceptDispatcher = <P>(
	excludedPlayer: Player,
	packet: P & ErasedPacketDefinition,
	data: InferType<P>
) -> ()

export type BroadcastImmediateDispatcher = <P>(packet: P & ErasedPacketDefinition, data: InferType<P>) -> ()

export type OnDispatcher =
	(<P>(packet: P & ErasedPacketDefinition, listener: (Player, InferType<P>) -> ()) -> Connection)
	& (<P>(packet: P & ErasedPacketDefinition, listener: (InferType<P>) -> ()) -> Connection)

export type OnceDispatcher =
	(<P>(packet: P & ErasedPacketDefinition, listener: (Player, InferType<P>) -> ()) -> Connection)
	& (<P>(packet: P & ErasedPacketDefinition, listener: (InferType<P>) -> ()) -> Connection)

export type WaitDispatcher = <P>(packet: P & ErasedPacketDefinition) -> (Player?, InferType<P>)

export type InvokeDispatcher = <P, ResD>(
	packet: P & ErasedPacketDefinition,
	responseSchema: ResD & AnyTypeDescriptor,
	data: InferType<P>
) -> InferType<ResD>?

export type HandleRequestDispatcher = <P, ResD>(
	packet: P & ErasedPacketDefinition,
	responseSchema: ResD & AnyTypeDescriptor,
	handler: (Player, InferType<P>) -> InferType<ResD>
) -> ()

export type NetworkBindings = {
	read send: SendDispatcher,
	read sendImmediate: SendImmediateDispatcher,
	read broadcast: BroadcastDispatcher,
	read broadcastExcept: BroadcastExceptDispatcher,
	read broadcastImmediate: BroadcastImmediateDispatcher,
	read on: OnDispatcher,
	read once: OnceDispatcher,
	read wait: WaitDispatcher,
	read invoke: InvokeDispatcher,
	read handleRequest: HandleRequestDispatcher,
}

return nil
