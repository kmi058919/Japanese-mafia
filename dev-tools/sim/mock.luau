-- Minimal Roblox runtime mock for headless testing.
-- Validates property / method / enum names and value types against the real API dump.
-- (__API is defined by the bundler before this file.)

local __realos = os
local __realtypeof = typeof
local __now = 0
local __errors = {}
local __warnings = {}
local __netlog = {}
local __unimpl = {}
local __isClient = false
local __localPlayer = nil

local function __logerr(msg)
	table.insert(__errors, msg)
	print("[ERROR] " .. tostring(msg))
end

local function typeof(v)
	if type(v) == "table" then
		local mt = getmetatable(v)
		if type(mt) == "table" and mt.__type then
			return mt.__type
		end
	end
	return __realtypeof(v)
end

local function warn(...)
	local parts = {}
	for i = 1, select("#", ...) do
		table.insert(parts, tostring((select(i, ...))))
	end
	local msg = table.concat(parts, " ")
	table.insert(__warnings, msg)
	print("[WARN] " .. msg)
end

--------------------------------------------------------------------------------
-- Scheduler
--------------------------------------------------------------------------------
local __queue = {}
local function __resume(co, ...)
	if coroutine.status(co) ~= "suspended" then
		return
	end
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		__logerr(debug.traceback(co, tostring(err)))
	end
end
local function __spawn(fn, ...)
	local co = type(fn) == "thread" and fn or coroutine.create(fn)
	__resume(co, ...)
	return co
end
local function __schedule(t, co, ...)
	table.insert(__queue, { t = t, co = co, args = table.pack(...) })
end

local task = {}
function task.spawn(fn, ...)
	return __spawn(fn, ...)
end
function task.defer(fn, ...)
	local co = type(fn) == "thread" and fn or coroutine.create(fn)
	__schedule(__now, co, ...)
	return co
end
function task.delay(t, fn, ...)
	local co = type(fn) == "thread" and fn or coroutine.create(fn)
	__schedule(__now + (t or 0), co, ...)
	return co
end
function task.wait(t)
	local co = coroutine.running()
	local start = __now
	__schedule(__now + math.max(t or 0, 1 / 60), co)
	coroutine.yield()
	return __now - start
end
function task.cancel(co)
	for i = #__queue, 1, -1 do
		if __queue[i].co == co then
			table.remove(__queue, i)
		end
	end
end
local wait = task.wait
local spawn = task.spawn
local delay = task.delay

local os = setmetatable({
	clock = function()
		return __now
	end,
	time = function()
		return 1765000000 + math.floor(__now)
	end,
}, { __index = __realos })
local function tick()
	return 1765000000 + __now
end
local function time()
	return __now
end
math.randomseed(12345)

--------------------------------------------------------------------------------
-- Data types
--------------------------------------------------------------------------------
local Vector3 = {}
local V3 = { __type = "Vector3" }
local function v3(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3)
end
local function isV3(v)
	return getmetatable(v) == V3
end
V3.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		if m == 0 then
			return v3(0 / 0, 0 / 0, 0 / 0)
		end
		return v3(v.X / m, v.Y / m, v.Z / m)
	elseif k == "x" then
		return v.X
	elseif k == "y" then
		return v.Y
	elseif k == "z" then
		return v.Z
	elseif k == "Dot" then
		return function(a, b)
			return a.X * b.X + a.Y * b.Y + a.Z * b.Z
		end
	elseif k == "Cross" then
		return function(a, b)
			return v3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
		end
	elseif k == "Lerp" then
		return function(a, b, t)
			return v3(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t)
		end
	elseif k == "Abs" then
		return function(a)
			return v3(math.abs(a.X), math.abs(a.Y), math.abs(a.Z))
		end
	elseif k == "FuzzyEq" then
		return function(a, b, eps)
			eps = eps or 1e-5
			return math.abs(a.X - b.X) < eps and math.abs(a.Y - b.Y) < eps and math.abs(a.Z - b.Z) < eps
		end
	end
	error(tostring(k) .. " is not a valid member of Vector3", 2)
end
V3.__newindex = function()
	error("Vector3 is read-only", 2)
end
V3.__add = function(a, b)
	if not isV3(a) or not isV3(b) then
		error("invalid Vector3 addition with " .. typeof(a) .. " and " .. typeof(b), 2)
	end
	return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3.__sub = function(a, b)
	if not isV3(a) or not isV3(b) then
		error("invalid Vector3 subtraction with " .. typeof(a) .. " and " .. typeof(b), 2)
	end
	return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3.__mul = function(a, b)
	if type(a) == "number" then
		return v3(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return v3(a.X * b, a.Y * b, a.Z * b)
	elseif isV3(a) and isV3(b) then
		return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
	end
	error("invalid Vector3 multiplication with " .. typeof(a) .. " and " .. typeof(b), 2)
end
V3.__div = function(a, b)
	if type(b) == "number" then
		return v3(a.X / b, a.Y / b, a.Z / b)
	elseif isV3(b) then
		return v3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
	end
	error("invalid Vector3 division", 2)
end
V3.__unm = function(a)
	return v3(-a.X, -a.Y, -a.Z)
end
V3.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
V3.__tostring = function(a)
	return string.format("%g, %g, %g", a.X, a.Y, a.Z)
end
Vector3.new = function(x, y, z)
	return v3(x, y, z)
end
Vector3.zero = v3(0, 0, 0)
Vector3.one = v3(1, 1, 1)
Vector3.xAxis = v3(1, 0, 0)
Vector3.yAxis = v3(0, 1, 0)
Vector3.zAxis = v3(0, 0, 1)

local Vector2 = {}
local V2 = { __type = "Vector2" }
local function v2(x, y)
	return setmetatable({ X = x or 0, Y = y or 0 }, V2)
end
V2.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y)
	elseif k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y)
		return v2(v.X / m, v.Y / m)
	end
	error(tostring(k) .. " is not a valid member of Vector2", 2)
end
V2.__add = function(a, b)
	return v2(a.X + b.X, a.Y + b.Y)
end
V2.__sub = function(a, b)
	return v2(a.X - b.X, a.Y - b.Y)
end
V2.__mul = function(a, b)
	if type(b) == "number" then
		return v2(a.X * b, a.Y * b)
	end
	return v2(a.X * b.X, a.Y * b.Y)
end
V2.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y
end
Vector2.new = v2
Vector2.zero = v2(0, 0)
Vector2.one = v2(1, 1)

-- CFrame: p = position, m = row-major 3x3 rotation (columns: right, up, back)
local CFrame = {}
local CF = { __type = "CFrame" }
local __nanReported = false
local function cf(p, m)
	if
		not __nanReported
		and (
			p.X ~= p.X
			or p.Y ~= p.Y
			or p.Z ~= p.Z
			or (function()
				for i = 1, 9 do
					if m[i] ~= m[i] or math.abs(m[i]) > 1.01 then
						return true
					end
				end
				return false
			end)()
		)
	then
		__nanReported = true
		print("[MOCK] NaN CFrame created\n" .. debug.traceback())
	end
	return setmetatable({ p = p, m = m }, CF)
end
local IDM = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function mulM(a, b)
	local r = {}
	for i = 0, 2 do
		for j = 0, 2 do
			r[i * 3 + j + 1] = a[i * 3 + 1] * b[j + 1] + a[i * 3 + 2] * b[3 + j + 1] + a[i * 3 + 3] * b[6 + j + 1]
		end
	end
	return r
end
local function mulMV(m, v)
	return v3(
		m[1] * v.X + m[2] * v.Y + m[3] * v.Z,
		m[4] * v.X + m[5] * v.Y + m[6] * v.Z,
		m[7] * v.X + m[8] * v.Y + m[9] * v.Z
	)
end
local function transM(m)
	return { m[1], m[4], m[7], m[2], m[5], m[8], m[3], m[6], m[9] }
end
local function cfInverse(c)
	local t = transM(c.m)
	return cf(-mulMV(t, c.p), t)
end
CF.__index = function(c, k)
	if k == "Position" then
		return c.p
	elseif k == "X" then
		return c.p.X
	elseif k == "Y" then
		return c.p.Y
	elseif k == "Z" then
		return c.p.Z
	elseif k == "Rotation" then
		return cf(v3(0, 0, 0), c.m)
	elseif k == "LookVector" then
		return v3(-c.m[3], -c.m[6], -c.m[9])
	elseif k == "RightVector" then
		return v3(c.m[1], c.m[4], c.m[7])
	elseif k == "UpVector" then
		return v3(c.m[2], c.m[5], c.m[8])
	elseif k == "Inverse" then
		return cfInverse
	elseif k == "ToWorldSpace" then
		return function(a, b)
			return a * b
		end
	elseif k == "ToObjectSpace" then
		return function(a, b)
			return cfInverse(a) * b
		end
	elseif k == "PointToWorldSpace" then
		return function(a, v)
			return a * v
		end
	elseif k == "PointToObjectSpace" then
		return function(a, v)
			return cfInverse(a) * v
		end
	elseif k == "VectorToWorldSpace" then
		return function(a, v)
			return mulMV(a.m, v)
		end
	elseif k == "VectorToObjectSpace" then
		return function(a, v)
			return mulMV(transM(a.m), v)
		end
	elseif k == "GetComponents" then
		return function(a)
			return a.p.X, a.p.Y, a.p.Z, table.unpack(a.m)
		end
	elseif k == "Lerp" then
		return function(a, b, t)
			return cf(a.p:Lerp(b.p, t), t < 0.5 and a.m or b.m)
		end
	end
	error(tostring(k) .. " is not a valid member of CFrame", 2)
