-- GameServer (ServerScriptService 안의 Script)
-- 게임 전체의 진입점. 로비 / 필드 / 던전, 플레이어 세팅, 공격 처리, 무기·장비 요청을 서로 연결한다.
--
-- 구조 (자세한 배치는 README.md / manifest.json 참고)
--   ReplicatedStorage:      Config, Remotes, AudioIds (ModuleScript)
--   ServerScriptService:    GameServer (이 Script) + Modules 폴더(Effects, WeaponService, GearService, PartyService,
--                           LobbyService, DummyService, FieldService, DungeonService, QuestService, RankService, DataService)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes")) -- RemoteEvent 들이 여기서 만들어짐

local Modules = ServerScriptService:WaitForChild("Modules")
local Effects = require(Modules:WaitForChild("Effects"))
task.spawn(function() require(Modules:WaitForChild("DeathLog")) end) -- 사망 원인 한 줄 (Studio Output)
task.spawn(function() require(Modules:WaitForChild("FieldSignalService")) end) -- 필드 2축 신호: 구역 고정값을 ReplicatedStorage.FieldSignal 에 올린다
local Weapon = require(Modules:WaitForChild("WeaponService"))
Weapon.BuildPreviews() -- 강화창 3D 미리보기용 총 모델 (ReplicatedStorage.WeaponPreviews)
local Gear = require(Modules:WaitForChild("GearService"))
local Party = require(Modules:WaitForChild("PartyService"))
local Lobby = require(Modules:WaitForChild("LobbyService"))
local Dummy = require(Modules:WaitForChild("DummyService"))
local Dungeon = require(Modules:WaitForChild("DungeonService"))
local Field = require(Modules:WaitForChild("FieldService"))
local Skill = require(Modules:WaitForChild("SkillService"))
local Daily = require(Modules:WaitForChild("DailyService"))
local Meta = require(Modules:WaitForChild("MetaService"))
local Tutorial = require(Modules:WaitForChild("TutorialService"))
local EventService = require(Modules:WaitForChild("EventService"))
local Showcase = require(Modules:WaitForChild("ShowcaseService"))
local Evolve = require(Modules:WaitForChild("EvolveService")) -- 전투 진화 (질풍 대시 / 각성)
local Titles = require(Modules:WaitForChild("TitleService")) -- 머리 위 칭호 (주간 챔피언 / 명예의 전당 / 던전 깊이)
local Quest = require(Modules:WaitForChild("QuestService"))
local Level = require(Modules:WaitForChild("LevelService"))
local Rank = require(Modules:WaitForChild("RankService"))
local Inventory = require(Modules:WaitForChild("InventoryService"))
local Keys = require(Modules:WaitForChild("KeyService"))
local Growth = require(Modules:WaitForChild("GrowthService"))
local LevelStat = require(Modules:WaitForChild("LevelStatService"))
local Aug = require(Modules:WaitForChild("AugService"))
local Monetization = require(Modules:WaitForChild("MonetizationService"))
local Data = require(Modules:WaitForChild("DataService"))
local Rift = require(Modules:WaitForChild("RiftService"))
local Advice = require(Modules:WaitForChild("AdviceService"))
local Idle = require(Modules:WaitForChild("IdleService"))
local Guide = require(Modules:WaitForChild("GuideService")) -- 🎯 튜토리얼 뒤 다음 목표 2단계 (스탯 2점 → 휴식 구역 10초)
local Journey = require(Modules:WaitForChild("JourneyService"))
local Npc = require(Modules:WaitForChild("NpcService"))
local _admin = require(Modules:WaitForChild("AdminService")) -- 운영자 전용 읽기 화면
local _ops = require(Modules:WaitForChild("OpsLog")) -- 운영 로그(접속/퇴장/구매): 불러오기만 해도 동작한다
require(Modules:WaitForChild("FunnelLog")).Start(Quest) -- 분석: 튜토리얼 / 이정표 / 접속 요약 (Creator Hub 애널리틱스)

Monetization.SaveHook = Data.Save -- 결제 영수증 처리 때 "저장 성공"을 확인하는 데 사용

------------------------------------------------------------
-- 로비 / 게이트 / 강화대 / 뽑기 머신 / 허수아비 / 랭킹판 / 필드
------------------------------------------------------------
local lobby = Lobby.Build()

local function promptPosition(prompt)
	local parent = prompt.Parent
	if parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent:IsA("BasePart") then
		return parent.Position
	end
	return parent:GetPivot().Position
end
Tutorial.SetTargets({ -- 튜토리얼 미션 표지 위치
	Dummy = lobby.DummyStart + Vector3.new(0, 1, 0), -- 대장간 옆 훈련장의 큰 허수아비 (입문용 둘째 허수아비는 없앴다)
	Anvil = promptPosition(lobby.AnvilPrompt),
	Gacha = promptPosition(lobby.GachaPrompt),
	Field = promptPosition(lobby.WarpPrompt),
	Gate = promptPosition(lobby.GatePrompt),
})
Dungeon.Init(lobby.SpawnCFrame)
Dummy.Build(lobby.DummyStart, lobby.DummyFacing)
Dummy.BuildRest(lobby.RestStart) -- 휴식 구역 (방치 수입)
Npc.Init(lobby.DummyStart.Y, { -- 시설마다 NPC 가 서서 말을 건다 (허공에 대고 말하는 느낌을 없애려고)
	{ Name = "Tom", Title = "🔨 Blacksmith", Position = promptPosition(lobby.AnvilPrompt), Shirt = Color3.fromRGB(150, 98, 60), Pants = Color3.fromRGB(70, 56, 48), Hat = "cap", Accent = Color3.fromRGB(110, 70, 44), Prop = "hammer",
		Lines = { "Clang clang! Shall we hammer out a weapon?", "Keep upgrading and you'll unlock new weapons!", "Don't worry, failing won't lower your level!" } },
	{ Name = "Luna", Title = "🎰 Gacha Merchant", Position = promptPosition(lobby.GachaPrompt), Shirt = Color3.fromRGB(120, 80, 170), Pants = Color3.fromRGB(60, 44, 90), Hat = "wizard", Accent = Color3.fromRGB(150, 100, 210), Prop = "staff",
		Lines = { "Got a ticket? Try your luck!", "They say multi-pulls sometimes hide good stuff.", "You have to collect set gear out in the field!" } },
	{ Name = "Kai", Title = "🛡 Field Gatekeeper", Position = promptPosition(lobby.WarpPrompt), Shirt = Color3.fromRGB(110, 120, 140), Pants = Color3.fromRGB(70, 74, 90), Hat = "helmet", Accent = Color3.fromRGB(190, 60, 60), Prop = "spear",
		Lines = { "The field is dangerous. Defeat the lord and the next zone opens.", "Try dodging shots narrowly with the Q dash!", "Head to the gate when you're ready!" } },
	{ Name = "Belle", Title = "🗝 Dungeon Guide", Position = promptPosition(lobby.GatePrompt), Shirt = Color3.fromRGB(70, 110, 100), Pants = Color3.fromRGB(46, 62, 60), Hat = "hood", Accent = Color3.fromRGB(60, 96, 90), Prop = "lantern",
		Lines = { "Dungeons have free daily entries.", "Every dungeon has different monsters and bosses!", "Field lords drop the keys." } },
	{ Name = "Mira", Title = "👹 Boss Rush Keeper", Position = promptPosition(lobby.RiftPrompt), Shirt = Color3.fromRGB(150, 60, 120), Pants = Color3.fromRGB(70, 36, 66), Hat = "hood", Accent = Color3.fromRGB(190, 70, 150), Prop = "staff",
		Lines = { "Only those who conquer the field may enter the Boss Rush.", "Bosses keep coming. Survive longer, hit harder.", "Your score is seconds survived x damage dealt - the weekly ranking resets every week." } },
})
task.spawn(function() -- 마을에서만 체력이 빠르게 찬다 (초당 최대 체력 5%): 기본 자연 회복을 껐으므로 마을이 쉬는 곳
	while true do
		task.wait(1)
		for _, member in ipairs(Players:GetPlayers()) do
			if member:GetAttribute("Zone") == "Lobby" then
				local hum = member.Character and member.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 and hum.Health < hum.MaxHealth then
					hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * 0.05)
				end
			end
		end
	end
