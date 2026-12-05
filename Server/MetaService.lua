-- MetaService (ServerScriptService > Modules 안의 ModuleScript, 이름: MetaService)
-- 캐릭터 성장 보조 시스템 세 가지를 한곳에서 관리한다.
--   1) 스킬 강화: 골드로 스킬 레벨업 (SkillLv_<스킬> Attribute)
--   2) 펫: 골드로 펫 기능 열기 / 레벨업(기능이 하나씩 늘어남) / 외형 선택 (Pet* Attribute 로 효과를 알린다)
--   3) 무한의 탑 최고 층 (TowerBest Attribute)
-- 저장: { Skills = {...}, Pet = { Unlocked, Level, Look, Color }, Tower = 최고층, Rift }

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local RunService = game:GetService("RunService")
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local Level = require(script.Parent:WaitForChild("LevelService"))
local Event = require(script.Parent:WaitForChild("EventService"))
local PetModel = require(script.Parent:WaitForChild("PetModel"))

local Meta = {}

local states = {} -- [player] = { Skills, Owned, Equipped, Tower }

local function notify(player, text)
	Remotes.Notify:FireClient(player, text)
end

------------------------------------------------------------
-- 펫 능력치 / 모델
------------------------------------------------------------
local PET_ATTRS = { "PetSpeed", "PetXp", "PetDamage", "PetCrit", "PetHaste", "PetAtkSpeed", "PetGold", "PetLoot", "PetGuard", "PetShoot", "PetMark" }

local function applyPetStats(player, state)
	for _, attr in ipairs(PET_ATTRS) do
		player:SetAttribute(attr, 0)
	end
	local pet = state.Pet
	if pet.Unlocked then
		for attr, value in pairs(Config.GetPetStats(pet.Level)) do
			player:SetAttribute(attr, value)
		end
	end
	player:SetAttribute("PetLevel", pet.Unlocked and pet.Level or 0)
	player:SetAttribute("PetLook", pet.Look)
end

-- 이 외형을 쓸 수 있는가: 처음부터 / 필드 군주를 쓰러뜨림 / 칭호(업적)를 땀
local function lookUnlocked(player, lookKey)
	local look = Config.Pet.Looks[lookKey]
	if not look then return false end
	local rule = look.Unlock
	if rule == "Free" then return true end
	if rule.Zone then return (player:GetAttribute("ClearedZone") or 0) >= rule.Zone end
	if rule.Ach then
		local ok, Quest = pcall(function() return require(script.Parent:WaitForChild("QuestService")) end)
		return ok and Quest.IsDone(player, rule.Ach) or false
	end
	return false
end

local function removePetModel(player)
	local character = player.Character
	if not character then return end
	-- 펫 모델이 여러 개 남아 있어도(예전 것이 안 지워진 경우) 전부 지운다. 몸에 남은 따라다니기 고정점도 같이 정리한다.
	for _, child in ipairs(character:GetChildren()) do
		if child.Name == "PetModel" then child:Destroy() end
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root then
		for _, child in ipairs(root:GetChildren()) do
			if child.Name == "PetAnchor" then child:Destroy() end
		end
	end
end

