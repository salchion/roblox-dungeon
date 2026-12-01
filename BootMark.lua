-- BootMark (StarterPlayer > StarterPlayerScripts 안의 ModuleScript, 이름: BootMark)
-- 부팅 구간 계측: 화면(창)을 어느 구간에서 몇 ms 쓰는지 Studio 출력창에 한 줄씩 남긴다.
--   * PlayerClient 는 맨 바깥 지역 변수가 한도에 가까워서, 계측을 위해 지역 변수를 하나도 늘리지 않으려고 모듈로 뺐다
--     (쓰는 쪽은 `require(script.Parent:WaitForChild("BootMark")).Mark("이름")` 한 줄).
--   * 첫 접속 끊김을 잡을 때 "어느 구간이 무거운지"를 로그 한 줄로 가른다. 게임에는 아무 영향이 없다.
local started = os.clock()
local last = started

local BootMark = {}

function BootMark.Mark(label)
	local now = os.clock()
	print(string.format("[부팅] %s · 구간 %dms · 시작 후 %dms", tostring(label), math.floor((now - last) * 1000 + 0.5), math.floor((now - started) * 1000 + 0.5)))
	last = now
end

return BootMark
