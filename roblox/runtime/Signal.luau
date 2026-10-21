local Signal = {}
Signal.__index = Signal
function Signal.new()
	return setmetatable({ _listeners = {}, _next = 0 }, Signal)
end
function Signal:Connect(fn)
	self._next += 1
	local id = self._next
	self._listeners[id] = fn
	local owner = self
	local connection = { Connected = true }
	function connection:Disconnect()
		self.Connected = false
		owner._listeners[id] = nil
	end
	return connection
end
function Signal:Fire(...)
	local listeners = table.clone(self._listeners)
	for id, fn in listeners do
		if self._listeners[id] then
			local ok, err = pcall(fn, ...)
			if not ok then
				warn(err)
			end
		end
	end
end
function Signal:Destroy()
	table.clear(self._listeners)
end
return Signal
