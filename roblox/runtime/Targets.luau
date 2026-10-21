local Targets = {}
function Targets.isCamera(o)
	return o and (o:IsA('Camera') or (o:IsA('Model') and o:GetAttribute('ASCamera') == true))
end
function Targets.read(o, property)
	assert(o, 'Missing target')
	if property == '$Transform' then
		if o:IsA('Attachment') then
			assert(not o:IsA('Bone'), 'Bone editing is not supported')
			return o.CFrame
		end
		if o:IsA('Camera') then
			return o.CFrame
		end
		return o:GetPivot()
	elseif property == '$Scale' then
		return o:GetScale()
	elseif Targets.isCamera(o) and property == 'FieldOfView' and not o:IsA('Camera') then
		return o:GetAttribute('ASFieldOfView') or 70
	elseif Targets.isCamera(o) and property == 'Roll' then
		return o:GetAttribute('ASRoll') or 0
	end
	assert(
		property ~= 'Parent' and property ~= 'Source' and property ~= 'Name' and property ~= 'Archivable',
		'Structural properties cannot be animated'
	)
	return o[property]
end
function Targets.write(o, property, value)
	assert(o and o.Parent, 'Target was removed')
	if property == '$Transform' then
		if o:IsA('Attachment') then
			assert(not o:IsA('Bone'), 'Bone editing is not supported')
			o.CFrame = value
		elseif o:IsA('Camera') then
			o.CFrame = value
		else
			o:PivotTo(value)
		end
	elseif property == '$Scale' then
		o:ScaleTo(math.max(0.001, value))
	elseif Targets.isCamera(o) and property == 'FieldOfView' and not o:IsA('Camera') then
		o:SetAttribute('ASFieldOfView', math.clamp(value, 1, 120))
	elseif Targets.isCamera(o) and property == 'Roll' then
		o:SetAttribute('ASRoll', value)
	else
		assert(
			property ~= 'Parent' and property ~= 'Source' and property ~= 'Name' and property ~= 'Archivable',
			'Structural properties cannot be animated'
		)
		o[property] = value
	end
end
function Targets.world(o)
	if o:IsA('Attachment') then
		return o.WorldCFrame
	elseif o:IsA('Camera') then
		return o.CFrame
	else
		return o:GetPivot()
	end
end
function Targets.setWorld(o, frame)
	if o:IsA('Attachment') then
		o.WorldCFrame = frame
	elseif o:IsA('Camera') then
		o.CFrame = frame
	else
		o:PivotTo(frame)
	end
end
function Targets.resolve(o)
	if o:IsA('Bone') or o:IsA('Motor6D') then
		return nil
	end
	if
		(o:IsA('BasePart') or o:IsA('Camera'))
		and o.Parent
		and o.Parent:IsA('Model')
		and o.Parent:GetAttribute('ASCamera')
	then
		return o.Parent
	end
	if
		o:IsA('BasePart')
		or o:IsA('Model')
		or o:IsA('Camera')
		or o:IsA('Attachment')
		or o:IsA('GuiObject')
	then
		return o
	end
	if o:IsA('Light') or o:IsA('ParticleEmitter') or o:IsA('Beam') or o:IsA('Trail') or o:IsA('Sound') then
		local p = o.Parent
		while p do
			if p:IsA('BasePart') or (p:IsA('Attachment') and not p:IsA('Bone')) then
				return p
			end
			p = p.Parent
		end
	end
	return nil
end
function Targets.collect(selection)
	local found, seen = {}, {}
	local function add(o)
		if o:IsA('Folder') then
			for _, c in o:GetChildren() do
				add(c)
			end
			return
		end
		local target = Targets.resolve(o)
		assert(target, 'No transform adapter for ' .. o.ClassName .. ' ' .. o.Name)
		if not seen[target] then
			seen[target] = true
			table.insert(found, target)
		end
	end
	for _, o in selection do
		add(o)
	end
	local roots = {}
	for _, o in found do
		local p = o.Parent
		local skip = false
		while p do
			if seen[p] and not p:IsA('Attachment') then
				skip = true
				break
			end
			p = p.Parent
		end
		if not skip then
			table.insert(roots, o)
		end
	end
	return roots
end
function Targets.guiEditable(o)
	local parent = o.Parent
	if parent then
		for _, child in parent:GetChildren() do
			if child:IsA('UIGridStyleLayout') or child:IsA('UIPageLayout') then
				return false, 'Position is controlled by ' .. child.ClassName
			end
		end
	end
	return true
end
return Targets