-- 캐릭터 옆을 둥둥 떠서 따라다니는 펫 (AlignPosition 으로 부드럽게 따라옴)
function Meta.RefreshPetModel(player)
	local state = states[player]
	removePetModel(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not state or not state.Pet.Unlocked or not root then return end
	local pet = state.Pet
	local color = Config.Pet.Colors[pet.Color] or Config.Pet.Colors[1]
	local okBuild, model = pcall(PetModel.Build, pet.Look, color)
	if not okBuild then
		warn("[Pet] Could not build model:", pet.Look, model)
		return
	end
	local body = model.PrimaryPart
	body.CFrame = root.CFrame * CFrame.new(3, 2.5, 3)

	local petAttachment = Instance.new("Attachment")
	petAttachment.Parent = body
	local anchorAttachment = Instance.new("Attachment")
	anchorAttachment.Name = "PetAnchor"
	anchorAttachment.Position = Vector3.new(3, 2.5, 3)
	anchorAttachment.Parent = root

	local align = Instance.new("AlignPosition")
	align.Attachment0 = petAttachment
	align.Attachment1 = anchorAttachment
	align.MaxForce = 40000
	align.Responsiveness = 12
	align.Parent = body

	local orient = Instance.new("AlignOrientation")
	orient.Attachment0 = petAttachment
	orient.Attachment1 = anchorAttachment
	orient.MaxTorque = 40000
	orient.Responsiveness = 12
	orient.Parent = body

	model.Parent = character
	pcall(function()
		body:SetNetworkOwner(nil)
	end)
	print(string.format("[Pet] Changed %s's follower pet to %s (color %d)", player.Name, tostring(pet.Look), pet.Color or 1))
end

------------------------------------------------------------
-- 클라이언트로 상태 보내기
------------------------------------------------------------
local function buildPayload(state)
	return { Skills = state.Skills, Branch = state.Branch, Pet = state.Pet, Tower = state.Tower, Talents = state.Talents }
end

function Meta.Push(player)
	local state = states[player]
	if state and player.Parent then
		local payload = buildPayload(state)
		local unlockedLooks = {}
		for _, key in ipairs(Config.Pet.LookOrder) do
			unlockedLooks[key] = lookUnlocked(player, key)
		end
		payload.UnlockedLooks = unlockedLooks
		Remotes.Meta:FireClient(player, "State", payload)
	end
end

------------------------------------------------------------
-- 불러오기 / 저장
------------------------------------------------------------
-- 특성 트리 (와우 방식): state.Talents = { [칸] = 점수, ["<칸>_S"] = "A"/"B" (선택 칸) }
local function talentSpent(talents)
	local spent, byRow = 0, {}
	for _, key in ipairs(Config.Talents.Order) do
		local node = Config.Talents[key]
		local rank = talents[key] or 0
		spent += rank
		byRow[node.Row] = (byRow[node.Row] or 0) + rank
	end
	return spent, byRow
end
local function syncTalents(player, state)
	local talents = state.Talents or {}
	for _, key in ipairs(Config.Talents.Order) do
		player:SetAttribute("Tal_" .. key, (talents[key] or 0) > 0 and talents[key] or nil)
		player:SetAttribute("TalS_" .. key, talents[key .. "_S"])
	end
	local spent = talentSpent(talents)
	player:SetAttribute("TalentLeft", math.max(0, Config.TalentPoints(player:GetAttribute("Level") or 1) - spent))
end
local function sanitizeTalents(saved)
	local out = {}
	if typeof(saved) ~= "table" then return out end
	for _, key in ipairs(Config.Talents.Order) do
		local node = Config.Talents[key]
		local rank = math.clamp(math.floor(tonumber(saved[key]) or 0), 0, node.Max)
		if rank > 0 then
			if node.Choice then
				local side = saved[key .. "_S"]
				if side == "A" or side == "B" then out[key], out[key .. "_S"] = 1, side end
			else
				out[key] = rank
			end
		end
	end
	-- 트리 모양이 바뀌어 예전에 찍은 점수가 지금 규칙에 안 맞으면 전부 돌려준다 (무료 초기화)
	local total = 0
	for _, key in ipairs(Config.Talents.Order) do
		local node = Config.Talents[key]
		total += out[key] or 0
		if (out[key] or 0) > 0 and Config.TalentPathSpent(out, node.Path, node.Row) < (Config.Talents.RowNeed[node.Row] or 0) then return {} end
	end
	if total > Config.Talents.MaxPoints then return {} end
	return out
end
-- 한 점 찍기: arg = "칸" 또는 "칸|A" (선택 칸)
local function spendTalent(player, arg)
	local state = states[player]
	if not state or typeof(arg) ~= "string" then return end
	local key, side = string.match(arg, "^(%w+)|?([AB]?)$")
	local node = key and Config.Talents[key]
	if not node or type(node) ~= "table" or not node.Row then return end
	local talents = state.Talents
	local spent = talentSpent(talents)
	if spent >= Config.TalentPoints(player:GetAttribute("Level") or 1) then
		notify(player, "No talent points left (you get 1 every 5 levels)")
		return
	end
	local above = Config.TalentPathSpent(talents, node.Path, node.Row) -- 같은 길 위쪽 줄에 쓴 점수
	if above < (Config.Talents.RowNeed[node.Row] or 0) then
		notify(player, string.format("🔒 Spend %d points higher up this path first", Config.Talents.RowNeed[node.Row]))
		return
	end
	if (talents[key] or 0) >= node.Max then return end
	if node.Choice then
		if side ~= "A" and side ~= "B" then return end
		talents[key .. "_S"] = side
	end
	talents[key] = (talents[key] or 0) + 1
	syncTalents(player, state)
	Meta.Push(player)
end
local function resetTalents(player)
	local state = states[player]
	if not state or next(state.Talents) == nil then return end
	local cost = Config.TalentResetCost(player:GetAttribute("Level") or 1)
	local gold = player:GetAttribute("Gold") or 0
	if gold < cost then
		notify(player, string.format("Not enough gold. (%d G needed)", cost))
		return
	end
	player:SetAttribute("Gold", gold - cost)
	state.Talents = {}
	syncTalents(player, state)
	notify(player, "🔁 Talents reset! All points are back")
	Meta.Push(player)
end

local function syncSkillAttributes(player, state)
	for _, key in ipairs(Config.Skills.UpgradeOrder) do
		player:SetAttribute("SkillLv_" .. key, state.Skills[key])
		for _, tier in ipairs(Config.SkillBranchTiers) do -- 고른 갈래 ("A" / "B", 안 골랐으면 비움)
			local picked = state.Branch[key] and state.Branch[key][tostring(tier)]
			player:SetAttribute("SkillBr" .. tier .. "_" .. key, (picked == "A" or picked == "B") and picked or nil)
		end
	end
end

function Meta.Load(player, saved)
	local state = { Sweep = { Depth = 0, Gold = 0 }, Pace = { Depth = 0, Secs = 0, Power = 0 }, Skills = {}, Branch = {}, Pet = { Unlocked = false, Level = 1, Look = "Orb", Color = 1 }, Tower = 0, Codex = { Kills = {}, Boss = {}, Sets = {}, Items = {}, ZoneKills = {}, Done = {} }, Depth = { All = 0 }, Rift = { BestScore = 0, BestBoss = 0, BestTime = 0, Week = 0, WeekBest = 0, Day = 0, Used = 0, Hints = {}, LvStats = {}, Paragon = { Xp = 0, Earned = 0, Stats = {} } } }
	for _, key in ipairs(Config.Skills.UpgradeOrder) do
		local level = typeof(saved) == "table" and typeof(saved.Skills) == "table" and tonumber(saved.Skills[key]) or 1
		state.Skills[key] = math.clamp(math.floor(level), 1, Config.SkillUpgrade.MaxLevel)
		local picks = {}
		for _, tier in ipairs(Config.SkillBranchTiers) do -- 저장된 갈래: 그 단계 레벨에 닿았고 정의된 길만 인정한다
			local savedPick = typeof(saved) == "table" and typeof(saved.Branch) == "table" and typeof(saved.Branch[key]) == "table" and saved.Branch[key][tostring(tier)]
			if (savedPick == "A" or savedPick == "B") and Config.SkillBranch[key] and Config.SkillBranch[key][tier] and state.Skills[key] >= tier then
				picks[tostring(tier)] = savedPick
			end
		end
		state.Branch[key] = picks
	end
	state.Talents = sanitizeTalents(typeof(saved) == "table" and saved.Talents)
	if typeof(saved) == "table" then
		if typeof(saved.Pet) == "table" then
			local p = saved.Pet
			state.Pet.Unlocked = p.Unlocked == true
			state.Pet.Level = math.clamp(math.floor(tonumber(p.Level) or 1), 1, Config.Pet.MaxLevel)
			if typeof(p.Look) == "string" and Config.Pet.Looks[p.Look] then state.Pet.Look = p.Look end
			state.Pet.Color = math.clamp(math.floor(tonumber(p.Color) or 1), 1, #Config.Pet.Colors)
		elseif typeof(saved.Owned) == "table" then -- 예전 저장(알 부화 방식): 펫이 하나라도 있었으면 기능을 열어 주고, 가장 높은 레벨을 이어받는다
			local best = 0
			for _, level in pairs(saved.Owned) do
				best = math.max(best, tonumber(level) or 0)
			end
			if best > 0 then
				state.Pet.Unlocked = true
				state.Pet.Level = math.clamp(math.floor(best), 1, Config.Pet.MaxLevel)
			end
		end
		if typeof(saved.Codex) == "table" then
			for _, group in ipairs({ "Kills", "Boss", "Sets", "Items", "ZoneKills" }) do
				if typeof(saved.Codex[group]) == "table" then
					for key, count in pairs(saved.Codex[group]) do
						if typeof(key) == "string" and #key <= 16 and tonumber(count) then state.Codex[group][key] = math.max(0, math.floor(tonumber(count))) end
					end
				end
			end
			if typeof(saved.Codex.Done) == "table" then -- 도감 완성한 구역 (11-30): 키 = 구역 번호 문자열
				for zone = 1, Config.Field.ZoneCount do
					if saved.Codex.Done[tostring(zone)] == true then state.Codex.Done[tostring(zone)] = true end
				end
			end
		end
		if typeof(saved.Depth) == "table" then -- 던전 깊이 최고 기록 (종류별)
			-- 종류별 기록이 있던 저장 데이터는 가장 높은 값 하나로 합친다
			local best = 0
			for _, key in ipairs({ "All", "Cave", "Ice", "Fire" }) do best = math.max(best, math.floor(tonumber(saved.Depth[key]) or 0)) end
			state.Depth.All = math.clamp(best, 0, Config.Dungeon.Depth.MaxDepth)
		end
		state.Tower = math.max(0, math.floor(tonumber(saved.Tower) or 0))
		if typeof(saved.Sweep) == "table" then -- 소탕: 최고 깊이를 마지막으로 깼을 때 번 골드
			state.Sweep = { Depth = math.clamp(math.floor(tonumber(saved.Sweep.Depth) or 0), 0, Config.Dungeon.Depth.MaxDepth), Gold = math.max(0, math.floor(tonumber(saved.Sweep.Gold) or 0)) }
		end
		if typeof(saved.Pace) == "table" and tonumber(saved.Pace.Ver) == Config.Dungeon.PaceVer then -- 마지막으로 깬 던전의 보스 처치 속도 (깊이 창의 예상 시간: DepthPace). 옛 형식(세트 효과 빠진 전투력)은 "기록 없음"
			state.Pace = { Depth = math.clamp(math.floor(tonumber(saved.Pace.Depth) or 0), 0, Config.Dungeon.Depth.MaxDepth), Secs = math.max(0, tonumber(saved.Pace.Secs) or 0), Power = math.max(0, math.floor(tonumber(saved.Pace.Power) or 0)), Ver = Config.Dungeon.PaceVer }
		end
		if typeof(saved.Rift) == "table" then
			state.Rift = { BestScore = math.max(0, math.floor(tonumber(saved.Rift.BestScore) or 0)), Day = math.floor(tonumber(saved.Rift.Day) or 0), Used = math.max(0, math.floor(tonumber(saved.Rift.Used) or 0)), Tip = saved.Rift.Tip == true, DungeonTip = saved.Rift.DungeonTip == true, DungeonDay = math.floor(tonumber(saved.Rift.DungeonDay) or 0), DungeonUsed = math.max(0, math.floor(tonumber(saved.Rift.DungeonUsed) or 0)), KeyDay = math.floor(tonumber(saved.Rift.KeyDay) or 0), KeyDropsTier = typeof(saved.Rift.KeyDropsTier) == "table" and { tonumber(saved.Rift.KeyDropsTier[1]) or 0, tonumber(saved.Rift.KeyDropsTier[2]) or 0, tonumber(saved.Rift.KeyDropsTier[3]) or 0 } or { 0, 0, 0 }, Hints = (function() local list = {} if typeof(saved.Rift.Hints) == "table" then for key, value in pairs(saved.Rift.Hints) do if typeof(key) == "string" and #key <= 24 and value == true then list[key] = true end end end return list end)(), GrowthTip = saved.Rift.GrowthTip == true, BestBoss = math.max(0, math.floor(tonumber(saved.Rift.BestBoss) or 0)), BestDealt = math.max(0, tonumber(saved.Rift.BestDealt) or 0), BestTime = math.max(0, math.floor(tonumber(saved.Rift.BestTime) or 0)), Week = math.floor(tonumber(saved.Rift.Week) or 0), WeekBest = math.max(0, tonumber(saved.Rift.WeekBest) or 0), IdleSeen = math.max(0, math.floor(tonumber(saved.Rift.IdleSeen) or 0)), LvStats = (function() local list = {} for _, key in ipairs(Config.LevelStats.Order) do list[key] = typeof(saved.Rift.LvStats) == "table" and math.clamp(math.floor(tonumber(saved.Rift.LvStats[key]) or 0), 0, 99) or 0 end return list end)(), LvGold = math.clamp(math.floor(tonumber(saved.Rift.LvGold) or 0), 0, Config.LevelStats.MaxGoldPoints), Paragon = (function() local p = typeof(saved.Rift.Paragon) == "table" and saved.Rift.Paragon or {} local stats = {} for _, key in ipairs(Config.Paragon.Order) do stats[key] = typeof(p.Stats) == "table" and math.clamp(math.floor(tonumber(p.Stats[key]) or 0), 0, Config.Paragon.Cap[key]) or 0 end return { Xp = math.max(0, math.floor(tonumber(p.Xp) or 0)), Earned = math.clamp(math.floor(tonumber(p.Earned) or 0), 0, Config.ParagonMaxPoints), Stats = stats } end)(), AugBoss = (function() local list = {} if typeof(saved.Rift.AugBoss) == "table" then for z = 1, Config.Field.ZoneCount do if saved.Rift.AugBoss[tostring(z)] == true then list[tostring(z)] = true end end end return list end)(), AugStone = (function() local list = {} if typeof(saved.Rift.AugStone) == "table" then for z = 1, #Config.Sets.ZoneAug do local v = math.clamp(math.floor(tonumber(saved.Rift.AugStone[tostring(z)]) or 0), 0, #Config.Guard.StoneCost) if v > 0 then list[tostring(z)] = v end end end return list end)(), Stones = math.max(0, math.floor(tonumber(saved.Rift.Stones) or 0)), AugSlot = (function() local src = saved.Rift.AugSlot if typeof(src) ~= "table" then return nil end local out = {} for i = 1, 3 do local z = math.floor(tonumber(src[i] or src[tostring(i)]) or 0) out[i] = (z >= 1 and z <= #Config.Sets.ZoneAug) and z or 0 end return out end)(), AugSlotLv = (function() local src = typeof(saved.Rift.AugSlotLv) == "table" and saved.Rift.AugSlotLv or {} local out = {} for i = 1, 3 do out[i] = math.clamp(math.floor(tonumber(src[i] or src[tostring(i)]) or 0), 0, #Config.AugSlots.Cost) end return out end)(), PrefSet = math.clamp(math.floor(tonumber(saved.Rift.PrefSet) or 0), 0, Config.Field.ZoneCount), AugDef = (function() local z = tonumber(saved.Rift.AugDef) if z == nil then return nil end z = math.floor(z) return (z >= 1 and z <= #Config.Sets.ZoneAug) and z or 0 end)(), PityL = math.max(0, math.floor(tonumber(saved.Rift.PityL) or 0)), PityM = math.max(0, math.floor(tonumber(saved.Rift.PityM) or 0)), BoxWeek = math.floor(tonumber(saved.Rift.BoxWeek) or 0), LordWeek = math.floor(tonumber(saved.Rift.LordWeek) or 0), FeverDay = math.floor(tonumber(saved.Rift.FeverDay) or 0), FeverUsed = math.max(0, math.floor(tonumber(saved.Rift.FeverUsed) or 0)), FirstClear = (function() -- 구역 군주 첫 처치 보상을 받은 구역 (없던 예전 저장: 이미 잡은 군주(AugBoss)는 받은 것으로)
				local src = typeof(saved.Rift.FirstClear) == "table" and saved.Rift.FirstClear or (typeof(saved.Rift.AugBoss) == "table" and saved.Rift.AugBoss or {})
				local list = {}
				for z = 1, Config.Field.ZoneCount do if src[tostring(z)] == true then list[tostring(z)] = true end end
				return list
			end)() }
		end
	end
	states[player] = state
	player:SetAttribute("TowerBest", state.Tower or 0) -- (무한의 탑 최고 층: 입장 창 / 칭호가 읽는다)
	player:SetAttribute("SweepDepth", state.Sweep.Depth)
	player:SetAttribute("SweepGold", state.Sweep.Gold)
	player:SetAttribute("PaceDepth", state.Pace.Depth)
	player:SetAttribute("PaceSecs", state.Pace.Secs)
	player:SetAttribute("PacePower", state.Pace.Power)
	player:SetAttribute("PaceVer", state.Pace.Ver or 0)
	for typeKey, best in pairs(state.Depth) do player:SetAttribute("DepthBest_" .. typeKey, best) end
	syncSkillAttributes(player, state)
	syncTalents(player, state)
	if not player:GetAttribute("TalentWatch") then -- 레벨이 오르면 남은 특성 점수도 다시 센다
		player:SetAttribute("TalentWatch", true)
		player:GetAttributeChangedSignal("Level"):Connect(function()
			local current = states[player]
			if current then syncTalents(player, current) end
		end)
	end
	applyPetStats(player, state)
	player:SetAttribute("RiftBest", state.Rift.BestScore)
	player:SetAttribute("RiftBossBest", state.Rift.BestBoss)
	player:SetAttribute("RiftTimeBest", state.Rift.BestTime)
	-- 도감 완성 구역 Attribute (11-30): Attribute 는 저장되지 않아서, 접속할 때마다 저장된 Done 에서 다시 세팅한다
	for zone = 1, Config.Field.ZoneCount do
		if state.Codex.Done[tostring(zone)] then player:SetAttribute("CodexZone" .. zone, 1) end
	end
	Meta.RefreshPetModel(player)
	Meta.Push(player)
end

-- 운영자 테스트용 (AdminService "MaxOut"): 스킬 / 펫 / 세트 효과 / 레벨 스탯 금 포인트를 전부 만렙으로
function Meta.AdminMax(player)
	local state = states[player]
	if not state then return false end
	for _, key in ipairs(Config.Skills.UpgradeOrder) do state.Skills[key] = Config.SkillUpgrade.MaxLevel end
	state.Pet.Unlocked = true
	state.Pet.Level = Config.Pet.MaxLevel
	local rift = state.Rift
	rift.LvGold = Config.LevelStats.MaxGoldPoints
	rift.AugBoss = {}
	for z = 1, Config.Field.ZoneCount do
		rift.AugBoss[tostring(z)] = true
	end
	syncSkillAttributes(player, state)
	applyPetStats(player, state)
	Meta.RefreshPetModel(player)
	Meta.Push(player)
	return true
end

function Meta.Serialize(player)
	local state = states[player]
	if not state then return nil end
	return { Skills = state.Skills, Branch = state.Branch, Pet = state.Pet, Tower = state.Tower, Rift = state.Rift, Codex = state.Codex, Depth = state.Depth, Sweep = state.Sweep, Pace = state.Pace, Talents = state.Talents }
end

function Meta.Forget(player)
	states[player] = nil
end

-- 도감: 몬스터 처치 수 / 구역별 몬스터 처치 수 / 구역 군주 처치 수 / 세트 장비 획득 수 (키는 문자열: "Slime", "3:Turret", "1", "Zone3")
--   zone 을 주면 구역별 칸(ZoneKills)도 같이 올린다 (11-30: 같은 Slime 도 1구역과 4구역을 따로 센다 — 구역 도감 완성 조건)
local function zoneKillTotal(state, zone)
	local pool = Config.Field.ZonePools and Config.Field.ZonePools[zone]
	if not pool then return 0 end
	local total = 0
	for key in pairs(pool) do
		total += state.Codex.ZoneKills[zone .. ":" .. key] or 0
	end
	return total
end

local function zoneCodexDone(state, zone)
	local pool = Config.Field.ZonePools and Config.Field.ZonePools[zone]
	if not pool then return false end
	local any = false
	for key in pairs(pool) do
		any = true
		if (state.Codex.ZoneKills[zone .. ":" .. key] or 0) <= 0 then return false end
	end
	if not any or (state.Codex.Boss[tostring(zone)] or 0) <= 0 then return false end
	-- 11-30 종태 님: "한 마리씩 잡아서 도감 오픈하는 게 조건이면 너무 쉬워" -> 그 구역에서 정해진 마릿수를 잡아야 완성 (12-03: 1구역 120 -> 400, 관문 3바퀴 + 처치 속도 보정)
	local need = Config.Codex.ZoneKillsNeeded and Config.Codex.ZoneKillsNeeded[zone] or 1
	return zoneKillTotal(state, zone) >= need
end

function Meta.CodexKill(player, typeKey, bossZone, zone)
	local state = states[player]
	if not state then return end
	local group, key = "Kills", typeKey
	if bossZone then group, key = "Boss", tostring(bossZone) end
	if typeof(key) ~= "string" then return end
	state.Codex[group][key] = (state.Codex[group][key] or 0) + 1
	if zone and group == "Kills" and (player:GetAttribute("Zone") == "Field" or bossZone) then
		local zoneKey = tostring(zone) .. ":" .. key
		if #zoneKey <= 16 then state.Codex.ZoneKills[zoneKey] = (state.Codex.ZoneKills[zoneKey] or 0) + 1 end
	end
	-- 도감 완성 (11-30): 그 구역 몬스터 전부 + 그 구역 군주 -> 그 구역 몬스터 피해 +10% (자동 지급, 받기 버튼 없음)
	local checkZone = zone or bossZone
	if checkZone and state.Codex.Done[tostring(checkZone)] ~= true and zoneCodexDone(state, checkZone) then
		state.Codex.Done[tostring(checkZone)] = true
		player:SetAttribute("CodexZone" .. checkZone, 1)
		notify(player, string.format("📖 Zone %d codex complete! Damage +%d%% to this zone's monsters", checkZone, math.floor((Config.Codex.ZoneBonus or 0) * 100 + 0.5)))
	end
end

-- 도감(아이템): 얻어 본 장비 등급 / 유니크 효과. 키: "부위등급" (예: "Armor3") / "U_유니크키" (예: "U_Split") -> 얻은 횟수
function Meta.CodexItem(player, slotKey, rarity, uniqueKey)
	local state = states[player]
	if not state then return end
	local items = state.Codex.Items
	if typeof(slotKey) == "string" and typeof(rarity) == "number" and rarity >= 1 and rarity <= #Config.Gear.RarityNames then
		local key = slotKey .. math.floor(rarity)
		if #key <= 16 then items[key] = (items[key] or 0) + 1 end
	end
	if typeof(uniqueKey) == "string" and Config.Uniques[uniqueKey] and uniqueKey ~= "Order" and #uniqueKey <= 14 then
		items["U_" .. uniqueKey] = (items["U_" .. uniqueKey] or 0) + 1
	end
end

-- 도감을 열 때: 지금 끼고 있는 뽑기 장비 등급과 가방 / 장착 중인 아이템을 훑어서, 업데이트 전에 얻은 것도 기록한다 (이미 기록된 것은 1 이상으로만 맞춘다)
local function scanCodexItems(player, state)
	local items = state.Codex.Items
	local function mark(key)
		if (items[key] or 0) < 1 and #key <= 16 then items[key] = 1 end
	end
	for _, slot in ipairs(Config.Gear.Slots) do
		local rarity = player:GetAttribute("Gear_" .. slot.Key .. "_R") or 0
		for r = 1, math.floor(rarity) do -- 더 높은 등급을 가졌으면 낮은 등급도 알 만큼 봤다고 친다
			mark(slot.Key .. r)
		end
	end
	local okI, Inventory = pcall(function() return require(script.Parent:WaitForChild("InventoryService")) end)
	if okI and Inventory.EachItem then
		Inventory.EachItem(player, function(item)
			if item.Slot and item.Rarity then mark(item.Slot .. math.floor(item.Rarity)) end
			if item.Unique and Config.Uniques[item.Unique] then mark("U_" .. item.Unique) end
		end)
	end
end

-- 이 구역 군주를 지금까지 몇 번 쓰러뜨렸나 (처음 쓰러뜨림 표시용)
function Meta.BossKills(player, zone)
	local state = states[player]
	return state and state.Codex.Boss[tostring(zone)] or 0
end

-- 던전 깊이 기록: 깬 깊이가 최고 기록보다 높으면 갱신한다. 반환: 새 기록인가, 최고 깊이
function Meta.DepthClear(player, typeKey, depth)
	local state = states[player]
	if not state or state.Depth[typeKey] == nil or typeof(depth) ~= "number" then return false, 0 end
	if depth > state.Depth[typeKey] then
		state.Depth[typeKey] = math.min(depth, Config.Dungeon.Depth.MaxDepth)
		player:SetAttribute("DepthBest_" .. typeKey, state.Depth[typeKey])
		return true, state.Depth[typeKey]
	end
	return false, state.Depth[typeKey]
end

-- 소탕 기록: 최고 깊이를 깰 때 실제로 번 골드를 적어 둔다 (그 깊이를 다시 깨면 최근 값으로 바뀐다). 더 낮은 깊이를 깼을 때는 건드리지 않는다.
function Meta.SweepRecord(player, depth, gold)
	local state = states[player]
	if not state or typeof(depth) ~= "number" or typeof(gold) ~= "number" then return end
	if depth < state.Sweep.Depth or depth < (state.Depth.All or 0) then return end
	state.Sweep = { Depth = depth, Gold = math.max(0, math.floor(gold)) }
	player:SetAttribute("SweepDepth", state.Sweep.Depth)
	player:SetAttribute("SweepGold", state.Sweep.Gold)
end

-- 던전 보스 처치 속도 기록 (가장 최근 클리어로 덮어쓴다: 지금 빌드의 실력을 보여 준다). secs = 혼자 기준으로 환산한 초
function Meta.PaceRecord(player, depth, secs, power)
	local state = states[player]
	if not state or typeof(depth) ~= "number" or typeof(secs) ~= "number" or secs <= 0 then return end
	state.Pace = { Depth = math.floor(depth), Secs = math.floor(secs * 10 + 0.5) / 10, Power = math.max(0, math.floor(tonumber(power) or 0)), Ver = Config.Dungeon.PaceVer }
	player:SetAttribute("PaceDepth", state.Pace.Depth)
	player:SetAttribute("PaceSecs", state.Pace.Secs)
	player:SetAttribute("PacePower", state.Pace.Power)
	player:SetAttribute("PaceVer", state.Pace.Ver or 0)
end

-- 소탕으로 받을 골드 (기록이 최고 깊이와 맞을 때만). 없으면 nil
function Meta.SweepGold(player, depth)
	local state = states[player]
	if state and state.Sweep.Depth == depth and state.Sweep.Gold > 0 then return state.Sweep.Gold end
	return nil
end

function Meta.DepthBest(player, typeKey)
	local state = states[player]
	return state and state.Depth[typeKey] or 0
end

function Meta.CodexSet(player, setKey)
	local state = states[player]
	if not state or typeof(setKey) ~= "string" then return end
	state.Codex.Sets[setKey] = (state.Codex.Sets[setKey] or 0) + 1
end

-- 기본값(저장 데이터가 없을 때) 초기화: setupPlayer 에서 호출
function Meta.Init(player)
	if not states[player] then
		Meta.Load(player, nil)
	end
end

------------------------------------------------------------
-- 무한의 탑 기록
------------------------------------------------------------
-- 심연 도전 기록 (RiftService 가 읽고 쓴다): { Best, Day, Used }
-- 무한의 탑 최고 층 (저장: Tower). 더 높을 때만 바꾼다
function Meta.GetTower(player)
	local state = states[player]
	return state and state.Tower or 0
end
function Meta.SetTower(player, floor)
	local state = states[player]
	if not state then return false end
	floor = math.max(0, math.floor(tonumber(floor) or 0))
	if floor <= (state.Tower or 0) then return false end
	state.Tower = floor
	player:SetAttribute("TowerBest", floor)
	return true
end

function Meta.GetRift(player)
	local state = states[player]
	return state and state.Rift or nil
end

------------------------------------------------------------
-- 스킬 강화
------------------------------------------------------------
local function growthModule()
	local ok, Growth = pcall(function() return require(script.Parent:WaitForChild("GrowthService")) end)
	return ok and Growth or nil
end

local completeSkill, completePet

local function upgradeSkill(player, key)
	local state = states[player]
	if not state or typeof(key) ~= "string" or key == "Order" or not Config.Skills[key] or not state.Skills[key] then return end
	local level = state.Skills[key]
	if level >= Config.SkillUpgrade.MaxLevel then
		notify(player, "Already at max level!")
		return
	end
	local cost = Config.GetSkillUpgradeCost(level)
	local gold = player:GetAttribute("Gold") or 0
	if gold < cost then
		notify(player, string.format("Not enough gold. (%d G needed)", cost))
		return
	end
	local Growth = growthModule()
	if not Growth then return end
	local canStart, reason = Growth.CanStartUpgrade(player, "Skill", key)
	if not canStart then
		notify(player, "⚠ " .. reason)
		return
	end
	player:SetAttribute("Gold", gold - cost)
	local duration = Growth.StartUpgrade(player, "Skill", key, Config.GetSkillUpgradeTime(level))
	Meta.Push(player)
end

-- 스킬 갈래 고르기: arg = "스킬|단계|A또는B". 처음 고르는 건 무료, 이미 고른 길을 바꾸면 골드가 든다
local function chooseBranch(player, arg)
	local state = states[player]
	if not state or typeof(arg) ~= "string" then return end
	local key, tierText, choice = string.match(arg, "^(%a+)|(%d+)|([AB])$")
	local tier = tonumber(tierText)
	local defs = key and Config.SkillBranch[key]
	if not defs or not tier or not defs[tier] or not state.Skills[key] then return end
	if state.Skills[key] < tier then
		notify(player, "🔒 Reach the required skill level first")
		return
	end
	local current = state.Branch[key][tostring(tier)]
	if current == choice then return end
	if current then
		local cost = math.floor(Config.GetSkillUpgradeCost(tier) * Config.SkillBranchSwapRatio)
		local gold = player:GetAttribute("Gold") or 0
		if gold < cost then
			notify(player, string.format("Not enough gold. (%d G needed)", cost))
			return
		end
		player:SetAttribute("Gold", gold - cost)
		notify(player, string.format("🔁 Path changed! (-%d G)", cost))
	else
		notify(player, "🌟 Path chosen!")
	end
	state.Branch[key][tostring(tier)] = choice
	player:SetAttribute("SkillBr" .. tier .. "_" .. key, choice)
	Meta.Push(player)
end

-- 강화 시간이 끝났을 때 GrowthService 가 부른다: 실제 레벨업. 성공하면 true (false 면 GrowthService 가 나중에 다시 시도)
function completeSkill(player, key)
	local state = states[player]
	if not state or not state.Skills[key] then return false end
	local level = state.Skills[key]
	if level < Config.SkillUpgrade.MaxLevel then
		state.Skills[key] = level + 1
		player:SetAttribute("SkillLv_" .. key, level + 1)
		notify(player, string.format("✨ %s Lv.%d!", Config.Skills[key].Name, level + 1))
		Meta.Push(player)
	end
	return true
end

------------------------------------------------------------
-- 펫: 기능 열기 (골드 한 번) / 레벨업 (골드) / 외형 / 색
------------------------------------------------------------
local function unlockPet(player)
	local state = states[player]
	if not state or state.Pet.Unlocked then return end
	local cost = Config.Pet.UnlockCost
	local gold = player:GetAttribute("Gold") or 0
	if gold < cost then
		notify(player, string.format("Not enough gold. (%d G needed)", cost))
		return
	end
	player:SetAttribute("Gold", gold - cost)
	state.Pet.Unlocked = true
	state.Pet.Level = 1
	notify(player, "🐾 Pets unlocked! Level up with gold to gain new abilities. (More looks unlock by defeating Lords or earning titles)")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root then
		Effects.Burst(root.Position + Vector3.new(0, 3, 0), Color3.fromRGB(255, 220, 120), 80)
	end
	applyPetStats(player, state)
	Meta.RefreshPetModel(player)
	Meta.Push(player)
end

local function levelUpPet(player)
	local state = states[player]
	if not state or not state.Pet.Unlocked then return end
	local level = state.Pet.Level
	if level >= Config.Pet.MaxLevel then
		notify(player, "Your pet is already at max level!")
		return
	end
	local cost = Config.GetPetLevelCost(level)
	local gold = player:GetAttribute("Gold") or 0
	if gold < cost then
		notify(player, string.format("Not enough gold. (%d G needed)", cost))
		return
	end
	local Growth = growthModule()
	if not Growth then return end
	local canStart, reason = Growth.CanStartUpgrade(player, "Pet", "Pet")
	if not canStart then
		notify(player, "⚠ " .. reason)
		return
	end
	player:SetAttribute("Gold", gold - cost)
	local duration = Growth.StartUpgrade(player, "Pet", "Pet", Config.GetPetLevelTime(level))
	Meta.Push(player)
end

function completePet(player)
	local state = states[player]
	if not state or not state.Pet.Unlocked then return false end
	local level = state.Pet.Level
	if level >= Config.Pet.MaxLevel then return true end
	state.Pet.Level = level + 1
	local gained
	for _, fn in ipairs(Config.Pet.Functions) do
		if fn.Level == level + 1 then gained = fn end
	end
	notify(player, gained and string.format("🐾 Pet Lv.%d! New ability %s %s — %s", level + 1, gained.Icon, gained.Name, gained.Desc) or string.format("🐾 Pet Lv.%d!", level + 1))
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root then
		Effects.Burst(root.Position + Vector3.new(0, 3, 0), Color3.fromRGB(255, 225, 120), gained and 70 or 30)
	end
	applyPetStats(player, state)
	Meta.Push(player)
	return true
end

function Meta.CompleteUpgrade(player, kind, key)
	if kind == "Skill" then return completeSkill(player, key) end
	if kind == "Pet" then return completePet(player) end
	return true
end

local function setPetLook(player, key)
	local state = states[player]
	if not state or not state.Pet.Unlocked then return end
	if typeof(key) ~= "string" or not lookUnlocked(player, key) then
		notify(player, "This look isn't unlocked yet.")
		return
	end
	state.Pet.Look = key
	applyPetStats(player, state)
	Meta.RefreshPetModel(player)
	Meta.Push(player)
end

local function setPetColor(player, index)
	local state = states[player]
	if not state or not state.Pet.Unlocked or typeof(index) ~= "number" or index ~= index then return end -- (12-05 감사) NaN 거부
	state.Pet.Color = math.clamp(math.floor(index), 1, #Config.Pet.Colors)
	Meta.RefreshPetModel(player)
	Meta.Push(player)
end

-- 펫 수호: 체력이 25% 아래로 떨어지면 3초 동안 무적 (90초마다)
local guardReady = setmetatable({}, { __mode = "k" })
task.spawn(function()
	while true do
		task.wait(0.4)
		local now = os.clock()
		for _, player in ipairs(Players:GetPlayers()) do
			if (player:GetAttribute("PetGuard") or 0) > 0 and now >= (guardReady[player] or 0) then
				local character = player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 and humanoid.Health / math.max(1, humanoid.MaxHealth) <= 0.25 and not character:FindFirstChildOfClass("ForceField") then
					guardReady[player] = now + 90
					local shield = Instance.new("ForceField")
					shield.Parent = character
					game:GetService("Debris"):AddItem(shield, 3)
					notify(player, "🛡 Pet's Guard! Invincible for 3 seconds (every 90 seconds)")
				end
			end
		end
	end
end)

local last = setmetatable({}, { __mode = "k" })
Players.PlayerRemoving:Connect(function(player)
	last[player] = nil
end)

-- 업그레이드(골드를 쓰는 강화)는 모두 마을에서만 된다: 어떤 건 필드에서 되고 어떤 건 안 돼서 헷갈린다는 의견 (튜토리얼 중에는 필드에서도 가능)
local function townOnly(player)
	if player:GetAttribute("TutorialActive") == true or player:GetAttribute("Zone") == "Lobby" then return true end
	Remotes.Notify:FireClient(player, "🏘 Upgrades can only be done in town")
	return false
end

Remotes.Meta.OnServerEvent:Connect(function(player, action, arg)
	local now = os.clock()
	if now - (last[player] or 0) < 0.25 then return end
	last[player] = now
	if action == "Request" then
		Meta.Push(player)
	elseif action == "Codex" then
		local state = states[player]
		if state then
			pcall(scanCodexItems, player, state)
			Remotes.Meta:FireClient(player, "Codex", state.Codex)
		end
	elseif action == "PetPeek" then -- 펫 창을 열어 봤다 (첫날 퀘스트 "펫 구경")
		if os.clock() - (player:GetAttribute("PetPeekAt") or -100) < 10 then return end -- (12-05 보안) 클라가 보내는 신호: 10초에 한 번만 센다
		player:SetAttribute("PetPeekAt", os.clock())
		local okQ, Quest = pcall(function() return require(script.Parent:WaitForChild("QuestService")) end)
		if okQ then Quest.Add(player, "PetPeek", 1) end
	elseif action == "SkillUp" then
		if townOnly(player) then upgradeSkill(player, arg) end
	elseif action == "SkillBranch" then
		if townOnly(player) then chooseBranch(player, arg) end
	elseif action == "Talent" then -- 특성 찍기는 어디서나 (와우처럼 바로바로)
		spendTalent(player, arg)
	elseif action == "TalentReset" then
		if townOnly(player) then resetTalents(player) end
	elseif action == "PetUnlock" then
		if townOnly(player) then unlockPet(player) end
	elseif action == "PetLevel" then
		if townOnly(player) then levelUpPet(player) end
	elseif action == "PetLook" then
		setPetLook(player, arg)
	elseif action == "PetColor" then
		setPetColor(player, arg)
	end
end)

return Meta
