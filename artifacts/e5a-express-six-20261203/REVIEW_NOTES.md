# E5a · 여객열차 기본 편성

양끝 운전실 5.5m + 중간 객차 4×4.75m = 30m. `bc03b69`의 운전실 v3와 객차를 등록했다. 32m 승강장의 정차 기준은 편성 중앙 그대로이며 앞뒤 여유는 각각 1m다. 기존 3량 차량 등록·화물·지하철은 유지했다. 승객 경로 배정은 편성 좌석 수를 입력으로 쓰지 않고 등록용 원본에도 좌석 수가 없어 새 정원을 가정하지 않았다.

## 기대값 변경 (예전 → 새 값 / 이유 / 검사 완화 여부)

- `test_transit_operations` 워커 결과: 여객 차량 수 3 → 운전실·객차×4·운전실 순서와 ID 일치 / 새 기본 편성 / 완화 없음(강화).
- `test_transit_operations` 운행 수량·길이: 여객 3량·32m → 6량·30m / 실제 차체 길이 합 / 완화 없음(지하철 64m·화물 26m 유지).
- `test_transit_operations_fifo` 배포와 읽기 복사본: 각각 3량 → 6량 / 전체 편성 배포와 원본 불변 확인 / 완화 없음.
- `test_terminal_turnback` 회차: 진행 방향을 따라 차체 방향 반전 → 같은 운전실 ID가 정차 후 몸체 방향을 유지하고 반대로 이동해 출발지로 복귀 / 반대 운전실이 선두 / 완화 없음(지하철 기존 판정 유지).
- `test_terminal_turnback` FIFO 배포: 마지막 소유 노선 차량 3 → 6 / 생존 편성 전체 확인 / 완화 없음.
- `test_terminal_turnback_native` 교차선 장면: 유지 스프라이트 3 → 6 / 실제 운행 편성 교체 / 완화 없음.
- `test_vehicles` 카탈로그: 47 → 49, 철도 선두차 2 → 3·객차 1 → 2 / 신규 모델 2종 추가, 도로 41종과 이전 차량 보존 / 완화 없음.
- `test_transit_operations_view` 워커·렌더러·포획용 도시: 여객 3 → 6 / 배포된 모든 차량과 텍스처 확인 / 완화 없음(기존 v3 경로 및 지하철·화물·버스 검사 유지).
- `test_transit_commuting_view` 통근 화면: 유지 차량 3 → 6 / 여객 6량 모두 표시 / 완화 없음.
- `test_underground_rail_ui` 표본: 기관차·x=(52.2,54.5) → 급행 운전실·x=(52.1,53.2), 0.5초×400 → 0.25초×800 / 짧아진 차량 중심 간격에서 한 량만 −5m를 넘는 장면을 같은 200초 안에 선택 / 완화 없음.
- `test_underground_rail_ui` 참호·터널: 얕은 2+깊은 1 → 얕은 5+깊은 1, 피복 터널 3 → 6 / 각 차량의 깊이와 가시성 확인 / 완화 없음.

## 검증

`tools/run_dotnet.py`로 실행한 지정 시험 9개, **664/664**. 헤드리스: express_six 30, transit_operations 39, transit_operations_fifo 20, terminal_turnback 66, vehicles 334. 네이티브 GL: terminal_turnback_native 12, transit_operations_view 71, transit_commuting_view 15, underground_rail_ui 77. 기존 선로·옹벽·포털 PNG의 프로젝트 모드 직접 로드 경고는 패키지 검증과 구분했다. 전수·D27·패키지 검증은 하지 않았다.

네이티브 GL `--fixture-check`(저장 0장) 후 같은 장면을 `--save-captures`로 저장: [기차역 v2 정차](station.png), [12m/s 곡선 주행](curve.png), 각 1920×1080. 실제 운행 좌표에 등록 GLB를 놓은 검수 화면이다. 다섯 연결기 접촉면 거리는 두 장면 모두 0.002m 미만이며, 곡선의 인접 차체 상대각은 4.30°~4.88°였다.
