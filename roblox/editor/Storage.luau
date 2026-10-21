local Http = game:GetService('HttpService')
local RS = game:GetService('ReplicatedStorage')
local Schema = require(script.Parent.AnimationStudio.Schema)
local Storage = { LIBRARY = 'AnimationStudioLibrary' }
function Storage.id()
	return Http:GenerateGUID(false)
end
function Storage.find()
	return RS:FindFirstChild(Storage.LIBRARY)
end
function Storage.ensure()
	local library = Storage.find()
	if library then
		assert(
			library:IsA('Folder') and library:GetAttribute('FormatVersion') == 1,
			'AnimationStudioLibrary name is occupied or unsupported'
		)
		return library
	end
	library = Instance.new('Folder')
	library.Name = Storage.LIBRARY
	library:SetAttribute('FormatVersion', 1)
	for _, name in { 'Clips', 'Bindings' } do
		local folder = Instance.new('Folder')
		folder.Name = name
		folder.Parent = library
	end
	library.Parent = RS
	return library
end
function Storage.load()
	local library = Storage.find()
	local clips = {}
	if not library then
		return clips
	end
	assert(library:GetAttribute('FormatVersion') == 1, 'Unsupported library version')
	for _, item in library.Clips:GetChildren() do
		if item:IsA('StringValue') then
			local clip = Schema.validate(Http:JSONDecode(item.Value))
			table.insert(clips, clip)
		end
	end
	table.sort(clips, function(a, b)
		return a.name < b.name
	end)
	return clips
end
function Storage.save(clips)
	for _, clip in clips do
		Schema.validate(clip)
	end
	local library = Storage.ensure()
	local keep = {}
	for _, clip in clips do
		local item = library.Clips:FindFirstChild(clip.id)
		if not item then
			item = Instance.new('StringValue')
			item.Name = clip.id
			item.Parent = library.Clips
		end
		item.Value = Http:JSONEncode(clip)
		item:SetAttribute('ClipName', clip.name)
		keep[item] = true
	end
	for _, item in library.Clips:GetChildren() do
		if not keep[item] then
			item:Destroy()
		end
	end
	return library
end
function Storage.bind(o, name)
	local library = Storage.ensure()
	for _, ref in library.Bindings:GetChildren() do
		if ref:IsA('ObjectValue') and ref.Value == o then
			return ref.Name
		end
	end
	name = (name or o.Name):gsub('[^%w_%-]', '_')
	if name == '' then
		name = 'Object'
	end
	local base = name
	local n = 2
	while library.Bindings:FindFirstChild(name) do
		name = base .. '_' .. n
		n += 1
	end
	local ref = Instance.new('ObjectValue')
	ref.Name = name
	ref.Value = o
	ref.Parent = library.Bindings
	return name
end
function Storage.bindings()
	local out = {}
	local library = Storage.find()
	if library then
		for _, ref in library.Bindings:GetChildren() do
			if ref:IsA('ObjectValue') then
				out[ref.Name] = ref.Value
			end
		end
	end
	return out
end
function Storage.rebind(name, o)
	local ref = assert(Storage.ensure().Bindings:FindFirstChild(name), 'Missing named binding')
	ref.Value = o
end
function Storage.install()
	local existing = RS:FindFirstChild('AnimationStudio')
	assert(
		not existing or existing:GetAttribute('ASRuntime') == true,
		'ReplicatedStorage.AnimationStudio is already occupied'
	)
	if existing then
		existing:Destroy()
	end
	local runtime = script.Parent.AnimationStudio:Clone()
	runtime:SetAttribute('ASRuntime', true)
	runtime.Parent = RS
	Storage.ensure()
	return runtime
end
return Storage