end
CF.__mul = function(a, b)
	if getmetatable(b) == CF then
		return cf(a.p + mulMV(a.m, b.p), mulM(a.m, b.m))
	elseif isV3(b) then
		return a.p + mulMV(a.m, b)
	end
	error("invalid CFrame multiplication with " .. typeof(b), 2)
end
CF.__add = function(a, b)
	if not isV3(b) then
		error("CFrame + " .. typeof(b) .. " is invalid", 2)
	end
	return cf(a.p + b, a.m)
end
CF.__sub = function(a, b)
	if not isV3(b) then
		error("CFrame - " .. typeof(b) .. " is invalid", 2)
	end
	return cf(a.p - b, a.m)
end
CF.__eq = function(a, b)
	if a.p ~= b.p then
		return false
	end
	for i = 1, 9 do
		if a.m[i] ~= b.m[i] then
			return false
		end
	end
	return true
end
CF.__tostring = function(a)
	return tostring(a.p) .. ", " .. table.concat(a.m, ", ")
end
local function rotX(a)
	local c, s = math.cos(a), math.sin(a)
	return { 1, 0, 0, 0, c, -s, 0, s, c }
end
local function rotY(a)
	local c, s = math.cos(a), math.sin(a)
	return { c, 0, s, 0, 1, 0, -s, 0, c }
end
local function rotZ(a)
	local c, s = math.cos(a), math.sin(a)
	return { c, -s, 0, s, c, 0, 0, 0, 1 }
end
local function lookAt(at, target, up)
	up = up or Vector3.yAxis
	local look = (target - at).Unit
	local right = look:Cross(up)
	if right.Magnitude < 1e-6 then
		right = look:Cross(Vector3.zAxis)
	end
	right = right.Unit
	local up2 = right:Cross(look)
	return cf(at, { right.X, up2.X, -look.X, right.Y, up2.Y, -look.Y, right.Z, up2.Z, -look.Z })
end
CFrame.new = function(...)
	local n = select("#", ...)
	local a, b, c = ...
	if n == 0 then
		return cf(v3(0, 0, 0), IDM)
	elseif n == 1 then
		assert(isV3(a), "CFrame.new expects Vector3")
		return cf(a, IDM)
	elseif n == 2 then
		return lookAt(a, b)
	elseif n == 3 then
		assert(type(a) == "number" and type(b) == "number" and type(c) == "number", "CFrame.new expects numbers")
		return cf(v3(a, b, c), IDM)
	elseif n == 12 then
		local t = { ... }
		return cf(v3(t[1], t[2], t[3]), { t[4], t[5], t[6], t[7], t[8], t[9], t[10], t[11], t[12] })
	end
	error("CFrame.new with " .. n .. " args not supported in mock", 2)
end
CFrame.Angles = function(rx, ry, rz)
	return cf(v3(0, 0, 0), mulM(mulM(rotX(rx), rotY(ry)), rotZ(rz)))
end
CFrame.fromEulerAnglesXYZ = CFrame.Angles
CFrame.fromEulerAnglesYXZ = function(rx, ry, rz)
	return cf(v3(0, 0, 0), mulM(mulM(rotY(ry), rotX(rx)), rotZ(rz)))
end
CFrame.fromOrientation = CFrame.fromEulerAnglesYXZ
CFrame.lookAt = lookAt
CFrame.fromMatrix = function(pos, vx, vy, vz)
	vz = vz or vx:Cross(vy).Unit
	return cf(pos, { vx.X, vy.X, vz.X, vx.Y, vy.Y, vz.Y, vx.Z, vy.Z, vz.Z })
end
CFrame.identity = cf(v3(0, 0, 0), IDM)

local Color3 = {}
local C3 = { __type = "Color3" }
C3.__index = function(c, k)
	if k == "Lerp" then
		return function(a, b, t)
			return setmetatable({ R = a.R + (b.R - a.R) * t, G = a.G + (b.G - a.G) * t, B = a.B + (b.B - a.B) * t }, C3)
		end
	elseif k == "ToHSV" then
		return function()
			return 0, 0, 0
		end
	end
	error(tostring(k) .. " is not a valid member of Color3", 2)
end
C3.__eq = function(a, b)
	return a.R == b.R and a.G == b.G and a.B == b.B
end
Color3.new = function(r, g, b)
	return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, C3)
end
Color3.fromRGB = function(r, g, b)
	for _, x in ipairs({ r, g, b }) do
		assert(type(x) == "number", "Color3.fromRGB expects numbers")
	end
	return Color3.new(r / 255, g / 255, b / 255)
end
Color3.fromHSV = function(h, s, v)
	return Color3.new(v, v, v)
end

local UDim = {}
local UD = { __type = "UDim" }
UD.__index = function(_, k)
	error(tostring(k) .. " is not a valid member of UDim", 2)
end
UDim.new = function(s, o)
	return setmetatable({ Scale = s or 0, Offset = o or 0 }, UD)
end
local UDim2 = {}
local UD2 = { __type = "UDim2" }
UD2.__index = function(u, k)
	if k == "Width" then
		return u.X
	elseif k == "Height" then
		return u.Y
	end
	error(tostring(k) .. " is not a valid member of UDim2", 2)
end
UD2.__add = function(a, b)
	return UDim2.new(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset, a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset)
end
UD2.__eq = function(a, b)
	return a.X.Scale == b.X.Scale and a.X.Offset == b.X.Offset and a.Y.Scale == b.Y.Scale and a.Y.Offset == b.Y.Offset
end
UDim2.new = function(xs, xo, ys, yo)
	if typeof(xs) == "UDim" then
		return setmetatable({ X = xs, Y = xo }, UD2)
	end
	for _, x in ipairs({ xs or 0, xo or 0, ys or 0, yo or 0 }) do
		assert(type(x) == "number", "UDim2.new expects numbers")
	end
	return setmetatable({ X = UDim.new(xs, xo), Y = UDim.new(ys, yo) }, UD2)
end
UDim2.fromScale = function(x, y)
	return UDim2.new(x, 0, y, 0)
end
UDim2.fromOffset = function(x, y)
	return UDim2.new(0, x, 0, y)
end

local function simpleType(name, ctor)
	local mt = { __type = name }
	return {
		new = function(...)
			local t = ctor and ctor(...) or { ... }
			return setmetatable(t, mt)
		end,
	}
end
local ColorSequence = simpleType("ColorSequence", function(a, b)
	assert(typeof(a) == "Color3" or type(a) == "table", "ColorSequence.new bad arg")
	return { a = a, b = b }
end)
local NumberSequence = simpleType("NumberSequence", function(a, b)
	assert(type(a) == "number" or type(a) == "table", "NumberSequence.new bad arg")
	return { a = a, b = b }
end)
local ColorSequenceKeypoint = simpleType("ColorSequenceKeypoint")
local NumberSequenceKeypoint = simpleType("NumberSequenceKeypoint")
local NumberRange = simpleType("NumberRange", function(a, b)
	return { Min = a, Max = b or a }
end)
local TweenInfo = simpleType("TweenInfo", function(t, style, dir, rep, rev, d)
	assert(t == nil or type(t) == "number", "TweenInfo.new time must be a number")
	return { Time = t or 1, EasingStyle = style, EasingDirection = dir }
end)
local Font = simpleType("Font", function(family, weight, style)
	return { Family = family, Weight = weight, Style = style }
end)
local Ray = simpleType("Ray", function(o, d)
	return { Origin = o, Direction = d }
end)
local PhysicalProperties = simpleType("PhysicalProperties")
local BrickColor = simpleType("BrickColor", function(n)
	return { Name = n }
end)
local Rect = simpleType("Rect")
local Faces = simpleType("Faces")
local Axes = simpleType("Axes")

-- Random (deterministic LCG)
local Random = {}
local RND = { __type = "Random" }
RND.__index = {
	NextNumber = function(r, a, b)
		r.s = (r.s * 1103515245 + 12345) % 2147483648
		local f = r.s / 2147483648
		if a then
			return a + f * (b - a)
		end
		return f
	end,
	NextInteger = function(r, a, b)
		r.s = (r.s * 1103515245 + 12345) % 2147483648
		return a + math.floor((r.s / 2147483648) * (b - a + 1))
	end,
}
Random.new = function(seed)
	return setmetatable({ s = math.floor(seed or 1) % 2147483648 }, RND)
end

