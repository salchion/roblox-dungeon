# Gear Rush — 게임패드 / 콘솔 조작표 (12-04)

DevForum 피드백(@PennyMcDev: 키보드 전용 조작)에 맞춰 콘솔 · 게임패드 조작을 넣었다.
구현은 `Shared/PadBind.lua` (ContextActionService, `createTouchButton = false` — 폰 화면에 버튼을 더 만들지 않는다).

## 조작표

| 하는 일 | 키보드 / 마우스 | 게임패드 | Xbox | PlayStation |
|---|---|---|---|---|
| 이동 | W A S D | 왼쪽 스틱 | 왼 스틱 | 왼 스틱 |
| 시점 | 마우스 | 오른쪽 스틱 | 오른 스틱 | 오른 스틱 |
| 점프 | Space | **ButtonA** (Roblox 기본 그대로) | A | ✕ |
| 사격 (누르고 있으면 계속) | 마우스 왼쪽 / 화면 탭 | **ButtonR2** | RT | R2 |
| 자동 공격 켜기 / 끄기 | R | **ButtonR1** | RB | R1 |
| 대시 | Q | **ButtonX** | X | □ |
| 블레이드 블룸 | F | **ButtonY** | Y | △ |
| 데드아이 (궁극기) | V | **ButtonB** | B | ○ |
| 응급 치료 | C | **ButtonL1** | LB | L1 |
| 메뉴 열기 / 닫기 | I · B | **DPadUp** | ↑ | ↑ |
| 도움말 / 설정 열기 / 닫기 | H | **ButtonSelect** | View | Share |
| 열린 창 닫기 (창이 열려 있을 때만, 아니면 데드아이) | 창의 닫기 버튼 | **ButtonB** | B | ○ |
| 스탯 창 | T | **DPadDown** | ↓ | ↓ |
| 무기 이전 / 다음 | 1 ~ 0 | **DPadLeft / DPadRight** | ← / → | ← / → |
| 세트 효과 창 | Y | **ButtonL2** | LT | L2 |
| 도감 | J | **ButtonR3** (오른 스틱 누르기) | R3 | R3 |
| 펫 | P | **ButtonL3** (왼 스틱 누르기) | L3 | L3 |

* **ButtonA(점프) · 스틱(이동 · 카메라) · ButtonStart(Roblox 메뉴)** 는 건드리지 않는다.
* **큰 창이 열려 있으면** 패드 조작은 Roblox 화면 고르기(십자키 · 스틱 + ButtonA)로 넘긴다 — 창 안 버튼을 패드로 고를 수 있다.
  단 **메뉴(DPadUp)와 도움말(ButtonSelect)은 창이 열려 있어도 받는다**: 같은 버튼으로 창을 닫을 수 있어야 하기 때문.
* 마우스가 없는 화면(콘솔)에서는 **화면 가운데에 조준점**이 그려진다 (어디로 쏘는지 보이게).
* 마우스가 같이 있는 PC 에서는 R2 사격도 마우스 자리(십자선)로 나간다.
* 상점 · 뽑기 · 던전 깊이 창 · 결과 카드 같은 화면은 원래 버튼(GuiButton)이라 콘솔의 화면 고르기로 그대로 쓸 수 있다.

## 바꾼 파일

| 파일 | 내용 |
|---|---|
| `Shared/PadBind.lua` (신규) | 패드 버튼 묶음 (`Bind` / `Attach`): 큰 창이 열려 있으면 Pass, ButtonA · 스틱 · Start 는 안 씀 |
| `PlayerClient.lua` | 사격 · 자동 · 대시 · 세 스킬 · 메뉴 연결, R2 사격(화면 가운데 / 마우스 자리), 콘솔 조준점, 스킬 조준점 |
| `WeaponBarClient.lua` | 십자키 좌 · 우로 무기 바꾸기 (키보드 1~0 과 같은 `equip`) |
| `MenuDockClient.lua` | 창 열기를 `openDef` 로 묶고, DPadDown(스탯) · L2(세트) · R3(도감) · L3(펫) 연결 |

## 확인한 것 / 확인이 필요한 것

* 코드 검사: Luau 컴파일 191개 파일 전부 통과, `python3 Tools/check_repo.py` 통과.
* **Studio 실기 확인 필요**: 콘솔 에뮬레이션(Studio 의 Gamepad / Ten Foot)에서
  ① R2 연사가 공격 간격대로 나가는지 ② 창을 열었을 때 십자키로 버튼이 골라지는지 ③ 메뉴가 DPadUp 으로 닫히는지.
* 실제 콘솔 기기(엑스박스 · 플레이스테이션)에서는 Roblox 정책상 계정 · 기기 테스트가 필요하다.
