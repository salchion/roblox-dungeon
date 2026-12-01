-- GuideService (ServerScriptService > Modules 안의 ModuleScript, 이름: GuideService)
-- 🎯 다음 목표 (Guide): 튜토리얼(Config.Tutorial.Steps)이 끝난 뒤 이어지는 짧은 안내 2단계 (11-29 종태 님 · 도꾸 님, 시안 (i))
--   1) 스탯 2포인트 배분  2) 휴식 구역에서 10초 (방치 수입 체험)
--   * 튜토리얼과 따로 저장한다 (저장 키 "Guide"): 튜토리얼 단계 / 저장 형식은 건드리지 않는다. Guide 중에도 TutorialActive 는 false 그대로
--   * 화면은 튜토리얼 미션 카드를 그대로 쓴다 (Remotes.Tutorial "Step" 에 Guide = true). 떠 있는 동안 GuideActive = true
--   * 예전 유저(저장된 Guide 가 없는데 튜토리얼이 이미 끝났다)는 완료로 처리해서 뜨지 않는다

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local Guide = {}

local STAT_GOAL = 2
local REST_GOAL = 10
local START_DELAY = 1.5 -- 튜토리얼이 끝난 뒤 (TutorialService 의 완료 알림 / "Done" 이 먼저 도착하게)

local restCenter = nil
local states = {} -- [player] = { Step, Progress, Done, Running, Sent, EarnStart }

local STEPS = {
	{ Text = "✨ Spend 2 stat points\nMenu (b) → ✨ Stats: tap + on a stat", Goal = STAT_GOAL },
	{ Text = "💤 Stand in the Rest Zone for 10 seconds\nIdle gold keeps piling up while you stand here", Goal = REST_GOAL, Rest = true },
}

local function statPoints(player)
	local total = 0
	for _, key in ipairs(Config.LevelStats.Order) do
		total += tonumber(player:GetAttribute("LvPts_" .. key)) or 0
	end
	return total
end

local function send(player, state)
	local step = STEPS[state.Step]
	if not step then return end
	local shown = math.min(step.Goal, math.floor(state.Progress))
	state.Sent = shown
	Remotes.Tutorial:FireClient(player, "Step", {
		Guide = true, Index = state.Step, Total = #STEPS, Text = step.Text, Progress = shown, Goal = step.Goal,
		Target = step.Rest and restCenter or nil, TargetName = step.Rest and "🏃 Rest Zone" or nil, TargetKey = step.Rest and "Rest" or nil,
	})
end

local function finish(player, state)
	state.Done = true
	state.Running = false
	player:SetAttribute("GuideActive", false)
	Remotes.Tutorial:FireClient(player, "Done")
	local earned = math.max(0, math.floor((player:GetAttribute("IdleEarned") or 0) - (state.EarnStart or 0)))
	Remotes.Notify:FireClient(player, string.format("💤 Next goals complete! Idle gold +%d G", earned))
	local cap = math.max(1, math.floor(tonumber(player:GetAttribute("IdleCapHours")) or 8))
	task.delay(1.2, function()
		if player.Parent then
			Remotes.Tutorial:FireClient(player, "Prompt", { Key = "💤", Title = "💤 Idle income",
				Text = string.format("Stand in the Rest Zone and gold piles up by itself. It keeps piling up even while you are away (up to %d hours).", cap), Duration = 9 })
		end
	end)
end

local function enterStep(player, state, index)
	state.Step = index
	if index == 2 then
		state.EarnStart = player:GetAttribute("IdleEarned") or 0
	end
	send(player, state)
end

