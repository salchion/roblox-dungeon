-- Remotes (ReplicatedStorage 안의 ModuleScript, 이름: Remotes)
-- 서버에서 처음 require 하면 RemoteEvent들이 만들어지고, 클라이언트는 만들어질 때까지 기다렸다가 가져온다.
--
--   Attack       C->S  (aimPoint: Vector3)                     공격
--   Enhance      C->S  ()                                      무기 강화 요청
--                S->C  (ok, message)                           강화 결과
--   OpenEnhance  S->C  ()                                      모루(강화대) 사용 -> 강화창 열기
--   Party        C->S  ("Invite", userId) ("Accept", userId) ("Decline", userId) ("Leave") ("Kick", userId)
--                S->C  ("State", partyData|nil) ("Invite", inviterUserId, inviterName)
--   Dungeon      C->S  ("StartDepth", "All", depth) ("Leave") ("Sweep")
--                S->C  ("State", stateTable) ("Result", resultTable) ("OpenDepth", { Type })
--   Gear         C->S  ("Enhance", slotKey) ("Roll")                    장비 강화 / 티켓 뽑기
--                S->C  ("Result", { Ok, Message, Roll })             결과
--   OpenGear     S->C  ()                                      뽑기 머신 사용 -> 장비창 열기
--   Quest        C->S  ("Request") ("Claim", questId) ("ClaimAch", achievementId) ("Title", titleOrNil)
--                S->C  ("State", { Daily, Achievements, Titles, Equipped, Stats })
--   Rank         C->S  ("Request")   S->C  ("List", { { Name, Power }... })
--   Weapon       C->S  ("Equip", typeKey) ("Buy", typeKey)             무기 종류 장착 / 구매
--   Inventory    C->S  ("Request") ("Equip", id) ("Scrap", id) ("Reroll", id) ("ScrapBelow", rarity) ("AutoScrap", rarity)
--                S->C  ("State", { Items, Capacity, Essence, AutoScrap })
--   Loot         S->C  ("Drop", id, position, rarity, name) ("Gone", id)   내 전리품 빔 (개인 전리품)
--   Warp         C->S  ("Go", zone)  zone 0 = 로비         S->C  ("Open")   캠프/게이트 워프 메뉴
--   Shop         C->S  ("Buy", kind, key) ("Aura", key)    kind = "Pass" | "Product"
--   Growth       C->S  ("Request") ("Train", stat) ("Gate") ("Skip", "Train", stat) ("Skip", "Gate")   훈련소 / 돌파 / 시간 단축
--                S->C  ("State", { Levels, Jobs, Slots, GatePassed, GateJob, TimeSkip, ServerTime })
--   Aug          C->S  ("Buy", zone) ("Toggle", zone)                        세트 효과: 골드로 단계 올리기 / 켜고 끄기
--   LevelStat    C->S  ("Add", key, n) ("Sub", key, n) ("Reset")             레벨 스탯 포인트 배분 (이동속도 / 사정거리 / 투사체 / 쿨감 / 줍기)
--   Fx           S->C  (events)                                전투 시각 효과 묶음 (총알 / 폭발 / 피해 숫자 / 적 탄). 클라이언트 FxClient 가 그린다
--   Notify       S->C  (text)                                  화면 알림
--   BossStage    S->C  ("Intro"|"Enrage"|"Victory", { Zone, Name, ... })   구역 군주 연출 (배너 / 번쩍임)
--   Admin        C->S  ("List")   S->C ("List", { Players, JobId, Count })   운영자 전용(서버가 확인)
--   Intro        C->S  ("Stream")  S->C ("Ready")                 오프닝 연출: 필드 전체를 미리 불러와 달라는 요청 / 다 불러왔다는 알림
--   Meter        C->S  ("Reset")                              대미지 미터기 처음부터 다시 세기
--   Banner       S->C  ("Zone", { Zone, Name, Stars, HealthMult, DamageMult, RewardMult })   구역에 들어설 때 뜨는 큰 경고 배너
--   Hurt         S->C  ({ Label, Position, Amount, HpLeft })   피격 방향 (11-30): 맞은 쪽 화면 가장자리가 짧게 붉어진다. 0.2초 묶어서 보낸다

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NAMES = { "Attack", "Enhance", "OpenEnhance", "Party", "Dungeon", "Notify", "Gear", "OpenGear", "Quest", "Rank", "Weapon", "Inventory", "Loot", "Warp", "Shop", "Growth", "Rift", "Skill", "Hit", "Meta", "Tutorial", "Banner", "LevelStat", "Fx", "Aug", "Admin", "BossStage", "Meter", "Intro", "Hurt" }

local folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("RemoteEvents")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "RemoteEvents"
		folder.Parent = ReplicatedStorage
	end
	-- (11-30) 원격을 하나 추가할 때(Names 에 "Hurt") 이미 있는 폴더에는 그 칸이 없다 -> 없으면 만든다
	--   (예전에는 폴더가 있을 때만 통째로 만들기를 건너뛰어서, 새 원격이 없으면 WaitForChild 가 영원히 기다렸다)
	for _, name in ipairs(NAMES) do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild("RemoteEvents")
end

return setmetatable({}, {
	__index = function(_, name)
		return folder:WaitForChild(name)
	end,
})