-- Enum
local EnumItemMT = {
	__type = "EnumItem",
	__tostring = function(s)
		return "Enum." .. s.EnumType.Name .. "." .. s.Name
	end,
}
local EnumTypeMT = { __type = "Enum" }
local __enumCache = {}
local Enum = setmetatable({}, {
	__index = function(_, ename)
		if __enumCache[ename] then
			return __enumCache[ename]
		end
		local items = __API.enums[ename]
		if not items then
			error("Enum." .. tostring(ename) .. " is not a valid Enum", 2)
		end
		local et = { Name = ename, __items = {} }
		for iname, value in pairs(items) do
			et.__items[iname] = setmetatable({ Name = iname, Value = value, EnumType = et }, EnumItemMT)
		end
		EnumTypeMT.__index = function(e, k)
			if k == "GetEnumItems" then
				return function()
					local l = {}
					for _, it in pairs(e.__items) do
						table.insert(l, it)
					end
					return l
				end
			end
			local it = e.__items[k]
			if not it then
				error(tostring(k) .. " is not a valid EnumItem of Enum." .. e.Name, 2)
			end
			return it
		end
		setmetatable(et, EnumTypeMT)
		__enumCache[ename] = et
		return et
	end,
})

--------------------------------------------------------------------------------
-- Signals
--------------------------------------------------------------------------------
local SignalMT = { __type = "RBXScriptSignal" }
SignalMT.__index = SignalMT
local ConnMT = { __type = "RBXScriptConnection" }
ConnMT.__index = ConnMT
function ConnMT:Disconnect()
	self.Connected = false
end
local function newSignal(name)
	return setmetatable({ handlers = {}, name = name }, SignalMT)
end
function SignalMT:Connect(fn)
	assert(type(fn) == "function", "Connect expects a function (" .. tostring(self.name) .. ")")
	local c = setmetatable({ Connected = true, fn = fn }, ConnMT)
	table.insert(self.handlers, c)
	return c
end
function SignalMT:Once(fn)
	local c
	c = self:Connect(function(...)
		c:Disconnect()
		fn(...)
	end)
	return c
end
function SignalMT:Wait()
	local co = coroutine.running()
	self:Once(function(...)
		__schedule(__now, co, ...)
	end)
	return coroutine.yield()
end
function SignalMT:Fire(...)
	local list = table.clone(self.handlers)
	for _, c in ipairs(list) do
		if c.Connected then
			__spawn(c.fn, ...)
		end
	end
end

--------------------------------------------------------------------------------
-- Instances
--------------------------------------------------------------------------------
local CLASSES = __API.classes
local D = setmetatable({}, { __mode = "k" })
local InstMT = { __type = "Instance" }
local Instance = {}

local function findMember(cn, key)
	while cn and CLASSES[cn] do
		local m = CLASSES[cn].m[key]
		if m then
			return m, cn
		end
		cn = CLASSES[cn].s
	end
	return nil
end
local function classIsA(cn, target)
	while cn and CLASSES[cn] do
		if cn == target then
			return true
		end
		cn = CLASSES[cn].s
	end
	return false
end

local Getters, Setters, Methods = {}, {}, {}
local function lookupIn(tbl, cn, key)
	while cn and CLASSES[cn] do
		local t = tbl[cn]
		if t and t[key] ~= nil then
			return t[key]
		end
		cn = CLASSES[cn].s
	end
	return nil
end

local __allParts = {} -- set of BaseParts (for raycasts)

local function newInstanceRaw(cn)
	local inst = setmetatable({}, InstMT)
	D[inst] = {
		cls = cn,
		props = { Name = cn },
		children = {},
		parent = nil,
		attrs = {},
		sigs = {},
		propSigs = {},
		attrSigs = {},
		tags = {},
	}
	return inst
end

local function sig(inst, name)
	local d = D[inst]
	local s = d.sigs[name]
	if not s then
		s = newSignal(d.cls .. "." .. name)
		d.sigs[name] = s
	end
	return s
end

local function fireProp(inst, k)
	local d = D[inst]
	if d.sigs.Changed then
		d.sigs.Changed:Fire(k)
	end
	if d.propSigs[k] then
		d.propSigs[k]:Fire()
	end
end

local function rawset_prop(inst, k, v)
	D[inst].props[k] = v
	fireProp(inst, k)
end

local function isDescendantOf(inst, anc)
	local p = D[inst].parent
	while p do
		if p == anc then
			return true
		end
		p = D[p].parent
	end
	return false
end

local function descendants(inst, out)
	out = out or {}
	for _, c in ipairs(D[inst].children) do
		table.insert(out, c)
		descendants(c, out)
	end
	return out
end

local game -- DataModel
local workspace

local function inWorkspace(inst)
	return workspace ~= nil and (inst == workspace or isDescendantOf(inst, workspace))
end

local function setParent(inst, newParent)
	local d = D[inst]
	if d.destroyed then
		error(
			"The Parent property of "
				.. tostring(d.props.Name)
				.. " is locked, current parent: NULL, new parent "
				.. (newParent and D[newParent].props.Name or "nil"),
			3
		)
	end
	if newParent ~= nil and typeof(newParent) ~= "Instance" then
		error("Parent must be an Instance", 3)
	end
	if newParent == inst or (newParent and isDescendantOf(newParent, inst)) then
		error("Attempt to set parent of " .. d.props.Name .. " to itself or a descendant", 3)
	end
	local old = d.parent
	if old == newParent then
		return
	end
	local subtree = { inst }
	descendants(inst, subtree)
	if old then
		local oc = D[old].children
		for i, c in ipairs(oc) do
			if c == inst then
				table.remove(oc, i)
				break
			end
		end
		if D[old].sigs.ChildRemoved then
			D[old].sigs.ChildRemoved:Fire(inst)
		end
		local a = old
		while a do
			if D[a].sigs.DescendantRemoving then
				for _, x in ipairs(subtree) do
					D[a].sigs.DescendantRemoving:Fire(x)
				end
			end
			a = D[a].parent
		end
	end
	d.parent = newParent
	d.props.Parent = newParent
	if newParent then
		table.insert(D[newParent].children, inst)
	end
	for _, x in ipairs(subtree) do
		if classIsA(D[x].cls, "BasePart") then
			if inWorkspace(x) then
				__allParts[x] = true
			else
				__allParts[x] = nil
			end
		end
	end
	for _, x in ipairs(subtree) do
		if D[x].sigs.AncestryChanged then
			D[x].sigs.AncestryChanged:Fire(inst, newParent)
		end
	end
	fireProp(inst, "Parent")
	if newParent then
		if D[newParent].sigs.ChildAdded then
			D[newParent].sigs.ChildAdded:Fire(inst)
		end
		local a = newParent
		while a do
			if D[a].sigs.DescendantAdded then
				for _, x in ipairs(subtree) do
					D[a].sigs.DescendantAdded:Fire(x)
				end
			end
			a = D[a].parent
		end
	end
end

local TYPECHECK = {
	["Primitive:bool"] = "boolean",
	["Primitive:float"] = "number",
	["Primitive:double"] = "number",
	["Primitive:int"] = "number",
	["Primitive:int64"] = "number",
	["Primitive:string"] = "string",
	["DataType:Content"] = "string",
	["DataType:ContentId"] = "string",
	["DataType:Vector3"] = "Vector3",
	["DataType:Vector2"] = "Vector2",
	["DataType:CFrame"] = "CFrame",
	["DataType:Color3"] = "Color3",
	["DataType:UDim2"] = "UDim2",
	["DataType:UDim"] = "UDim",
	["DataType:ColorSequence"] = "ColorSequence",
	["DataType:NumberSequence"] = "NumberSequence",
	["DataType:NumberRange"] = "NumberRange",
	["DataType:Font"] = "Font",
}

local function checkValue(cls, k, vt, v)
	local want = TYPECHECK[vt]
	if want then
		if typeof(v) ~= want then
			-- Roblox converts strings to Content and allows nil only for none
			error(string.format("Unable to assign property %s. %s expected, got %s (%s)", k, want, typeof(v), cls), 3)
		end
		return
	end
	local cat, name = vt:match("^(%w+):(.+)$")
	if cat == "Enum" then
		if typeof(v) == "EnumItem" then
			if v.EnumType.Name ~= name then
				error(
					string.format(
						"Unable to assign property %s. EnumItem of type %s expected, got %s",
						k,
						name,
						v.EnumType.Name
					),
					3
				)
			end
		elseif type(v) ~= "number" and type(v) ~= "string" then
			error(string.format("Unable to assign property %s. EnumItem expected, got %s", k, typeof(v)), 3)
		end
	elseif cat == "Class" then
		if v ~= nil and (typeof(v) ~= "Instance" or not classIsA(D[v].cls, name)) then
			error(
				string.format(
					"Unable to assign property %s. %s expected, got %s",
					k,
					name,
					typeof(v) == "Instance" and D[v].cls or typeof(v)
				),
				3
			)
		end
	end
end

