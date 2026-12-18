# F5a 고가·지하 도로·철도 건설비·유지비 배수 — REVIEW NOTES (2026-12-18, cities-claude)

기준: `docs/design/COST_HEIGHT_DEPTH_KO.md` 3.2 추천안(사용자 확정 2026-12-18). 고가 1 + 0.5×(높이÷5), 지하 1 + 1.0×(깊이÷5). 건설비·유지비에 같은 배수.

## 한 일

- `cities_do/core/elevated_road_config.json`: 네 설정(`height_cost`, `depth_cost`, `rail_height_cost`, `rail_depth_cost`)을 `enabled:true`, `approval_status:user_approved_2026-12-18`로 바꿨다. 'pending_user_approval', 'preview metadata only, never charged'를 지웠다. 식은 기존 `1 + (h/기준)^지수` 그대로 두고 숫자만 바꿨다: 지수 2.0 → 1.0, 지하 기준 10m → 5m, 고가 기준 10m(고가 도로는 새로 넣음).
- `cities_do/core/road_height.gd`: `depth_cost_factor`(도로)와 `height_cost_factor`(철도)를 공용 `weighted_cost_factor`로 합쳤다. 고가·지하를 구간마다 따로 본다. 경사로는 코드 방식(구간 양 끝 높이 평균, 길이 가중)이다. 0m를 가로지르는 구간은 0m에서 나눠 계산한다. R1의 '평탄 −5m 트렌치 2.00' 특례는 지웠다. 새 식에서도 같은 2.00이 나온다.
- 새 파일 `cities_do/core/infrastructure_cost.gd`: 값 = 평지 단가(8m당) × 길이 ÷ 8m × 배수. 여러 조각을 모두 더한 뒤 한 번만 반올림한다.
- `cities_do/core/city_model.gd`
  - `add_road`: 플레이어 획(`connect_ends`·`enforce_units`·일방통행)만 돈을 낸다. 미리보기에도 `construction_cost`를 싣는다. 이미 있는 구간에 겹쳐 그린 부분은 값을 받지 않는다.
  - `_finish_height_roads`(고가·지하·지상 그리기 도구, 중앙 고가차도 공통): `construction_cost`를 계산하고 자금을 검사한 뒤 확정할 때 차감한다. 결과에서 `height_cost_pending`을 지웠다.
  - `add_transit_route`: 철도·지하철 선로를 차감한다. `update_transit_route`(선로 다시 그리기)는 늘어난 값만 받는다(새 값 − 옛 값, 0 미만이면 0).
  - 자금 검사 `construction_funds_error`: 공공시설 배치와 같은 규칙이다. 파산이면 거부하고, 쓸 수 있는 자금(`utility_balance`)이 값보다 적으면 '자금 부족'으로 거부한다. 자금이 0 미만이면 쓸 수 있는 자금이 0이므로 유료 건설이 모두 막힌다(LOAN_RULES_KO). 검사는 철거 확인과 모든 변경보다 먼저 한다. 그래서 실패한 건설은 차감도 기록 변경도 없다.
  - 확정한 도로·선로에는 `priced:true`를 단다. 철거로 생긴 조각도 이 표시를 물려받는다.
- `cities_do/core/transit_routes.gd`: `height_cost_pending`을 지웠다.
- `cities_do/core/public_facilities.gd` `bill_months`: 한 달 경계마다 `priced` 도로·선로의 유지비(같은 배수)를 시설 유지비와 함께 차감한다. 장부의 `facility_upkeep`(예산 창 '시설 유지비' 줄)에 합산된다. 워커 시계 경로도 같은 함수를 쓴다.
- `docs/economy-balance/ECONOMY_BALANCE.csv`와 그 복사본 `cities_do/assets/economy/ECONOMY_BALANCE.csv.txt`(두 파일 내용 동일)
  - 도로·철도·지하철 선로 행의 상태를 '제안'에서 '임시 적용 2026-12-18'로 바꾸고 메모를 고쳤다.
  - 일반 6·7차로 행을 더했다.