end)
task.spawn(function() -- 마을을 돌아다니는 모험가 NPC (플레이어처럼 생겼지만 머리 위에 NPC 표시)
	local y = lobby.DummyStart.Y
	local function near(position, pull) -- 시설 앞: 마을 가운데 쪽으로 조금 당긴 자리
		local flat = Vector3.new(position.X, 0, position.Z)
		local toCenter = flat.Magnitude > 1 and -flat.Unit or Vector3.new(0, 0, 1)
		return Vector3.new(position.X, y, position.Z) + toCenter * pull
	end
	local spots = {
		Vector3.new(0, y, 62), Vector3.new(16, y, 46), Vector3.new(-16, y, 46), -- 광장
		near(promptPosition(lobby.AnvilPrompt), 12), near(promptPosition(lobby.GachaPrompt), 12),
		near(promptPosition(lobby.GatePrompt), 14), near(promptPosition(lobby.WarpPrompt), 16),
		near(lobby.RestStart, 12), near(lobby.DummyStart, 14),
	}
	local ok, err = pcall(function() require(Modules:WaitForChild("TownAdventurers")).Init(y, spots) end)
	if not ok then warn("[GameServer] 모험가 NPC 오류: " .. tostring(err)) end
end)
Rank.Init(lobby.RankBoardCFrame)
Showcase.Init(lobby.RankBoardCFrame) -- 랭킹판 앞 명예의 전당 (전 서버 최강 3명) + 이번 주 챔피언
Titles.Start()
Evolve.Init({ Dungeon = Dungeon, Field = Field })
Field.Init(lobby.SpawnCFrame)
Rift.Init(lobby.RiftPrompt) -- 심연 도전 포탈
do -- 튜토리얼 이후 안내 (구역 2 / 심연 / 새 던전 게이트 표지, 전투 중 첫 위기 한 줄)
	local gatePositions = {}
	for _, gate in ipairs(lobby.Gates) do
		gatePositions[gate.Index] = promptPosition(gate.Prompt)
	end
	Journey.Init({ Field = promptPosition(lobby.WarpPrompt), Rift = promptPosition(lobby.RiftPrompt), Gates = gatePositions })
	Journey.Start()
end
Idle.Init(lobby.RestStart) -- 방치 수입 (휴식 구역 원 안에 서 있기 + 오프라인 적립)
Guide.Init(lobby.RestStart) -- 다음 목표 2단계: 휴식 구역 빛기둥 위치
EventService.Start() -- 주기적 골든 타임

-- 던전 게이트: 파티장(또는 솔로)에게 던전 종류 / 난이도 선택창을 띄운다
for _, gate in ipairs(lobby.Gates) do -- 던전마다 게이트가 따로 있다
	gate.Prompt.Triggered:Connect(function(player)
		Dungeon.StartGate(player, gate.Index)
	end)
end

lobby.AnvilPrompt.Triggered:Connect(function(player)
	if player:GetAttribute("Zone") == "Lobby" then
		Remotes.OpenEnhance:FireClient(player)
	end
end)

-- 필드 입구: 도달한 구역의 캠프로 바로 워프하는 메뉴
lobby.WarpPrompt.Triggered:Connect(function(player)
	if player:GetAttribute("Zone") ~= "Dungeon" then
		Remotes.Warp:FireClient(player, "Open")
	end
end)

lobby.GachaPrompt.Triggered:Connect(function(player)
	if player:GetAttribute("Zone") == "Lobby" then
		Remotes.OpenGear:FireClient(player)
	end
end)