InstMT.__index = function(inst, k)
	local d = D[inst]
	if not d then
		error("invalid instance", 2)
	end
	local g = lookupIn(Getters, d.cls, k)
	if g then
		return g(inst, d)
	end
	local v = d.props[k]
	if v ~= nil then
		return v
	end
	local mem = findMember(d.cls, k)
	local meth = lookupIn(Methods, d.cls, k) or Methods.Instance[k]
	if mem then
		local kind, flags = mem:match("^(%a)|(%a*)|")
		if flags:find("N") or flags:find("S") then
			error(tostring(k) .. " is not accessible from scripts (" .. d.cls .. ")", 2)
		end
		if kind == "P" or kind == "C" then
			return nil
		elseif kind == "F" then
			if meth then
				return meth
			end
			if not __unimpl[d.cls .. ":" .. k] then
				__unimpl[d.cls .. ":" .. k] = true
				print("[MOCK] unimplemented method " .. d.cls .. ":" .. k)
			end
			return function() end
		elseif kind == "E" then
			return sig(inst, k)
		end
	end
	if meth then
		return meth
	end
	for _, c in ipairs(d.children) do
		if D[c].props.Name == k then
			return c
		end
	end
	error(tostring(k) .. " is not a valid member of " .. d.cls .. ' "' .. tostring(d.props.Name) .. '"', 2)
end

InstMT.__newindex = function(inst, k, v)
	local d = D[inst]
	if k == "Parent" then
		setParent(inst, v)
		return
	end
	local s = lookupIn(Setters, d.cls, k)
	local mem = findMember(d.cls, k)
	if not mem then
		error(tostring(k) .. " is not a valid member of " .. d.cls .. ' "' .. tostring(d.props.Name) .. '"', 2)
	end
	local kind, flags, vt = mem:match("^(%a)|(%a*)|(.*)$")
	if kind == "C" then
		d.props[k] = v
		return
	end
	if kind ~= "P" then
		error("cannot assign to " .. kind .. " member " .. k .. " of " .. d.cls, 2)
	end
	if flags:find("R") or flags:find("N") or flags:find("W") then
		error("Unable to assign property " .. k .. ". Property is read only (" .. d.cls .. ")", 2)
	end
	checkValue(d.cls, k, vt, v)
	if s then
		s(inst, d, v)
		fireProp(inst, k)
		return
	end
	rawset_prop(inst, k, v)
end
InstMT.__tostring = function(inst)
	return tostring(D[inst].props.Name)
end

-- defaults applied on creation
local DEFAULTS = {
	BasePart = function(p)
		p.Size = v3(4, 1, 2)
		p.CFrame = CFrame.new()
		p.Anchored = false
		p.CanCollide = true
		p.CanQuery = true
		p.CanTouch = true
		p.Transparency = 0
		p.Color = Color3.fromRGB(163, 162, 165)
		p.Massless = false
		p.CastShadow = true
		p.AssemblyLinearVelocity = v3(0, 0, 0)
	end,
	Humanoid = function(p)
		p.Health = 100
		p.MaxHealth = 100
		p.WalkSpeed = 16
		p.HipHeight = 2
		p.DisplayName = ""
		p.CameraOffset = v3(0, 0, 0)
		p.AutoRotate = true
	end,
	GuiObject = function(p)
		p.Visible = true
		p.Size = UDim2.new(0, 100, 0, 100)
		p.Position = UDim2.new()
		p.BackgroundTransparency = 0
		p.LayoutOrder = 0
		p.ZIndex = 1
		p.Active = false
		p.AutoButtonColor = true
		p.TextTransparency = 0
		p.Text = ""
	end,
	ProximityPrompt = function(p)
		p.Enabled = true
		p.HoldDuration = 0
		p.MaxActivationDistance = 10
		p.ActionText = "Interact"
		p.ObjectText = ""
	end,
	SpawnLocation = function(p)
		p.Enabled = true
		p.Duration = 10
		p.Neutral = true
	end,
	Tool = function(p)
		p.RequiresHandle = true
		p.CanBeDropped = true
		p.Enabled = true
		p.Grip = CFrame.new()
	end,
	Attachment = function(p)
		p.CFrame = CFrame.new()
	end,
	LayerCollector = function(p)
		p.Enabled = true
	end,
	Sound = function(p)
		p.Volume = 0.5
		p.PlaybackSpeed = 1
		p.Looped = false
		p.IsPlaying = false
		p.TimePosition = 0
		p.PlaybackRegionsEnabled = false
	end,
	AnimationTrack = function(p)
		p.IsPlaying = false
		p.Looped = false
	end,
}

local function applyDefaults(inst)
	local d = D[inst]
	local chain = {}
	local cn = d.cls
	while cn and CLASSES[cn] do
		table.insert(chain, 1, cn)
		cn = CLASSES[cn].s
	end
	for _, c in ipairs(chain) do
		if DEFAULTS[c] then
			DEFAULTS[c](d.props)
		end
	end
	d.props.Name = d.cls
end

local function makeInstance(cn, parent, internal)
	local c = CLASSES[cn]
	if not c then
		error('Unable to create an Instance of type "' .. tostring(cn) .. '"', 3)
	end
	if not internal and c.t:find("C") then
		error('Unable to create an Instance of type "' .. cn .. '" (NotCreatable)', 3)
	end
	local inst = newInstanceRaw(cn)
	applyDefaults(inst)
	if parent then
		setParent(inst, parent)
	end
	return inst
end
Instance.new = function(cn, parent)
	if parent ~= nil then
		print("[MOCK] note: Instance.new with parent argument for " .. cn)
	end
	return makeInstance(cn, parent, false)
end

--------------------------------------------------------------------------------
-- Generic methods
--------------------------------------------------------------------------------
Methods.Instance = {}
local M = Methods.Instance
function M.GetChildren(inst)
	return table.clone(D[inst].children)
end
function M.GetDescendants(inst)
	return descendants(inst)
end
function M.FindFirstChild(inst, name, rec)
	assert(type(name) == "string", "FindFirstChild expects a string")
	for _, c in ipairs(D[inst].children) do
		if D[c].props.Name == name then
			return c
		end
	end
	if rec then
		for _, c in ipairs(D[inst].children) do
			local r = M.FindFirstChild(c, name, true)
			if r then
				return r
			end
		end
	end
	return nil
end
function M.FindFirstChildOfClass(inst, cn)
	assert(CLASSES[cn], "FindFirstChildOfClass: unknown class " .. tostring(cn))
	for _, c in ipairs(D[inst].children) do
		if D[c].cls == cn then
			return c
		end
	end
	return nil
end
function M.FindFirstChildWhichIsA(inst, cn, rec)
	assert(CLASSES[cn], "FindFirstChildWhichIsA: unknown class " .. tostring(cn))
	for _, c in ipairs(rec and descendants(inst) or D[inst].children) do
		if classIsA(D[c].cls, cn) then
			return c
		end
	end
	return nil
end
function M.FindFirstAncestor(inst, name)
	local p = D[inst].parent
	while p do
		if D[p].props.Name == name then
			return p
		end
		p = D[p].parent
	end
	return nil
end
function M.FindFirstAncestorOfClass(inst, cn)
	assert(CLASSES[cn], "FindFirstAncestorOfClass: unknown class " .. tostring(cn))
	local p = D[inst].parent
	while p do
		if D[p].cls == cn then
			return p
		end
		p = D[p].parent
	end
	return nil
end
function M.FindFirstAncestorWhichIsA(inst, cn)
	local p = D[inst].parent
	while p do
		if classIsA(D[p].cls, cn) then
			return p
		end
		p = D[p].parent
	end
	return nil
end
function M.IsA(inst, cn)
	assert(type(cn) == "string", "IsA expects a string")
	if not CLASSES[cn] then
		print("[MOCK] IsA with unknown class " .. cn)
	end
	return classIsA(D[inst].cls, cn)
end
function M.IsDescendantOf(inst, anc)
	return isDescendantOf(inst, anc)
end
function M.IsAncestorOf(inst, desc)
	return isDescendantOf(desc, inst)
end
function M.Destroy(inst)
	local d = D[inst]
	if d.destroyed then
		return
	end
	if d.sigs.Destroying then
		d.sigs.Destroying:Fire()
	end
	for _, c in ipairs(table.clone(d.children)) do
		M.Destroy(c)
	end
	if d.parent then
		setParent(inst, nil)
	end
	d.destroyed = true
	for _, s in pairs(d.sigs) do
		for _, c in ipairs(s.handlers) do
			c.Connected = false
		end
	end
end
function M.ClearAllChildren(inst)
	for _, c in ipairs(table.clone(D[inst].children)) do
		M.Destroy(c)
	end
end
function M.Clone(inst)
	local d = D[inst]
	local n = newInstanceRaw(d.cls)
	for k, v in pairs(d.props) do
		if k ~= "Parent" then
			D[n].props[k] = v
		end
	end
	for k, v in pairs(d.attrs) do
		D[n].attrs[k] = v
	end
	for _, c in ipairs(d.children) do
		setParent(M.Clone(c), n)
	end
	return n
end
local ATTR_TYPES = {
	boolean = true,
	number = true,
	string = true,
	Vector3 = true,
	Vector2 = true,
	Color3 = true,
	UDim2 = true,
	UDim = true,
	CFrame = true,
	EnumItem = true,
	NumberRange = true,
	BrickColor = true,
	Rect = true,
	Font = true,
	NumberSequence = true,
	ColorSequence = true,
}
function M.SetAttribute(inst, name, value)
	assert(type(name) == "string", "SetAttribute name must be a string")
	if value ~= nil and not ATTR_TYPES[typeof(value)] then
		error("SetAttribute: type " .. typeof(value) .. " is not supported (" .. name .. ")", 2)
	end
	local d = D[inst]
	if d.attrs[name] == value then
		return
	end
	d.attrs[name] = value
	if d.sigs.AttributeChanged then
		d.sigs.AttributeChanged:Fire(name)
	end
	if d.attrSigs[name] then
		d.attrSigs[name]:Fire()
	end
