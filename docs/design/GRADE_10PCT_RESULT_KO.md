# 경사 한도 10%와 F1 나들목

## 적용 기준

- `ROADMAP_SUBPLAN_20261215_KO.md` 0-2절과 후속 4m 올림 지시를 따른다. 고속도로·일반 도로·철도의 오르막과 내리막 모두 최대 10%다. 지하와 지상에 같은 규칙을 쓴다.
- `road_height.gd`에서 높이가 같은 방향으로 바뀌는 **전체 경사로**의 최소 수평 길이를 4m 단위로 올린다. 10m 높이 차는 100m(25칸)다. 5m 높이 차는 이론상 50m지만 4m로 나누어떨어지지 않아 단독 경사로는 52m(13칸)다. 10m 경사로 중간의 5m 단면은 50m 지점이다. 중간 단면마다 따로 올리지 않는다.
- 평면 건설 단위와 연결 규칙은 그대로다. 중앙 고가는 16m 분기 구간을 별도로 둔다. 도로·다리·트렌치·철도 자동 경사로는 공통 최소 길이를 참조한다. 트렌치 자동 경사로(0↔−5m)는 양방향 모두 52m다. 렌더러는 실제 높이를 읽는다. 기존 저장 도로는 다시 맞추지 않는다.
- 새 지도에는 `interchange-diamond-03` (`48509d1`, 448×128m)과 `interchange-trumpet-04` (`3eab876`, 440×190.62m)의 원본 `blueprint.json`을 사용한다. 고가 중심에서 16m까지 평탄하고 66m 지점은 높이 5m, 116m 지점은 지면이다. 다이아몬드 일반 도로는 128m 전체를 사용하고 중심 양쪽 40m에 신호가 있다. 트럼펫의 양방향 공용 연결로는 232m다.

## 시험 목록

`cities_do/tests/test_*.gd` 기준. 이전 길이가 실제로 유효한 완만한 경사로 표본은 유지한다.

| 구분 | 시험 이름 | 확인 항목 |
|---|---|---|
| 신규 | `grade_limit` | 세 종류의 ±5m·±10m, 한도 미만·경계·초과, 연속 경사와 구간별 기울기 |
| 기대값·배치 변경 | `elevated_roads`, `underground_roads`, `elevated_road_ui`, `underground_road_ui` | 도로 높이, 지하 진입, 실제 입력과 경사 끝점 |
| 기대값·배치 변경 | `elevated_rail`, `underground_rail`, `elevated_rail_ui`, `underground_rail_ui` | 철도 경사와 높이별 연결·표시 |
| 기대값·배치 변경 | `center_flyover_model`, `center_flyover_edits`, `center_flyover_ui`, `e4c_flyover_cross_traffic` | 중앙 고가의 분기 포함 최소 길이, 교각 간격과 하부 통행 |
| 수치 확인 강화 | `r1_trench_ui`, `f1_screen` | 트렌치·다리 자동 경사로 길이를 고정 수치와 대조 |
| 신규 설계도 반영 | `f1_highway`, `f1_abutment` | 신호·경로·도색과 양쪽 5m 경계의 차로별 노면, 노출 옹벽 보존 |
| 관련 회귀 | `e4c_d20_median_hatching`, `e4c_d20_hatch_seam`, `r1_trench`, `r1_trench_save`, `r1_trench_render`, `f1_save` | 고가 도색, 트렌치, 새 지도 저장 왕복 |

별도 검증: 변경 전 `2ba71c3`에서 저장한 일반 도로 128m·고속도로 200m·철도 288m 및 중앙 고가를 복구본 없이 불러와 원본의 도로·선로 배열과 비교했다. 새 지도 화면은 `D:/tools/validation/grade-10pct/`의 `road.png`, `rail.png`, `diamond.png`, `trumpet.png`, `ground.png`로 구분한다.
