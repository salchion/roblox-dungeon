-- InputHints (ReplicatedStorage 안의 ModuleScript, 이름: InputHints)
-- (12-05) PC 키 안내(R / Q / C / F / V ...)를 터치 / 게임패드로 바꿔 보여 준다 (DevForum 피드백: "R,Q,C,V,F,H 만 있고 컨트롤러가 없다").
--   * 서버가 보내는 영어 원문은 그대로 두고, 화면에 그리기 직전에 입력 방식에 맞는 문장으로 바꾼다 (바뀐 문장도 번역표에 있다)
--   * 패드 버튼은 Shared/PadBind 배치와 같다: RB 자동 공격 · X 대시 · LB 응급 치료 · Y 블레이드 블룸 · B 데드아이
local UserInputService = game:GetService("UserInputService")

local Hints = {}

function Hints.Mode()
	local last = UserInputService:GetLastInputType()
	if last and string.find(last.Name, "Gamepad", 1, true) then return "pad" end
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then return "touch" end
	return "kb"
end

-- 키 모양 칸에 쓰는 짧은 글자
local CAP = {
	touch = { R = "AUTO", Q = "💨", C = "💚", F = "🌸", V = "🎯", Y = "🌟", T = "✨", P = "🐾", H = "⚙" },
	pad = { R = "RB", Q = "X", C = "LB", F = "Y", V = "B", Y = "L2", T = "▼", P = "L3", H = "Select" }, -- (12-05: H 도움말 = Select 버튼, 메뉴는 ▲)
}
function Hints.Cap(key)
	local map = CAP[Hints.Mode()]
	return map and map[key] or key
end

-- 문장 바꾸기 (영어 원문 -> 입력 방식별 영어 문장). 없으면 원문 그대로
local TEXT = {
	touch = {
		["⚔ Defeat 5 monsters! (R = auto-attack)"] = "⚔ Defeat 5 monsters! (AUTO button = auto-attack)",
		["Q Key: Dash!"] = "💨 Dash!",
		["Q dashes forward. Dodge shots at the last second for a bonus!"] = "Tap the 💨 button to dash forward. Dodge shots at the last second for a bonus!",
		["Press C to heal."] = "Tap the 💚 button to heal.",
		["Press Q to dash through bullets. Close shaves give a bonus!"] = "Tap the 💨 button to dash through bullets. Close shaves give a bonus!",
		["Surrounded? Press F!"] = "Surrounded? Tap 🌸!",
		["Press Q to dash! Narrowly dodge enemy bullets to stack attack power"] = "Tap 💨 to dash! Narrowly dodge enemy bullets to stack attack power",
		["Press R to auto-aim at the nearest enemy"] = "Tap AUTO to auto-aim at the nearest enemy",
		["When you level up, press T to spend stat points (respec for free anytime)"] = "When you level up, open ✨ Stats to spend stat points (respec for free anytime)",
		["Tip · Press Q to dash. Narrowly dodging enemy shots gives a bonus."] = "Tip · Tap 💨 to dash. Narrowly dodging enemy shots gives a bonus.",
		["Press Q to dash. Narrowly dodging enemy shots gives a bonus."] = "Tap 💨 to dash. Narrowly dodging enemy shots gives a bonus.",
		["Press Q to burst forward"] = "Tap 💨 to burst forward",
		["✨ Spend 2 stat points\nMenu (b) → ✨ Stats: tap + on a stat"] = "✨ Spend 2 stat points\n✨ Stats button: tap + on a stat", -- (12-05 감사) 다음 목표 카드: 터치엔 b 키가 없다
	},
	pad = {
		["⚔ Defeat 5 monsters! (R = auto-attack)"] = "⚔ Defeat 5 monsters! (RB = auto-attack)",
		["Q Key: Dash!"] = "💨 Dash!",
		["Q dashes forward. Dodge shots at the last second for a bonus!"] = "Press X to dash forward. Dodge shots at the last second for a bonus!",
		["Press C to heal."] = "Press LB to heal.",
		["Press Q to dash through bullets. Close shaves give a bonus!"] = "Press X to dash through bullets. Close shaves give a bonus!",
		["Surrounded? Press F!"] = "Surrounded? Press Y!",
		["Press Q to dash! Narrowly dodge enemy bullets to stack attack power"] = "Press X to dash! Narrowly dodge enemy bullets to stack attack power",
		["Press R to auto-aim at the nearest enemy"] = "Press RB to auto-aim at the nearest enemy",
		["When you level up, press T to spend stat points (respec for free anytime)"] = "When you level up, open ✨ Stats to spend stat points (respec for free anytime)",
		["Tip · Press Q to dash. Narrowly dodging enemy shots gives a bonus."] = "Tip · Press X to dash. Narrowly dodging enemy shots gives a bonus.",
		["Press Q to dash. Narrowly dodging enemy shots gives a bonus."] = "Press X to dash. Narrowly dodging enemy shots gives a bonus.",
		["Press Q to burst forward"] = "Press X to burst forward",
		["▼ Press V!"] = "▼ Press B!",
		["✨ Spend 2 stat points\nMenu (b) → ✨ Stats: tap + on a stat"] = "✨ Spend 2 stat points\nD-pad ▼ → ✨ Stats: select + on a stat", -- (12-05 감사) 패드의 B 는 창 닫기 / 데드아이, 스탯 창은 십자키 ▼
	},
}
-- 문장 끝의 PC 키 괄호 (서버 알림 / 퀘스트 / 팁): 터치·패드 모두 메뉴 버튼 이름으로 바꾼다
local SUFFIX = {
	{ "%(Y key%)$", "(🌟 Sets button)" },
	{ "%(T key / Stats button%)$", "(✨ Stats button)" },
	{ "%(P key / Growth > Pet%)$", "(🐾 Pets button)" },
}
function Hints.Text(text)
	if type(text) ~= "string" then return text end
	local mode = Hints.Mode()
	local map = TEXT[mode]
	if map and map[text] then return map[text] end
	if mode ~= "kb" then
		for _, rule in ipairs(SUFFIX) do
			local swapped, n = string.gsub(text, rule[1], rule[2])
			if n > 0 then return swapped end
		end
	end
	return text
end

-- 다른 스크립트에서 한 줄로 쓰기: InputHints 가 없거나 깨져도 원문 그대로
function Hints.Safe(text)
	local ok, result = pcall(Hints.Text, text)
	return ok and result or text
end

return Hints