end
function M.GetAttribute(inst, name)
	return D[inst].attrs[name]
end
function M.GetAttributes(inst)
	return table.clone(D[inst].attrs)
end
function M.GetAttributeChangedSignal(inst, name)
	local d = D[inst]
	d.attrSigs[name] = d.attrSigs[name] or newSignal("attr " .. name)
	return d.attrSigs[name]
end
function M.GetPropertyChangedSignal(inst, name)
	local d = D[inst]
	if not findMember(d.cls, name) then
		error(name .. " is not a valid property name.", 2)
	end
	d.propSigs[name] = d.propSigs[name] or newSignal("prop " .. name)
	return d.propSigs[name]
end
function M.WaitForChild(inst, name, timeout)
	local c = M.FindFirstChild(inst, name)
	local waited = 0
	while not c do
		task.wait(0.05)
		waited += 0.05
		c = M.FindFirstChild(inst, name)
		if timeout and waited >= timeout then
			return nil
		end
		if not timeout and waited > 5 and not D[inst].warnedWait then
			D[inst].warnedWait = true
			warn("Infinite yield possible on WaitForChild(" .. name .. ") on " .. tostring(D[inst].props.Name))
		end
	end
	return c
end
function M.AddTag(inst, tag)
	D[inst].tags[tag] = true
end
function M.RemoveTag(inst, tag)
	D[inst].tags[tag] = nil
end
function M.HasTag(inst, tag)
	return D[inst].tags[tag] == true
end
function M.GetFullName(inst)
	local names = {}
	local p = inst
	while p and p ~= game do
		table.insert(names, 1, D[p].props.Name)
		p = D[p].parent
	end
	return table.concat(names, ".")
end

--------------------------------------------------------------------------------
-- Class-specific behaviour
--------------------------------------------------------------------------------
Getters.BasePart = {
	Position = function(inst, d)
		return d.props.CFrame.p
	end,
}
Setters.BasePart = {
	Position = function(inst, d, v)
		d.props.CFrame = cf(v, d.props.CFrame.m)
	end,
	Shape = function(inst, d, v)
		d.props.Shape = v
		if typeof(v) == "EnumItem" and v.Name == "Ball" then
			local s = d.props.Size.X
			d.props.Size = v3(s, s, s)
		end
	end,
}
Methods.BasePart = {
	SetNetworkOwner = function(inst)
		local d = D[inst]
		if not inWorkspace(inst) then
			error("Network Ownership API can only be called on parts in Workspace", 2)
		end
		if d.props.Anchored then
			error("Network Ownership API cannot be called on Anchored parts or parts welded to Anchored parts.", 2)
		end
		if __isClient then
			error("SetNetworkOwner can only be called from the server", 2)
		end
	end,
	PivotTo = function(inst, c)
		D[inst].props.CFrame = c
	end,
	GetPivot = function(inst)
		return D[inst].props.CFrame
	end,
	ApplyImpulse = function() end,
	GetMass = function()
		return 1
	end,
}
Getters.Attachment = {
	Position = function(inst, d)
		return d.props.CFrame.p
	end,
	WorldPosition = function(inst, d)
		local p = d.parent
		if p and classIsA(D[p].cls, "BasePart") then
			return D[p].props.CFrame * d.props.CFrame.p
		end
		return d.props.CFrame.p
	end,
	WorldCFrame = function(inst, d)
		local p = d.parent
		if p and classIsA(D[p].cls, "BasePart") then
			return D[p].props.CFrame * d.props.CFrame
		end
		return d.props.CFrame
	end,
}
Setters.Attachment = {
	Position = function(inst, d, v)
		d.props.CFrame = cf(v, d.props.CFrame.m)
	end,
	WorldPosition = function(inst, d, v)
		local p = d.parent
		if p and classIsA(D[p].cls, "BasePart") then
			d.props.CFrame = cf(cfInverse(D[p].props.CFrame) * v, d.props.CFrame.m)
		else
			d.props.CFrame = cf(v, d.props.CFrame.m)
		end
	end,
}

local function modelParts(model)
	local out = {}
	for _, x in ipairs(descendants(model)) do
		if classIsA(D[x].cls, "BasePart") then
			table.insert(out, x)
		end
	end
	return out
end
local function modelPivot(model)
	local pp = D[model].props.PrimaryPart
	if pp then
		return D[pp].props.CFrame
	end
	local parts = modelParts(model)
	if parts[1] then
		return D[parts[1]].props.CFrame
	end
	return CFrame.new()
end
Methods.Model = {
	PivotTo = function(model, target)
		assert(typeof(target) == "CFrame", "PivotTo expects a CFrame")
		local delta = target * cfInverse(modelPivot(model))
		for _, p in ipairs(modelParts(model)) do
			local nc = delta * D[p].props.CFrame
			-- re-orthonormalize to stop float drift
			local m = nc.m
			local x = v3(m[1], m[4], m[7]).Unit
			local y = v3(m[2], m[5], m[8])
			y = (y - x * x:Dot(y)).Unit
			local z = x:Cross(y)
			D[p].props.CFrame = cf(nc.p, { x.X, y.X, z.X, x.Y, y.Y, z.Y, x.Z, y.Z, z.Z })
		end
	end,
	GetPivot = function(model)
		return modelPivot(model)
	end,
	GetBoundingBox = function(model)
		return modelPivot(model), v3(4, 5, 2)
	end,
	GetExtentsSize = function()
		return v3(4, 5, 2)
	end,
}

local function charModel(hum)
	local m = D[hum].parent
	return m
end
Setters.Humanoid = {
	Health = function(hum, d, v)
		local maxH = d.props.MaxHealth or 100
		v = math.clamp(v, 0, maxH)
		d.props.Health = v
		if v <= 0 and not d.dead then
			d.dead = true
			d.moveTarget = nil
			sig(hum, "Died"):Fire()
		end
	end,
}
Methods.Humanoid = {
	TakeDamage = function(hum, amount)
		assert(type(amount) == "number", "TakeDamage expects a number")
		local m = charModel(hum)
		if m and M.FindFirstChildOfClass(m, "ForceField") then
			return
		end
		hum.Health = (D[hum].props.Health or 0) - amount
	end,
	MoveTo = function(hum, pos)
		assert(isV3(pos), "MoveTo expects Vector3")
		D[hum].moveTarget = pos
	end,
	Move = function() end,
	ChangeState = function() end,
	GetState = function()
		return Enum.HumanoidStateType.Running
	end,
	LoadAnimation = function(hum, anim)
		return Methods.Animator.LoadAnimation(hum, anim)
	end,
	UnequipTools = function(hum)
		local m = charModel(hum)
		local p = game:GetService("Players"):GetPlayerFromCharacter(m)
		if p then
			for _, t in ipairs(D[m].children) do
				if D[t].cls == "Tool" then
					t.Parent = M.FindFirstChildOfClass(p, "Backpack")
				end
			end
		end
	end,
	EquipTool = function(hum, tool)
		tool.Parent = charModel(hum)
	end,
}
Methods.Animator = {
	LoadAnimation = function(animator, anim)
		assert(typeof(anim) == "Instance" and D[anim].cls == "Animation", "LoadAnimation expects an Animation")
		local id = D[anim].props.AnimationId
		assert(type(id) == "string" and id:match("^rbxassetid://%d+$"), "bad AnimationId " .. tostring(id))
		local tr = makeInstance("AnimationTrack", nil, true)
		return tr
	end,
}
Methods.AnimationTrack = {
	Play = function(tr)
		D[tr].props.IsPlaying = true
	end,
	Stop = function(tr)
		D[tr].props.IsPlaying = false
	end,
	AdjustSpeed = function() end,
	AdjustWeight = function() end,
}
-- 再生中かどうかと位置だけ真似る（Play したら少し進んだことにする。Pause は位置を残す）
Methods.Sound = {
	Play = function(snd)
		D[snd].props.IsPlaying = true
		D[snd].props.TimePosition = 0.5
		D[snd].plays = (D[snd].plays or 0) + 1
	end,
	Stop = function(snd)
		D[snd].props.IsPlaying = false
		D[snd].props.TimePosition = 0
	end,
	Pause = function(snd)
		D[snd].props.IsPlaying = false
	end,
	Resume = function(snd)
		D[snd].props.IsPlaying = true
		D[snd].resumes = (D[snd].resumes or 0) + 1
	end,
}

-- Services ------------------------------------------------------------------
local services = {}
game = makeInstance("DataModel", nil, true)
D[game].props.Name = "Game"
local function getService(name)
	if services[name] then
		return services[name]
	end
	local c = CLASSES[name]
	if not c then
		error("'" .. tostring(name) .. "' is not a valid Service name", 2)
	end
	local s = makeInstance(name, nil, true)
	D[s].props.Name = name
	setParent(s, game)
	services[name] = s
	return s
