# S1 저장 경계 — 2026-12-15

기준 `fcf44fb`. 구현 전 100×100 도시 두 개에서 도로 레코드만 바이너리 왕복한 뒤 새 모델의 `_update_zoning_for_road`를 호출했다. 시드 42(T자 2개 도로)는 틀 30개·칸 896개, 9127(대각선)은 틀 26개·칸 784개다. 각각 칸 ID와 순서, 틀·칸 내용, 지정 키 12개 및 세 용도 건물 3개의 틀이 모두 일치했다. 칸을 중복 저장하지 않는다. 지정과 건물 자체의 틀·정면 속성은 저장한다.

## 구현 전 분류표

상위 및 하위 객체의 스크립트 변수 기준. 저장 쪽 객체는 아래 행에서 한 번 더 거른다. `population`, `happiness`는 별도 구획이며 `core`는 객체가 아니라 기존 체크포인트 값만 나타낸다. 다시 계산은 새 생성자 바인딩, 임시 상태 폐기도 포함한다.

|객체|저장|다시 계산|
|---|---|---|
|도시 기본|difficulty city_name funds width height appearance_rng rng config clock population_enabled happiness_enabled|catalog simulation _detached_worker|
|도시 진행 F2|`progress`: 최고 단계 `stage`, 지급 단계 `paid`, `slots`별 마지막 카드 `id`·활성 `active`·교체 잠금 잔여 개월 `remaining`|카드 효과·시설 잠금·대출 우대율은 JSON에서 재계산. 구 저장은 0단계에서 첫 인구 갱신으로 판정. 재생하지 않는 알림은 저장하지 않는다.|
|도시 공간|buildings roads road_topology_revision zone_designations next_id next_road_id external_infrastructure next_external_link_id public_facilities|zoning_grid zoning_lattices road_crosswalks road_stop_lines intersection_regions road_pavement road_asphalt road_medians road_lane_marks road_branch_edge_marks road_direction_arrows junction_pavement junction_asphalt junctions road_joins road_visuals|
|도시 운행·성장|transit_routes next_transit_route_id transit_lines next_transit_line_id transit_state population happiness commuting _commuting_generation society_elapsed development_elapsed development_cursor|_commuting_summary _labor_world_dirty society_frozen_cycles|
|도시 경제·망|loans _treasury_recovered _tax_production _tax_day_economy economic_ledger _upkeep_day _upkeep_per_day power water utilities|_loan_view|
|config|size_weights score_threshold neighbor_chance max_chain road_access_distance road_width zoning_depth parcel_block_length parcel_turn_degrees parcel_max_deviation development_interval_seconds development_max_steps development_checks_per_step|—|
|clock|game_seconds|—|
|zoning_grid / catalog|—|chunks frames parcels / entries lodging_by_id|
|public_facilities|lots|balance entries subway_platform owner_reference city|
|public_facilities.balance|—|values units valid|
|power 및 water.geometry 각각|bounds plants wires ports next_id revision imported_kwh exported_kwh pending_doth|nodes adjacency graph_revision _network_cache last_state|
|water|geometry tariffs pending_doth water_purchase_doth sewage_disposal_doth water_sales_doth facilities supplied_m3 treated_m3 imported_water_m3 exported_water_m3 exported_sewage_m3|—|
|utilities|started elapsed next_power next_water|owner power_dirty water_dirty power_generation water_generation power_snapshot water_snapshot returned_demand export_price_dirty _export_multiplier|
|utilities 메타 power_cache / water_cache|—|loads buildings inputs|
|loans|config principal carry last_command_result last_day negative_days evaluated_day bankrupt interest_total forced_repayment_total|—|
|economic_ledger|seconds days|—|
|commuting|planner|last_plan last_apply _stamp|
|commuting.planner|_config _day _neighbors|—|
|population|core config rng(체크포인트의 rng_seed·rng_state)|_people _households _workplaces _views _legacy_hash _config_hash _depth _geometry_transport _labor_owner _labor_enabled _read_view people households workplaces next_person next_household elapsed_days birth_day tick_active demand_full_scans|
|happiness|core dirty last_count signature city_average supply_changes|owner records bound _read_view background_enabled _worker_supplies|
|화면|map_zoom origin simulation_speed|일시정지(항상 정지로 시작), 열린 창, 선택, 그림 캐시, 개별 자동차|

기획 1.2와 다른 묶음 판정은 없다. 설정·변경 순번은 편집한 값과 다음 계산의 입력을 보존하기 위해 포함한다. 행복도 지연 상태는 재계산하지 않는다. 반면 E5g의 전기·수도 결과와 캐시, 공급 관찰 모드는 기존 객체에 종속되므로 제외하고, 새 망은 변경 표시로 시작한다. 시뮬레이션 조정기와 운행 계획은 발행 경계에서 새로 만든다. 시민의 표시용 속성은 C# 정본과 중복해서 쓰지 않는다.

**발행 경계**: 워커와 조정 객체는 새로 만든다. 단, 조정 객체의 `_elapsed`는 다음 틱까지 남은 시간을 결정하므로 `model.coordinator_elapsed`로 보존한다(없으면 0). `society_elapsed`와 별개다. 편집을 반영한 후 HUD가 직접 고친 도시 이름과 이미 발급한 뒤 삭제한 건물·시설의 다음 ID도 메인 도시에서 읽는다. 발행 전에 생성과 철거가 상쇄되면 자동 개발 워커의 다음 ID와 메인 수동 배치용 ID가 다를 수 있다. 이때만 `model.worker_next_id`를 추가해 워커 초기화에 사용한다. 두 ID 모두 남아 있는 건물·시설 ID보다 커야 한다.

**진행 중인 계량 구간**: 소비자 편집 직후에는 다음 계산보다 먼저 이전 구간의 요금을 정산한다. 현재 배치로만 계산하면 아직 끝나지 않은 구간의 요금이 바뀐다. `utilities.meter_period`에는 계량 그룹별 건물 ID·용량·수요·반환량·거래 상대와 거래량, 마지막으로 표시한 합계를 저장한다. 공급 표시는 이 ID와 그룹 배분율로 복원하고 그래프·소비자별 계산 결과·캐시는 저장하지 않는다. 다음 계산부터는 새 결과가 이 기준을 대체한다.

## 관찰 항목 #69 — 종료 시 충돌 (원인 미확인)

전수 회귀는 269/270으로 기록한다. #251은 통과했다. #69 `test_city_worker_parity`는 5,400틱의 검사 54,010개를 모두 통과한 뒤 종료 중 `Godot.Variant+Disposer.Finalize()`에서 접근 위반(`0xC0000005`)이 발생했다. 종료 코드는 0이었지만 표준 출력에 치명적 오류가 남아 실패로 판정했다.

같은 시험을 main(`fcf44fb`)과 S1에서 각각 단독 실행하니 모두 54,010개를 통과하고 정상 종료했다. 두 실행의 표준 출력과 엔진 로그는 각각 바이트 단위로 일치했다. 단독 결과로 전수 실패를 대체하지 않는다. 사용자 병합 승인 후 main 병합 직전 전수 시험에서 다시 확인한다. #69가 다시 실패하면 병합을 중단하고 보고한 뒤 원인을 조사한다.
