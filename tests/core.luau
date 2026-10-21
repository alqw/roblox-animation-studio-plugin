local fs = require('@lune/fs')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local loaded = {}
local function module(name)
	if loaded[name] then
		return loaded[name]
	end
	local env = {
		script = { Parent = setmetatable({}, {
			__index = function(_, k)
				return k
			end,
		}) },
		require = module,
	}
	for _, key in { 'Vector2', 'Vector3', 'CFrame', 'Color3', 'UDim', 'UDim2', 'NumberRange', 'Enum' } do
		env[key] = roblox[key]
	end
	local source = fs.readFile('roblox/runtime/' .. name .. '.luau')
	local result = luau.load(source, { debugName = name, environment = env })()
	loaded[name] = result
	return result
end
local Curve, Value, Evaluate, Schema, Signal =
	module('Curve'), module('Value'), module('Evaluate'), module('Schema'), module('Signal')
local count = 0
local function close(a, b, tolerance)
	count += 1
	assert(math.abs(a - b) < (tolerance or 1e-5), string.format('%g != %g', a, b))
end
for _, u in { 0, 0.001, 0.1, 0.5, 0.9, 0.999, 1 } do
	local v, s = Curve.segment(0, 2, 2, 10, u * 2, 'Linear')
	close(v, 2 + 8 * u)
	close(s, 4)
end
local v, s = Curve.segment(0, 2, 2, 10, 1, 'Constant')
close(v, 2)
close(s, 0)
local previous = 0
local integral = 0
local n = 12000
local dt = 2 / n
for i = 0, n do
	local t = i * dt
	local value, velocity = Curve.segment(0, 0, 2, 10, t, 'Bezier', 0, 0, 0.8, 0.7)
	if i > 0 then
		integral += (previous + velocity) * 0.5 * dt
	end
	previous = velocity
	if i > 1 and i < n then
		local a = Curve.segment(0, 0, 2, 10, t - 1e-5, 'Bezier', 0, 0, 0.8, 0.7)
		local b = Curve.segment(0, 0, 2, 10, t + 1e-5, 'Bezier', 0, 0, 0.8, 0.7)
		close(velocity, (b - a) / 2e-5, 0.003)
	end
	assert(value >= -1e-8 and value <= 10 + 1e-8)
end
close(integral, 10, 0.0001)
local arc = Curve.arc({ 0, 0, 0 }, { 20, 8, -5 }, { -10, 10, 4 }, { 10, 0, 0 })
assert(arc.length > 20)
local previousPoint = Curve.atDistance(arc, 0)
local travelled = 0
for i = 1, 10000 do
	local p = Curve.atDistance(arc, arc.length * i / 10000)
	local sum = 0
	for c = 1, 3 do
		sum += (p[c] - previousPoint[c]) ^ 2
	end
	travelled += math.sqrt(sum)
	previousPoint = p
end
close(travelled, arc.length, 0.005)
local track = {
	valueType = 'CFrame',
	spatial = true,
	keys = {
		{
			id = 'a',
			time = 0,
			value = { 0, 0, 0, 0, 0, 0 },
			pathOut = { 20, 8, -5 },
			interpolation = 'Linear',
		},
		{ id = 'b', time = 2, value = { 10, 0, 0, 0, 360, 0 }, pathIn = { -20, 10, 4 } },
	},
}
for i = 1, 99 do
	local values, _, speed = Evaluate.components(track, 2 * i / 100)
	close(speed, arc.length / 2, 0.00001)
	close(values[5], 360 * i / 100)
end
assert(
	Evaluate.direction(track, 0).Magnitude > 0 and Evaluate.direction(track, 2).Magnitude > 0,
	'Path direction must remain defined at endpoints'
)
close(Curve.unwrap(-179, 179), 181)
close(Curve.unwrap(179, -179), -181)
local cf = roblox.CFrame.new(1, 2, 3) * roblox.CFrame.fromEulerAnglesXYZ(0.1, 0.2, 0.3)
local t, encoded = Value.encode(cf)
local restored = Value.decode(t, encoded)
close((restored.Position - cf.Position).Magnitude, 0)
close((restored.XVector - cf.XVector).Magnitude, 0)
for _, value in
	{
		true,
		'text',
		42,
		roblox.Vector3.new(1, 2, 3),
		roblox.Color3.new(0.1, 0.2, 0.3),
		roblox.UDim2.new(0.1, 12, 0.3, 14),
		roblox.NumberRange.new(2, 5),
		roblox.Enum.Material.Plastic,
	}
do
	local kind, e = Value.encode(value)
	local decoded = Value.decode(kind, e)
	assert(decoded == value, 'Value roundtrip ' .. kind)
end
local clip = Schema.clip('Test', 'test')
track.id = 'track'
track.kind = 'Property'
track.context = 'Client'
track.binding = 'object'
track.property = '$Transform'
clip.tracks = { track }
Schema.validate(clip)
track.keys[2].time = 0
assert(not pcall(Schema.validate, clip))
track.keys[2].time = 2
local signal = Signal.new()
local fired = 0
local connection = signal:Connect(function(v)
	fired += v
end)
signal:Fire(2)
connection:Disconnect()
signal:Fire(3)
close(fired, 2)
print(
	'Core passed: '
		.. count
		.. ' numerical assertions; arc length, speed integral, full turns, typed values, validation, signals'
)