end
Methods.DataModel = {
	GetService = function(_, name)
		return getService(name)
	end,
	FindService = function(_, name)
		return services[name]
	end,
	IsLoaded = function()
		return true
	end,
	BindToClose = function() end,
}
Getters.Players = {
	LocalPlayer = function()
		return __localPlayer
	end,
}
Getters.DataModel = {
	Workspace = function()
		return workspace
	end,
	PlaceId = function()
		return 0
	end,
	JobId = function()
		return ""
	end,
}

workspace = getService("Workspace")
local Workspace = workspace
local terrain = makeInstance("Terrain", nil, true)
D[terrain].props.Name = "Terrain"
setParent(terrain, workspace)
local camera = makeInstance("Camera", nil, true)
D[camera].props.Name = "Camera"
D[camera].props.CFrame = CFrame.new(v3(0, 20, 20), v3(0, 0, 0))
D[camera].props.ViewportSize = v2(1280, 720)
setParent(camera, workspace)
D[camera].props.Focus = CFrame.new(0, 5, 0)
D[camera].props.FieldOfView = 70
D[workspace].props.CurrentCamera = camera
D[workspace].props.Terrain = terrain
D[workspace].props.Gravity = 196.2

local function raycastParts(origin, dir, params)
	local filter, include = nil, false
	if params then
		local pd = params
		filter = pd.FilterDescendantsInstances
		include = pd.FilterType == Enum.RaycastFilterType.Include
	end
	local best, bestT, bestN
	local len = dir.Magnitude
	if len == 0 then
		return nil
	end
	for part in pairs(__allParts) do
		local pd = D[part]
		if pd and not pd.destroyed and pd.props.CanQuery ~= false then
			local skip = false
			if filter then
				local hit = false
				for _, f in ipairs(filter) do
					if part == f or isDescendantOf(part, f) then
						hit = true
						break
					end
				end
				skip = (include and not hit) or (not include and hit)
			end
			if not skip then
				local inv = cfInverse(pd.props.CFrame)
				local o = inv * origin
				local dd = mulMV(inv.m, dir)
				local h = pd.props.Size / 2
				local tmin, tmax = 0, 1
				local nAxis, nSign = nil, 0
				local ok = true
				for _, ax in ipairs({ "X", "Y", "Z" }) do
					local oa, da, ha = o[ax], dd[ax], h[ax]
					if math.abs(da) < 1e-9 then
						if oa < -ha or oa > ha then
							ok = false
							break
						end
					else
						local t1, t2 = (-ha - oa) / da, (ha - oa) / da
						local s = -1
						if t1 > t2 then
							t1, t2 = t2, t1
							s = 1
						end
						if t1 > tmin then
							tmin = t1
							nAxis, nSign = ax, s
						end
						if t2 < tmax then
							tmax = t2
						end
						if tmin > tmax then
							ok = false
							break
						end
					end
				end
				if ok and nAxis and (not bestT or tmin < bestT) then
					best, bestT = part, tmin
					local ln = v3(nAxis == "X" and nSign or 0, nAxis == "Y" and nSign or 0, nAxis == "Z" and nSign or 0)
					bestN = mulMV(pd.props.CFrame.m, ln)
				end
			end
		end
	end
	if best then
		local pos = origin + dir * bestT
		return setmetatable({
			Instance = best,
			Position = pos,
			Normal = bestN,
			Distance = len * bestT,
			Material = D[best].props.Material,
		}, { __type = "RaycastResult" })
	end
	return nil
end
Methods.Workspace = {
	Raycast = function(_, origin, dir, params)
		assert(isV3(origin) and isV3(dir), "Raycast expects Vector3s")
		if params ~= nil then
			assert(typeof(params) == "RaycastParams", "Raycast expects RaycastParams")
		end
		return raycastParts(origin, dir, params)
	end,
	GetServerTimeNow = function()
		return 1765000000 + __now
	end,
	Spherecast = function(_, origin, r, dir, params)
		return raycastParts(origin, dir, params)
	end,
	GetPartBoundsInRadius = function()
		return {}
	end,
}
local RaycastParams = {}
local RPMT = { __type = "RaycastParams" }
RPMT.__index = function(_, k)
	if k == "AddToFilter" then
		return function(self, x)
			table.insert(self.FilterDescendantsInstances, x)
		end
	end
	error(tostring(k) .. " is not a valid member of RaycastParams", 2)
end
RPMT.__newindex = function(t, k, v)
	if k == "FilterType" then
		assert(typeof(v) == "EnumItem" and v.EnumType.Name == "RaycastFilterType", "bad FilterType")
	elseif k == "FilterDescendantsInstances" then
		assert(type(v) == "table", "FilterDescendantsInstances expects a table")
		for _, x in ipairs(v) do
			assert(typeof(x) == "Instance", "FilterDescendantsInstances must contain Instances")
		end
	elseif k ~= "RespectCanCollide" and k ~= "CollisionGroup" and k ~= "IgnoreWater" and k ~= "BruteForceAllSlow" then
		error(tostring(k) .. " is not a valid member of RaycastParams", 2)
	end
	rawset(t, k, v)
end
RaycastParams.new = function()
	local t = setmetatable({}, RPMT)
	rawset(t, "FilterType", Enum.RaycastFilterType.Exclude)
	rawset(t, "FilterDescendantsInstances", {})
	return t
end

Methods.Camera = {
	ViewportPointToRay = function(cam, x, y)
		local c = D[cam].props.CFrame
		return Ray.new(c.p, c.LookVector)
	end,
	ScreenPointToRay = function(cam, x, y)
		local c = D[cam].props.CFrame
		return Ray.new(c.p, c.LookVector)
	end,
	WorldToViewportPoint = function()
		return v3(0, 0, 0), true
	end,
}

-- Players
local Players = getService("Players")
D[Players].props.CharacterAutoLoads = true
local __players = {}
Methods.Players = {
	GetPlayers = function()
		local l = {}
		for _, c in ipairs(D[Players].children) do
			if D[c].cls == "Player" then
				table.insert(l, c)
			end
		end
		return l
	end,
	GetPlayerByUserId = function(_, id)
		for _, c in ipairs(D[Players].children) do
			if D[c].cls == "Player" and D[c].props.UserId == id then
				return c
			end
		end
		return nil
	end,
	GetPlayerFromCharacter = function(_, ch)
		if ch == nil then
			return nil
		end
		for _, c in ipairs(D[Players].children) do
			if D[c].cls == "Player" and D[c].props.Character == ch then
				return c
			end
		end
		return nil
	end,
}

local function makeRig(name)
	local m = makeInstance("Model", nil, true)
	D[m].props.Name = name or "Rig"
	local function part(n, size, offset)
		local p = makeInstance("Part", nil, true)
		D[p].props.Name = n
		D[p].props.Size = size
		D[p].props.CFrame = CFrame.new(offset)
		setParent(p, m)
		return p
	end
	local hrp = part("HumanoidRootPart", v3(2, 2, 1), v3(0, 0, 0))
	D[hrp].props.Transparency = 1
	part("LowerTorso", v3(2, 0.4, 1), v3(0, -0.2, 0))
	part("UpperTorso", v3(2, 1.6, 1), v3(0, 0.8, 0))
	part("Head", v3(1.2, 1.2, 1.2), v3(0, 2.2, 0))
	part("RightHand", v3(0.3, 0.3, 0.3), v3(1.5, -0.8, 0))
	local hum = makeInstance("Humanoid", nil, true)
	D[hum].props.HipHeight = 2.0
	setParent(hum, m)
	local animator = makeInstance("Animator", nil, true)
	setParent(animator, hum)
	-- R15 の関節（部位は一部しか作らないので、関節は今ある部位の下に置く）
	local function joint(n, parentName)
		local j = makeInstance("Motor6D", nil, true)
		D[j].props.Name = n
		D[j].props.Transform = CFrame.new()
		D[j].props.C0 = CFrame.new()
		D[j].props.C1 = CFrame.new()
		for _, c in ipairs(D[m].children) do
			if D[c].props.Name == parentName then
				setParent(j, c)
			end
		end
	end
	for _, jn in ipairs({ "Root" }) do
		joint(jn, "LowerTorso")
	end
	for _, jn in ipairs({ "Waist", "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow" }) do
		joint(jn, "UpperTorso")
	end
	for _, jn in ipairs({ "RightHip", "LeftHip", "RightKnee", "LeftKnee" }) do
		joint(jn, "LowerTorso")
	end
	joint("Neck", "Head")
	joint("RightWrist", "RightHand")
	D[m].props.PrimaryPart = hrp
	return m
end
local function createRig(_, desc, rigType)
	assert(typeof(desc) == "Instance" and D[desc].cls == "HumanoidDescription", "expects HumanoidDescription")
	assert(typeof(rigType) == "EnumItem", "expects rig type")
	task.wait(0.05)
	return makeRig("Rig")
end
Methods.Players.CreateHumanoidModelFromDescription = createRig
Methods.Players.CreateHumanoidModelFromDescriptionAsync = createRig

