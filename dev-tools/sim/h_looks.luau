-- 服装の見本：箱の R15 人形に役ごとの服を着せて書き出す（dev-tools/render で絵にする）
local Looks = require(game:GetService("ServerScriptService").MafiaLooks)
local function part(m, name, size, pos)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = CFrame.new(pos)
	p.Anchored = true
	p.Parent = m
	return p
end
local function dummy(x)
	local m = Instance.new("Model")
	local o = Vector3.new(x, 0, 0)
	part(m, "Head", Vector3.new(1.2, 1.2, 1.2), o + Vector3.new(0, 5.6, 0))
	part(m, "UpperTorso", Vector3.new(2, 1.6, 1), o + Vector3.new(0, 4.2, 0))
	part(m, "LowerTorso", Vector3.new(2, 0.4, 1), o + Vector3.new(0, 3.2, 0))
	for _, s in ipairs({ { "Right", 1.5 }, { "Left", -1.5 } }) do
		part(m, s[1] .. "UpperArm", Vector3.new(1, 1.0, 1), o + Vector3.new(s[2], 4.45, 0))
		part(m, s[1] .. "LowerArm", Vector3.new(0.9, 1.0, 0.9), o + Vector3.new(s[2], 3.45, 0))
		part(m, s[1] .. "Hand", Vector3.new(0.8, 0.3, 0.8), o + Vector3.new(s[2], 2.8, 0))
		part(m, s[1] .. "UpperLeg", Vector3.new(1, 1.1, 1), o + Vector3.new(s[2] / 3, 2.45, 0))
		part(m, s[1] .. "LowerLeg", Vector3.new(0.95, 1.1, 0.95), o + Vector3.new(s[2] / 3, 1.35, 0))
		part(m, s[1] .. "Foot", Vector3.new(0.95, 0.4, 1.3), o + Vector3.new(s[2] / 3, 0.6, -0.15))
	end
	m.Parent = workspace
	return m
end
local roles = {
	{ "Thug", 1 }, { "Thug", 2 }, { "Thug", 3 }, { "Thug", 4 }, { "Thug", 5 }, { "Thug", 6 },
	{ "Guard", 1 }, { "Guard", 2 }, { "Raider", 1 }, { "Aniki", 1 }, { "Boss", 1 }, { "Boss", 2 },
	{ "Merchant", 1 }, { "Henchman", 1 }, { "Henchman", 2 }, { "Henchman", 3 },
}
for i, r in ipairs(roles) do
	math.randomseed(r[2] * 31 + i)
	local opts = r[1] == "Henchman" and { tier = r[2], familyColor = Color3.fromRGB(180, 40, 40), seed = 7 } or nil
	local m = dummy((i - 1) * 6)
	Looks.dress(m, Looks.outfit(r[1], opts))
	if r[1] == "Henchman" then
		Looks.holdProp(m, ({ "Bat", "Dosu", "Katana" })[r[2]])
	end
	print("ROLE", i, r[1], r[2])
end
-- 入れ墨の見本（タンクトップのチンピラを必ず1人）
do
	local o
	repeat
		o = Looks.outfit("Thug")
	until o.style == "tank"
	Looks.dress(dummy(#roles * 6), o)
	print("ROLE", #roles + 1, "Thug", "tank")
end

local function enc(v)
	local t = type(v)
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return "0" end
		return string.format("%.7g", v)
	elseif t == "string" then
		return '"' .. v:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n') .. '"'
	elseif t == "boolean" then return tostring(v)
	elseif t == "table" then
		if #v > 0 or next(v) == nil then
			local o = {} for _, x in ipairs(v) do table.insert(o, enc(x)) end
			return "[" .. table.concat(o, ",") .. "]"
		end
		local o = {} for k, x in pairs(v) do table.insert(o, enc(tostring(k)) .. ":" .. enc(x)) end
		return "{" .. table.concat(o, ",") .. "}"
	end
	return "null"
end
local n = 0
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("BasePart") then
		local dd = D[d]
		local cf = dd.props.CFrame
		local c = dd.props.Color or Color3.new(0.6, 0.6, 0.6)
		local rec = {
			p = { cf.p.X, cf.p.Y, cf.p.Z },
			m = cf.m,
			s = { dd.props.Size.X, dd.props.Size.Y, dd.props.Size.Z },
			c = { c.R, c.G, c.B },
			mat = dd.props.Material and dd.props.Material.Name or "Plastic",
			tr = dd.props.Transparency or 0,
			sh = (dd.props.Shape and dd.props.Shape.Name) or (d.ClassName == "WedgePart" and "Wedge") or "Block",
			cls = d.ClassName,
			rf = dd.props.Reflectance or 0,
		}
		local texts = {}
		for _, g in ipairs(d:GetChildren()) do
			if g:IsA("SurfaceGui") then
				local rects = {}
				for _, f in ipairs(g:GetDescendants()) do
					if f:IsA("Frame") then
						local st = f:FindFirstChildOfClass("UIStroke")
						local c = f.BackgroundColor3
						table.insert(rects, { x = f.Position.X.Scale, y = f.Position.Y.Scale, w = f.Size.X.Scale, h = f.Size.Y.Scale, rot = f.Rotation, c = { c.R, c.G, c.B }, a = 1 - f.BackgroundTransparency, round = f:FindFirstChildOfClass("UICorner") ~= nil, st = st and { st.Color.R, st.Color.G, st.Color.B, st.Thickness } or false })
					end
				end
				if #rects > 0 then table.insert(texts, { kind = "f", face = g.Face.Name, rects = rects }) end
				for _, l in ipairs(g:GetDescendants()) do
					if l:IsA("TextLabel") and l.Text ~= "" then
						local tc = l.TextColor3
						table.insert(texts, { kind = "s", face = g.Face.Name, text = l.Text, li = D[g].props.LightInfluence or 0, br = D[g].props.Brightness or 1, c = { tc.R, tc.G, tc.B }, ta = D[l].props.TextTransparency or 0, f = D[l].props.Font and D[l].props.Font.Name or nil, bg = l.BackgroundTransparency < 1 and { l.BackgroundColor3.R, l.BackgroundColor3.G, l.BackgroundColor3.B } or false })
					end
				end
			elseif g:IsA("BillboardGui") then
				local off = D[g].props.StudsOffsetWorldSpace or Vector3.zero
				local off2 = D[g].props.StudsOffset or Vector3.zero
				local lines = {}
				for _, l in ipairs(g:GetDescendants()) do
					if l:IsA("TextLabel") and l.Text ~= "" then
						local tc = l.TextColor3
						table.insert(lines, { text = l.Text, c = { tc.R, tc.G, tc.B } })
					end
				end
				if #lines > 0 then
					table.insert(texts, { kind = "b", off = { off.X + off2.X, off.Y + off2.Y, off.Z + off2.Z }, lines = lines })
				end
			elseif g:IsA("PointLight") or g:IsA("SpotLight") or g:IsA("SurfaceLight") then
				local lc = g.Color
				rec.light = { lc.R, lc.G, lc.B, g.Range, g.Brightness, g.ClassName == "SpotLight" and 1 or 0 }
			end
		end
		if #texts > 0 then rec.t = texts end
		print("PART " .. enc(rec))
		n += 1
	end
end
print("COUNT", n, "errors", #__errors)
