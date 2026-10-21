local Curve = require(script.Parent.Curve)
local Value = require(script.Parent.Value)
local Evaluate = {}
local cache = setmetatable({}, { __mode = 'k' })
function Evaluate.invalidate(track)
	if track then
		cache[track] = nil
	else
		cache = setmetatable({}, { __mode = 'k' })
	end
end
function Evaluate.arc(track, a, b)
	local entries = cache[track]
	if not entries then
		entries = {}
		cache[track] = entries
	end
	local arc = entries[a]
	if not arc then
		local p0, p1, p2, p3 = {}, {}, {}, {}
		for c = 1, 3 do
			p0[c] = a.value[c]
			p3[c] = b.value[c]
			p1[c] = p0[c] + (a.pathOut and a.pathOut[c] or (p3[c] - p0[c]) / 3)
			p2[c] = p3[c] + (b.pathIn and b.pathIn[c] or (p0[c] - p3[c]) / 3)
		end
		arc = Curve.arc(p0, p1, p2, p3)
		entries[a] = arc
	end
	return arc
end
-- segmentIndex gives exact one-sided derivatives at a key (graph/velocity editing).
function Evaluate.components(track, time, segmentIndex)
	local a, b = Curve.interval(track.keys, time)
	if segmentIndex then
		a, b = track.keys[segmentIndex], track.keys[segmentIndex + 1]
	end
	if not a then
		return nil
	end
	if not Value.components[track.valueType] then
		return a.value, {}
	end
	local values, speeds = {}, {}
	for c = 1, #Value.components[track.valueType] do
		values[c], speeds[c] = Curve.sample(track.keys, time, c, segmentIndex)
	end
	local totalSpeed
	if track.spatial and b and (track.valueType == 'CFrame' or track.valueType == 'Vector3') then
		local arc = Evaluate.arc(track, a, b)
		local s, v = Curve.segment(
			a.time,
			0,
			b.time,
			arc.length,
			time,
			a.interpolation,
			a.pathOutSpeed,
			b.pathInSpeed,
			a.outInfluence,
			b.inInfluence
		)
		if arc.length < 1e-8 then
			v = 0
		end
		-- Path distance can reverse, but must stay on this segment's geometry.
		local clamped = math.clamp(s, 0, arc.length)
		if clamped ~= s then
			v = 0
		end
		local p, u = Curve.atDistance(arc, clamped)
		local tangent = {}
		local magnitude = 0
		for c = 1, 3 do
			tangent[c] = Curve.derivative(arc.a[c], arc.b[c], arc.c[c], arc.d[c], u)
			magnitude += tangent[c] ^ 2
		end
		magnitude = math.sqrt(magnitude)
		for c = 1, 3 do
			values[c] = p[c]
			speeds[c] = if magnitude > 1e-8 then tangent[c] / magnitude * v else 0
		end
		totalSpeed = math.abs(v)
	elseif track.valueType == 'CFrame' or track.valueType == 'Vector3' then
		totalSpeed = math.sqrt(speeds[1] ^ 2 + speeds[2] ^ 2 + speeds[3] ^ 2)
	end
	return values, speeds, totalSpeed
end
function Evaluate.value(track, time)
	local values = Evaluate.components(track, time)
	if values == nil then
		return nil
	end
	return Value.decode(track.valueType, values)
end
function Evaluate.direction(track, time)
	if #track.keys < 2 then
		return Vector3.zero
	end
	if track.spatial then
		local a, b = Curve.interval(track.keys, time)
		if not b then
			a = track.keys[#track.keys - 1]
			b = track.keys[#track.keys]
		end
		local arc = Evaluate.arc(track, a, b)
		local distance = Curve.segment(
			a.time,
			0,
			b.time,
			arc.length,
			time,
			a.interpolation,
			a.pathOutSpeed,
			b.pathInSpeed,
			a.outInfluence,
			b.inInfluence
		)
		local _, u = Curve.atDistance(arc, distance)
		local direction = Vector3.new(
			Curve.derivative(arc.a[1], arc.b[1], arc.c[1], arc.d[1], u),
			Curve.derivative(arc.a[2], arc.b[2], arc.c[2], arc.d[2], u),
			Curve.derivative(arc.a[3], arc.b[3], arc.c[3], arc.d[3], u)
		)
		if direction.Magnitude < 1e-7 then
			local before = Curve.point(arc.a, arc.b, arc.c, arc.d, math.max(0, u - 0.001))
			local after = Curve.point(arc.a, arc.b, arc.c, arc.d, math.min(1, u + 0.001))
			direction = Vector3.new(after[1] - before[1], after[2] - before[2], after[3] - before[3])
		end
		return direction
	end
	local before = Evaluate.components(track, math.max(0, time - 0.01))
	local after = Evaluate.components(track, time + 0.01)
	return Vector3.new(after[1] - before[1], after[2] - before[2], after[3] - before[3])
end
function Evaluate.cameraFrame(camera)
	local frame = if camera:IsA('Camera') then camera.CFrame else camera:GetPivot()
	local mode = camera:GetAttribute('ASDirection') or 'Manual'
	local target = camera:FindFirstChild('LookAt')
	if mode == 'LookAt' and target and target.Value then
		local obj = target.Value
		local p = if obj:IsA('Attachment')
			then obj.WorldPosition
			elseif obj:IsA('PVInstance') then obj:GetPivot().Position
			else nil
		if p and (p - frame.Position).Magnitude > 1e-6 then
			frame = CFrame.lookAt(frame.Position, p)
		end
	end
	local roll = camera:GetAttribute('ASRoll') or 0
	return frame * CFrame.Angles(0, 0, math.rad(roll)),
		if camera:IsA('Camera') then camera.FieldOfView else camera:GetAttribute('ASFieldOfView') or 70
end
return Evaluate
