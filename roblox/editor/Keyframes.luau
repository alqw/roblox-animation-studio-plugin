-- All graph controls, menu commands and easing use these same operations.
local Value = require(script.Parent.AnimationStudio.Value)
local Evaluate = require(script.Parent.AnimationStudio.Evaluate)
local Keyframes = {}
Keyframes.presets = {
	{ id = 'Linear', name = 'Linear · constant speed', mode = 'Linear' },
	{ id = 'Hold', name = 'Constant · hold, then jump', mode = 'Constant' },
	{ id = 'Smooth', name = 'Smooth · Easy Ease', points = { 1 / 3, 0, 2 / 3, 1 } },
	{ id = 'Strong', name = 'Strong · peak in the middle', points = { 0.5, 0, 0.5, 1 } },
	{ id = 'EaseIn', name = 'Ease In · accelerate', points = { 0.42, 0, 1 - 1 / 3, 2 / 3 } },
	{ id = 'EaseOut', name = 'Ease Out · decelerate', points = { 1 / 3, 1 / 3, 0.58, 1 } },
	{ id = 'Sine', name = 'Sine · soft ease in/out', points = { 0.3642, 0, 0.6358, 1 } },
	{ id = 'QuadIn', name = 'Quadratic · ease in', points = { 1 / 3, 0, 2 / 3, 1 / 3 } },
	{ id = 'QuadOut', name = 'Quadratic · ease out', points = { 1 / 3, 2 / 3, 2 / 3, 1 } },
	{ id = 'CubicIn', name = 'Cubic · ease in', points = { 1 / 3, 0, 2 / 3, 0 } },
	{ id = 'CubicOut', name = 'Cubic · ease out', points = { 1 / 3, 1, 2 / 3, 1 } },
}
function Keyframes.numeric(track)
	return track.kind == 'Property' and Value.components[track.valueType] ~= nil
end
function Keyframes.index(track, key)
	return table.find(track.keys, key)
end
function Keyframes.velocity(track, key, side, component)
	local i = Keyframes.index(track, key)
	local segment = if side == 'in' then i - 1 else i
	if segment < 1 or segment >= #track.keys then
		return 0
	end
	local _, speeds, total = Evaluate.components(track, key.time, segment)
	return if component == 0 then total or 0 else speeds[component] or 0
