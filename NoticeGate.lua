-- NoticeGate (StarterPlayer > StarterPlayerScripts 안의 ModuleScript, 이름: NoticeGate)
-- 잦은 안내를 화면에서 한 번만 보이게 묶는다 (PlayerClient 의 토스트가 부르는 문).
--   * 대상: 반복해서 뜨는 5종 — 안전지대 사격 / 데드아이 "적 없음" / 덤불 매복 예고 / 엘리트 부대 / 훈련 자리 부족
--   * 첫 번째는 그대로 즉시 뜬다 (버튼을 눌렀는데 안 될 때의 피드백은 잃지 않는다). 쿨다운 안의 "반복"만 조용히 버린다.
--   * 문구(영어 원문)를 앞부분으로 알아본다: 서버가 영어 원문을 보내고 화면에서 번역되기 때문 (번역표는 안 건드린다)
--   * 서버 스로틀은 그대로 둔다 — 네트워크가 아니라 화면(피로도)만 정리하는 층이다.
local RULES = {
	{ Prefix = "🛡 Shots", Cooldown = 20, Hold = 3.5 },      -- 안전지대 안에서 사격 (서버 4초 스로틀 위에 한 겹 더)
	{ Prefix = "🌸 No enemy", Cooldown = 12, Hold = 3 },    -- 데드아이: 반경 안에 적 없음
	{ Prefix = "🌿 The bush", Cooldown = 40, Hold = 3 },    -- 덤불 매복 예고
	{ Prefix = "👑 Elite squad", Cooldown = 60 },           -- 엘리트 부대 등장 (지난 로그에서 5분에 4번)
	{ Prefix = "⚠ Training slots", Cooldown = 15, Hold = 5 }, -- 훈련 자리 부족 (연타하면 연속으로 떴다)
}
-- (묶지 않는 것: Kill goal reached / Lord reappeared · 월드 보스 · 황금 고블린 · 현상금 — 행동을 바꾸게 하는 정보라 그대로)

local lastAt = {}

-- returns allow (boolean), hold (number?): 화면에 띄울지 / 이 안내만의 표시 시간(초, 없으면 nil = 기본값)
local function gate(text)
	if type(text) ~= "string" then return true end
	for _, rule in ipairs(RULES) do
		if string.sub(text, 1, #rule.Prefix) == rule.Prefix then
			local now = os.clock()
			if now - (lastAt[rule.Prefix] or -math.huge) < rule.Cooldown then
				return false
			end
			lastAt[rule.Prefix] = now
			return true, rule.Hold
		end
	end
	return true
end

return gate