## 검증 (모두 `python tools/run_dotnet.py`, 최종 실행 기준)

| 시험 | 결과 |
|---|---|
| test_f5a_height_cost (새 시험) | 69/69 |
| test_elevated_rail | 105/105 (비용 검사를 확정식 1.0·2.0·3.0으로 고침) |
| test_underground_rail | 109/109 (1.0·3.0·5.0으로 고침) |
| test_underground_roads | 111/111 (1.0·3.0·5.0, 단계 차이 같음으로 고침) |
| test_r1_trench | 56/56 |
| test_road_overlap_policy | 71/71 (자금 0이면 거부, 새 80m만 800 Đ로 고침) |
| test_elevated_roads | 135/135 (고가 획 3,200 Đ 차감을 확인하고, 기존 기록은 그대로인지 따로 검사) |
| test_branch_one_way | 254/254 (버스 정류장이 예산을 쓴 뒤 대조 도로를 지을 자금을 넣음) |
| test_transit_fifo | 10/10 (실제 워커 경로에서 선로마다 한 번만 차감: 50,000 − 2,000 − 6,000) |
| test_r1_trench_save | 1/1 |
| test_center_flyover_model | 457/457 |
| test_center_flyover_edits | 67/67 |
| test_one_way_roads | 138/138 |
| test_one_way_ground_edits | 135/135 |
| test_demolition | 48/48 |
| test_road_demolition_model | 23/23 |
| test_elevated_roads_fifo | 12/12 |
| test_second_fix_shared_rail_edit | 29/29 |
| test_transit_facilities_fifo | 9/9 |
| test_central_station_rail | 160/160 |
| test_road_draw_modes | 30/30 |
| test_budget_window | 623/623 |
| test_tax_economic_status | 22/22 |
| test_f4_ledger | 74/74 |
| test_loans | 86/86 |
| test_save_s1_fields | 31/31 |
| test_save_s1_roundtrip | 18,374/18,374 |
| test_elevated_road_ui | 64/64 |
| test_underground_road_ui | 118/118 |
| test_elevated_rail_ui | 25/25 |
| test_underground_rail_ui | 77/77 |
| test_one_way_road_ui | 467/467 |
| test_center_flyover_ui | 384/384 |
| test_branch_one_way_ui | 248/248 |
| test_r1_trench_ui (GL, `--headless` 없이) | 46/46 |

- 처음 실행에서 깨진 시험은 넷이었다: test_elevated_roads, test_branch_one_way, test_transit_fifo, test_road_overlap_policy. 넷 다 '도로·선로는 무료'를 전제로 쓴 검사였고, 위 표의 괄호처럼 고쳤다.
- test_r1_trench_ui를 `--headless`로 돌리면 `frame_post_draw`를 기다리다 시간 초과가 난다. 화면이 있어야 하는 시험이라 GL로 다시 돌렸고 통과했다.

test_f5a_height_cost가 덮는 것:

- 배수 경계값. 0, ±5, ±10, ±15, ±20, ±25m를 도로·철도 둘 다 본다.
- 내리막 평균 배수. 트렌치 1.60, 덮개 2.60, 철도 트렌치 1.70, 철도 덮개 2.70.
- 경사로 중간. 0→10m는 1·2·4·16구간 어느 쪽이든 1.50이다. 0m를 가로지르는 구간은 0m에서 나눈다.
- 3.3 표. 건설비·유지비 8줄 모두 글자 그대로 맞는지 본다.
- 4.2 '길 하나 넘기' 총액. 2차선 4,480/6,080, 4차선 8,960/12,160, 고속 4차선 39,840/53,760, 철도 23,200/31,200.
- 실제 차감
  - 플레이어 획 800 Đ, +10m 4,160 Đ, −10m 5,920 Đ, 철도 4,000 Đ, 철도 다시 그리기 차액 2,000 Đ.
  - 철도 고가 10,400 Đ, 철도 지하 14,800 Đ.
  - 1 Đ 모자라면 거부(차감·기록 없음), 딱 맞으면 성공, 자금이 음수이거나 파산이면 거부.
  - 겹쳐서 실패한 건설은 차감 없음. 철거는 환급 없음.
