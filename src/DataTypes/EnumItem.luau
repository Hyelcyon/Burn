--!strict

const Types = require(script.Parent.Parent.Types)

export type function ExtractEnumItem(GetItemsFn: type, Fallback: type)
	if GetItemsFn:is("function") then
		const rets = GetItemsFn:returns().head
		if rets and #rets > 0 and rets[1]:is("table") then
			const idx = rets[1]:indexer()
			if idx and not idx.readresult:is("any") then
				return idx.readresult
			end
		end
	end
	return Fallback
end

export type EnumDescriptor<E = Enum> = Types.TypeDescriptor<ExtractEnumItem<index<E, "GetEnumItems">, EnumItem>>

@native
const function skip(_buf: buffer, offset: number): number
	return offset + 2
end

const function createEnumItemDescriptor<E>(enumType: E & Enum): EnumDescriptor<E>
	type Item = ExtractEnumItem<index<E, "GetEnumItems">, EnumItem>
	const itemsByValue: { [number]: Item } = {}
	for _, rawItem in enumType:GetEnumItems() do
		const item = rawItem :: Item
		itemsByValue[(rawItem :: EnumItem).Value] = item
	end

	@native
	const function write(buf: buffer, offset: number, value: Item): number
		buffer.writeu16(buf, offset, (value :: EnumItem).Value)
		return offset + 2
	end

	@native
	const function read(buf: buffer, offset: number): (Item, number)
		const bufLen = buffer.len(buf)
		if offset + 2 > bufLen then
			error(`[Burn] Buffer underflow: cannot read EnumItem at offset {offset} (bufLen {bufLen})`)
		end
		const val = buffer.readu16(buf, offset)
		const item = itemsByValue[val]
		if item == nil then
			error(`[Burn] Invalid EnumItem value {val} at offset {offset}`)
		end
		return item, offset + 2
	end

	return table.freeze({
		size = 2,
		write = write,
		read = read,
		skip = skip,
	})
end

return createEnumItemDescriptor
