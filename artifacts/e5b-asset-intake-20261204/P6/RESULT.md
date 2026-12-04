# P6 · 숙박 상업 8종

`feature/e5b-asset-intake` 기준 `4d1e805`. [커밋 대상 경로](allowlist.json) · [플레이 화면](lodging-player.png). 애셋 `c9acd23`의 여관 1·모텔 4·호텔 3 원본과 공통 빌더를 그대로 수록했다. Blender 4.3.2에서 자동 스크립트를 끄고 저장 없이 메시·간판과 정면 표식을 GLB로 내보냈다. 파생 모델만 받침 하단을 0m로 옮겼으며, PNG와 축척·앵커는 원본 그대로다. 종전 2×2 부티크 호텔은 그대로 일반 상업 후보이다.

| 숙박 외관 | 2×2 | 4×4 | 8×8 |
|---|---|---|---|
| 소형 (1·2단계) | 여관 01, 모텔 01 | 모텔 03 | — |
| 중형 (3·4단계) | 모텔 02 | 모텔 04, 호텔 01 | — |
| 대형 (5단계) | — | 호텔 02 | 호텔 03 |

`assets/buildings/lodging.json`은 게임의 `BuildingCatalog`에 연결된다. 등재된 숙박도 같은 상업 부지·접도·층급·무료 성장 경로를 쓴다. 일반 성장 후보와 별도로 보관하므로 일반 상업 수요에 숙박이나 추가 난수 추첨이 섞이지 않는다. 기존 숙박 외관이 여전히 맞으면 유지하고, 맞지 않으면 기존 일반 외관 규칙으로 돌아간다. 이전 worker 체크포인트에 새 목록이 없어도 설치된 외관을 해석한다. 관광객·객실 운영·숙박 매출·세금 추가 없음.

## 실제 검증

| 최종 실행 | 통과 | 증거 |
|---|---:|---|
| 숙박 등재·실제 GLB/PNG·부지·단계·정면·체크포인트·성장 | 103/103 | [lodging_intake.log](lodging_intake.log) |
| 기존 성장 외관 | 308/308 | [growth_appearance.log](growth_appearance.log) |
| 부지·구획 성장 | 86/86 | [lot_rules.log](lot_rules.log) |
| 기존 접도·방향 | 204/204 | [building_frontage.log](building_frontage.log) |
| 게임 GL, 8종 방향 렌더, 4종 지도 클릭·선택, PNG 저장 | 33/33 | [capture.log](capture.log) |

P1–P5 통합 스냅샷 `e5b-run/p1/cities_do`에서 `python .../e5b-run/engine.py --timeout 140 godot --path <snapshot>/cities_do`를 사용했다. [새 파생 자원 일반 임포트](import.log): `--headless --editor --import`; 위 네 SceneTree: `--headless --script res://tests/test_<suite>.gd`. TDD: 등록 전에는 정확히 8개 ID가 누락되어 실패했다. 다음 단계에서 조건부 비율 데이터 누락과 적합한 숙박 외관 상실을 확인한 뒤 고쳤다. 이전 저장 검사는 새 필드가 없는 체크포인트를 실제 어댑터로 복원하여 현재 도시에 대한 동일 시드의 부지·외관·난수·자금을 비교했다. 자체 검토, 관련 검사만 수행했다.

`tools/review_e5b_lodging.gd`를 같은 스냅샷의 `tests/_p6_lodging_capture.gd`로 복사한 뒤 `--rendering-method gl_compatibility --rendering-driver opengl3 --max-fps 30 --resolution 1440x900 --script res://tests/_p6_lodging_capture.gd -- --fixture-check`로 연습(저장 없음). 이어 `--fixture-check` 대신 `--out=<P6>/lodging-player.png`로 **한 장** 저장했다. 3.0× 플레이 줌에서 실제 도로를 보는 여관, 수평/수직 MOTEL, HOTEL 간판이 읽힌다. 네 건물은 검수용 시나리오 배치이며 관광 수요에 의한 신축이 아니다. 별도로 8종 모두 90° 방향의 게임 모델 뷰에서 불투명 픽셀이 생기는지 확인했다. PNG SHA-256 `1c8538b663100f72c73b4885dd72506d660ae6545f5a70082b377673d79eba08`.

## 확인 대기

- 실제 관광 수요가 아직 없어 신규 숙박 자동 선택은 비활성이다. `core/lodging_selection.json`의 0.20은 **수요가 있을 때만 적용할 잠정 비율**로 데이터에만 남겼다. 관광 수요·최종 비율·수입식이 정해지면 연결한다.
- 네이티브 로그의 철도 strip PNG 3건은 P1 `validation.log`와 같은 패키징 경고다. 숙박 자원 경고·엔진 오류 없음. 패키징·전체 회귀·D27·main·push는 범위 밖이다.
