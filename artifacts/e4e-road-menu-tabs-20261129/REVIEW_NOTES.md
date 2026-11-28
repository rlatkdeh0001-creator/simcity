# E4e 도로 메뉴 검수

기준 `5c028d3`, [E4_BRIEF 8.5절](../../docs/design/E4_BRIEF_KO.md#85-e4e--도로-메뉴-최종-모양-조건부) 및 [시안 B와 사용자 정정](../../docs/concepts/road-menu-e4-20261127/DECISION_KO.md). 제품 변경은 `bottom_ui.gd`와 `core/road_height_controls.gd`만이다. 지도 렌더·교통·도로 규칙·저장 코드 미변경으로 D27은 **해당 없음**.

- [검증 집계와 원본·크롭 해시](verification.json): 신규 1920×1080·1280×820에서 헤드리스·실제 GL 각각 114/114, 기존 UI 헤드리스 16/16(1,946개 검사)·실제 GL 9/9(1,569개 검사). 대상 UI만 실행했다. Godot 4.6.3 Mono GL Compatibility, 실행파일 `D:/tools/godot-dotnet/Godot_v4.6.3-stable_mono_win64/Godot_v4.6.3-stable_mono_win64_console.exe`, .NET `D:/tools/dotnet/dotnet.exe`.
- 원본·1:1 크롭: [양방향 1920](ordinary-1920.png) / [크롭](ordinary-1920-crop.png), [편도 선택 1920](one-way-1920.png) / [크롭](one-way-1920-crop.png), [중앙분리 선택 1920](median-1920.png) / [크롭](median-1920-crop.png), [양방향 1280×820](small-1280.png) / [크롭](small-1280-crop.png). 중앙분리 장면은 +10 m, 높이 −/+는 숨김이다.

## 시험 기대값 변경

행 번호는 기준 `5c028d3` 기준. 카드 종류에 도달하는 클릭 단계 외에 바뀐 기대값만 적었다.

| 시험:행 | 옛 기대값 → 새 기대값 | 근거 | 완화 여부 |
| --- | --- | --- | --- |
| `test_center_flyover_ui.gd:129,136` | 목록·카드 이름 `중앙 %d차선` → `중앙분리 %d차선`; 정확한 이름, ≥18px 및 안 잘림 검사 유지 | E4_BRIEF:427, DECISION:5 | 사용자 결정, 완화 아님 |
| `test_one_way_road_ui.gd:269` | 허용 이름 `중앙 %d차선` → `중앙분리 %d차선`; 그 외 설명 금지 유지 | E4_BRIEF:427, DECISION:5 | 사용자 결정, 완화 아님 |
| `test_center_flyover_ui.gd:170` | 중앙 −/+ 비활성·흐림 → 비활성·숨김; 실제 클릭과 강제 신호 모두 +10 m 유지 | E4_BRIEF:426, DECISION:6 | 사용자 결정, 완화 아님 |
| `test_horizontal_card_strip.gd:36–38` | 전체 줄의 맨 끝 포커스·전체 14장 기준 스크롤 → 880px에서 넘치는 양방향 탭의 맨 끝 포커스, 1920에서는 활성 탭이 무스크롤, 2560에서도 막대 없음. 휠·실제 막대 끌기·지도 줌 검사는 유지 | E4_BRIEF:423–424 | 사용자 결정, 완화 아님; 좁은 창의 실제 스크롤 동작 유지 |
| `test_road_lane_cards.gd:54–58` | 각 크기의 한 줄 14장 비겹침 → 같은 크기에서 세 탭을 실제로 눌러 각각 정확히 7/4/3장 및 비겹침; 전체 14장 순서·ID·선택은 그대로 검사 | E4_BRIEF:423 | 사용자 결정, 완화 아님 |

별도 E2 시험 수정에는 기대값 변경이 없다. 기존 프레임버퍼 회귀의 113/115에서 실패한 두 클릭은, 기준 main에서 입력 도중 커서를 밖으로 보내도 그대로 재현됐다(`down/up/pressed=1/1/0`). 기존 입력 위치와 단언을 유지하되 이동·누름·놓음을 같은 턴에 보냈다. 기존 로그의 `checks=… failed=…` 형식과 교통 탭의 `passed, failed` 형식은 원 로그에서 다시 집계했다.

## 확인 대기

- E4e 진행을 막는 항목 없음. 기준 main에 중앙분리 카드 전용 PNG가 없어 기존 텍스트 카드 표시를 유지했다. 새 썸네일은 제작하지 않았다.
- 기존 철도 PNG의 export 경고는 기준에서도 발생했으며 이 작업은 내보내기 경로를 바꾸거나 검사하지 않았다.
