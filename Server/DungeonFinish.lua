-- DungeonFinish (ServerScriptService > Modules 안의 ModuleScript, 이름: DungeonFinish)
-- 던전 한 판의 끝 처리: 마을 복귀 / 판 정리 / 결과 카드(finish) / 심연 도전 정산(riftFinish) / 나가기(Leave).
--   DungeonService.lua 가 크기 한도(200,000자)에 닿아 따로 뺐다 (12-04 분할). 함수 몸통은 그대로 옮겼다.
--   DungeonService 의 지역 값 / 함수는 Make(ctx) 로 받는다: ctx 키 = 원래 이름 그대로 (DungeonFever / DungeonBossPatterns 와 같은 방식)
--   * 마을 위치(lobbySpawn)만 값이 아니라 getLobbySpawn() 함수로 받는다: GameServer 가 Dungeon.Init(lobby.SpawnCFrame) 으로 나중에 정하기 때문
local M = {}

function M.Make(ctx)
local Dungeon, Config, D, Remotes, SoundBank = ctx.Dungeon, ctx.Config, ctx.D, ctx.Remotes, ctx.SoundBank
local Quest, Loot, Advice, Effects, DungeonTerrain = ctx.Quest, ctx.Loot, ctx.Advice, ctx.Effects, ctx.DungeonTerrain
local playerRun, runs, usedSlots, getLobbySpawn = ctx.playerRun, ctx.runs, ctx.usedSlots, ctx.getLobbySpawn
local resetStats, pivotTo, giveGold, giveXp, getAliveParts = ctx.resetStats, ctx.pivotTo, ctx.giveGold, ctx.giveXp, ctx.getAliveParts
local broadcast, rushScore, notify = ctx.broadcast, ctx.rushScore, ctx.notify

------------------------------------------------------------
-- 종료 / 정리
------------------------------------------------------------
local function returnToLobby(player)
	playerRun[player] = nil
	player:SetAttribute("RiftLeft", 0)
	player:SetAttribute("RiftScore", 0)
	player:SetAttribute("RiftDealt", 0)
	player:SetAttribute("RiftBosses", 0)
	player:SetAttribute("Zone", "Lobby")
	resetStats(player)
	do -- 마을을 미리 받아 둔 뒤 옮긴다 (최대 0.8초): 바로 옮기면 Roblox 의 "일시 중지(불러오는 중)" 화면이 떴다
		local done = false
		task.spawn(function()
			pcall(function() player:RequestStreamAroundAsync(getLobbySpawn().Position, 3) end)
			done = true
		end)
		local started = os.clock()
		while not done and os.clock() - started < 0.8 do task.wait(0.05) end
	end
	pivotTo(player, getLobbySpawn())
end

local function destroyRun(run)
	if run.Destroyed then return end
	run.Destroyed = true
	runs[run.Id] = nil
	usedSlots[run.Slot] = nil
	local members = table.clone(run.Members)
	for _, member in ipairs(members) do -- (모두 한꺼번에 마을을 미리 받기 시작: 한 명씩 기다리면 뒤 사람일수록 늦게 나온다)
		task.spawn(function() pcall(function() member:RequestStreamAroundAsync(getLobbySpawn().Position, 3) end) end)
	end
	for _, member in ipairs(members) do
		returnToLobby(member)
	end
	run.Members = {}
	run.Folder:Destroy()
	DungeonTerrain.Clear(run, D)
end