local function run(player, state)
	if state.Running or state.Done then return end
	state.Running = true
	player:SetAttribute("GuideActive", true)
	-- (12-01 출시 전 감사) 스탯 포인트는 레벨당 0.25라 Lv9 가 되어야 2점이 된다: 튜토리얼을 Lv8 이하로 끝낸 유저는 1단계를 아무리 기다려도 못 채운다.
	--   채울 수 없는 목표로 길 안내를 막지 않게, 받을 수 있는 포인트가 2점보다 적으면 1단계를 건너뛰고 2단계(휴식 구역)로 간다.
	--   (스탯 배분은 일일 퀘스트 "Allocate Stats" 와 메뉴의 ✨ Stats 가 그대로 알려 준다)
	local function canFinishStatStep(player)
		return math.floor(tonumber(player:GetAttribute("LvTotal")) or 0) >= STAT_GOAL
	end
	if state.Step == 1 then -- (재접속 / 이미 찍은 상태: 첫 카드부터 실제로 찍힌 포인트를 보여 준다. 이미 2점이면 1단계를 스쳐 지나가지 않는다)
		state.Progress = math.min(STAT_GOAL, statPoints(player))
		if state.Progress >= STAT_GOAL or not canFinishStatStep(player) then
			state.Progress = 0
			state.Step = 2
		end
	end
	enterStep(player, state, math.clamp(state.Step, 1, #STEPS))
	task.delay(5, function() -- (화면 스크립트가 늦게 시작해 첫 신호를 놓쳤을 때를 위해 한 번 더)
		if states[player] == state and state.Running then send(player, state) end
	end)
	task.spawn(function()
		while player.Parent and states[player] == state and state.Running do
			task.wait(0.5)
			if not (player.Parent and states[player] == state and state.Running) then break end
			if state.Step == 1 then
				state.Progress = math.min(STAT_GOAL, statPoints(player)) -- (지금 찍혀 있는 포인트: 저장 / 재접속 / 초기화에 안전)
				if state.Progress >= STAT_GOAL or not canFinishStatStep(player) then -- (Lv8 이하: 2점을 받을 수 없으니 2단계로)
					if state.Progress >= STAT_GOAL then
						Remotes.Notify:FireClient(player, "✨ Next goal 1/2 done — now step into the Rest Zone")
					end
					state.Progress = 0
					enterStep(player, state, 2)
				elseif math.floor(state.Progress) ~= state.Sent then
					send(player, state)
				end
			elseif state.Step == 2 then
				if player:GetAttribute("IdleActive") == true then
					state.Progress = math.min(REST_GOAL, state.Progress + 0.5) -- (원을 벗어나도 쌓인 시간은 그대로)
				end
				if state.Progress >= REST_GOAL then
					finish(player, state)
				elseif math.floor(state.Progress) ~= state.Sent then
					send(player, state)
				end
			else
				finish(player, state)
			end
		end
	end)
end

function Guide.Init(center)
	restCenter = center
end

-- GameServer: Tutorial.Load 바로 다음에 부른다 (TutorialActive 가 이미 정해진 뒤)
function Guide.Load(player, saved)
	local state
	if typeof(saved) == "table" then
		state = {
			Step = math.clamp(math.floor(tonumber(saved.Step) or 1), 1, #STEPS),
			Progress = math.max(0, tonumber(saved.Progress) or 0),
			Done = saved.Done == true,
		}
	elseif player:GetAttribute("TutorialActive") ~= true then
		state = { Step = #STEPS, Progress = 0, Done = true } -- 이미 튜토리얼을 끝낸 예전 유저: 다음 목표는 띄우지 않는다
	else
		state = { Step = 1, Progress = 0, Done = false } -- 튜토리얼 중: 끝나면 시작
	end
	states[player] = state
	player:SetAttribute("GuideActive", false)
	if state.Done then return end
	local function tryStart()
		if states[player] ~= state or state.Running or state.Done then return end
		if player:GetAttribute("TutorialActive") == true then return end
		task.delay(START_DELAY, function()
			if player.Parent and player:GetAttribute("TutorialActive") ~= true then run(player, state) end
		end)
	end
	player:GetAttributeChangedSignal("TutorialActive"):Connect(tryStart)
	tryStart()
end

function Guide.Serialize(player)
	local state = states[player]
	if not state then return nil end
	return { Step = state.Step, Progress = math.floor(state.Progress * 2 + 0.5) / 2, Done = state.Done == true }
end

function Guide.Forget(player)
	states[player] = nil
end

return Guide
