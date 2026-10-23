-- Pure timeline operations, shared by drag previews and committed edits.
local Timeline = {}
local epsilon = 1e-6
function Timeline.bounds(clip, selected)
	local first, last = math.huge, -math.huge
	for _, track in clip.tracks do
		for _, key in track.keys do
			if selected[key.id] then
				first = math.min(first, key.time)
				last = math.max(last, key.time)
			end
		end
	end
	return first, last
end
function Timeline.snap(clip, time, enabled, tolerance, excluded, playhead)
	time = math.clamp(time, 0, clip.duration)
	if not enabled then
		return time
	end
	local best, distance
	local function consider(t)
		local d = math.abs(t - time)
		if d <= (tolerance or 0) and (not distance or d < distance) then
			best, distance = t, d
		end
	end
	consider(0)
	consider(clip.duration)
	if playhead then
		consider(playhead)
	end
	for _, track in clip.tracks do
		for _, key in track.keys do
			if not excluded or not excluded[key.id] then
				consider(key.time)
				if track.kind == 'Animation' then
					consider(math.min(clip.duration, key.time + (key.duration or clip.duration)))
				end
			end
		end
	end
	if best then
		return best, best
	end
	return math.clamp(math.round(time * clip.fps) / clip.fps, 0, clip.duration)
end
function Timeline.dragDelta(clip, selected, delta, anchor, enabled, tolerance, playhead)
	local first, last = Timeline.bounds(clip, selected)
	if first == math.huge then
		return 0
	end
	delta = math.clamp(delta, -first, clip.duration - last)
	local target, guide = Timeline.snap(clip, anchor + delta, enabled, tolerance, selected, playhead)
	delta = math.clamp(target - anchor, -first, clip.duration - last)
	return delta, guide
end
function Timeline.plan(clip, selected, delta, scale, snap)
	assert(type(delta) == 'number' and delta == delta and math.abs(delta) < math.huge, 'Invalid time offset')
	local first, last = Timeline.bounds(clip, selected)
	local plan = { times = {}, scale = 1, delta = 0 }
	if first == math.huge then
		return plan
	end
	if scale then
		assert(scale > 0 and scale < math.huge, 'Timing scale must be positive')
		local minimum = 0.00001
		for _, track in clip.tracks do
			local previous
			for _, key in track.keys do
				if selected[key.id] then
					if previous then
						minimum =
							math.max(minimum, (snap and 1 / clip.fps or epsilon * 2) / (key.time - previous))
					end
					previous = key.time
				end
			end
		end
		local maximum = if last > first then (clip.duration - first) / (last - first) else math.huge
		-- Preserve all selected keys even when an existing clip has sub-frame keys.
		plan.scale = math.min(maximum, math.max(minimum, scale))
	else
		if snap then
			delta = math.round((first + delta) * clip.fps) / clip.fps - first
		end
		plan.delta = math.clamp(delta, -first, clip.duration - last)
	end
	for _, track in clip.tracks do
		for _, key in track.keys do
			if selected[key.id] then
				plan.times[key.id] =
					math.clamp(first + (key.time - first) * plan.scale + plan.delta, 0, clip.duration)
				if scale and snap then
					plan.times[key.id] =
						math.clamp(math.round(plan.times[key.id] * clip.fps) / clip.fps, 0, clip.duration)
				end
			end
		end
	end
	return plan
end
function Timeline.apply(clip, selected, plan)
	for _, track in clip.tracks do
		local kept = {}
		for _, key in track.keys do
			local time = plan.times[key.id]
			if time then
				key.time = time
				if plan.scale ~= 1 then
					for _, field in { 'inSlope', 'outSlope' } do
						if key[field] then
							for c, v in key[field] do
								key[field][c] = v / plan.scale
							end
						end
					end
					for _, field in { 'pathInSpeed', 'pathOutSpeed' } do
						if key[field] then
							key[field] /= plan.scale
						end
					end
				end
				table.insert(kept, key)
			else
				local replaced = false
				for _, moving in track.keys do
					local destination = plan.times[moving.id]
					if destination and math.abs(destination - key.time) < epsilon then
						replaced = true
						break
					end
				end
				if not replaced then
					table.insert(kept, key)
				else
					selected[key.id] = nil
				end
			end
		end
		table.sort(kept, function(a, b)
			return a.time < b.time
		end)
		track.keys = kept
	end
end
return Timeline