- 유지비. 한 달 186 Đ가 같은 배수로 청구된다.
- 저장. 저장→불러오기에서 돈이 그대로이고 유지비도 같다. `priced` 표시가 없는 구버전 기록은 불러와도 차감이 없고, 한 달 경계에도 청구하지 않는다.

## 임시값

- 평지 단가는 `ECONOMY_BALANCE.csv`의 예전 제안가다. 지금까지 게임은 도로·선로 건설비를 받지 않았다.
  - 2차로 80, 3차로 120, 4차로 160, 5차로 220, 8차로 400 Đ.
  - 고속도로 2차로 240, 4차로 480 Đ.
  - 철도 200, 지하철 600 Đ.
  - 모두 8m당 건설비다. 유지비도 같은 행의 값을 쓴다.
- 6·7차로: 건설비 280·340 Đ, 유지비 4·4 Đ. 문서 6장 2번의 '5·8차로를 곧게 이은 값'이다.
- 일방통행 도로(1~4차로)와 분기 일방통행은 같은 차로 수의 일반 도로 값을 쓴다. 1차로는 2차로 값이다. 중앙 고가·지하차도는 그 도로의 `lanes` 값을 쓴다.

## 확인 대기 (스스로 정한 것)

1. **평지 단가 자체**: 위 임시값으로 평지 도로·선로도 이제 돈을 낸다. 확정식은 평지 값이 있어야 돈이 되므로 이렇게 했다.
2. **돈을 내는 경로**
   - 도로를 그리는 플레이어 경로(그리기 도구 `add_elevated_road`·`add_center_flyover`, 옛 획 `add_road(..., connect_ends=true)`)는 모두 돈을 낸다.
   - 지도에 처음부터 있는 고속도로(`map_highway.gd`)와 데모·시험용 `add_road`(별도 옵션 없음)는 무료다.
   - `add_elevated_road`·`add_transit_route`를 직접 부르면 늘 돈을 낸다.
3. **기존 도로의 유지비**: 유지비는 F5a 이후 돈을 내고 지은 기록(`priced`)에만 붙는다. 지도 고속도로와 구버전 저장의 도로·선로는 유지비가 없다. 이유는 둘이다.
   - '구버전 저장을 불러와도 돈이 빠지지 않아야 한다'는 조건을 지킨다.
   - 문서 7장이 '이미 지어 둔 도로의 유지비를 언제부터 받을지'를 미정으로 남겼다.
   
   모두에게 받으려면 `infrastructure_cost.gd`의 `monthly_upkeep`에서 `priced` 조건만 빼면 된다.
4. **예산 창**: 도로·선로 유지비를 따로 보여 주는 줄은 만들지 않았다(UI 모양 변경 금지). 유지비는 '시설 유지비' 줄에 더해진다. 따로 보여 주려면 화면 시안이 먼저 필요하다.
5. **미리보기 비용 표시**: 도로·철도 그리기 화면에는 지금 비용을 보여 주는 곳이 없어서 새로 만들지 않았다. 계산 결과에는 `construction_cost`가 실려 있어 나중에 화면에서 쓸 수 있다. 자금이 모자라면 미리보기가 '자금 부족'(빨강)으로 거부된다.
6. **철거·다시 그리기 환급**: 환급 규칙이 없어 돌려주지 않는다. 선로를 다시 그려 짧아져도 돌려주지 않는다.
7. **지하철 선로**: 문서 3.2대로 배수 없이 600 Đ/8m를 받는다. 역에 딸린 내부 선로(`station_id`)는 역 시설의 일부로 보고 값과 유지비를 받지 않는다.
8. **되돌리기(undo)**: 이 게임에는 도로·선로 되돌리기 기능이 없어 시험하지 않았다.
9. **반올림**: 한 번 건설할 때와 한 달 유지비를 계산할 때, 전체를 더한 뒤 한 번만 반올림한다(문서 3.3).
