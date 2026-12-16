-- 縄張りの仕組み（地元の店・激戦区の宣戦布告・保護・預かり・抗争ラウンド）と依頼のテスト
local fails = 0
local function check(c, msg)
	if c then print("  ok   " .. msg) else fails += 1; print("  FAIL " .. msg) end
end
local function tp(p, pos) p.Character:PivotTo(CFrame.new(pos + Vector3.new(0, 3, 0))) end
local function prompts(action)
	local o = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ProximityPrompt") and (action == nil or d.ActionText == action) then table.insert(o, d) end
	end
	return o
end
local function promptAt(pos, action)
	local best, bd
	for _, pp in ipairs(prompts(action)) do
		local d = (pp.Parent.Position - pos).Magnitude
		if not bd or d < bd then best, bd = pp, d end
	end
	return best
end
local function killThugsNear(pos, r)
	for _, m in ipairs(workspace.NPCs:GetChildren()) do
		local h = m:FindFirstChildOfClass("Humanoid")
		if h and h.DisplayName == "チンピラ" and (m:GetPivot().Position - pos).Magnitude < (r or 10) then h.Health = 0 end
	end
	__run(0.3)
end
local function lastToast(p)
	for i = #__netlog, 1, -1 do
		local e = __netlog[i]
		if e.remote == "Toast" and e.to == p.Name then return e.args[1] end
	end
	return nil
end
local function toastSince(p, mark, needle)
	for i = mark + 1, #__netlog do
		local e = __netlog[i]
		if e.remote == "Toast" and (e.to == "*" or e.to == p.Name) and string.find(e.args[1], needle, 1, true) then return true end
	end
	return false
end

local Config = require(game.ReplicatedStorage.MafiaConfig)
Config.TURF_ROUND = 300 -- テストでは5分で区切る
__runScript(__S.MafiaServer)
__run(2)
local Rm = game.ReplicatedStorage.MafiaRemotes

print("== six families + a guest")
local names = { "Alice", "Bob", "Cara", "Dan", "Eve", "Finn", "Gus" }
local P = {}
for i, n in ipairs(names) do P[i] = __addPlayer(n) end
__run(4)
local A, B, C, G = P[1], P[2], P[3], P[7]
local fams = {}
for i = 1, 6 do fams[P[i]:GetAttribute("FamilyKanji")] = true end
local nf = 0 for _ in pairs(fams) do nf += 1 end
check(nf == 6, "six players got six different families (" .. nf .. ")")
check(G:GetAttribute("FamilyKanji") == "", "7th player is a guest")
for _, i in ipairs({ 4, 5, 6 }) do __removePlayer(P[i]) end
__run(1)
for _, p in ipairs({ A, B, C, G }) do __equip(p, "Fists") end

