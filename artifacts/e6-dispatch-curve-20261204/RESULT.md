# E6 · 24시간 배차 띠

버스·여객철도·지하철·화물 노선 목록에서 노선 이름을 누르면 트레이 위에 C안의 배차 띠가 열린다. 칸 사이 곡선은 표시용이다. 실제 운행은 각 게임 시각의 정수 목표와 비어 있는 출발 정류장·역을 사용한다. 한 칸의 변경량을 Δ라 하면 바로 양옆 칸만 같은 방향으로 `ceil(abs(Δ)/2)`만큼 움직인다. 0시와 23시는 연결하지 않는다. 기본 1대, 상한은 한 바퀴 시간 ÷ `min_dispatch_interval_minutes`(현재 게임 4분)를 내림한 값이며 최소는 1이다. [결정 원문 및 최종 정정](../../docs/concepts/transit-dispatch-curve-20261204/DECISION_KO.md).

- 배차 간격은 회차 소요 시간 ÷ 해당 시간대 목표 대수다. 정차·신호·충돌 방지가 우선이므로 목표 간격보다 실제 출발이 늦어질 수 있다. 증차는 출발점에서, 감차는 운행 중인 차가 자기 회차를 마친 뒤에 일어난다. 양방향 열차 두 편성이 서로 비켜설 수 없는 짧은 회차 구간에서는 추가 편성이 선로 밖에서 기다린다.
- 기존 체크포인트에 시간표가 없으면 24칸을 모두 1로 복원한다. 운행 중인 차량의 ID·위치·출발 및 정차 이력은 이어진다. 다차량 체크포인트를 직렬화한 뒤 실제 워커 발행과 네 차례 연속 대조했다. 일반 플레이어용 파일 저장/불러오기 메뉴를 추가한 것은 아니다.
- [s1 버스](s1.png): 07:30 목표 4대, 계산 배차 9.9분. [s2 철도](s2.png): 10:40에 12시를 1→3편성으로 끄는 중으로, 11·12·13시는 2·3·2편성이다. 43.8분/14.6분은 검수 도시의 실제 선로 길이로 계산한 값이다. 두 PNG는 같은 최종 UI·모델 소스의 1920×1080 Godot 게임 창에서 저장했다. 당시 운행부는 통합 전이므로 차량 수의 증거로 쓰지 않았다. 최종 통합본에서도 같은 입력 장면을 무저장으로 검증했다.

## 검증

**최종 통합본 관련 19종 1,082/1,082**: 헤드리스 936건, 실제 게임 창 146건. [시험별 수·소스 해시](validation.json) · [실행 로그](validation.log). 별도 캡처 실행의 79건, 초안 실패, 중복 리허설은 합계에서 제외했다.

| 시험 | 확인한 동작 |
|---|---|
| `test_dispatch_curve_neighbors.gd` (33/33) | 03시 1→2 및 1→3에서 02·04시가 2, 3→1에서 다시 1. ±0.5 바깥 방향 올림, ±2 무변경, 자정 비연결, 상·하한, 구형 체크포인트와 워커 편집 |
| `test_dispatch_bus_boundary.gd` (2/2) | 두 시각에 걸친 워커 틱에서 정각에 투입된 버스가 정각 전 시간을 정차 시간으로 쓰지 않음 |
| `test_dispatch_fleet_publication.gd` (14/14) | 자정 전후 실제 버스·열차 수, 차량별 ID, 발행된 전체 운행 상태의 저장·복원 |
| `test_dispatch_buses.gd` / `test_dispatch_rail.gd` (43/43, 65/65) | 여러 차량의 출발 간격·이동·정차·감차, 공유 정류장·회차 선로의 점유, 기존 운행 기록 보존 |
| `test_dispatch_ribbon.gd` (통합 게임 창 75/75) | 실제 24칸 드래그, 취소·재선택, FIFO 편집, 3개 창 크기에서 목록·띠·트레이 배치 |

기준 `c120586`의 정상 임포트 격리본에 최종 소스를 겹치고, 기존 `python tools/run_dotnet.py --timeout 120 godot --headless --path <snapshot>/cities_do --script res://tests/test_<name>.gd`로 검증했다. 화면 시험은 `--headless` 대신 실제 GL을 썼다. `test_dispatch_ribbon.gd`는 `python tools/run_dotnet.py --timeout 120 godot --rendering-method gl_compatibility --audio-driver Dummy --borderless --resolution 1920x1080 --position 0,0 --max-fps 30 --quit-after 660 --path <snapshot>/cities_do --script res://tests/test_dispatch_ribbon.gd -- --fixture-check`로 저장 없이 실행했다. 통합 중 정각에 버스가 이미 2초를 정차한 문제와 명시적 단일편성 시간표에 회차 시간이 이중 적용된 문제를 별도로 재현·수정했다. 기존 검사를 완화하지 않았다. 기존 선로 strip PNG 3종의 export 경고 외 엔진 오류 없음. 전체 회귀·D27·패키징·main 병합·push 미실행.
