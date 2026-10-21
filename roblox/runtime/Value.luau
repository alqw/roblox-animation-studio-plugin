local Value = {}
Value.components = {
	number = { 'Value' },
	Vector2 = { 'X', 'Y' },
	Vector3 = { 'X', 'Y', 'Z' },
	Color3 = { 'R', 'G', 'B' },
	CFrame = { 'X', 'Y', 'Z', 'RX', 'RY', 'RZ' },
	UDim = { 'Scale', 'Offset' },
	UDim2 = { 'X Scale', 'X Offset', 'Y Scale', 'Y Offset' },
	NumberRange = { 'Min', 'Max' },
}
function Value.encode(v)
	local t = typeof(v)
	if t == 'number' then
		return t, { v }
	elseif t == 'Vector2' then
		return t, { v.X, v.Y }
	elseif t == 'Vector3' then
		return t, { v.X, v.Y, v.Z }
	elseif t == 'Color3' then
		return t, { v.R, v.G, v.B }
	elseif t == 'CFrame' then
		local x, y, z = v:ToEulerAnglesXYZ()
		return t, { v.X, v.Y, v.Z, math.deg(x), math.deg(y), math.deg(z) }
	elseif t == 'UDim' then
		return t, { v.Scale, v.Offset }
	elseif t == 'UDim2' then
		return t, { v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset }
	elseif t == 'NumberRange' then
		return t, { v.Min, v.Max }
	elseif t == 'EnumItem' then
		return t, { tostring(v.EnumType):gsub('^Enum%.', ''), v.Name }
	elseif t == 'boolean' or t == 'string' then
		return t, v
	end
	error('Unsupported animation value: ' .. t)
end
function Value.decode(t, v)
	if t == 'number' then
		return v[1]
	elseif t == 'Vector2' then
		return Vector2.new(v[1], v[2])
	elseif t == 'Vector3' then
		return Vector3.new(v[1], v[2], v[3])
	elseif t == 'Color3' then
		return Color3.new(math.clamp(v[1], 0, 1), math.clamp(v[2], 0, 1), math.clamp(v[3], 0, 1))
	elseif t == 'CFrame' then
		return CFrame.new(v[1], v[2], v[3])
			* CFrame.fromEulerAnglesXYZ(math.rad(v[4]), math.rad(v[5]), math.rad(v[6]))
	elseif t == 'UDim' then
		return UDim.new(v[1], v[2])
	elseif t == 'UDim2' then
		return UDim2.new(v[1], v[2], v[3], v[4])
	elseif t == 'NumberRange' then
		return NumberRange.new(math.min(v[1], v[2]), math.max(v[1], v[2]))
	elseif t == 'EnumItem' then
		return Enum[v[1]][v[2]]
	elseif t == 'boolean' or t == 'string' then
		return v
	end
	error('Unsupported value type: ' .. t)
end
function Value.copy(v)
	if type(v) ~= 'table' then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = Value.copy(x)
	end
	return out
end
function Value.finite(v)
	return type(v) == 'number' and v == v and math.abs(v) < 1e12
end
return Value