local nextUserId = 1000
local function __addPlayer(name, userId)
	nextUserId += 1
	local p = makeInstance("Player", nil, true)
	D[p].props.Name = name
	D[p].props.DisplayName = name
	D[p].props.UserId = userId or nextUserId
	local bp = makeInstance("Backpack", nil, true)
	D[bp].props.Name = "Backpack"
	setParent(bp, p)
	local sg = makeInstance("StarterGear", nil, true)
	D[sg].props.Name = "StarterGear"
	setParent(sg, p)
	local pg = makeInstance("PlayerGui", nil, true)
	D[pg].props.Name = "PlayerGui"
	setParent(pg, p)
	setParent(p, Players)
	sig(Players, "PlayerAdded"):Fire(p)
	return p
end
local function __removePlayer(p)
	sig(Players, "PlayerRemoving"):Fire(p)
	local ch = D[p].props.Character
	if ch then
		M.Destroy(ch)
	end
	M.Destroy(p)
end

Methods.Player = {
	LoadCharacter = function(p)
		local d = D[p]
		if d.props.Character then
			M.Destroy(d.props.Character)
		end
		local oldBp = M.FindFirstChildOfClass(p, "Backpack")
		if oldBp then
			M.Destroy(oldBp)
		end
		local bp = makeInstance("Backpack", nil, true)
		D[bp].props.Name = "Backpack"
		setParent(bp, p)
		local sg = M.FindFirstChildOfClass(p, "StarterGear")
		if sg then
			for _, t in ipairs(D[sg].children) do
				setParent(M.Clone(t), bp)
			end
		end
		local ch = makeRig(d.props.Name)
		local spawnAt = d.props.RespawnLocation
		local pos = spawnAt and D[spawnAt].props.CFrame * v3(0, 3, 0) or v3(0, 5, 0)
		Methods.Model.PivotTo(ch, CFrame.new(pos))
		d.props.Character = ch
		setParent(ch, workspace)
		sig(p, "CharacterAdded"):Fire(ch)
		local hum = M.FindFirstChildOfClass(ch, "Humanoid")
		local dur = spawnAt and D[spawnAt].props.Duration or 10
		if dur and dur > 0 then
			local ff = makeInstance("ForceField", nil, true)
			D[ff].props.Name = "ForceField"
			setParent(ff, ch)
			task.delay(dur, function()
				if D[ff] and not D[ff].destroyed then
					M.Destroy(ff)
				end
			end)
		end
		-- default Health script
		task.spawn(function()
			while D[hum] and not D[hum].destroyed and not D[hum].dead do
				task.wait(1)
				if not D[hum].dead and D[hum].props.Health < D[hum].props.MaxHealth then
					hum.Health = math.min(D[hum].props.MaxHealth, D[hum].props.Health + 1)
				end
			end
		end)
	end,
	Kick = function(p)
		__removePlayer(p)
	end,
	GetMouse = function()
		return { Hit = CFrame.new() }
	end,
}

-- Tools: equip/unequip helpers for the harness
local function __equip(p, toolName)
	local ch = D[p].props.Character
	local bp = M.FindFirstChildOfClass(p, "Backpack")
	for _, t in ipairs(D[ch].children) do
		if D[t].cls == "Tool" then
			setParent(t, bp)
			sig(t, "Unequipped"):Fire()
		end
	end
	for _, t in ipairs(D[bp].children) do
		if D[t].cls == "Tool" and D[t].props.Name == toolName then
			setParent(t, ch)
			sig(t, "Equipped"):Fire()
			return t
		end
	end
	error("tool not found: " .. toolName)
end

-- Remotes (loopback network)
local function checkNetArgs(...)
	for i = 1, select("#", ...) do
		local a = select(i, ...)
		if type(a) == "function" then
			error("cannot send functions over the network", 3)
		end
	end
end
Methods.RemoteEvent = {
	FireClient = function(re, p, ...)
		assert(typeof(p) == "Instance" and D[p].cls == "Player", "FireClient: first arg must be a Player")
		checkNetArgs(...)
		table.insert(__netlog, { t = __now, remote = D[re].props.Name, to = D[p].props.Name, args = table.pack(...) })
		if __localPlayer == p and D[re].sigs.OnClientEvent then
			local args = table.pack(...)
			task.defer(function()
				sig(re, "OnClientEvent"):Fire(table.unpack(args, 1, args.n))
			end)
		end
	end,
	FireAllClients = function(re, ...)
		checkNetArgs(...)
		table.insert(__netlog, { t = __now, remote = D[re].props.Name, to = "*", args = table.pack(...) })
		if __localPlayer and D[re].sigs.OnClientEvent then
			local args = table.pack(...)
			task.defer(function()
				sig(re, "OnClientEvent"):Fire(table.unpack(args, 1, args.n))
			end)
		end
	end,
	FireServer = function(re, ...)
		checkNetArgs(...)
		local args = table.pack(...)
		table.insert(__netlog, { t = __now, remote = D[re].props.Name, to = "server", args = args })
		task.defer(function()
			sig(re, "OnServerEvent"):Fire(__localPlayer, table.unpack(args, 1, args.n))
		end)
	end,
}
Methods.RemoteFunction = {
	InvokeServer = function(rf, ...)
		local cb = D[rf].props.OnServerInvoke
		assert(cb, "OnServerInvoke not set for " .. D[rf].props.Name)
		return cb(__localPlayer, ...)
	end,
}
Methods.BindableEvent = {
	Fire = function(be, ...)
		sig(be, "Event"):Fire(...)
	end,
}

-- HttpService（JSON だけ）
local function jsonEncode(v)
	local t = type(v)
	if t == "nil" then
		return "null"
	elseif t == "boolean" then
		return tostring(v)
	elseif t == "number" then
		assert(v == v and v ~= math.huge and v ~= -math.huge, "JSONEncode: bad number")
		if v == math.floor(v) and math.abs(v) < 1e15 then
			return string.format("%d", v)
		end
		return string.format("%.14g", v)
	elseif t == "string" then
		return '"'
			.. v:gsub('[%c"\\]', function(c)
				local map = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
				return map[c] or string.format("\\u%04x", string.byte(c))
			end)
			.. '"'
	elseif t == "table" then
		if next(v) == nil or #v > 0 then
			local o = {}
			for _, x in ipairs(v) do
				table.insert(o, jsonEncode(x))
			end
			return "[" .. table.concat(o, ",") .. "]"
		end
		local o = {}
		for k, x in pairs(v) do
			assert(type(k) == "string", "JSONEncode: mixed keys")
			table.insert(o, jsonEncode(k) .. ":" .. jsonEncode(x))
		end
		return "{" .. table.concat(o, ",") .. "}"
	end
	error("JSONEncode: can't encode " .. t)
end
local function jsonDecode(str)
	local i = 1
	local function ws()
		i = string.find(str, "[^ \t\r\n]", i) or #str + 1
	end
	local value
	function value()
		ws()
		local c = string.sub(str, i, i)
		if c == "{" then
			i += 1
			local o = {}
			ws()
			if string.sub(str, i, i) == "}" then
				i += 1
				return o
			end
			while true do
				local k = value()
				ws()
				assert(string.sub(str, i, i) == ":", "JSONDecode: expected :")
				i += 1
				o[k] = value()
				ws()
				local d = string.sub(str, i, i)
				i += 1
				if d == "}" then
					return o
				end
				assert(d == ",", "JSONDecode: expected ,")
			end
		elseif c == "[" then
			i += 1
			local o = {}
			ws()
			if string.sub(str, i, i) == "]" then
				i += 1
				return o
			end
			while true do
				table.insert(o, value())
				ws()
				local d = string.sub(str, i, i)
				i += 1
				if d == "]" then
					return o
				end
				assert(d == ",", "JSONDecode: expected ,")
			end
		elseif c == '"' then
			local out = {}
			i += 1
			while true do
				local ch = string.sub(str, i, i)
				assert(ch ~= "", "JSONDecode: unterminated string")
				if ch == '"' then
					i += 1
					break
				elseif ch == "\\" then
					local e = string.sub(str, i + 1, i + 1)
					if e == "u" then
						table.insert(out, utf8.char(tonumber(string.sub(str, i + 2, i + 5), 16)))
						i += 6
					else
						table.insert(out, ({ n = "\n", r = "\r", t = "\t" })[e] or e)
						i += 2
					end
				else
					table.insert(out, ch)
					i += 1
				end
			end
			return table.concat(out)
		elseif string.sub(str, i, i + 3) == "true" then
			i += 4
			return true
		elseif string.sub(str, i, i + 4) == "false" then
			i += 5
			return false
		elseif string.sub(str, i, i + 3) == "null" then
			i += 4
			return nil
		end
		local num = string.match(str, "^-?[%d%.eE+-]+", i)
		assert(num, "JSONDecode: bad value at " .. i)
		i += #num
		return tonumber(num)
	end
	local v = value()
	return v
