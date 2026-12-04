--!strict

const Types = require(script.Parent.Types)

const u8 = require(script.u8)
const u16 = require(script.u16)
const u24 = require(script.u24)
const u32 = require(script.u32)
const i8 = require(script.i8)
const i16 = require(script.i16)
const i24 = require(script.i24)
const i32 = require(script.i32)
const f32 = require(script.f32)
const f48 = require(script.f48)
const f64 = require(script.f64)
const boolean = require(script.boolean)
const str = require(script.string)
const buff = require(script.buffer)
const Vector2 = require(script.Vector2)
const Vector3 = require(script.Vector3)
const Color3 = require(script.Color3)
const color2 = require(script.color2)
const CFrame = require(script.CFrame)
const EnumItem = require(script.EnumItem)
const Instance = require(script.Instance)
const Array = require(script.Array)
const Map = require(script.Map)
const Struct = require(script.Struct)
const Optional = require(script.Optional)
const Auto = require(script.Auto)
const Bitfield = require(script.Bitfield)
const VarInt = require(script.VarInt)

export type StructDescriptor<F> = Struct.StructDescriptor<F>
export type InferStruct<F> = Struct.InferStruct<F>
export type BitfieldDescriptor<F> = Bitfield.BitfieldDescriptor<F>
export type InferBitfield<F> = Bitfield.InferBitfield<F>
export type ArrayDescriptor<T> = Array.ArrayDescriptor<T>
export type MapDescriptor<K, V> = Map.MapDescriptor<K, V>
export type OptionalDescriptor<T> = Optional.OptionalDescriptor<T>
export type EnumDescriptor<E> = EnumItem.EnumDescriptor<E>
export type InstanceDescriptor<T = Instance?> = Instance.InstanceDescriptor<T>

const DataTypes = table.freeze({
	u8 = u8 :: Types.TypeDescriptor<number>,
	u16 = u16 :: Types.TypeDescriptor<number>,
	u24 = u24 :: Types.TypeDescriptor<number>,
	u32 = u32 :: Types.TypeDescriptor<number>,
	i8 = i8 :: Types.TypeDescriptor<number>,
	i16 = i16 :: Types.TypeDescriptor<number>,
	i24 = i24 :: Types.TypeDescriptor<number>,
	i32 = i32 :: Types.TypeDescriptor<number>,
	f32 = f32 :: Types.TypeDescriptor<number>,
	f48 = f48 :: Types.TypeDescriptor<number>,
	f64 = f64 :: Types.TypeDescriptor<number>,
	boolean = boolean :: Types.TypeDescriptor<boolean>,
	string = str :: Types.TypeDescriptor<string>,
	buffer = buff :: Types.TypeDescriptor<buffer>,
	varu32 = VarInt.VarU32 :: Types.TypeDescriptor<number>,
	vari32 = VarInt.VarI32 :: Types.TypeDescriptor<number>,

	Vector2 = Vector2 :: Types.TypeDescriptor<Vector2>,
	Vector3 = Vector3 :: Types.TypeDescriptor<Vector3>,
	Color2 = color2 :: Types.TypeDescriptor<Color3>,
	Color3 = Color3 :: Types.TypeDescriptor<Color3>,
	CFrame = CFrame :: Types.TypeDescriptor<CFrame>,
	EnumItem = EnumItem,
	Instance = Instance :: InstanceDescriptor<Instance?>,

	Struct = Struct,
	Array = Array,
	Map = Map,
	Optional = Optional,
	Bitfield = Bitfield,
	Auto = Auto,

	U8 = u8 :: Types.TypeDescriptor<number>,
	U16 = u16 :: Types.TypeDescriptor<number>,
	U24 = u24 :: Types.TypeDescriptor<number>,
	U32 = u32 :: Types.TypeDescriptor<number>,
	I8 = i8 :: Types.TypeDescriptor<number>,
	I16 = i16 :: Types.TypeDescriptor<number>,
	I24 = i24 :: Types.TypeDescriptor<number>,
	I32 = i32 :: Types.TypeDescriptor<number>,
	F32 = f32 :: Types.TypeDescriptor<number>,
	F48 = f48 :: Types.TypeDescriptor<number>,
	F64 = f64 :: Types.TypeDescriptor<number>,
	Boolean = boolean :: Types.TypeDescriptor<boolean>,
	String = str :: Types.TypeDescriptor<string>,
	Buffer = buff :: Types.TypeDescriptor<buffer>,
	RawBuffer = buff :: Types.TypeDescriptor<buffer>,
	VarU32 = VarInt.VarU32 :: Types.TypeDescriptor<number>,
	VarI32 = VarInt.VarI32 :: Types.TypeDescriptor<number>,
	varint = VarInt.VarU32 :: Types.TypeDescriptor<number>,
	VarInt = VarInt,
	color2 = color2 :: Types.TypeDescriptor<Color3>,
	vector2 = Vector2 :: Types.TypeDescriptor<Vector2>,
	vector3 = Vector3 :: Types.TypeDescriptor<Vector3>,
	color3 = Color3 :: Types.TypeDescriptor<Color3>,
	cframe = CFrame :: Types.TypeDescriptor<CFrame>,
	enumItem = EnumItem,
	instance = Instance :: InstanceDescriptor<Instance?>,
	struct = Struct,
	array = Array,
	map = Map,
	optional = Optional,
	bitfield = Bitfield,
	auto = Auto,
})

export type DataTypes = typeof(DataTypes)

return DataTypes