------------------------------------------------------------
-- 플레이어
------------------------------------------------------------
local function onCharacterAdded(player, character)
	local humanoid = character:WaitForChild("Humanoid", 15) -- (12-05) 시간 제한: 캐릭터가 바로 지워지면(퇴장 / 즉시 리스폰) 영원히 기다리는 스레드가 남았다
	if not humanoid or not character.Parent then return end
	task.spawn(function() -- 로블록스 기본 자연 회복(매초 최대 체력 1%) 끄기: 필드 / 던전에서 체력이 저절로 차서 긴장감이 없었다. 마을 회복은 아래 반복문이 한다
		local regen = character:WaitForChild("Health", 5)
		if regen and regen:IsA("Script") then regen:Destroy() end
	end)
	-- (예전에는 Tutorial.EarlyFreeze 로 데이터를 불러오는 동안 몸을 잠갔다: 시작이 멈춘 것처럼 느껴져서 없앤다. 화면에는 "불러오는 중" 표시가 뜬다)
	do -- 마을에서 시작할 때는 항상 시작 언덕(lobby.SpawnCFrame)에서: 로블록스가 스폰 패드가 만들어지기 전에 캐릭터를 월드 중앙(0,3,0)에 세워 버리는 경우가 있어서 직접 옮긴다 (다른 곳이 되돌리는 경우를 막으려고 1.5초 동안 몇 번 더 확인한다)
		local isStudio = game:GetService("RunService"):IsStudio()
		task.spawn(function()
			for attempt = 1, 5 do
				local zone = player:GetAttribute("Zone")
				local rootPart = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 5)
				if not rootPart or not character.Parent then return end
				local far = (rootPart.Position - lobby.SpawnCFrame.Position).Magnitude
				if (zone == nil or zone == "Lobby") and not player:GetAttribute("DiedInField") and far > 40 then
					character:PivotTo(lobby.SpawnCFrame)
					if isStudio then print(string.format("[스폰 이동] 시도 %d · Zone=%s · (%d,%d,%d) -> (%d,%d,%d)", attempt, tostring(zone), rootPart.Position.X, rootPart.Position.Y, rootPart.Position.Z, lobby.SpawnCFrame.Position.X, lobby.SpawnCFrame.Position.Y, lobby.SpawnCFrame.Position.Z)) end
				elseif isStudio and attempt == 1 then
					print(string.format("[스폰 이동] 건너뜀 · Zone=%s · DiedInField=%s · 스폰까지 거리 %d", tostring(zone), tostring(player:GetAttribute("DiedInField")), far))
				end
				task.wait(0.3)
			end
		end)
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- 기본 이름표 대신 전투력/무기 레벨이 보이는 이름표 사용
	humanoid.MaxHealth = Dungeon.GetMaxHealth(player)
	humanoid.Health = humanoid.MaxHealth

	-- 로블록스 기본 체력 자동 회복(초당 1%)을 끈다: 필드에서는 힐 스킬로만 회복. 마을(로비)에서는 천천히 가득 찬다
	task.spawn(function()
		local regen = character:WaitForChild("Health", 3)
		if regen then regen:Destroy() end
		while character.Parent and humanoid.Health > 0 do
			if player:GetAttribute("Zone") == "Lobby" and humanoid.Health < humanoid.MaxHealth then
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * 0.1)
			end
			task.wait(1)
		end
	end)

	Dungeon.OnCharacterAdded(player, character)

	if game:GetService("RunService"):IsStudio() then -- (Studio 진단) 스폰 위치 / 바라보는 방향: "엉뚱한 곳에서 시작한다" 원인 추적용
		task.delay(1.5, function()
			local root = character:FindFirstChild("HumanoidRootPart")
			if not root then return end
			local spawns = {}
			for _, item in ipairs(workspace:GetDescendants()) do
				if item:IsA("SpawnLocation") then table.insert(spawns, string.format("%s(%d,%d,%d)", item.Name, item.Position.X, item.Position.Y, item.Position.Z)) end
			end
			local look = root.CFrame.LookVector
			print(string.format("[스폰 진단] %s 위치 (%d,%d,%d) · 바라보는 방향 (%.2f,%.2f) · Zone=%s · SpawnLocation: %s",
				player.Name, root.Position.X, root.Position.Y, root.Position.Z, look.X, look.Z, tostring(player:GetAttribute("Zone")), #spawns > 0 and table.concat(spawns, ", ") or "없음"))
		end)
	end

	-- 필드에서 죽으면 로비(마을)로 귀환한다: 기본 스폰 위치에서 다시 시작 (진행한 구역 / 관문 / 아이템은 그대로)
	if player:GetAttribute("DiedInField") then
		player:SetAttribute("DiedInField", nil)
		local diedZone = player:GetAttribute("DiedZone")
		player:SetAttribute("DiedZone", nil) -- (한 번 쓰고 지운다: 다음 스폰에서 꼬이지 않게)
		local doomed = player:GetAttribute("TutorialDoomed")
		local campZone = (Config.Field.CampRespawn and not doomed and type(diedZone) == "number" and diedZone >= 1 and diedZone <= Config.Field.ZoneCount
			and not player:GetAttribute("TutorialDoom") and not player:GetAttribute("TutorialDungeonDoom") and not player:GetAttribute("InDoomArena")) and diedZone or nil
		player:SetAttribute("Zone", campZone and "Field" or "Lobby")
		if campZone then -- 그 구역 캠프에서 부활 (몬스터 / 관문 / 수입은 그대로: 걸어오는 벌칙만 없앤다)
			task.spawn(function() Field.RespawnAtCamp(player, character, campZone) end)
			Remotes.Notify:FireClient(player, string.format("💀 You fell! Revived at the Zone %d camp.", campZone))
		elseif doomed then
			player:SetAttribute("TutorialDoomed", nil)
			if doomed == "Retry" then
				Remotes.Notify:FireClient(player, "💀 You fell! A one-time power surges within you (big damage boost vs. the lord + full ultimate) — challenge the lord again!")
			else
				Remotes.Notify:FireClient(player, "💀 You were defeated by the Final Lord... but the loot remains!")
			end
		else
			Remotes.Notify:FireClient(player, "💀 You fell and returned to town. Gear up and try again!")
		end
		task.delay(1.5, function() Advice.AfterDefeat(player) end) -- 쓰러진 직후: 지금 남은 골드 / 티켓 / 빈 장비 / 빈 훈련 슬롯을 알려준다
	end
	humanoid.Died:Connect(function()
		if player:GetAttribute("Zone") == "Field" then
			player:SetAttribute("DiedInField", true)
			local okZ, diedZone = pcall(Field.ZoneOf, player)
			player:SetAttribute("DiedZone", okZ and tonumber(diedZone) or 0) -- (0 / 없음 = 예전처럼 마을)
			if player:GetAttribute("TutorialDoom") and not player:GetAttribute("InDoomArena") then
				-- 지역 군주에게 쓰러짐: 미션은 끝나지 않는다. 일회성 힘을 받아 다시 군주에게 도전 (군주를 잡아야 최후의 군주에게 끌려간다)
				player:SetAttribute("TutorialDoomed", "Retry")
				player:SetAttribute("TutorialRetryBuff", true)
			elseif player:GetAttribute("TutorialDungeonDoom") then
				-- 던전 보스 뒤에 나타난 최후의 군주에게 쓰러짐 (미션 완료). 그 밖의 곳에서 쓰러진 것은 세지 않는다
				if player:GetAttribute("InDoomArena") then
					player:SetAttribute("TutorialDoomed", "Final")
					Quest.Add(player, "FieldDeaths", 1)
				end
			else
				Quest.Add(player, "FieldDeaths", 1)
			end
		end
	end)

	if not character:WaitForChild("Head", 15) or not player.Parent then return end -- (12-05) 시간 제한 (위와 같은 이유)
	Weapon.Refresh(player)
	Meta.RefreshPetModel(player)
	task.wait(0.2) -- 몸 부위가 다 붙은 뒤 장비 외형을 씌운다
	Gear.ApplyVisuals(player)
	Monetization.ApplyAura(player) -- 꾸미기 오라
end

-- 전투력 = 무기(종류+강화) + 스탯 + 장비 (이름표 / 리더보드 / 랭킹에 표시)
-- 진단: 전투력이 바뀔 때마다 "무엇 때문에" 바뀌었는지 한 줄 (Studio 출력)
--   같은 동작이 여러 Attribute 를 한꺼번에 바꾸면(장비 교체 = 체력/치명/공격) 한 줄로 모아 찍는다.
--   InventoryService / AugService 가 큰 동작 직전에 player:SetAttribute("PowerCause", "장비 교체") 처럼 이름을 붙이면 그 이름을 쓴다.
local POWER_CAUSES = {
	Level = "레벨", WeaponLevel = "무기 강화", WeaponType = "무기 형",
	CritPoints = "던전 특성", SpeedPoints = "던전 특성", -- (전투력에는 안 들어간다: 로그용 이름만)
	GearHealth = "장비", GearCrit = "장비", GearDamage = "장비",
	TrainHealth = "훈련", TrainCrit = "훈련", TrainDamage = "훈련",
	PetDamage = "펫", AugAtkLv = "세트 효과", AugDefLv = "세트 효과",
}
local powerLog = setmetatable({}, { __mode = "k" })
-- (11-29 도꾸 님) 무엇이 얼마에서 얼마로 바뀌었는지 같이 찍는다: "던전에서 나오면 전투력이 깎여 보임" 원인 찾기
local POWER_INPUTS = { "Level", "WeaponLevel", "WeaponType", "CritPoints", "SpeedPoints", "GearHealth", "GearCrit", "GearDamage", "TrainHealth", "TrainCrit", "TrainDamage", "PetDamage", "AugAtkLv", "AugDefLv" }
local powerSnap = setmetatable({}, { __mode = "k" })
local function shortValue(v)
	if type(v) == "number" then return v == math.floor(v) and tostring(v) or string.format("%.2f", v) end
	return tostring(v)
end
local function comma(n)
	return (tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
local function updatePower(player, cause)
	local before = player:GetAttribute("Power") or 0
	local after = Config.PowerFor(player) -- (입력 묶음은 Config.PowerFor: 장비 창 전투력 미리보기와 같은 식)
	player:SetAttribute("Power", after)
	local snap = powerSnap[player] or {}
	powerSnap[player] = snap
	local changes = {}
	for _, attribute in ipairs(POWER_INPUTS) do
		local now = player:GetAttribute(attribute)
		if snap[attribute] ~= nil and snap[attribute] ~= now then table.insert(changes, attribute .. " " .. shortValue(snap[attribute]) .. "→" .. shortValue(now)) end
		snap[attribute] = now
	end
	if after == before then return end
	if player:GetAttribute("DataReady") ~= true then return end -- (불러오는 중에는 덧채워지는 값이라 로그를 남기지 않는다: 접속할 때만 나오는 줄을 없앤다)
	local pending = powerLog[player]
	if not pending then
		pending = { From = before, Causes = {}, Seen = {}, Changes = {} }
		powerLog[player] = pending
		task.defer(function()
			powerLog[player] = nil
			local hint = player:GetAttribute("PowerCause")
			if type(hint) == "string" and hint ~= "" then player:SetAttribute("PowerCause", nil) end
			if not player.Parent then return end
			local to = player:GetAttribute("Power") or pending.From -- (같은 틱 안에서 더 바뀌었으면 마지막 값)
			local labels, seen = {}, pending.Seen
			local function add(label) if not table.find(labels, label) then table.insert(labels, label) end end
			if seen["프리셋 전환"] then -- (프리셋이 원인: 세트 단계도 같이 바뀌었지만 한 줄로는 프리셋만)
				add("프리셋 전환")
			elseif seen["장비 교체"] or seen["최강 장착"] or seen["세트 장착"] or seen["세트 맞춤 장착"] then -- (장비 동작이 원인: "장비" 세부 원인은 빼고 한 줄로)
				for _, label in ipairs(pending.Causes) do if label ~= "장비" then add(label) end end
			else
				for _, label in ipairs(pending.Causes) do add(label) end
			end
			if #labels > 2 then labels = { labels[1], labels[2] .. " 외" } end
			local text = #labels > 0 and table.concat(labels, " + ") or "원인 미상"
			if RunService:IsStudio() then
				print(string.format("[전투력] %s · %s → %s (%s%s)%s", text, comma(pending.From), comma(to), to >= pending.From and "+" or "-", comma(math.abs(to - pending.From)),
					#pending.Changes > 0 and (" · " .. table.concat(pending.Changes, ", ", 1, math.min(#pending.Changes, 6))) or ""))
			end
		end)
	end
	for _, change in ipairs(changes) do table.insert(pending.Changes, change) end
	local hint = player:GetAttribute("PowerCause") -- (큰 동작이 붙여 둔 이름: 장비 교체 / 세트 장착 / 최강 장착 ...)
	local label = (type(hint) == "string" and hint ~= "" and hint) or cause or "변경"
	if not pending.Seen[label] then
		pending.Seen[label] = true
		table.insert(pending.Causes, label)
	end
end

-- 무기 형(권총 / 기관단총 ...)은 강화 단계로 해금되고, 어떤 형으로 싸울지는 플레이어가 고른다 (WeaponType). 잠긴 형이면 권총.
local function syncWeaponLevel(player)
	local level = player:GetAttribute("WeaponLevel") or 0
	local resolved = Config.ResolveWeaponType(level, player:GetAttribute("WeaponType"))
	if player:GetAttribute("WeaponType") ~= resolved then
		player:SetAttribute("WeaponType", resolved)
	end
end

local function setupPlayer(player)
	-- 접속한 나라(예: "KR")를 알려 준다: 클라이언트가 한국이면 한국어로 시작한다 (KoreanClient). 못 알아내면 빈 글자.
	task.spawn(function()
		local ok, region = pcall(function() return game:GetService("LocalizationService"):GetCountryRegionForPlayerAsync(player) end)
		if player.Parent then player:SetAttribute("CountryCode", ok and typeof(region) == "string" and region or "") end
	end)
	-- 3인칭 카메라 (1인칭으로 들어가지 못하게 최소 거리를 둠)
	player.CameraMode = Enum.CameraMode.Classic
	player.CameraMinZoomDistance = 8
	player.CameraMaxZoomDistance = 60
	-- 처음 접속하면 카메라를 조금 멀리 / 높게 잡는다 (기본은 12.5): 잠깐 한 거리로 고정했다가 풀면 그 거리에서 시작하고, 이후에는 마음대로 줌할 수 있다
	do
		local START_ZOOM = 26
		player.CameraMinZoomDistance = START_ZOOM
		player.CameraMaxZoomDistance = START_ZOOM
		task.spawn(function()
			local waited = 0
			while player.Parent and not player.Character and waited < 12 do
				task.wait(0.25)
				waited += 0.25
			end
			task.wait(1.5) -- 카메라가 그 거리로 자리 잡을 시간
			if player.Parent then
				player.CameraMinZoomDistance = 8
				player.CameraMaxZoomDistance = 60
			end
		end)
	end

	player:SetAttribute("Zone", "Lobby")
	player:SetAttribute("PartyId", 0)
	player:SetAttribute("Gold", 0)
	player:SetAttribute("Tickets", 0)
	player:SetAttribute("WeaponLevel", 0)
	player:SetAttribute("WeaponType", "Pistol")
	player:SetAttribute("MaxZone", 0)
	player:SetAttribute("ClearedZone", 0)
	player:SetAttribute("GateKills", 0)
	player:SetAttribute("Power", 0)
	player:SetAttribute("Title", "")
	Level.Load(player, 1, 0)
	for _, attribute in pairs(Config.StatAttributes) do
		player:SetAttribute(attribute, 0)
	end
	player:SetAttribute("StatPoints", 0)
	Skill.Reset(player)
	Meta.Init(player) -- 저장 데이터를 읽기 전에도 스킬 레벨 등 기본값 보장

	player:SetAttribute("RespawnZone", 0)
	player:SetAttribute("Keys", 0)
	player:SetAttribute("GatePassed", 0)
	player:SetAttribute("TimeSkip", 0)
	player:SetAttribute("KeyNext", 0)
	Gear.Load(player, nil) -- 빈 장비로 시작 (저장 데이터는 아래에서 덮어씀)
	Gear.Watch(player)

	-- 리더보드: 전투력 / 골드 / 무기 / 티켓
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player

	local function addStat(name, attribute, onChange)
		local value = Instance.new("IntValue")
		value.Name = name
		value.Parent = leaderstats
		player:GetAttributeChangedSignal(attribute):Connect(function()
			value.Value = player:GetAttribute(attribute) or 0
			if onChange then
				onChange()
			end
		end)
	end
	addStat("Power", "Power", function()
		Weapon.UpdateNameplate(player)
		Quest.Refresh(player)
	end)
	addStat("Lv", "Level")
	addStat("Gold", "Gold")
	addStat("Weapon", "WeaponLevel")
	addStat("Tickets", "Tickets")

	-- 강화 단계 / 무기 종류 / 모델 / 전투력 동기화
	player:GetAttributeChangedSignal("WeaponLevel"):Connect(function()
		syncWeaponLevel(player) -- 단계가 오르면 무기(종류)가 바뀔 수 있다
		Quest.Refresh(player)
		Weapon.Refresh(player) -- 강화 즉시 무기 외형 변경 (모든 플레이어에게 보임)
		updatePower(player, "무기 강화")
	end)
	player:GetAttributeChangedSignal("WeaponType"):Connect(function() -- 무기 형을 바꿔 들었다
		Weapon.Refresh(player)
		updatePower(player, "무기 형")
	end)
	for _, attribute in ipairs({ "CritPoints", "SpeedPoints", "GearHealth", "GearCrit", "GearDamage", "TrainHealth", "TrainCrit", "TrainDamage", "PetDamage", "AugAtkLv", "AugDefLv" }) do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			updatePower(player, POWER_CAUSES[attribute])
		end)
	end
	-- 장비로 최대 체력이 바뀌면 바로 반영
	player:GetAttributeChangedSignal("GearHealth"):Connect(function()
		Dungeon.RefreshMaxHealth(player)
	end)
	player:GetAttributeChangedSignal("TrainHealth"):Connect(function()
		Dungeon.RefreshMaxHealth(player) -- 훈련소 체력 단련
	end)
	player:GetAttributeChangedSignal("PartyId"):Connect(function()
		Weapon.UpdateNameplate(player)
	end)
	player:GetAttributeChangedSignal("MaxZone"):Connect(function()
		Weapon.UpdateNameplate(player)
		Quest.Refresh(player)
	end)
	player:GetAttributeChangedSignal("Title"):Connect(function()
		Weapon.UpdateNameplate(player)
	end)
	for _, cosmeticKind in ipairs({ "Aura", "Banner", "Mount" }) do
		player:GetAttributeChangedSignal(cosmeticKind):Connect(function()
			Monetization.ApplyAura(player)
		end)
	end
	-- 레벨이 오르면 최대 체력(완전 회복) / 전투력 / 이름표 / 업적 갱신
	player:GetAttributeChangedSignal("Level"):Connect(function()
		Dungeon.RefreshMaxHealth(player, true)
		updatePower(player, "레벨")
		Quest.Refresh(player)
	end)
	for _, slot in ipairs(Config.Gear.Slots) do
		player:GetAttributeChangedSignal("Gear_" .. slot.Key .. "_R"):Connect(function()
			Quest.Refresh(player)
		end)
	end

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end

	-- 저장된 데이터 적용 (DataStore 대기 중에도 캐릭터는 이미 스폰될 수 있음)
	local saved = Data.Load(player)
	if saved.LoadFailed and player.Parent then -- 저장 데이터를 못 읽었다: 이 상태로 하면 저장이 막혀서 진행이 사라지므로 안내 후 내보낸다
		player:Kick("Your save data could not be loaded (you may be logged in on another device). Wait 1-2 minutes and rejoin - your progress is safe. / 저장 데이터를 불러오지 못했어요 (다른 기기에서 접속 중일 수 있어요). 1~2분 뒤 다시 접속해 주세요. 진행 상황은 안전해요.")
		return
	end
	if player.Parent then
		player:SetAttribute("Gold", saved.Gold)
		player:SetAttribute("Tickets", saved.Tickets)
		player:SetAttribute("MaxZone", saved.MaxZone)
		player:SetAttribute("ClearedZone", saved.ClearedZone or 0)
		player:SetAttribute("WeaponType", saved.Weapons and saved.Weapons.Type or "Pistol") -- 저장된 선택 무기 (잠겨 있으면 아래에서 권총으로)
		player:SetAttribute("WeaponLevel", saved.WeaponLevel)
		syncWeaponLevel(player)
		Level.Load(player, saved.Level, saved.XP)
		Monetization.Load(player, saved.Monetization)  -- 가방 칸 / 열쇠 보관량 등 BM 효과가 먼저 반영돼야 함
		Inventory.Load(player, saved.Inventory, saved.Gear) -- 예전 저장 형식의 장비는 아이템으로 이어받음
		Keys.Load(player, saved.KeysData and saved.KeysData.Keys, saved.KeysData and saved.KeysData.Base, saved.KeysData)
		Growth.Load(player, saved.Growth) -- 훈련소 / 돌파 (오프라인 중 끝난 것도 완료 처리)
		Quest.Load(player, saved.Quest)
		Daily.Load(player, saved.Daily) -- 출석 보상 (하루 한 번 자동 지급)
		Meta.Load(player, saved.Meta)   -- 스킬 레벨 / 펫 / 무한의 탑 기록
		Aug.Refresh(player)             -- 세트 효과 (골드로 활성화한 것)
		LevelStat.Refresh(player)       -- 레벨 스탯 (이동 속도 / 사정거리 / 투사체 ...) 효과 반영
		Tutorial.Load(player, saved.Tutorial, saved.MenuUnlocks) -- 처음 1~5분 가이드 미션
		Guide.Load(player, saved.Guide) -- 튜토리얼이 끝나면 이어지는 다음 목표 (따로 저장)
		Idle.OnJoin(player) -- 자리를 비운 동안 쌓인 방치 골드
		Journey.OnJoin(player) -- 이미 본 안내 기록
		updatePower(player, "접속 불러오기")
		player:SetAttribute("DataReady", true) -- 저장된 정보를 다 불러왔다 (화면의 "불러오는 중" 표시를 끈다)
		-- 진행 기록(Studio 출력창): 접속 후 몇 분 몇 초에 어디까지 왔는지 찍는다. 신규 플레이어가 5분 / 30분에 어디까지 오는지 재는 용도.
		task.spawn(function()
			local startedAt = os.clock()
			local function stamp() local t = math.floor(os.clock() - startedAt) return string.format("%d:%02d", t // 60, t % 60) end
			local function log(text) print(string.format("[진행 기록] %s · %s · %s", player.Name, stamp(), text)) end
			local lastWeaponTier = Config.GetUnlockedCount(player:GetAttribute("WeaponLevel") or 0)
			local seen = {}
			local function once(key, text) if not seen[key] then seen[key] = true log(text) end end
			log(string.format("시작 (레벨 %d, 골드 %d)", player:GetAttribute("Level") or 1, player:GetAttribute("Gold") or 0))
			player:GetAttributeChangedSignal("Level"):Connect(function() log(string.format("레벨 %d 달성 (전투력 %d)", player:GetAttribute("Level") or 1, player:GetAttribute("Power") or 0)) end)
			player:GetAttributeChangedSignal("ClearedZone"):Connect(function() log(string.format("%d구역 관문 열림 (군주 격파)", player:GetAttribute("ClearedZone") or 0)) end)
			player:GetAttributeChangedSignal("MaxZone"):Connect(function() log(string.format("%d구역에 처음 도착", player:GetAttribute("MaxZone") or 0)) end)
			player:GetAttributeChangedSignal("Zone"):Connect(function() once("zone_" .. tostring(player:GetAttribute("Zone")), "처음 입장: " .. tostring(player:GetAttribute("Zone"))) end)
			local boonNoticed = false
			player:GetAttributeChangedSignal("Zone"):Connect(function() -- 초보자 가호 안내 (필드에 처음 나갔을 때 한 번)
				if boonNoticed or player:GetAttribute("Zone") ~= "Field" or player:GetAttribute("InDoomArena") then return end
				if Config.NewbieStrength(player) > 0 and (Config.Newbie.Damage > 0 or Config.Newbie.Defense > 0) then -- (가호를 꺼 두면 안내도 안 띄운다)
					boonNoticed = true
					local N = Config.Newbie
					Remotes.Notify:FireClient(player, string.format("🌱 Beginner's Boon: +%d%% damage and -%d%% damage taken until you clear Zone %d (it fades by Lv %d)", N.Damage * 100, N.Defense * 100, N.EndZone, N.EndLevel))
				end
			end)
			player:GetAttributeChangedSignal("TutorialActive"):Connect(function() if player:GetAttribute("TutorialActive") ~= true then once("tut_end", "튜토리얼 종료") end end)
			player:GetAttributeChangedSignal("InDoomArena"):Connect(function() if player:GetAttribute("InDoomArena") then once("doom", "최후의 군주 결투장 입장") end end)
			player:GetAttributeChangedSignal("GrowthUnlocked"):Connect(function() if player:GetAttribute("GrowthUnlocked") then once("growth", "성장 훈련 해금") end end)
			player:GetAttributeChangedSignal("WeaponLevel"):Connect(function()
				once("weapon1", string.format("첫 무기 강화 (%d단계)", player:GetAttribute("WeaponLevel") or 0))
				local tier = Config.GetUnlockedCount(player:GetAttribute("WeaponLevel") or 0)
				if tier ~= lastWeaponTier then lastWeaponTier = tier log(string.format("무기 형 해금 → %d/%d형", tier, #Config.WeaponTypes.Order)) end
			end)
			for _, minutes in ipairs({ 5, 10, 20, 30 }) do
				task.delay(minutes * 60 - (os.clock() - startedAt), function()
					if player.Parent then
						log(string.format("== %d분 요약 == 레벨 %d · 전투력 %d · 무기 %d단계(%d번째) · 도달 %d구역 / 격파 %d구역 · 골드 %d · 티켓 %d", minutes,
							player:GetAttribute("Level") or 1, player:GetAttribute("Power") or 0, player:GetAttribute("WeaponLevel") or 0,
							Config.GetWeaponTier(player:GetAttribute("WeaponLevel") or 0).Index, player:GetAttribute("MaxZone") or 0, player:GetAttribute("ClearedZone") or 0,
							player:GetAttribute("Gold") or 0, player:GetAttribute("Tickets") or 0))
					end
				end)
			end
		end)
	end
end

Players.PlayerAdded:Connect(setupPlayer)

-- 캐릭터 물리 소유권 지키기: 순간이동 / 연출 중에 몸을 잠깐 고정(Anchored)했다가 풀면 소유권이 서버로 넘어가는 일이 있다.
-- 그러면 서버가 대신 움직여서 이동이 느리고(서버 기준 WalkSpeed 16) 끊긴다 (군주전 / 피버 던전 뒤에 필드에서도 느려지던 문제).
-- 1초마다 확인해서 서버로 넘어가 있으면 다시 그 플레이어에게 돌려준다.
task.spawn(function()
	while true do
		task.wait(1)
		for _, player in ipairs(Players:GetPlayers()) do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and not root.Anchored and root:IsDescendantOf(workspace) then
				local okOwner, owner = pcall(function() return root:GetNetworkOwner() end)
				if okOwner and owner ~= player then
					local okSet, err = pcall(function() root:SetNetworkOwner(player) end)
					if not okSet and RunService:IsStudio() then warn("[소유권] 복구 실패: " .. tostring(err)) end
				end
			end
		end
	end
end)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(setupPlayer, player)
end

local lastAttack = setmetatable({}, { __mode = "k" })
local lastEnhance = setmetatable({}, { __mode = "k" })
local lastGear = setmetatable({}, { __mode = "k" })
local lastWeapon = setmetatable({}, { __mode = "k" })

Players.PlayerRemoving:Connect(function(player)
	lastAttack[player] = nil
	lastEnhance[player] = nil
	lastGear[player] = nil
	lastWeapon[player] = nil
	Party.OnPlayerRemoving(player)
	Dungeon.OnPlayerRemoving(player)
	Data.Save(player, true)
	Data.Forget(player)
	Quest.Forget(player)
	Inventory.Forget(player)
	Keys.Forget(player)
	Monetization.Forget(player)
	Growth.Forget(player)
	LevelStat.Forget(player)
	Daily.Forget(player)
	Meta.Forget(player)
	Tutorial.Forget(player)
	Guide.Forget(player)
end)

task.spawn(function()
	while true do
		task.wait(60)
		for _, player in ipairs(Players:GetPlayers()) do
			Data.Save(player)
		end
	end
end)

game:BindToClose(function()
	-- 서버가 닫히기 전에 모든 플레이어 저장이 끝날 때까지 기다린다 (Roblox 는 종료 후 최대 30초까지 기다려 준다)
	local pending = 0
	for _, player in ipairs(Players:GetPlayers()) do
		pending += 1
		task.spawn(function()
			Data.Save(player, true)
			pending -= 1
		end)
	end
	local waited = 0
	while pending > 0 and waited < 25 do
		task.wait(0.25)
		waited += 0.25
	end
end)

------------------------------------------------------------
-- 공격: 클라이언트는 조준 지점만 보내고, 맞았는지는 서버가 판정한다.
--   던전 -> 몬스터 / 필드 -> 필드 몬스터 / 로비 -> 허수아비 (대미지 / DPS 연습)
-- 무기 종류에 따라 공격 속도 / 탄 수 / 퍼짐 / 사거리가 다르다 (Config.WeaponTypes)
------------------------------------------------------------
local function spreadDirection(direction, degrees)
	if degrees <= 0 then
		return direction
	end
	local yaw = math.rad((math.random() - 0.5) * degrees)
	local pitch = math.rad((math.random() - 0.5) * degrees * 0.6)
	return (CFrame.lookAt(Vector3.zero, direction) * CFrame.Angles(pitch, yaw, 0)).LookVector
end

Remotes.Attack.OnServerEvent:Connect(function(player, aimPoint, manual)
	if typeof(aimPoint) ~= "Vector3" or aimPoint ~= aimPoint then return end -- NaN 방어

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then return end

	local weaponType = Config.GetPlayerWeapon(player)
	local now = os.clock()
	local speedPoints = player:GetAttribute("SpeedPoints") or 0
	local adrenaline = workspace:GetServerTimeNow() < (player:GetAttribute("AdrenalineUntil") or 0) and (player:GetAttribute("GearKillHaste") or 0) or 0 -- 유니크 "Adrenaline"
	local cooldown = Config.Player.BaseCooldown * weaponType.Cooldown / ((1 + speedPoints * Config.Player.SpeedPerPoint) * (1 + (player:GetAttribute("PetAtkSpeed") or 0) + (player:GetAttribute("TrainAtkSpeed") or 0) + (player:GetAttribute("GearAtkSpeed") or 0)) * (1 + adrenaline)) -- 펫 가속 포함
	if now - (lastAttack[player] or 0) < cooldown * 0.9 then return end -- 연타 제한 (네트워크 오차 10% 허용)
	lastAttack[player] = now
	Dungeon.NoteShot(player) -- 세트 효과 "튕기는 표창"이 쏜 횟수를 센다

	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local offset = aimPoint - origin
	if offset.Magnitude < 0.5 then return end
	local baseDirection = offset.Unit

	-- 무기 등급마다 모양이 다른 발사체 (무기 종류별로 크기 / 속도 보정)
	local level = player:GetAttribute("WeaponLevel") or 0
	local progressTier = Config.GetWeaponTier(level) -- 강화 진행도 (탄 크기가 이어서 커지게)
	local tier = Config.GetLookTier(level, Config.ResolveWeaponType(level, player:GetAttribute("WeaponType"))) -- 고른 무기 형 + 지금 시대의 색 / 탄 모양
	local color = tier.Rainbow and Color3.fromHSV((now * 0.5) % 1, 0.8, 1) or tier.Color
	local extra = player:GetAttribute("Zone") == "Dungeon" and (player:GetAttribute("PerkMulti") or 0) or 0 -- 던전 특성 "분산탄": 부채꼴로 +N발
	local gearShots = math.clamp(player:GetAttribute("GearShot") or 0, 0, 3) -- 장비(신화) 옵션 "추가 탄": 부채꼴이 아니라 같은 방향으로 한 번 더 쏜다 (가운데 적이 안 맞던 문제)
	local shot = table.clone(tier.Shot)
	local stageNow = Config.GetWeaponStage(level)
	local progress = Config.Weapon.VisualProgress(progressTier, stageNow)
	shot.Size = (0.55 + 0.022 * progress) * (Config.Weapon.ShotBias[tier.Shot.Style] or 1) * weaponType.ShotScale -- 강화 진행도로 이어서 커진다 (시대가 바뀌어도 작아지지 않는다)
	if shot.Length then shot.Length *= 1 + 0.006 * progress end
	shot.Speed *= weaponType.SpeedScale
	if weaponType.Pellets + extra > 1 then
		shot.Impact = math.floor(shot.Impact / 3)
	end
	local tipPosition = Weapon.GetTipPosition(player) or origin

	-- 던전 특성 "분산탄": 탄이 +N발, 부채꼴로 흩어져 나간다 (권총류는 대칭 부채꼴, 샷건은 산탄이 더 늘어남)
	local pellets = weaponType.Pellets + extra
	local hitsBefore = player:GetAttribute("HitTick") or 0
	local isManual = manual == true
	local fanAngle = math.rad(Config.Perks.FanAngle)
	-- 한 번의 사격(탄 여러 발). 더블샷이 터지면 이어서 한 번 더 부른다.
	-- 레일건 튕김: 맞은 곳 주변(BounceRange)의 가까운 적에게 연달아 튕긴다 (Bounce 마리까지, 한 번 맞은 적은 건너뜀)
	local function bounceChain(startPosition)
		local used = {}
		local last = startPosition
		local bounceRange = weaponType.BounceRange or 34
		for index = 0, (weaponType.Bounce or 0) + (player:GetAttribute("GearBounce") or 0) do -- (유니크 "Ricochet Rounds" 로 튕김 +1)
			local list = Dungeon.TargetsIn(player, last, bounceRange, 8) or Field.TargetsIn(player, last, bounceRange, 8)
			local pick
			for _, candidate in ipairs(list or {}) do
				if not used[candidate] and (index > 0 or (candidate.Position - last).Magnitude < 16) then
					pick = candidate
					break
				end
			end
			if not pick then break end
			used[pick] = true
			if index > 0 then -- (index 0 = 방금 직접 맞힌 적: 표시만 해 두고 건너뛴다)
				local bounceDamage = math.max(1, math.floor(Dungeon.ComputeDamage(player) * (weaponType.BounceMult or 0.7)))
				Effects.Shot(last, pick.Position, { Size = 0.9, Speed = 700, Impact = 0, Style = "Bolt", Length = 3 }, color, false, "Rail", tier.Era, progress)
				local Meter = require(Modules:WaitForChild("DamageMeter"))
				Meter.Source = "Bounce" -- 대미지 미터기: 튕김 (레일건 / 유니크 Ricochet)
				local _ = Dungeon.HitPart(player, pick, bounceDamage) or Field.HitPart(player, pick, bounceDamage)
				Meter.Source = nil
				player:SetAttribute("HitTick", (player:GetAttribute("HitTick") or 0) + 1)
			end
			last = pick.Position
		end
	end
	-- 레일건 관통: 처음 맞힌 적 뒤로 일직선에 있는 모든 적을 꿰뚫는다 (Pierce 마리까지, 한 마리 지날 때마다 피해 PierceMult 배). 돌려주는 값: 빔이 끝나는 지점
	local function pierceLine(volleyOrigin, direction, hitPosition)
		local range = Config.GetRange(player, weaponType)
		local alongHit = (hitPosition - volleyOrigin):Dot(direction)
		local middle = volleyOrigin + direction * (range / 2)
		local list = Dungeon.TargetsIn(player, middle, range / 2, 80) or Field.TargetsIn(player, middle, range / 2, 80) or {}
		local line = {}
		for _, part in ipairs(list) do
			local rel = part.Position - volleyOrigin
			local along = rel:Dot(direction)
			local reach = math.max(part.Size.X, part.Size.Z) / 2 + 3.5 -- 빔 굵기 + 적 몸집
			if along > alongHit - 1 and along <= range and (rel - direction * along).Magnitude <= reach and (part.Position - hitPosition).Magnitude > part.Size.X / 2 + 1.5 then
				table.insert(line, { Part = part, Along = along })
			end
		end
		table.sort(line, function(a, b) return a.Along < b.Along end)
		local Meter = require(Modules:WaitForChild("DamageMeter"))
		local endPoint = hitPosition
		local damage = Dungeon.ComputeDamage(player)
		for index = 1, math.min(#line, weaponType.Pierce) do
			local part = line[index].Part
			local pierceDamage = math.max(1, math.floor(damage * (weaponType.PierceMult ^ index)))
			Meter.Source = "Pierce"
			local landed = Dungeon.HitPart(player, part, pierceDamage) or Field.HitPart(player, part, pierceDamage)
			Meter.Source = nil
			if landed then player:SetAttribute("HitTick", (player:GetAttribute("HitTick") or 0) + 1) end
			endPoint = volleyOrigin + direction * line[index].Along
		end
		return endPoint
	end
	local function fireVolley(volleyOrigin, volleyTip, volleyScale)
		Dungeon.AssistLeft[player] = 2 -- 이번 사격에서 조준 보정(구 레이캐스트)은 처음 2발까지만 (서버 부담)
		player:SetAttribute("ShotManual", isManual) -- Dungeon / Field.Shoot 이 읽는다: 약점 보너스는 직접 조준한 탄에만
		player:SetAttribute("ShotDmgScale", (extra > 0 and (pellets - extra + extra * Config.LevelStats.OtherExtraShotValue) / pellets or 1) * (volleyScale or 1)) -- 추가 탄은 위력이 낮다 (합계 피해가 배수로 뛰지 않게)
		for pellet = 1, pellets do
			local direction
			if weaponType.Pellets == 1 then
				if pellets == 1 then
					direction = baseDirection
				else
					direction = (CFrame.fromAxisAngle(Vector3.yAxis, (pellet - (pellets + 1) / 2) * fanAngle) * CFrame.new(baseDirection)).Position
				end
			else
				direction = spreadDirection(baseDirection, weaponType.Spread)
			end
			local endPosition = Dungeon.Shoot(player, volleyOrigin, direction)
				or Field.Shoot(player, volleyOrigin, direction)
				or Dummy.Shoot(player, volleyOrigin, direction)
			endPosition = endPosition or (volleyOrigin + direction * Config.GetRange(player, weaponType))
			if weaponType.Pierce and (player:GetAttribute("HitTick") or 0) > hitsBefore then
				local through = pierceLine(volleyOrigin, direction, endPosition)
				if (through - volleyOrigin).Magnitude > (endPosition - volleyOrigin).Magnitude then endPosition = through end -- 빔이 꿰뚫은 끝까지 그린다
			end
			Effects.Shot(volleyTip, endPosition, shot, color, tier.Rainbow, tier.Class, tier.Era, progress)
			if ((weaponType.Bounce or 0) + (player:GetAttribute("GearBounce") or 0)) > 0 and (player:GetAttribute("HitTick") or 0) > hitsBefore then bounceChain(endPosition) end
		end
		player:SetAttribute("ShotDmgScale", 1)
		Weapon.PlayShot(player)
	end
	-- 마법책: 디아블로2 소서리스의 체인 라이트닝. 조준한 쪽의 가장 가까운 적에게 번개가 나가고, 거기서 주변 적에게 차례로 튄다 (최대 4 + 무기 레벨 / 80 번, 튈 때마다 피해 80%). 주변에 적이 없으면 아래의 일반 사격으로 넘어간다
	if weaponType.Form == "Flamer" then
		local jumps = math.min(7, 4 + math.floor(level / 80))
		local reach = Config.GetRange(player, weaponType) -- 멀리 있는 적도 번개가 닿는다 (예전엔 90 안쪽만 번개, 그 밖은 총알이 나갔다)
		local all = Dungeon.TargetsIn(player, origin, reach, 80) or Field.TargetsIn(player, origin, reach, 80)
		if all and #all > 0 then
			local first, best = nil, math.huge
			for _, part in ipairs(all) do -- 조준한 곳에 가장 가까운 적부터
				local distance = (part.Position - aimPoint).Magnitude
				if distance < best then first, best = part, distance end
			end
			local startAt = tipPosition or (root.Position + Vector3.new(0, 2, 0))
			Weapon.PlayShot(player)
			task.spawn(function()
				local current, last, hit, landedAny = first, startAt, {}, false
				for hop = 1, jumps do
					if not player.Parent or not current or not current.Parent then break end
					local position = current.Position
					Effects.Raw(position, { "C", last, position, hop == 1, true })
					local damage = Dungeon.ComputeDamage(player)
					damage = math.max(1, math.floor(damage * (0.8 ^ (hop - 1)) * (hit[current] and 0.6 or 1)))
					local landed = Dungeon.HitPart(player, current, damage) or Field.HitPart(player, current, damage)
					if landed then
						landedAny = true
						player:SetAttribute("HitTick", (player:GetAttribute("HitTick") or 0) + 1)
					end
					hit[current] = true
					last = position
					local nextPart, bestDistance = nil, 26 -- 다음: 아직 안 맞은 가까운 적, 없으면 이미 맞은 적(지금 적 제외)
					for _, part in ipairs(all) do
						if part ~= current and part.Parent and not hit[part] then
							local distance = (part.Position - position).Magnitude
							if distance < bestDistance then nextPart, bestDistance = part, distance end
						end
					end
					if not nextPart then
						bestDistance = 26
						for _, part in ipairs(all) do
							if part ~= current and part.Parent then
								local distance = (part.Position - position).Magnitude
								if distance < bestDistance then nextPart, bestDistance = part, distance end
							end
						end
					end
					current = nextPart
					if hop < jumps and current then task.wait(0.05) end
				end
				if landedAny then Skill.AddCharge(player, Config.Skills.ChargePerShot * weaponType.Cooldown) end
			end)
			return
		elseif true then -- 적이 없어도 총알은 나가지 않는다: 조준한 쪽으로 번개만 짧게 번쩍인다
			local endPoint = origin + baseDirection * math.min(60, offset.Magnitude)
			Weapon.PlayShot(player)
			Effects.Raw(endPoint, { "C", tipPosition or origin, endPoint, true, true })
			return
		end
	end
	fireVolley(origin, tipPosition)
	-- 이어 쏘기: 같은 방향으로 "따-땅" 한 번 더 (지금 몸 위치에서)
	local followIndex = 0
	local function followUp(volleyScale)
		followIndex += 1
		task.delay(0.09 * followIndex, function()
			local liveRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local liveHumanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if not liveRoot or not liveHumanoid or liveHumanoid.Health <= 0 then return end
			local liveOrigin = liveRoot.Position + Vector3.new(0, 1.5, 0)
			fireVolley(liveOrigin, Weapon.GetTipPosition(player) or liveOrigin, volleyScale)
		end)
	end
	-- 장비 "추가 탄": 100% 로 한 번 더 (위력은 예전 추가 탄 한 발과 같게: 산탄총은 한 번에 여러 알이므로 알 수로 나눈다)
	for _ = 1, gearShots do
		followUp(Config.LevelStats.OtherExtraShotValue / math.max(1, weaponType.Pellets))
	end
	-- 더블샷: 레벨 스탯 확률로 한 번 더 (같은 방향, 위력도 같다). 장비 추가 탄과 따로 계산한다 (둘 다 터지면 3번)
	if math.random() < (player:GetAttribute("LvDouble") or 0) + (player:GetAttribute("TrainDouble") or 0) then
		followUp(1)
	end
	if isManual and (player:GetAttribute("HitTick") or 0) > hitsBefore then
		player:SetAttribute("ManualHitTick", (player:GetAttribute("ManualHitTick") or 0) + 1) -- 연습장 "직접 조준" 판정
	end
	-- 궁극기 게이지: 몬스터를 실제로 맞혔을 때만 찬다 (허공에 쏴서는 안 참)
	if (player:GetAttribute("HitTick") or 0) > hitsBefore then
		Skill.AddCharge(player, Config.Skills.ChargePerShot * weaponType.Cooldown) -- 연사 무기가 게이지를 더 빨리 채우지 않게: 공격 간격에 비례
	end
end)

------------------------------------------------------------
-- 무기 강화 / 무기 종류 구매·장착 / 장비 강화·뽑기
------------------------------------------------------------
Remotes.Enhance.OnServerEvent:Connect(function(player, count)
	local now = os.clock()
	if now - (lastEnhance[player] or 0) < 0.25 then return end
	lastEnhance[player] = now

	local allGold = count == -1 -- "모든 골드로 강화": 골드가 떨어질 때까지 (안전 상한 3000번)
	count = allGold and 3000 or (typeof(count) == "number" and math.clamp(math.floor(count), 1, 50) or 1)
	if player:GetAttribute("TutorialActive") and player:GetAttribute("TutorialEnhanceCost") == nil then
		count = 1 -- 처음 강화 미션에서는 한 번씩만 (무기 진화 미션부터는 x10 / 최대 강화도 쓸 수 있다)
	end
	if count == 1 then
		local ok, message = Weapon.Enhance(player)
		Remotes.Enhance:FireClient(player, ok, message)
		return
	end

	-- 여러 번 연속 강화 (골드가 모일 때 한 번에): 골드가 떨어지거나 무기가 진화하면 거기서 멈춘다 (진화한 새 무기를 보게)
	local attempts, successes, spent, evolvedMessage, lastMessage = 0, 0, 0, nil, ""
	for _ = 1, count do
		local ok, message, stop, evolved, cost = Weapon.Enhance(player)
		if stop then
			lastMessage = message
			break
		end
		attempts += 1
		spent += cost or 0
		lastMessage = message
		if ok then successes += 1 end
		if evolved then
			evolvedMessage = message
			break
		end
	end
	if attempts == 0 then
		Remotes.Enhance:FireClient(player, false, lastMessage)
		return
	end
	local summary = string.format("%d upgrades: %d success / %d fail  (Gold -%d)", attempts, successes, attempts - successes, spent)
	Remotes.Enhance:FireClient(player, successes > 0, evolvedMessage or summary, { Attempts = attempts, Successes = successes, Spent = spent, Evolved = evolvedMessage ~= nil, Summary = summary })
end)

-- 오프닝 연출: StreamingEnabled 가 켜져 있어서 캐릭터에서 먼 곳(필드 대부분)은 클라이언트에 없다.
-- 첫 접속 때 한 번만 필드 곳곳을 미리 불러 달라는 요청을 받아 RequestStreamAroundAsync 로 불러 주고, 끝나면 Ready 를 보낸다.
local introStreamed = setmetatable({}, { __mode = "k" })
local introFocus = setmetatable({}, { __mode = "k" })
local introAdded = setmetatable({}, { __mode = "k" }) -- [player] = true: AddReplicationFocus 로 붙였다 (false: 옛 방식 ReplicationFocus 로 옮겼다)
-- (11-23) 오프닝 카메라 지점은 "추가 초점"(Player:AddReplicationFocus)으로만 붙인다: 캐릭터 기본 초점(마을)은 그대로라 마을 주변이 스트리밍 밖으로
--   밀려나지 않는다. 예전에는 ReplicationFocus 를 카메라 쪽으로 옮겨서 마을이 빠져나갔다가 돌아올 때 [일시정지] 1.4~2.8초가 났다
--   (1초마다 마을을 다시 요청해도 RequestStreamAroundAsync 는 일시적 선반입이라 카메라 쪽 요청과 경쟁해 밀렸다. 두 번째 인자는 반경이 아니라 타임아웃 초)
local function endIntroFocus(player)
	local part = introFocus[player]
	introFocus[player] = nil
	if part then
		if player.Parent then
			if introAdded[player] then
				pcall(function() player:RemoveReplicationFocus(part) end)
			else
				pcall(function() player.ReplicationFocus = nil end)
			end
		end
		introAdded[player] = nil
		part:Destroy()
	end
end
Players.PlayerRemoving:Connect(endIntroFocus)
Remotes.Intro.OnServerEvent:Connect(function(player, action, x)
	if action == "Focus" then
		-- 날아가는 카메라 쪽으로 "불러오기 기준점"(ReplicationFocus)을 옮겨서, 지나가는 곳의 몬스터 / 벽 / 장식이 보이게 한다.
		--   (한때 꺼 뒀더니 오프닝에 바닥만 보이고 몬스터가 하나도 안 보였다. 예전 "Gameplay Paused" 는 필드 25곳을 한꺼번에 요청해
		--    내 캐릭터 주변이 늦게 온 탓이라, 지금은 내 주변을 먼저 받고 3곳씩 나눠 받는다. 바닥은 항상 불러오는 모델이다)
		if not introStreamed[player] or typeof(x) ~= "number" or x ~= x then return end
		x = math.clamp(x, -300, Config.Field.ZoneEnd(Config.Field.ZoneCount) + 400)
		local part = introFocus[player]
		if not part then
			part = Instance.new("Part")
			part.Name = "IntroFocus"
			part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
			part.Transparency = 1
			part.Size = Vector3.new(1, 1, 1)
			part.Position = Vector3.new(x, 60, 0)
			part.Parent = workspace
			introFocus[player] = part
			local okAdd = pcall(function() player:AddReplicationFocus(part) end)
			introAdded[player] = okAdd
			if not okAdd then player.ReplicationFocus = part end -- (추가 초점 API 가 없는 환경이면 옛 방식)
			task.delay(45, function() if introFocus[player] == part then endIntroFocus(player) end end) -- 안전장치: 오래 남지 않는다
		end
		part.Position = Vector3.new(x, 60, 0)
		if not introAdded[player] then -- (옛 방식일 때만: 캐릭터 주변을 가끔 다시 받는다)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and math.random() < 0.2 then task.spawn(function() pcall(function() player:RequestStreamAroundAsync(root.Position, 3) end) end) end
		end
		return
	elseif action == "End" then
		endIntroFocus(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") -- 착지 전에 내 캐릭터 주변을 한 번 더 받아 둔다 (이 연결 안에서 끝까지 기다린다)
		if root then pcall(function() player:RequestStreamAroundAsync(root.Position, 5) end) end
		return
	elseif action == "Place" then -- 새 유저: 오프닝 착지 장면이 1구역 캠프에서 나오도록 미리 옮긴다 (해당 없으면 아무것도 안 함)
		local placed = false
		local okT, Tutorial = pcall(function() return require(Modules:WaitForChild("TutorialService")) end)
		if okT and Tutorial.PlaceInField then
			-- (튜토리얼 진행 상태를 아직 못 불러왔으면 실패하므로 최대 2.5초 동안 다시 시도한다: 가끔 마을에 착지한 뒤 필드로 넘어가던 문제)
			local started = os.clock()
			repeat
				local okP, result = pcall(Tutorial.PlaceInField, player)
				placed = okP and result == true
				if not placed then task.wait(0.25) end
			until placed or os.clock() - started > 2.5 or not player.Parent
		end
		Remotes.Intro:FireClient(player, "Placed", placed)
		return
	end
	if action ~= "Stream" or introStreamed[player] then return end
	introStreamed[player] = true -- (오프닝이 접속할 때마다 나오므로 새 유저가 아니어도 필드를 미리 불러 준다)
	task.spawn(function()
		local F = Config.Field
		local last = F.ZoneEnd(F.ZoneCount) + 20
		local points, x = {}, F.StartX
		while x < last do
			table.insert(points, x)
			x += 400 -- (650 -> 400: 촘촘하게 불러야 날아가는 동안 빈 곳이 덜 보인다)
		end
		table.insert(points, last)
		local total = #points
		local pending = total
		-- 한꺼번에 25곳을 요청하면 내 캐릭터 주변이 늦게 와서 "Gameplay Paused" 가 떴다: 내 주변을 먼저, 그 다음 3곳씩 나눠서 받는다
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then pcall(function() player:RequestStreamAroundAsync(root.Position, 5) end) end
		local running, streamStart = 0, os.clock()
		for _, px in ipairs(points) do
			while running >= 3 and player.Parent and os.clock() - streamStart < 15 do task.wait(0.05) end -- (너무 오래 걸리면 기다리지 않고 나머지를 한꺼번에)
			if not player.Parent then break end
			running += 1
			task.spawn(function()
				local okStream, errStream = pcall(function() player:RequestStreamAroundAsync(Vector3.new(px, 60, 0), 4) end) -- (타임아웃 4초: 한 곳이 늦어도 오래 붙잡지 않는다)
				if not okStream then warn("[오프닝] 필드 미리 불러오기 실패 (x=" .. tostring(px) .. "): " .. tostring(errStream)) end
				running -= 1
				pending -= 1
				if player.Parent then Remotes.Intro:FireClient(player, "Progress", total - pending, total) end -- 로딩 화면의 막대가 차오른다
			end)
		end
		local waited = os.clock()
		while pending > 0 and os.clock() - waited < 20 and player.Parent do task.wait(0.1) end -- (8 -> 20초: 로딩 화면에서 조금 더 기다려 필드를 다 받아 둔다)
		-- 필드 바닥 조각이 모두 몇 개인지 같이 알려 준다: 화면 쪽이 그만큼 실제로 도착했는지 확인하고 출발한다
		local groundTotal = 0
		local fieldFolder = workspace:FindFirstChild("Field")
		for _, item in ipairs(fieldFolder and fieldFolder:GetChildren() or {}) do
			if string.sub(item.Name, 1, 6) == "Ground" then groundTotal += 1 end
		end
		if player.Parent then Remotes.Intro:FireClient(player, "Ready", groundTotal) end
	end)
end)

Remotes.Weapon.OnServerEvent:Connect(function(player, action, typeKey)
	local now = os.clock()
	if now - (lastWeapon[player] or 0) < 0.25 then return end
	lastWeapon[player] = now
	if typeof(typeKey) ~= "string" then return end

	local ok, message
	if action == "Equip" then
		ok, message = Weapon.Equip(player, typeKey)
	elseif action == "Buy" then
		if player:GetAttribute("Zone") ~= "Lobby" then
			ok, message = false, "Weapons can only be bought in the lobby."
		else
			ok, message = Weapon.Buy(player, typeKey)
		end
	else
		return
	end
	Remotes.Notify:FireClient(player, (ok and "✅ " or "⚠ ") .. message)
end)

Remotes.Gear.OnServerEvent:Connect(function(player, action, arg, arg2)
	local now = os.clock()
	if now - (lastGear[player] or 0) < 0.25 then return end
	lastGear[player] = now

	if action == "GachaSet" and typeof(arg) == "number" then -- 뽑기에서 노릴 구역 세트 (0 = 도달한 구역 중 무작위 세트). 도달한 구역까지만 고를 수 있다
		local zone = math.floor(arg)
		if zone >= 0 and zone <= math.min(Config.Field.ZoneCount, player:GetAttribute("MaxZone") or 1) then
			player:SetAttribute("GachaSet", zone)
		end
		return
	end
	if action == "Enhance" and typeof(arg) == "string" then
		local times = arg2 == -1 and 3000 or (typeof(arg2) == "number" and math.clamp(math.floor(arg2), 1, 50) or 1) -- -1 = 모든 골드를 쓸 때까지
		if times == 1 then
			local ok, message = Gear.Enhance(player, arg)
			Remotes.Gear:FireClient(player, "Result", { Ok = ok, Message = message })
		else
			local attempts, successes, spent = 0, 0, 0
			local lastMessage = ""
			for _ = 1, times do
				local goldBefore = player:GetAttribute("Gold") or 0
				local ok, message = Gear.Enhance(player, arg)
				lastMessage = message
				local used = goldBefore - (player:GetAttribute("Gold") or 0)
				if used <= 0 then break end -- 골드를 안 썼다 = 더 못 하는 상태 (골드 부족 / 최고 강화)
				attempts += 1
				spent += used
				if ok then successes += 1 end
			end
			local message = attempts > 0 and string.format("%d upgrades: %d success / %d fail  (Gold -%d)", attempts, successes, attempts - successes, spent) or lastMessage
			Remotes.Gear:FireClient(player, "Result", { Ok = successes > 0, Message = message })
		end
	elseif action == "Roll" then
		local count = typeof(arg) == "number" and math.clamp(math.floor(arg), 1, 10) or 1
		if count == 1 then
			local ok, message, roll = Gear.Roll(player)
			Remotes.Gear:FireClient(player, "Result", { Ok = ok, Message = message, Roll = roll, Upgrades = ok and Inventory.CountUpgrades(player) or 0 })
		elseif (player:GetAttribute("Tickets") or 0) < count then
			Remotes.Gear:FireClient(player, "Result", { Ok = false, Message = string.format("🎫 A %dx pull needs %d tickets (you have %d)", count, count, player:GetAttribute("Tickets") or 0) })
		else
			-- 여러 개 동시에 뽑기 (10연): 티켓이 10장 있을 때만
			local rolls, failMessage = {}, nil
			local heroAt = (player:GetAttribute("TutorialRoll") == "Hero" and not player:GetAttribute("TutorialHero") and count >= 10) and math.random(count) or nil
			for index = 1, count do
				local ok, message, roll = Gear.Roll(player, index == heroAt and 3 or nil)
				if not ok then
					failMessage = message
					break
				end
				table.insert(rolls, roll)
			end
			if #rolls == 0 then
				Remotes.Gear:FireClient(player, "Result", { Ok = false, Message = failMessage or "Can't pull." })
			else
				local best = rolls[1]
				for _, roll in ipairs(rolls) do
					if roll.Rarity > best.Rarity then best = roll end
				end
				Remotes.Gear:FireClient(player, "Result", {
					Ok = true, Roll = best, Rolls = rolls, Upgrades = Inventory.CountUpgrades(player),
					Message = string.format("%d pulls done! Best rarity: %s", #rolls, Config.Gear.RarityNames[best.Rarity]),
				})
			end
		end
	end
end)
