__runScript(__S.MafiaServer)
__run(2)
local a = __addPlayer("Alice")
local b = __addPlayer("Bob")
__run(6)
-- give Alice a higher rank to see a bigger HQ
a:SetAttribute("TurfClaimed", 2); a:SetAttribute("Money", 50000)
game.ReplicatedStorage.MafiaRemotes.Promote.OnServerInvoke(a)
__run(4)
-- 看板の見本（20種類を同じ店名で並べる。街から離れた北の空き地）
local World = require(game:GetService("ServerScriptService").MafiaWorld)
World.buildSignGallery(Vector3.new(-160, 0, 400))
World.buildSignGallery(Vector3.new(-160, 0, 440), {
	text = "DINER", bg = Color3.fromRGB(26, 40, 44), fg = Color3.fromRGB(255, 70, 70), font = Enum.Font.Oswald, short = "D", sculpt = "cup",
})
local stats = {}
for id, c in pairs(World.signDesignCount) do table.insert(stats, id .. "=" .. c) end
table.sort(stats)
print("SIGNS " .. table.concat(stats, " "))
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
