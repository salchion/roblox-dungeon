-- PadBind (ReplicatedStorage 안의 ModuleScript, 이름: PadBind)
-- 게임패드 · 콘솔 조작: 키보드 / 마우스에만 있던 조작을 패드 버튼으로도 쓸 수 있게 ContextActionService 로 묶는다 (12-04 @PennyMcDev 피드백).
--
-- 규칙
--   * createTouchButton = false: 폰 화면에 버튼을 더 만들지 않는다 (터치 조작은 그대로 있고, 패드가 없으면 아무 일도 없다).
--   * ButtonA(점프) · 왼/오른 스틱(이동 · 카메라) · ButtonStart(Roblox 메뉴) 는 건드리지 않는다.
--   * 큰 창(ModalOpen)이 열려 있거나 오프닝(IntroPlaying) 중이면 Pass 를 돌려준다:
--     콘솔에서 십자키 / 스틱으로 화면 안 버튼을 고르는 기본 조작을 가로채지 않는다.
--     단 opts.AllowModal 이면 창이 열려 있어도 받는다: 메뉴는 같은 버튼으로 닫을 수 있어야 한다.
--   * 배치는 Docs/PAD_CONTROLS.md 에 적어 둔다 (DevForum 안내용).
--
-- 쓰는 법
--   PlayerClient 처럼 지역 함수를 넘기는 쪽: PadBind.Attach({ Settings = settings, Attack = attack, ToggleAuto = toggleAuto, Dash = slide, UseSkill = useSkill, Menu = toggleMenu })
--   개별 버튼 (창 열기 등): PadBind.Bind("PadStats", Enum.KeyCode.DPadDown, function() openDef(def) end)
local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")

local player = Players.LocalPlayer

local PadBind = {}
local seq = 0

local function blocked()
	if player:GetAttribute("ModalOpen") == true then return true end
	if player:GetAttribute("IntroPlaying") == true then return true end
	return false
end

-- keys: Enum.KeyCode 하나 또는 표. onBegin / onEnd 는 인자 없이 불린다 (누름 / 뗌)
function PadBind.Bind(name, keys, onBegin, onEnd, opts)
	if type(keys) ~= "table" then keys = { keys } end
	opts = opts or {}
	seq += 1
	local action = "Pad_" .. tostring(name) .. "_" .. tostring(seq)
	local function call(fn)
		if not fn then return end
		local ok, err = pcall(fn)
		if not ok then warn("[PadBind] " .. action .. ": " .. tostring(err)) end
	end
	ContextActionService:BindActionAtPriority(action, function(_, state)
		if state == Enum.UserInputState.Begin then
			if not opts.AllowModal and blocked() then return Enum.ContextActionResult.Pass end
			call(onBegin)
			return Enum.ContextActionResult.Sink
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			call(onEnd)
			return Enum.ContextActionResult.Pass
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value + 10, table.unpack(keys))
	return action
end

-- 전투 / 스킬 / 자동 / 메뉴 한 묶음 (PlayerClient 가 자기 지역 함수를 넘긴다). 배치표는 Docs/PAD_CONTROLS.md 와 같게 유지한다.
function PadBind.Attach(api)
	local hold = function(on)
		return function() api.Settings.PadFiring = on end
	end
	PadBind.Bind("PadFire", Enum.KeyCode.ButtonR2, hold(true), hold(false))           -- 사격 (누르고 있으면 계속)
	PadBind.Bind("PadAuto", Enum.KeyCode.ButtonR1, api.ToggleAuto)                  -- 자동 공격 (R)
	PadBind.Bind("PadDash", Enum.KeyCode.ButtonX, api.Dash)                        -- 대시 (Q)
	PadBind.Bind("PadBloom", Enum.KeyCode.ButtonY, function() api.UseSkill("Spirit") end) -- 블레이드 블룸 (F)
	-- 데드아이 (V). (12-05) 큰 창이 열려 있으면 B 는 "창 닫기"(콘솔 관례: B = 뒤로): 예전엔 창이 열리면 패드 입력을 막아 B 로 닫을 수 없었다
	PadBind.Bind("PadDeadeye", Enum.KeyCode.ButtonB, function()
		if player:GetAttribute("ModalOpen") == true then
			if api.CloseWindows then api.CloseWindows() end
		elseif player:GetAttribute("IntroPlaying") ~= true then
			api.UseSkill("Ult")
		end
	end, nil, { AllowModal = true })
	PadBind.Bind("PadHeal", Enum.KeyCode.ButtonL1, function() api.UseSkill("Heal") end)   -- 응급 치료 (C)
	-- 메뉴는 창이 열려 있어도 받는다 (콘솔에서 같은 버튼으로 닫을 수 있어야 한다)
	PadBind.Bind("PadMenu", Enum.KeyCode.DPadUp, api.Menu, nil, { AllowModal = true })
	-- (12-05) 도움말 / 설정 창(H): Select 버튼. 예전엔 Select 도 메뉴였는데 패드로 설정 창을 열 방법이 없었다. 열린 창 위에서도 같은 버튼으로 닫힌다
	if api.Help then PadBind.Bind("PadHelp", Enum.KeyCode.ButtonSelect, api.Help, nil, { AllowModal = true }) end
end

return PadBind
