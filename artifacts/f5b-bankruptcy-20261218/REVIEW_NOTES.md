# F5b 파산 경고 띠·파산 화면 — REVIEW NOTES (2026-12-18, cities-claude)

기준: 사용자 선택 시안 **s3-B** (`docs/concepts/f5-economy-20261217/s3-B.png`, `mock/w1280/s3-B.png`, `mockups.html` s3 B, `DECISION_KO.md` s3), 규칙 `docs/design/LOAN_RULES_KO.md:30-36`, 완료 기준 `RELEASE_FEATURE_ROADMAP_KO.md:178`.

## 한 일

- 새 파일 `cities_do/core/bankruptcy_screen.gd` (CanvasLayer `BankruptcyLayer`, layer 90 — 하단 메뉴 위, 경로 경고(100) 아래)
  - **경고 띠**: 600×64, 위쪽 가운데 y=14, 3px 빨강 테두리. 경고 삼각형 · '적자 N달째'(22) · '파산까지 M달'(20) · [예산] · [대출](44px). M = 파산 일수(6) − 연속 적자 달수.
  - **파산 면**: 오른쪽 전체 높이, 폭 600(창 폭 1600 미만이면 540), 왼쪽 3px 빨강, 여백 28. 제목 '⚠ 파산'(36) + 날짜, '6달 연속 적자' + 빨강 칸 6개, 자금·월 수지, 구분선, '불러오기' + 저장 목록(스크롤), 아래 [새 게임](60px, 파랑).
  - 지도·하단 메뉴는 예산 창과 같은 불투명 섞기 셰이더(#142b37 0.62, `blend_disabled`)로 어둡게 함 → 반투명 없음.
  - 판정은 다시 만들지 않음: 기존 `loans.negative_days` / `loans.bankrupt` / `loan_config.json`의 `warning_days`·`bankruptcy_days`만 읽는다. 시간 정지·편집 거부도 기존 `city_model.gd` 그대로.
- `cities_do/bottom_ui.gd`
  - HUD를 만들 때 파산 층을 붙이고 `refresh_status`마다 `sync_bankruptcy()`로 띠/면을 맞춘다(예산 창이 열리면 띠는 숨고, 닫히면 다시 뜸).
  - [예산] → `open_budget`, [대출] → 예산 창을 열고 대출 게이지에 포커스.
  - 파산 면이 뜨면 예산 창·서랍·도구를 닫고, `_input`/`_unhandled_input`/`_unhandled_key_input`에서 면 밖의 모든 조작(지도 클릭·휠·키·F5/F9 개발 저장)을 막는다. 하단 메뉴 버튼은 어둡게 한 막(MOUSE_FILTER_STOP)에 가려 눌리지 않는다.
  - 띠/면이 보이는 동안 예전 HUD 한 줄 문구('재정 경고…'/'파산 · 게임 오버')는 글은 그대로 두고(기존 test_loan_ui가 읽음) 화면에서만 숨긴다.
  - 불러오기 = `DevSave.open_slot(path)`, 새 게임 = `change_scene_to_file("res://new_game.tscn")`(프로젝트 main_scene, 기존 `reset_city`의 정식 지도 흐름과 같음).
- `cities_do/core/dev_save.gd`: F9 불러오기 본문을 `open_slot(game, path)`로 빼내 F9와 파산 면이 같은 길(S1 `Save.load_game` → construction_session → main.tscn)을 쓴다. 동작 변화 없음.
- 시험: 새 `cities_do/tests/test_f5b_bankruptcy.gd`(헤드리스), 새 `cities_do/tests/f5b_bankruptcy_capture.gd`(GL 캡처 전용).

## 검증 (모두 `python tools/run_dotnet.py`, 최종 실행 기준)

| 시험 | 결과 |
|---|---|
| test_f5b_bankruptcy (새) | 128/128 |
| f5b_bankruptcy_capture (GL, 1920·1280) | 11/11, 캡처 4장 |
| test_loans | 86/86 |
| test_loan_ui | 28/28 (기존 HUD 문구 검사 그대로 통과) |
| test_budget_window | 623/623 |
| test_save_s1_fields | 31/31 |
| test_save_s1_corruption | 237/237 |
| test_f1_save | 43/43 |
| test_save_s1_roundtrip | 18374/18374 (약 9분, 500초 제한에서 시간 초과 → 1500초로 다시 돌림) |
| test_bottom_ui | 43/48 — **HEAD d197db4에서도 같은 5개 실패**(이 폴더에서 bottom_ui.gd만 HEAD 판으로 잠시 돌려 실행, 같은 43/48·같은 줄: fire/police 슬롯 카드 disabled, 보건·교육 Tool_ disabled, 화장장 카드). 서비스 카드 잠금 문제로 이번 변경과 무관, 손대지 않음 |

test_f5b_bankruptcy가 덮는 것:
- 2달째(실제 워커 발행 경로) 띠 없음 → 3달째 발행에서 띠 뜸, 문구 '적자 3달째 / 파산까지 3달', 600×64 위쪽 가운데.
- [예산] 클릭 → 예산 창, 띠는 비켜 줌 → 닫으면 띠 복귀. [대출] 클릭 → 대출 게이지 포커스.
- 자금 회복(기존 `observe_balance` 초기화) → 띠 사라짐.
- 5달째 띠만 → 6달째 실제 발행에서 파산 면, 띠 숨김, 도구 select·서랍 닫힘, 빨강 칸 6개, 날짜·자금 표시, 기존 S1 저장 목록.
- 시간 정지(`_process(100)` 뒤 시계·자금 불변), 하단 메뉴 버튼 3개 클릭·지도 클릭·휠·W/→/Esc 모두 무효, 모델 편집 거부.
- 1280×820·1920×1080 둘 다: 띠/면이 창 안, 글자 18px 이상, 버튼 40px 이상, 색은 팔레트 5색·불투명, 면 폭 540/600.
- 파산 상태 저장(S1 `Save.save` 성공) → 면에서 그 저장을 클릭 → 새 장면에서 **파산 면이 복원**됨.
- 그 면에서 파산 전 저장을 클릭 → 면·띠 없음, 일시정지 해제 후 시계가 흐름.
- 다시 6달째 → [새 게임] 클릭 → `res://new_game.tscn` 장면, 파산 아님, 자금 양수, 면 없음.

캡처(직접 vision 확인): `warning-1920.png`, `bankrupt-1920.png`, `warning-1280.png`, `bankrupt-1280.png`. 띠 글자·버튼 안 잘림, 하단 메뉴와 안 겹침. 면은 1280에서도 새 게임까지 모두 보이고, 첫 저장 카드에 파란 3px 선택 테두리. 배경 도시는 `tests/budget_fixture.gd`(예산 창 캡처와 같은 실제 고정 도시), 저장 2개는 캡처 중 실제 S1로 만든 것.

## 스스로 정한 것 (임시값)

- **파산 상태 저장 허용 + 불러오면 면 복원**을 택했다. `loans.bankrupt`는 이미 S1 저장 필드라 따로 만들 것이 없다. 단 파산 중에는 F5(개발 저장) 키가 막혀 게임 안에서 파산 도시로 슬롯을 덮어쓸 수는 없다.
- 저장 목록 = `user://saves/*.cdsave`(현재 유일한 슬롯은 F5 개발 저장 `dev`) 헤더의 도시 이름 + 게임 날짜('N년 N일') + 슬롯 이름('개발 저장 (F5)' 또는 파일 이름), 수정 시각 최신순. S1 헤더에 썸네일이 없어 썸네일 칸은 생략. `.bak`은 따로 보이지 않는다(`load_game`이 원본이 깨졌을 때 스스로 씀).
- 카드를 누르면 바로 불러온다(시안 B에 별도 '불러오기' 버튼이 없음). 처음 뜰 때 가장 최근 저장 카드에 포커스(= 시안의 파란 선택 테두리).
- 카드 높이 76px(시안은 썸네일 때문에 97/79px).
- 굵은 글씨는 프로젝트에 굵은 글꼴이 없어 `FontVariation.variation_embolden=0.7`로 냄.
- 월 수지는 하단 메뉴와 같은 값(`economic_status().daily_net`, 게임 1일 = 1달). 값이 없으면 '—'.
- 경고 띠는 예산 창이 열려 있는 동안 숨긴다(창 머리 줄과 겹치지 않게).

## 확인 대기

- 새 게임은 정식 지도 새 게임(`new_game.tscn`)으로 바로 간다. 메인 메뉴가 생기면 그쪽으로 바꿀지.
- 저장 슬롯이 F5 개발 슬롯 하나뿐이라 목록이 1개뿐인 경우가 대부분이다. F7(저장/불러오기 화면)에서 슬롯·자동 저장이 생기면 같은 `user://saves/` 목록에 자동으로 나온다.
- `test_save_s1_screen`·`test_save_s1_idle`(F5/F9 네이티브, S1Screen- 격리 사본 필요)은 돌리지 않았다. F9 본문은 `open_slot`으로 옮기기만 했고, 같은 함수를 test_f5b가 실제 클릭으로 두 번 지난다.
