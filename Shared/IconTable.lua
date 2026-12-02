-- IconTable (ReplicatedStorage 안의 ModuleScript, 이름: IconTable)  [저장소 위치: Shared/IconTable.lua]
-- 손그림 PNG 아이콘 표 + 아이콘을 만드는 공용 함수. (12-02 P0 31종 · 종태 님이 Studio 에셋 관리자로 올린 ID)
--   * 키는 "뜻" 단위다 (🛡 갑옷 ≠ 🛡 방벽). 같은 그림을 여러 화면이 같은 키로 쓴다.
--   * ID 가 0 이면(아직 업로드 전 / 심사 대기) 예전처럼 이모지 글자로 그린다 -> 그림이 들어오는 대로 하나씩 바뀐다.
--   * 순수 화면용: 판정 / 저장 / 번역과 무관.

local Icon = {}

-- [파일 이름] = 에셋 ID 숫자 (0 = 아직 없음). 종태 님이 Studio 에서 올린 뒤 받은 숫자를 여기 채운다.
Icon.Ids = {
	-- 메뉴 독 12 (화면 36px)
	Menu_Gear = 76851971624842, -- menu_01_gear.png
	Menu_Weapon = 139365528877999, -- menu_02_weapon.png
	Menu_Growth = 84149791314260, -- menu_03_upgrade.png
	Menu_Stats = 111155493400672, -- menu_04_stats.png
	Menu_Quests = 74332551621581, -- menu_05_quests.png
	Menu_Pets = 113377397771668, -- menu_06_pets.png
	Menu_Sets = 106877440246657, -- menu_07_sets.png
	Menu_Codex = 122094324961063, -- menu_08_codex.png
	Menu_Shop = 128164587520475, -- menu_09_shop.png
	Menu_Ranking = 84378858548073, -- menu_10_ranking.png
	Menu_Tower = 128517456410676, -- menu_11_tower.png
	Menu_Settings = 129079295991369, -- menu_12_settings.png
	-- 재화 6 (화면 16~24px)
	Cur_Gold = 93534399649178, -- curr_01_gold.png
	Cur_Ticket = 94347995115195, -- curr_02_ticket.png
	Cur_Key = 83942732249770, -- curr_03_key.png
	Cur_Stone = 82352149983296, -- curr_04_wardstone.png
	Cur_Essence = 135537126535700, -- curr_05_essence.png
	Cur_Power = 137563993455544, -- curr_06_power.png
	-- 장비 부위 7 (화면 28~40px)  키 뒤 = Config.Gear.Slots 의 Key
	Slot_Armor = 115347164597002, -- equip_01_armor.png
	Slot_Gloves = 97074455318374, -- equip_02_gloves.png
	Slot_Boots = 116975319507502, -- equip_03_boots.png
	Slot_Helmet = 135603138160919, -- equip_04_helmet.png
	Slot_Ring = 108654136646603, -- equip_05_ring.png
	Slot_Necklace = 127201060950253, -- equip_06_necklace.png
	Slot_Weapon = 103640064186990, -- equip_07_weapon.png
	-- 스킬 6 (화면 32~40px)  키 뒤 = Config.Skills 의 키 (Dash 는 대시)
	Skill_Dash = 99223540105705, -- skill_01_dash.png
	Skill_Heal = 111387370790493, -- skill_02_heal.png
	Skill_Spirit = 139125064818297, -- skill_03_bladebloom.png (Blade Bloom)
	Skill_Ult = 71273810602494, -- skill_04_deadeye.png (Deadeye)
	Skill_Barrier = 131686178446149, -- skill_05_barrier.png
	Skill_Focus = 79590682304888, -- skill_06_passive.png (Aura Focus, 패시브)
	-- (Skill_Blast = Shockwave 💥 는 이번 묶음에 그림이 없다 -> 이모지 그대로)
}

-- 그림이 아직 없을 때 대신 쓰는 이모지 (지금 화면과 같은 글자)
Icon.Fallback = {
	Menu_Gear = "🎒", Menu_Weapon = "🔫", Menu_Growth = "📈", Menu_Stats = "✨", Menu_Quests = "📜", Menu_Pets = "🐾",
	Menu_Sets = "🌟", Menu_Codex = "📖", Menu_Shop = "🎁", Menu_Ranking = "🏆", Menu_Tower = "🗼", Menu_Settings = "⚙",
	Cur_Gold = "💰", Cur_Ticket = "🎫", Cur_Key = "🗝", Cur_Stone = "🔷", Cur_Essence = "♻", Cur_Power = "⚡",
	Slot_Armor = "🛡", Slot_Gloves = "🧤", Slot_Boots = "👢", Slot_Helmet = "⛑", Slot_Ring = "💍", Slot_Necklace = "📿", Slot_Weapon = "🔫",
	Skill_Dash = "💨", Skill_Heal = "💚", Skill_Spirit = "🌸", Skill_Ult = "🎯", Skill_Barrier = "🛡", Skill_Focus = "⚡", Skill_Blast = "💥",
}

function Icon.Id(key)
	local id = Icon.Ids[key]
	if type(id) == "number" and id > 0 then return "rbxassetid://" .. id end
	return nil
end

-- 아이콘 하나를 만든다. 그림이 있으면 ImageLabel, 없으면 이모지 TextLabel (지금과 같은 모양).
--   key: 위 표의 키 / size: 화면 크기(px) / props: Position / AnchorPoint / ZIndex / LayoutOrder 같은 추가 속성 (선택)
function Icon.Make(parent, key, size, props)
	local image = Icon.Id(key)
	local obj
	if image then
		obj = Instance.new("ImageLabel")
		obj.Image = image
		obj.ScaleType = Enum.ScaleType.Fit
	else
		obj = Instance.new("TextLabel")
		obj.Text = Icon.Fallback[key] or "?"
		obj.TextScaled = true
		obj.Font = Enum.Font.GothamBold
		obj.TextColor3 = Color3.new(1, 1, 1)
	end
	obj.Name = "Icon_" .. tostring(key)
	obj.BackgroundTransparency = 1
	obj.Size = UDim2.new(0, size, 0, size)
	for name, value in pairs(props or {}) do obj[name] = value end
	obj.Parent = parent
	return obj
end

-- 이미 있는 이모지 라벨을 그대로 두고 그림만 덮어씌울 때 (레이아웃을 안 건드리는 교체용)
--   label 의 글자를 지우고, 같은 크기의 ImageLabel 을 자식으로 붙인다. 그림이 없으면 아무것도 안 한다.
function Icon.Cover(label, key)
	local image = Icon.Id(key)
	if not image or not label then return false end
	local cover = label:FindFirstChild("IconCover") or Instance.new("ImageLabel")
	cover.Name = "IconCover"
	cover.BackgroundTransparency = 1
	cover.Image = image
	cover.ScaleType = Enum.ScaleType.Fit
	cover.Size = UDim2.new(1, 0, 1, 0)
	cover.ZIndex = label.ZIndex
	cover.Parent = label
	label.Text = ""
	return true
end

return Icon
