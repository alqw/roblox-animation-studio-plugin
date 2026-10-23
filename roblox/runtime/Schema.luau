local Value = require(script.Parent.Value)
local Schema = { VERSION = 1 }
local kinds = { Property = true, CameraCut = true, Sound = true, Event = true, Animation = true }
function Schema.validate(clip)
	assert(type(clip) == 'table' and clip.version == 1, 'Unsupported clip format')
	assert(type(clip.name) == 'string' and #clip.name > 0, 'Clip needs a name')
	assert(
		Value.finite(clip.duration) and clip.duration > 0 and clip.duration <= 86400,
		'Duration must be 0–86400 seconds'
	)
	assert(Value.finite(clip.fps) and clip.fps >= 1 and clip.fps <= 240, 'FPS must be 1–240')
	assert(type(clip.tracks) == 'table', 'Missing tracks')
	local ids = {}
	for _, track in clip.tracks do
		assert(type(track.id) == 'string' and not ids[track.id], 'Duplicate or missing track ID')
		ids[track.id] = true
		assert(kinds[track.kind], 'Unsupported track kind')
		assert(
			track.context == 'Client' or track.context == 'Server' or track.context == 'Both',
			'Invalid context'
		)
		assert(type(track.keys) == 'table', 'Missing keys')
		if track.kind == 'Property' then
			assert(
				Value.components[track.valueType]
					or track.valueType == 'boolean'
					or track.valueType == 'string'
					or track.valueType == 'EnumItem',
				'Unsupported property type'
			)
			assert(
				type(track.binding) == 'string' and type(track.property) == 'string',
				'Missing property binding'
			)
		end
		local last = -math.huge
		local keyIds = {}
		for _, key in track.keys do
			assert(Value.finite(key.time) and key.time >= 0 and key.time <= clip.duration, 'Key outside clip')
			assert(key.time > last, 'Keys must have distinct increasing times')
			last = key.time
			assert(type(key.id) == 'string' and not keyIds[key.id], 'Duplicate or missing key ID')
			keyIds[key.id] = true
			if track.kind == 'Animation' and key.loop ~= nil then
				assert(type(key.loop) == 'boolean', 'Animation loop must be a boolean')
			end
			if track.kind == 'Property' and Value.components[track.valueType] then
				assert(
					type(key.value) == 'table' and #key.value == #Value.components[track.valueType],
					'Wrong component count'
				)
				for _, v in key.value do
					assert(Value.finite(v), 'Non-finite key value')
				end
				for _, field in { 'inSlope', 'outSlope', 'pathIn', 'pathOut' } do
					if key[field] then
						for _, v in key[field] do
							assert(Value.finite(v), 'Non-finite curve handle')
						end
					end
				end
				for _, field in { 'inInfluence', 'outInfluence', 'pathInSpeed', 'pathOutSpeed' } do
					if key[field] ~= nil then
						assert(Value.finite(key[field]), 'Invalid velocity/influence')
					end
				end
			end
		end
	end
	return clip
end
function Schema.clip(name, id)
	return { version = 1, id = id, name = name, duration = 5, fps = 30, loop = false, tracks = {} }
end
function Schema.insert(track, key)
	for i, old in track.keys do
		if math.abs(old.time - key.time) < 1e-6 then
			key.id = old.id
			track.keys[i] = key
			return key
		end
	end
	table.insert(track.keys, key)
	table.sort(track.keys, function(a, b)
		return a.time < b.time
	end)
	return key
end
return Schema