end
Methods.HttpService = {
	JSONEncode = function(_, v)
		return jsonEncode(v)
	end,
	JSONDecode = function(_, s)
		assert(type(s) == "string", "JSONDecode expects a string")
		return jsonDecode(s)
	end,
}
-- TextService：「badword」を含む文字は # に置き換わる（本物の文字フィルターの代わり）
Methods.TextService = {
	FilterStringAsync = function(_, text, userId)
		assert(type(text) == "string" and type(userId) == "number", "FilterStringAsync args")
		task.wait(0.05)
		local filtered = string.find(string.lower(text), "badword", 1, true) and string.rep("#", #text) or text
		return {
			GetNonChatStringForBroadcastAsync = function()
				return filtered
			end,
		}
	end,
}

-- CollectionService
local CollectionService = getService("CollectionService")
local __dsData = {}
local __dsFail = false
Methods.DataStoreService = {
	GetDataStore = function(_, name)
		assert(type(name) == "string", "GetDataStore expects a name")
		__dsData[name] = __dsData[name] or {}
		local data = __dsData[name]
		local ds = {}
		function ds:GetAsync(key)
			assert(type(key) == "string", "key must be string")
			if __dsFail then
				error("502: API Services rejected request (mock)")
			end
			task.wait(0.05)
			return data[key] and table.clone(data[key]) or nil
		end
		function ds:SetAsync(key, value)
			assert(type(key) == "string", "key must be string")
			if __dsFail then
				error("502: API Services rejected request (mock)")
			end
			for k, v in pairs(value) do
				local t = type(v)
				assert(
					t == "number" or t == "string" or t == "boolean",
					"DataStore can't store " .. t .. " (" .. k .. ")"
				)
			end
			data[key] = table.clone(value)
		end
		function ds:UpdateAsync(key, fn)
			if __dsFail then
				error("502: API Services rejected request (mock)")
			end
			local nv = fn(data[key] and table.clone(data[key]) or nil)
			if nv ~= nil then
				ds:SetAsync(key, nv)
			end
			return nv
		end
		return ds
	end,
}
local tagAdded, tagRemoved = {}, {}
Methods.CollectionService = {
	AddTag = function(_, inst, tag)
		if D[inst].tags[tag] then
			return
		end
		D[inst].tags[tag] = true
		if tagAdded[tag] then
			tagAdded[tag]:Fire(inst)
		end
	end,
	RemoveTag = function(_, inst, tag)
		if not D[inst].tags[tag] then
			return
		end
		D[inst].tags[tag] = nil
		if tagRemoved[tag] then
			tagRemoved[tag]:Fire(inst)
		end
	end,
	HasTag = function(_, inst, tag)
		return D[inst].tags[tag] == true
	end,
	GetTagged = function(_, tag)
		local out = {}
		for _, x in ipairs(descendants(game)) do
			if D[x].tags[tag] then
				table.insert(out, x)
			end
		end
		return out
	end,
	GetInstanceAddedSignal = function(_, tag)
		tagAdded[tag] = tagAdded[tag] or newSignal("tag " .. tag)
		return tagAdded[tag]
	end,
	GetInstanceRemovedSignal = function(_, tag)
		tagRemoved[tag] = tagRemoved[tag] or newSignal("untag " .. tag)
		return tagRemoved[tag]
	end,
}

Methods.Debris = {
	AddItem = function(_, inst, t)
		task.delay(t or 10, function()
			if not D[inst].destroyed then
				M.Destroy(inst)
			end
		end)
	end,
}

Methods.TweenService = {
	Create = function(_, inst, info, props)
		assert(typeof(info) == "TweenInfo", "TweenService:Create expects TweenInfo")
		for k, v in pairs(props) do
			local mem = findMember(D[inst].cls, k)
			assert(mem and mem:sub(1, 1) == "P", "Tween property " .. k .. " is not a property of " .. D[inst].cls)
			local _, _, vt = mem:match("^(%a)|(%a*)|(.*)$")
			checkValue(D[inst].cls, k, vt, v)
		end
		local tw = makeInstance("Tween", nil, true)
		D[tw].tweenTarget = inst
		D[tw].tweenProps = props
		D[tw].tweenTime = info.Time
		return tw
	end,
	GetValue = function(_, a)
		return a
	end,
}
Methods.Tween = {
	Play = function(tw)
		local d = D[tw]
		task.delay(d.tweenTime, function()
			local inst = d.tweenTarget
			if D[inst] and not D[inst].destroyed then
				for k, v in pairs(d.tweenProps) do
					inst[k] = v
				end
			end
			sig(tw, "Completed"):Fire(Enum.PlaybackState.Completed)
		end)
	end,
	Cancel = function() end,
	Pause = function() end,
}

local RunService = getService("RunService")
local __bound = {} -- BindToRenderStep で登録された関数
Methods.RunService = {
	IsServer = function()
		return not __isClient
	end,
	IsClient = function()
		return __isClient
	end,
	IsStudio = function()
		return true
	end,
	IsRunning = function()
		return true
	end,
	BindToRenderStep = function(_, name, priority, fn)
		assert(
			type(name) == "string" and type(priority) == "number" and type(fn) == "function",
			"BindToRenderStep args"
		)
		__bound[name] = fn
	end,
	UnbindFromRenderStep = function(_, name)
		__bound[name] = nil
	end,
}

local UserInputService = getService("UserInputService")
D[UserInputService].props.TouchEnabled = false
D[UserInputService].props.MouseEnabled = true
D[UserInputService].props.KeyboardEnabled = true
D[UserInputService].props.GamepadEnabled = false
Methods.UserInputService = {
	GetMouseLocation = function()
		return v2(640, 360)
	end,
	IsKeyDown = function()
		return false
	end,
}

local __cas = {}
Methods.ContextActionService = {
	BindAction = function(_, name, fn, touch, ...)
		assert(type(name) == "string" and type(fn) == "function", "BindAction args")
		for i = 1, select("#", ...) do
			assert(typeof((select(i, ...))) == "EnumItem", "BindAction input types must be EnumItems")
		end
		__cas[name] = fn
	end,
	UnbindAction = function(_, name)
		__cas[name] = nil
	end,
	SetTitle = function(_, name)
		assert(__cas[name], "SetTitle on unbound action " .. name)
	end,
	SetPosition = function(_, name, pos)
		assert(__cas[name], "SetPosition on unbound action " .. name)
		assert(typeof(pos) == "UDim2", "SetPosition expects UDim2")
	end,
	SetImage = function() end,
	GetButton = function()
		return nil
	end,
}

-- modules / scripts --------------------------------------------------------------
local __modules = {}
local function require(m)
	if typeof(m) ~= "Instance" or D[m].cls ~= "ModuleScript" then
		error("require expects a ModuleScript", 2)
	end
	local d = D[m]
	if d.modDone then
		return d.modResult
	end
	if d.modRunning then
		error("Recursive require detected", 2)
	end
	d.modRunning = true
	local r = d.modFn(m)
	d.modDone = true
	d.modResult = r
	return r
end
local function __makeScript(cls, name, parent, fn)
	local s = makeInstance(cls, nil, true)
	D[s].props.Name = name
	D[s].modFn = fn
	setParent(s, parent)
	return s
end
local function __runScript(s)
	__spawn(D[s].modFn, s)
end

-- time stepping ----------------------------------------------------------------
local function __humanoidPhysics(dt)
	for part in pairs(__allParts) do
		local pd = D[part]
		if pd and pd.props.Name == "HumanoidRootPart" and not pd.destroyed then
			local model = pd.parent
			local hum = model and M.FindFirstChildOfClass(model, "Humanoid")
			if hum and not D[hum].dead and D[hum].moveTarget and not pd.props.Anchored then
				local target = D[hum].moveTarget
				local p = pd.props.CFrame.p
				local off = v3(target.X - p.X, 0, target.Z - p.Z)
				local dist = off.Magnitude
				local speed = D[hum].props.WalkSpeed or 16
				if dist < 0.3 then
					D[hum].moveTarget = nil
					sig(hum, "Running"):Fire(0)
					sig(hum, "MoveToFinished"):Fire(true)
				else
					local step = math.min(dist, speed * dt)
					local np = p + off.Unit * step
					Methods.Model.PivotTo(model, CFrame.lookAt(np, np + off.Unit))
					if not D[hum].wasRunning then
						sig(hum, "Running"):Fire(speed)
					end
				end
				D[hum].wasRunning = D[hum].moveTarget ~= nil
			end
		end
	end
end

local function __step(dt)
	__now += dt
	sig(RunService, "Stepped"):Fire(__now, dt)
	__humanoidPhysics(dt)
	sig(RunService, "Heartbeat"):Fire(dt)
	if __isClient or __localPlayer then
		sig(RunService, "RenderStepped"):Fire(dt)
		for _, fn in pairs(__bound) do
			fn(dt)
		end
	end
	local guard = 0
	while true do
		guard += 1
		if guard > 10000 then
			__logerr("scheduler: too many immediate resumes (infinite loop?)")
			break
		end
		local idx, best
		for i, e in ipairs(__queue) do
			if e.t <= __now and (not best or e.t < best.t) then
				idx, best = i, e
			end
		end
		if not idx then
			break
		end
		table.remove(__queue, idx)
		__resume(best.co, table.unpack(best.args, 1, best.args.n))
	end
end
local function __run(seconds, dt)
	dt = dt or 1 / 30
	local target = __now + seconds
	while __now < target - 1e-9 do
		__step(math.min(dt, target - __now))
	end
end