print("== home turf")
local aHome = promptAt(Vector3.new(-10.8, 0, -46), "Claim turf")
check(aHome:GetAttribute("OwnerUserId") == A.UserId, "Alice's home stall prompt is only for Alice")
killThugsNear(Vector3.new(-10.8, 0, -46))
local mark = #__netlog
aHome.Triggered:Fire(B)
__run(0.1)
check(B:GetAttribute("TurfClaimed") == nil or B:GetAttribute("TurfClaimed") == 0, "Bob cannot take Alice's home stall")
check(toastSince(B, mark, "home turf"), "Bob told it's a home turf")
aHome.Triggered:Fire(A)
__run(0.1)
check(A:GetAttribute("TurfClaimed") == 1, "Alice runs her home stall")
check(aHome:GetAttribute("OwnerUserId") == -1, "claimed home stall prompt hidden for everyone")
check(#prompts("Declare war") == 0, "no war on home stalls")

print("== central: claim, declare war, capture")
local RAMEN = Vector3.new(10.8, 0, -123)
killThugsNear(RAMEN)
local ramen = promptAt(RAMEN, "Claim turf")
ramen.Triggered:Fire(A)
__run(0.1)
check(A:GetAttribute("TurfClaimed") == 2, "Alice took the central ramen stall")
check(ramen.ActionText == "Declare war" and ramen:GetAttribute("HideForUserId") == A.UserId, "others see Declare war")
tp(A, Vector3.new(-30, 0, -60))
tp(B, RAMEN + Vector3.new(-3, 0, 0))
mark = #__netlog
ramen.Triggered:Fire(B)
__run(0.3)
check(toastSince(A, mark, "declared war on your"), "Alice warned of the war")
check(toastSince(C, mark, "declared war over"), "the city hears about it")
check(ramen:GetAttribute("OwnerUserId") == -1, "prompt hidden while the war runs")
local function statusText()
	for _, d in ipairs(ramen.Parent:GetDescendants()) do
		if d:IsA("TextLabel") and (string.find(d.Text, "WAR", 1, true) or string.find(d.Text, "PROTECTED", 1, true) or string.find(d.Text, "HELD", 1, true)) then return d.Text end
	end
	return ""
end
print("  status:", statusText())
check(string.find(statusText(), "WAR DECLARED", 1, true) ~= nil, "shop shows the countdown")
__run(30)
check(A:GetAttribute("TurfClaimed") == 2 and B:GetAttribute("TurfClaimed") == nil or B:GetAttribute("TurfClaimed") == 0, "nothing taken during the warning")
__run(31)
mark = #__netlog
for i = 1, 100 do
	__run(0.25)
	B.Character.Humanoid.Health = 100
	tp(B, RAMEN + Vector3.new(-3, 0, 0)) -- 居酒屋のチンピラに押されても店の前に戻る
	if (B:GetAttribute("TurfClaimed") or 0) >= 1 then break end
end
print("  status after:", statusText())
check(B:GetAttribute("TurfClaimed") == 1, "Bob captured the ramen stall by holding the spot")
check(toastSince(A, mark, "was taken by Bob"), "Alice told she lost it")
check(string.find(statusText(), "PROTECTED", 1, true) ~= nil, "shop under protection after the takeover")
check(ramen:GetAttribute("HideForUserId") == B.UserId, "now Bob's")

print("== protection and retake lock")
mark = #__netlog
ramen.Triggered:Fire(C)
__run(0.1)
check(toastSince(C, mark, "is protected for"), "Cara blocked by protection")
__run(610)
mark = #__netlog
ramen.Triggered:Fire(A)
__run(0.1)
check(toastSince(A, mark, "can't retake"), "Alice can't retake for 15 minutes")

print("== defense")
tp(B, RAMEN + Vector3.new(-2, 0, 2))
tp(C, RAMEN + Vector3.new(-3, 0, -2))
local bMoney = B:GetAttribute("Money")
mark = #__netlog
ramen.Triggered:Fire(C)
__run(0.3)
check(toastSince(B, mark, "declared war on your"), "Cara declared war on Bob")
for i = 1, 200 / 0.5 do
	__run(0.5)
	B.Character.Humanoid.Health = 100
	C.Character.Humanoid.Health = 100
	tp(B, RAMEN + Vector3.new(-2, 0, 2))
	tp(C, RAMEN + Vector3.new(-3, 0, -2))
	if toastSince(B, mark, "You held") then break end
end
check(toastSince(B, mark, "You held"), "Bob held the shop by standing his ground")
check(B:GetAttribute("Money") > bMoney, "defense reward paid")
check(ramen:GetAttribute("HideForUserId") == B.UserId, "still Bob's")
check(toastSince(C, mark, "attack on"), "Cara told the attack failed")

print("== custody")
local YAKI = Vector3.new(10.8, 0, -161)
killThugsNear(YAKI)
local yaki = promptAt(YAKI, "Claim turf")
yaki.Triggered:Fire(A)
__run(0.1)
local collectY
for _, pp in ipairs(yaki.Parent:GetChildren()) do if pp:IsA("ProximityPrompt") and pp.ActionText == "Collect" then collectY = pp end end
check(collectY:GetAttribute("OwnerUserId") == A.UserId, "Alice owns the yakitori stall")
local aId = A.UserId
__removePlayer(A)
__run(1)
check(yaki:GetAttribute("OwnerUserId") == -1, "held: nobody can claim it")
local held = false
for _, d in ipairs(yaki.Parent:GetDescendants()) do if d:IsA("TextLabel") and string.find(d.Text, "HELD", 1, true) then held = true end end
check(held, "shop shows HELD")
__run(60)
local alive = 0
for _, m in ipairs(workspace.NPCs:GetChildren()) do
	local h = m:FindFirstChildOfClass("Humanoid")
	if h and h.Health > 0 and h.DisplayName == "チンピラ" and (m:GetPivot().Position - YAKI).Magnitude < 10 then alive += 1 end
end
check(alive == 0, "no thugs come back while it is held")
A = __addPlayer("Alice", aId)
__run(4)
check(collectY:GetAttribute("OwnerUserId") == aId, "returned to Alice when she came back")
__removePlayer(A)
__run(Config.CUSTODY_TIME + 5)
check(collectY:GetAttribute("OwnerUserId") == 0 and yaki:GetAttribute("OwnerUserId") == nil, "custody ran out: the stall is free again")

print("== turf round")
local board = Rm:GetAttribute("TurfBoard")
print("  board", board)
check(type(board) == "string" and string.find(board, "Bob", 1, true) ~= nil, "board lists Bob (holds the central ramen stall)")
local prize = false
for _, e in ipairs(__netlog) do
	if e.remote == "Toast" and e.to == B.Name and string.find(e.args[1], "Turf round", 1, true) then prize = true end
end
check(prize, "round prize paid to Bob")
check((Rm:GetAttribute("TurfRoundEnd") or 0) > workspace:GetServerTimeNow(), "next round end published")

print("== jobs (guest)")
local broker = prompts("Take a job")
check(#broker == 1, "broker at the station")
broker = broker[1]
local kinds = {}
for n = 1, 10 do
	if kinds.Courier and kinds.Collect and kinds.Patrol then break end
	__run(13)
	G.Character.Humanoid.Health = 100
	tp(G, Vector3.new(-24, 0, 9))
	local m0 = G:GetAttribute("Money")
	broker.Triggered:Fire(G)
	__run(0.5)
	local title = G:GetAttribute("JobTitle")
	if not title then print("  no job:", lastToast(G)) continue end
	local kind = string.find(title, "Courier", 1, true) and "Courier" or string.find(title, "Debt", 1, true) and "Collect" or "Patrol"
	for step = 1, 40 do
		if not G:GetAttribute("JobTitle") then break end
		G.Character.Humanoid.Health = 100
		local target = G:GetAttribute("JobTarget")
		if typeof(target) == "Vector3" then tp(G, target + Vector3.new(1.5, 0, 0)) end
		__run(0.5)
		for _, pp in ipairs(prompts()) do
			if pp:GetAttribute("OwnerUserId") == G.UserId and (pp.ActionText == "Pick up the package" or pp.ActionText == "Hand over the package" or pp.ActionText == "Collect the debt") then
				pp.Triggered:Fire(G)
				__run(0.3)
				break
			end
		end
		-- 逆らってきた借金持ちは倒す
		for _, m in ipairs(workspace.NPCs:GetChildren()) do
			local h = m:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 and m.Name == "Debtor" then h.Health = 0 end
		end
		__run(0.5)
	end
	local done = G:GetAttribute("JobTitle") == nil and G:GetAttribute("Money") > m0
	print("  job", kind, done and "done" or "not done", G:GetAttribute("Money") - m0, lastToast(G))
	if done then kinds[kind] = true end
end
check(kinds.Courier, "courier job completed")
check(kinds.Collect, "debt collection completed")
check(kinds.Patrol, "patrol completed")
check(G:GetAttribute("JobTarget") == nil and G:GetAttribute("JobStep") == nil, "job attributes cleared")
-- 時間切れ
__run(13)
tp(G, Vector3.new(-24, 0, 9))
broker.Triggered:Fire(G)
__run(0.5)
check(G:GetAttribute("JobTitle") ~= nil, "took another job")
__run(160)
check(G:GetAttribute("JobTitle") == nil and string.find(lastToast(G) or "", "time's up", 1, true) ~= nil, "job fails when time runs out")
local spots = 0
for _, d in ipairs(workspace:GetChildren()) do if d.Name == "JobSpot" then spots += 1 end end
check(spots == 0, "job spots cleaned up")
-- やめる
__run(13)
broker.Triggered:Fire(G)
__run(0.3)
broker.Triggered:Fire(G)
__run(0.1)
check(G:GetAttribute("JobTitle") ~= nil, "first talk while busy only asks")
broker.Triggered:Fire(G)
__run(0.1)
check(G:GetAttribute("JobTitle") == nil, "talking again drops the job")

print("== summary")
print("fails", fails, "errors", #__errors, "warnings", #__warnings)
