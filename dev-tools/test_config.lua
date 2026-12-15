Color3 = { fromRGB = function(r,g,b) return {r,g,b} end }
local Config = dofile(arg[1])
local fails = 0
local function eq(a, b, msg) if a ~= b then fails = fails + 1; print("FAIL", msg, tostring(a), "~=", tostring(b)) end end
eq(Config.FormatMoney(0), "0", "fmt0")
eq(Config.FormatMoney(999), "999", "fmt999")
eq(Config.FormatMoney(1000), "1,000", "fmt1000")
eq(Config.FormatMoney(123456), "123,456", "fmt123456")
eq(Config.FormatMoney(1234567.9), "1,234,567", "fmtFloat")
eq(Config.FormatMoney(-5000), "-5,000", "fmtNeg")
eq(Config.FormatMoney(nil), "0", "fmtNil")
eq(Config.Accuracy(10), 0.95, "acc10"); eq(Config.Accuracy(30), 0.95, "acc30")
eq(Config.Accuracy(45), 0.75, "acc45"); eq(Config.Accuracy(90), 0.5, "acc90"); eq(Config.Accuracy(91), 0, "acc91")
eq(Config.IsSafeZone({Z=10}), true, "safe"); eq(Config.IsSafeZone({Z=-1}), false, "notsafe")
local h, n = Config.TrialProgress(Config.Ranks[2], {turf=1}); eq(h,1,"tp have"); eq(n,2,"tp need")
h, n = Config.TrialProgress(Config.Ranks[2], {turf=5}); eq(h,2,"tp clamp")
h, n = Config.TrialProgress(Config.Ranks[3], {raids=0}); eq(h,0,"raid0"); eq(n,1,"raidneed")
eq(Config.NextGoal(1, {money=0, turf=0}), "Take over 2 shops as turf (0/2)", "goal1")
eq(Config.NextGoal(1, {money=100, turf=2}), "Save ¥5,000 for your promotion", "goal2")
eq(Config.NextGoal(1, {money=5000, turf=2}), "Talk to your superior at the office to get promoted!", "goal3")
eq(Config.NextGoal(2, {money=0, raids=0}), "Steal from the Kurogane-gumi safe (0/1)", "goal4")
eq(Config.NextGoal(3, {}), "More ranks are coming in the full game.", "goal5")
eq(Config.NextGoal(5, {}), "You run the family.", "goal6")
-- data sanity
for i, r in ipairs(Config.Ranks) do
  if i > 1 then assert(r.mentor and r.mentor.title and r.cost, "rank "..i) end
  assert(r.hq >= 1 and r.hq <= 4)
end
for id, s in pairs(Config.ShopTypes) do assert(Config.Ranks[s.minRank], id) end
for cid, c in pairs(Config.Catalogs) do for _, it in ipairs(c.items) do assert(Config.Items[it], it) end end
assert(Config.Items.Ammo10.price == 1000)
for k, v in pairs(Config.Text) do
  local _, c = v:gsub("%%[sd]", "")
  -- make sure format strings work with sample args
  local args = {}
  for _ = 1, c do table.insert(args, 1) end
  local ok, err = pcall(string.format, v, unpack(args))
  if not ok then fails = fails + 1; print("FAIL text", k, err) end
end
print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