end
-- Derive icons from the curve, including the incoming segment of the last key.
-- No UI-only flags are saved, so old clips and Undo show the same shapes.
function Keyframes.shape(track, key)
	if not Keyframes.numeric(track) then
		return 'Constant'
	end
	local i = Keyframes.index(track, key)
	local solo = #track.keys == 1
	local incoming = i > 1 and track.keys[i - 1].interpolation == 'Bezier'
	local outgoing = i < #track.keys and key.interpolation == 'Bezier'
	if solo and key.interpolation == 'Bezier' then
		incoming, outgoing = key.inSlope ~= nil, key.outSlope ~= nil
	end
	local function stopped(side, bezier)
		if not bezier then
			return false
		end
		local speeds, total
		if solo then
			speeds = key[side .. 'Slope']
			total = key[side == 'in' and 'pathInSpeed' or 'pathOutSpeed']
		else
			local _
			_, speeds, total = Evaluate.components(track, key.time, side == 'in' and i - 1 or i)
		end
		if track.spatial and math.abs(total or 0) > 1e-6 then
			return false
		end
		for _, speed in speeds do
			if math.abs(speed) > 1e-6 then
				return false
			end
		end
		return true
	end
	local easeIn, easeOut = stopped('in', incoming), stopped('out', outgoing)
	if (easeIn and easeOut) or (i == 1 and easeOut) or (i == #track.keys and easeIn) then
		return 'EaseBoth'
	elseif easeIn then
		return 'EaseIn'
	elseif easeOut then
		return 'EaseOut'
	elseif incoming or outgoing or key.interpolation == 'Bezier' then
		return 'Bezier'
	end
	return key.interpolation == 'Constant' and 'Constant' or 'Linear'
end
function Keyframes.freeze(track, key)
	if key.handleMode ~= 'Auto' then
		return
	end
	local incoming, outgoing = {}, {}
	for c = 1, #Value.components[track.valueType] do
		incoming[c] = Keyframes.velocity(track, key, 'in', c)
		outgoing[c] = Keyframes.velocity(track, key, 'out', c)
	end
	key.inSlope, key.outSlope = incoming, outgoing
	key.handleMode = 'Free'
end
-- Clamp the dragged handle against its neighbour instead of moving that neighbour.
function Keyframes.dragInfluence(track, key, side, requested, linked)
	local i, limit = Keyframes.index(track, key), 1
	for _, target in if linked then { 'in', 'out' } else { side } do
		local other = track.keys[i + (target == 'in' and -1 or 1)]
		if other then
			local opposite = target == 'in' and 'out' or 'in'
			limit = math.min(limit, 1 - math.clamp(other[opposite .. 'Influence'] or 1 / 3, 0, 1))
		end
	end
	return math.clamp(requested, 0, math.max(0, limit))
end
function Keyframes.presetSegments(track, selected)
	local segments = {}
	if not Keyframes.numeric(track) or #track.keys < 2 then
		return segments
	end
	local first, last
	for i, key in track.keys do
		if selected[key.id] then
			first, last = first or i, i
		end
	end
	if first then
		if first == last then
			first = math.min(first, #track.keys - 1)
			last = first + 1
		end
		for i = first, last - 1 do
			table.insert(segments, i)
		end
	end
	return segments
end
function Keyframes.preset(track, selected, id)
	local preset
	for _, item in Keyframes.presets do
		if item.id == id then
			preset = item
			break
		end
	end
	assert(preset, 'Unknown curve preset: ' .. tostring(id))
	for _, i in Keyframes.presetSegments(track, selected) do
		local a, b = track.keys[i], track.keys[i + 1]
		Keyframes.freeze(track, a)
		Keyframes.freeze(track, b)
		if preset.mode then
			a.interpolation = preset.mode
		else
			Keyframes.bezier(track, i)
			local p = preset.points
			local startRate, endRate = p[2] / p[1], (1 - p[4]) / (1 - p[3])
			a.outInfluence, b.inInfluence = p[1], 1 - p[3]
			a.handleMode, b.handleMode = 'Free', 'Free'
			a.outSlope, b.inSlope = a.outSlope or {}, b.inSlope or {}
			for c = 1, #Value.components[track.valueType] do
				local secant = (b.value[c] - a.value[c]) / (b.time - a.time)
				a.outSlope[c], b.inSlope[c] = secant * startRate, secant * endRate
			end
			if track.spatial then
				local secant = Evaluate.arc(track, a, b).length / (b.time - a.time)
				a.pathOutSpeed, b.pathInSpeed = secant * startRate, secant * endRate
			end
		end
	end
end
function Keyframes.bezier(track, segment)
	local a, b = track.keys[segment], track.keys[segment + 1]
	if not a or not b or a.interpolation == 'Bezier' then
		return
	end
	-- Materialize both old endpoint velocities BEFORE changing the segment type.
	local _, sa, pa = Evaluate.components(track, a.time, segment)
	local _, sb, pb = Evaluate.components(track, b.time, segment)
	Keyframes.freeze(track, a)
	Keyframes.freeze(track, b)
	a.outSlope, b.inSlope = sa, sb
	if track.spatial then
		a.pathOutSpeed, b.pathInSpeed = pa or 0, pb or 0
	end
	a.interpolation = 'Bezier'
end
function Keyframes.setVelocity(track, key, side, component, speed, influence, linked)
	if component > #Value.components[track.valueType] or (component == 0 and not track.spatial) then
		return
	end
	local i = Keyframes.index(track, key)
	Keyframes.bezier(track, if side == 'in' then i - 1 else i)
	Keyframes.freeze(track, key)
	local other = if side == 'in' then 'out' else 'in'
	local link = if linked == nil then key.handleMode == 'Aligned' else linked
	if link then
		Keyframes.bezier(track, if other == 'in' then i - 1 else i)
	end
	key.handleMode = if link then 'Aligned' else 'Free'
	for _, target in if link then { side, other } else { side } do
		if speed ~= nil then
			if component == 0 then
				key[if target == 'in' then 'pathInSpeed' else 'pathOutSpeed'] = speed
			else
				key[target .. 'Slope'] = key[target .. 'Slope'] or {}
				key[target .. 'Slope'][component] = speed
			end
		end
		if influence ~= nil then
			local neighbor = track.keys[i + (target == 'in' and -1 or 1)]
			local opposite = if target == 'in' then 'out' else 'in'
			local requested = math.clamp(influence, 0, 1)
			key[target .. 'Influence'] = requested
			if neighbor and (neighbor[opposite .. 'Influence'] or 1 / 3) + requested > 1 then
				neighbor[opposite .. 'Influence'] = 1 - requested
			end
		end
	end
end
function Keyframes.ease(track, selected, which)
	if not Keyframes.numeric(track) then
		return
	end
	-- Convert all required segments first; the unselected endpoints keep their speed.
	for i, key in track.keys do
		if selected[key.id] then
			if which ~= 'Out' then
				Keyframes.bezier(track, i - 1)
			end
			if which ~= 'In' then
				Keyframes.bezier(track, i)
			end
		end
	end
	for _, key in track.keys do
		if selected[key.id] then
			if #track.keys == 1 then
				key.interpolation = 'Bezier'
			end
			for _, side in if which == 'Both' then { 'in', 'out' } else { string.lower(which) } do
				for c = 1, #Value.components[track.valueType] do
					Keyframes.setVelocity(track, key, side, c, 0, 1 / 3, false)
				end
				if track.spatial then
					Keyframes.setVelocity(track, key, side, 0, 0, 1 / 3, false)
				end
			end
		end
	end
end
return Keyframes
