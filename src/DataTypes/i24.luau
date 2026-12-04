--!strict

const Types = require(script.Parent.Parent.Types)

@native
const function write(buf: buffer, offset: number, value: number): number
	buffer.writeu16(buf, offset, bit32.band(value, 0xFFFF))
	buffer.writei8(buf, offset + 2, bit32.arshift(value, 16))
	return offset + 3
end

@native
const function read(buf: buffer, offset: number): (number, number)
	const bufLen = buffer.len(buf)
	if offset + 3 > bufLen then
		error(`[Burn] Buffer underflow: cannot read i24 at offset {offset} (bufLen {bufLen})`)
	end
	const low = buffer.readu16(buf, offset)
	const high = buffer.readi8(buf, offset + 2)
	return low + high * 65536, offset + 3
end

@native
const function skip(_buf: buffer, offset: number): number
	return offset + 3
end

const descriptor: Types.TypeDescriptor<number> = table.freeze({
	size = 3,
	write = write,
	read = read,
	skip = skip,
})

return descriptor