local function finish(run, victory)
	if run.Phase == "Ended" then return end
	run.Phase = "Ended"
	for _, member in ipairs(run.Members) do
		local endRoot = member.Character and member.Character:FindFirstChild("HumanoidRootPart")
		if endRoot then SoundBank.Play(endRoot, victory and "Dungeon_Clear" or "Dungeon_Fail") end
	end
	run.PhaseEnd = nil

	for part in pairs(run.Monsters) do
		part:Destroy()
	end
	run.Monsters = {}
	run.MonsterCount = 0
	for _, projectile in ipairs(run.Projectiles) do
		projectile.Part:Destroy()
	end
	run.Projectiles = {}

	if victory then
		giveGold(run, D.VictoryGold)
		giveXp(run, Config.Xp.DungeonClear)
		for _, member in ipairs(run.Members) do
			Quest.Add(member, "DungeonClears", 1)
			local clearedDepth = (not run.Tower) and D.DepthOf(run.DiffKey) or nil -- (탑은 깊이 기록 / 소탕에 넣지 않는다)
			if run.Tower then pcall(Dungeon.TowerCleared, member, run.Tower.Floor) end
			if clearedDepth then
				local okMeta, MetaD = pcall(function() return require(script.Parent:WaitForChild("MetaService")) end)
				if okMeta then
					local isRecord = MetaD.DepthClear(member, "All", clearedDepth)
					if not run.Tutorial and not run.RiftMode and not run.Fever then MetaD.SweepRecord(member, clearedDepth, run.Earned[member] or 0) end
					if isRecord then
						notify(member, string.format("⭐ New record! Depth %d cleared. Depth %d is unlocked.", clearedDepth, clearedDepth + 1))
					end
				end
			end
			local lines = run.LootLines[member] or {}
			for _, line in ipairs(Loot.DungeonChest(member, run.TypeKey, run.DiffKey)) do -- 보스 상자: 장비 아이템
				table.insert(lines, line)
			end
			run.LootLines[member] = lines
		end
	end
	-- 튜토리얼: 던전 보스를 쓰러뜨리면 결과 카드 없이 곧바로 최후의 군주 장면으로 넘어간다 (전리품은 쓰러진 뒤 마을에서 알려 준다)
	if victory and run.Tutorial and Dungeon.OnTutorialHandoff then
		local member = run.Members[1]
		if member and #run.Members == 1 and member:GetAttribute("TutorialDungeonDoom") == true and getAliveParts(member) then
			table.remove(run.Members, 1)
			run.Ready[member] = nil
			playerRun[member] = nil
			resetStats(member)
			local lines = run.LootLines[member] or {}
			print(string.format("[튜토리얼 던전] %s 던전 클리어 -> 최후의 군주로 인계 (골드 %d)", member.Name, run.Earned[member] or 0))
			Dungeon.OnTutorialHandoff(member, lines, run.Earned[member] or 0)
		end
	end
	for _, member in ipairs(run.Members) do
		if not victory then
			task.delay(2, function() Advice.AfterDefeat(member) end) -- 던전에서 졌을 때: 지금 부족한 것 / 안 쓴 것 조언
		end
		Remotes.Dungeon:FireClient(member, "Result", {
			Victory = victory,
			Gold = run.Earned[member] or 0,
			Tickets = run.TicketsEarned[member] or 0,
			Loot = run.LootLines[member] or {},
			Wave = run.Wave,
			TotalWaves = run.TotalWaves,
			TypeName = run.Type.Name,
			DifficultyName = run.Difficulty.Name,
			ReturnDelay = D.ReturnDelay,
		})
	end
	broadcast(run)

	task.delay(D.ReturnDelay, function()
		local members = table.clone(run.Members)
		destroyRun(run)
		if not run.RiftMode then
			for _, member in ipairs(members) do -- 처음 던전을 마치고 돌아오면 한 번: 다음 목표 + 강해지는 방법
				task.delay(3, function() if member.Parent then Advice.GrowthGuide(member) end end)
			end
		end
	end)
end

-- 심연 도전 종료: 점수로 등급을 매기고 (RiftService 가 보상 / 기록) 결과 카드를 보낸다. 시간이 끝나거나 전멸하면 호출된다.
Dungeon.OnTutorialHandoff = nil -- FieldService 가 채운다: function(player, lootLines, gold) (튜토리얼 던전 클리어 -> 최후의 군주 장면)
Dungeon.OnRiftFinished = nil -- RiftService 가 채운다: function(player, { Score, Seconds, Dealt, Bosses }) -> { Gold, Tickets, TimeSkip, Tier, Best, NewBest }
local function riftFinish(run)
	if run.Phase == "Ended" then return end
	run.Phase = "Ended"
	run.PhaseEnd = nil
	for part in pairs(run.Monsters) do
		part:Destroy()
	end
	run.Monsters = {}
	run.MonsterCount = 0
	for _, projectile in ipairs(run.Projectiles) do
		projectile.Part:Destroy()
	end
	run.Projectiles = {}
	run.RushEnd = run.RushEnd or os.clock()
	for _, member in ipairs(run.Members) do
		local seconds = run.RushStart and math.floor(run.RushEnd - run.RushStart) or 0
		local dealt = math.floor(run.Dealt[member] or 0)
		local result = { Score = rushScore(run, member), Seconds = seconds, Dealt = dealt, Bosses = run.Felled[member] or 0, Spawned = run.RushSpawned or 0 }
		local info = Dungeon.OnRiftFinished and Dungeon.OnRiftFinished(member, result) or {}
		member:SetAttribute("RiftLeft", 0)
		Remotes.Dungeon:FireClient(member, "Result", {
			Victory = true, Gold = info.Gold or 0, Tickets = info.Tickets or 0, Loot = {}, Wave = run.Wave, TotalWaves = 0,
			TypeName = run.Type.Name, DifficultyName = "", ReturnDelay = D.ReturnDelay,
			Rift = { Score = result.Score, Seconds = seconds, Dealt = dealt, Bosses = result.Bosses, Spawned = result.Spawned, Tier = info.Tier, TierIcon = info.TierIcon,
				Best = info.Best, NewBest = info.NewBest, WeekBest = info.WeekBest, NewWeekBest = info.NewWeekBest, TimeSkip = info.TimeSkip or 0 },
		})
	end
	broadcast(run)
	task.delay(D.ReturnDelay, function()
		destroyRun(run)
	end)
end

function Dungeon.Leave(player)
	local run = playerRun[player]
	if not run then return end

	local index = table.find(run.Members, player)
	if index then
		table.remove(run.Members, index)
	end
	run.Ready[player] = nil
	returnToLobby(player)

	if #run.Members == 0 then
		destroyRun(run)
	end
end

-- DungeonService 가 쓰는 것만 돌려준다 (Leave 는 Dungeon.Leave 로 그대로 붙는다)
return { ReturnToLobby = returnToLobby, DestroyRun = destroyRun, Finish = finish, RiftFinish = riftFinish, Leave = Dungeon.Leave }
end

return M
