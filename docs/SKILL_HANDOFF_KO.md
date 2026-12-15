# CITIES_DO 스킬 인계장

## F1 정식 지도 (cities-gpt)

기존 `test-driven-development`, `systematic-debugging`, `godot-windows-validation`, `requesting-code-review` 사용. `tools/run_dotnet.py`로 실제 시작 장면의 화면·입력과 저장 왕복을 검증한다. 큰 월드의 가는 도색은 첫 꼭짓점 기준으로 옮겨 삼각분할하고, 해금 경계는 UV 대신 투영 전 칸 거리로 판정한다. [설정·시험·화면](design/F1_MAP_RESULT_KO.md). 외부 설치·라이선스 변경 없음.

## R1 열린 트렌치와 도로 입력 (cities-gpt)

기존 로컬 `software-development/test-driven-development`, `systematic-debugging`, `godot-windows-validation`, `requesting-code-review` 절차를 적용한다. 새 외부 설치·업스트림 고정 SHA·라이선스/NOTICE 변경 없음. 도로 입력 높이와 화면 투영을 구분하고, `tools/run_dotnet.py`를 거쳐 격리한 실제 창에서 `test_r1_trench_ui.gd`로 눌러서 놓기와 지하 전환을 확인한다. [수정 파일·관련 시험·캡처 및 범위](design/R1_ROAD_TOOLS_RESULT_KO.md). 사용자 지시로 작업과 병합 모두 관련 시험만 실행하며 전수·성능 측정은 하지 않는다.

## E5e 건물 그리기 순서·30만 첫 화면 (2026-12-04, cities-gpt)

구현 `25ce8171f1`의 `cities_do/core/isometric_order.gd`와 `cities_do/tests/test_isometric_order_e5e.gd`는 투영 이웃 탐색·동점·순환·편집 뒤 결과를 구버전 Git blob과 바이트 단위로 대조한다. 로컬 `godot-scale-regression/references/cache-and-spatial-correctness.md`에는 선후관계 보존, 기존 조건이 실제로 ID를 읽는 시점, 정적 진입점의 도형 개수 기준을 보강했다. `godot-windows-validation`의 실창 확인과 `spike`의 리허설→별도 본측정을 적용했다. 새 외부 도구 설치·업스트림 개정·라이선스/NOTICE 변경 없음. 검증은 `tools/run_dotnet.py` 경유: 순서 215/215, 30만 안정 표시 43.988초, E8 30만 회전은 재방문까지 지연이 커 현 구현 채택 기준 미달. D27 3쌍, 전수의 실제 통과 수, 네이티브 시점 및 추적 한계는 [E5e 결과와 증거 묶음](../artifacts/e5e-draw-order-20261204/RESULT_KO.md)에 있다. 전역 비이차 복잡도나 E8 병합을 주장하지 않는다.

## E5c 구획 갱신 결과 보존 (cities-gpt)

`cities_do/core/city_model.gd`는 한 번의 격자 재생성 안에서만 도로 배치 리본을 재사용하고, `zoning_grid.gd`는 셀의 경계 상자를 기록한다. 기존 로컬 `godot-scale-regression/references/cache-and-spatial-correctness.md`에 원본 구획 순서·소유권·꼭짓점 해시를 비교하는 절차를 보강했다(외부 설치·라이선스 변경 없음). `test_zoning_rebuild_parity.gd`의 기준은 배포 main `803572f` 실측이며, 관련 시험과 120초 제한 원본 성능 시험을 별도로 검증했다. [수정 전후 3회 실측·D27·4번 설계안](validation/E5C_ZONING_REBUILD_RESULT_KO.md). 4번은 구현하지 않았다.

## E6 배차 띠 화면 정정 (2026-12-04, cities-gpt)

`dispatch_ribbon.gd`의 정수 막대와 보간선은 별도 도형이며 `route_overlay.gd`는 게임 창 양쪽을 기준으로 띠를 맞춘다. `test_dispatch_ribbon.gd`가 균일 구간의 모든 칸 경계와 실제 높이를 네이티브 픽셀로 검증한다. 로컬 `godot-windows-validation/references/windows-capture.md`에 같은 확인법을 추가했다(외부 설치·라이선스 변경 없음). [현재 C안 결과와 실제 캡처 3장](../artifacts/e6-dispatch-curve-20261204/c-bars/RESULT.md). 다음 항목의 화면 2장은 수정 전 기록이다.

## E6 노선별 24시간 배차 (2026-12-04, cities-gpt)

`core/dispatch_curve.gd`, `dispatch_ribbon.gd`, `transit_operations.gd`, `scheduled_bus_simulation.gd`에 C안·양옆 반올림·실제 시간대별 증감차를 연결했다. 로컬 프로필의 기존 `godot-scale-regression`과 `software-development/godot-windows-validation` 검증 절차(외부 설치·의존성·라이선스 변경 없음)를 적용했다. 게임 시각은 정수 절대 시간으로 비교하고 워커가 미리 반영한 시각에서 남은 하위 틱 시간을 빼서 정각 전 조기 투입을 막는다. 좁은 회차는 선로 점유가 풀릴 때까지 증편하지 않는다. [최종 관련 1,082/1,082, 정정 시험, 재현 명령 및 원본 캡처 2장](../artifacts/e6-dispatch-curve-20261204/RESULT.md). 로컬 feature 전용. 전체 회귀·D27·main 병합·push 없음.

## E5b P6 숙박 상업

기존 로컬 `software-development/test-driven-development`, `godot-windows-validation`(references/derived-asset-validation.md), `requesting-code-review` 사용. 신규 도구·외부 라이선스 없음(로컬 지침, upstream/pin 없음). `tools/export_lodging.py`는 원본을 저장하지 않고 GLB만 파생한다. `test_lodging_intake.gd`·`review_e5b_lodging.gd`로 구 저장 복원, 일반 성장 보존, 실제 방향 모델·간판을 확인했다. [엔진 명령·결과·미적용 범위](../artifacts/e5b-asset-intake-20261204/P6/RESULT.md).

## E4e 도로 종류 탭 (2026-11-29, cities-gpt)

병합 전 후속: 실제 GL에서 대중교통 카드 두 개의 `button_down`·`button_up`과 `pressed`를 구분해 대조했다. 정지 클릭을 한 입력 묶음으로 전송하되 도구 전환·노선 생성 단언은 유지한다. 첫 전수 실패와 표적 재시험 결과는 [대중교통 입력 검증](../artifacts/e4e-road-menu-tabs-20261129/REVIEW_NOTES.md#main-반영-전-대중교통-입력-검증)에 구분했다.

로컬 `software-development/godot-windows-validation/references/hud-integration.md`(상위 저장소·고정 SHA 없음, 스킬 MIT): 숨김 전후 슬롯을 고정하고 실제 부모 테마의 hover 여백을 맞춘 뒤, 인접 버튼에 포인터를 둔 채 rect를 대조한다. `bottom_ui.gd`·`core/road_height_controls.gd`, 격리본 `run_dotnet.py ... godot --path <scratch>/cities_do --script res://tests/test_road_menu_tabs_ui.gd`로 검증했다. [검수와 확인 대기](../artifacts/e4e-road-menu-tabs-20261129/REVIEW_NOTES.md), [시험·그림 해시](../artifacts/e4e-road-menu-tabs-20261129/verification.json). 패키징·전체 회귀·성능 측정·push는 하지 않았다.

## 화물 기관차 v3 색상만 변경 (2026-11-18, cities-asset)

`tools/build_rail_freight_v3.py`: 기존 열차 Dark `30383b`를 바퀴8·대차 틀6개 슬롯에만 적용. v2 형상/다른 재질 그대로,4536tri/10×3×3.8m. 신규 v3 blend/build/spec/preview/GLB/8방향 PNG 및 catalog 참조, render_manifest 교정값 동일. v1/v2 보존.
로컬 `software-development/godot-windows-validation`(upstream/pin 없음), 기존 MIT helper/NOTICE(아래 출처) 재사용. 실제 Blender4.3.2 렌더 성공, `run_rail_freight_v3.py` 독립 Godot4.6.3 GL 로드/크기/정면/레일/바퀴6검사 통과. v2/v3 GLB geometry BIN·nodes·accessors 동일, 허용14슬롯만 변경. 단일1600×1000 실화면 `docs/rail-park-validation/freight-loco-v3-1600.png` 육안 확인; 간단 결과 `FREIGHT_LOCO_V3_RESULTS.txt`. 최신 요청서 바이트 그대로 복사. 설치·게임 코드·운행·push·main 없음.


## 화물 기관차 v2 (2026-11-17, cities-asset)

`tools/build_rail_freight_v2.py`: 새 v2 원본/GLB/8방향 PNG, 큰 연속 루버·양끝 운전실 창·밝은 대차와 바퀴·하부 기기함·분할 보호판/발판/손잡이·어두운 낮은 팬터그래프. 차체9m/전체10×3×3.8m,4536tri, 팬터그래프 전체 정점 최고3.799999952m. v1 및 다른 애셋 보존. catalog v2 교체; render_manifest는 재생성 결과 기존24.815891762990255px/m·8각도와 동일하여 diff 없음.
기존 bogies/couplers/renderer(MIT 고정 출처·NOTICE 아래 기록)와 로컬 `software-development/godot-windows-validation`(upstream/pin 없음)을 사용, 설치 없음. `run_rail_freight_v2.py --godot <기존4.6.3> --cache <profile scratch/rail-park>` 실제 독립 GL 로드·치수·정면·접촉2곳·26m·바퀴/레일·팬터그래프14검사 통과. 단일1600×1000 원시 framebuffer `docs/rail-park-validation/freight-loco-v2-1600.png`: 같은 축척/조명의v1/v2 낮은 측면, 적재편성 및 옆 선두차v3 육안 확인. `FREIGHT_LOCO_V2_RESULTS.txt` 실제 결과. 갱신 요청서192행을 원문 바이트 그대로 복사. 사용자 검수 대기; 게임 코드·운행·가격·main·push 없음.

## 기차역 v2 지하도 (2026-11-17, cities-asset)

`tools/build_rail_station_v2.py`: v1의 읽기 전용 helper 재사용, 앞 구간 y−6m·기존 원본 보존. 새 v2 `.blend/build.py/spec/preview`와 GLB/PNG, 해당 카탈로그 항목만 교체. 실측32×36m, 지상최고10.56m/최저−3.85m,17461tri. 두 승강장32×4.2m·면1.1m, 계단통 각각 네 벽·유한 바닥−3.6m·중간참·내폭1.8m/옆 보행2.1m. StationFront/StationRear 두 노드와 위아래 빈7.6m 선로 자리; 지하 통로 없음.
기존 common/studio MIT 출처·NOTICE(아래 기록), 로컬 `godot-windows-validation`(upstream/pin 없음) 사용, 설치 없음. `run_rail_station_v2.py --godot <기존4.6.3> --cache <profile scratch/rail-park>` 실제 독립 GL 로드/치수/분리/계단통/편성접촉/간격/정면11검사 통과. 요청 단일 최종 `docs/rail-park-validation/station-v2-1600.png`에 앞/뒤·동일축척v1·택시/사람·캐노피만 숨긴 명시적 검사 컷어웨이 포함; source visibility 유지. 최초 구도 잘림·계단 과노출은 fixture 카메라/조명만 보정해 최종 확인. `STATION_V2_RESULTS.txt`에 실제 명령/결과. 지형 절개·배치·터널 연결·운행은 코드측 후속, 사용자 검수 대기. 게임 코드·가격·main·push 없음.

## 대형 공원 v2 나무 축척 (2026-11-17, cities-asset)

`tools/build_rail_park_large_v2.py`와 `measure_park_trees.py`: 기존 plaza/play .blend world 정점 읽기 전용 실측 후 동일 subdivision-1 수관·전체 높이4.5/4.8m로24그루 교체. 32×32×4.8m,4356tri(요청 하한6000 미달은 참조 지오메트리 우선, 불필요한 면 추가 없음). 부지·연못·길·정자·벤치·나무 위치 유지, 원본v1 보존. 신규 v2 소스/build.py/spec/GLB/800×680 studio PNG, 해당 catalog 항목만 갱신.
프로필 `software-development/godot-windows-validation`(로컬, upstream/pin 없음) 및 기존 common/studio MIT 고정 출처·NOTICE(아래 참조) 재사용, 설치 없음. `run_rail_park_large_v2.py --godot <기존4.6.3> --cache <profile scratch/rail-park>` 실제 GLB 로드·32m·정면·높이·24줄기/72수관 검사 통과, `park-large-v2-1600.png` 기존4×4 공원 옆 단일 실제 캡처 육안 확인. 결과 `PARK_LARGE_V2_RESULTS.txt`. 보호 원본·게임 코드·station v2·main·push 변경 없음.


## 박스형 전기 화물 기관차 (2026-11-17, cities-asset)

`tools/build_rail_freight.py`: train-loco-freight-01 차체9m/전체10×3×3.8m,4536tri. 저채도 황토 상자 차체·양끝 창2개·앞 전조등/뒤 미등·측면 루버/점검문·오목부 팬터그래프1기(최고3.8m), 디젤/노즈 없음. 기존 bogies/couplers/8방향 renderer(MIT 고정 출처/NOTICE 아래 참조), 프로필 godot-windows-validation 사용. `.blend`·build.py·spec·GLB·8×430×245 PNG와 catalog/manifest 등록. `run_rail_freight.py` 실제 Godot4.6.3 독립GL 검사14항목 통과, `freight-loco-1600.png`에서26m 적재 편성/옆 선두차v3/제작 복선 확인. 결과 FREIGHT_LOCO_RESULTS.txt. 스킬에 Sprite2D px/m·동심원 UV·디더링 경계 허용오차 교훈 추가. 기존 park/subway/역/차량 원본 보존; station v2 미승인으로 미착수. 설치·가격·게임 코드·운행·main·push 없음.

## 복선 선로 견본 (2026-11-17, cities-asset)

`tools/build_rail_track.py`: 신규 rail-track-01, 복선12×7.6m/1140tri, 단선320×288 emission 띠3장. 기존 vehicle/common·subway studio(MIT 고정 출처/NOTICE 아래 참조), 프로필 `software-development/godot-windows-validation` 재사용(로컬 스킬, upstream/pin 별도 없음), 설치 없음. `run_rail_track.py`는 scratch 독립 Godot4.6.3 GL에서 13검사 및 실제1600×1000 여섯 뷰 캡처. fixture 2D 표시는 Sprite2D로 정확한 px/m 축척, 곡선은 동심원32/36m UV 리본. 결과 `docs/rail-park-validation/RAIL_TRACK_RESULTS.txt`. 띠 경계 RGB 차이는 Blender 디더링1/255 이내, 육안 반복 이음 없음. 기존 원본·게임 코드·가격·station v2 변경 없음. 지도 그리기/운행 미구현, main/push 없음.

## 보도 전용 택시 정류장·버스 정류장 v2 (2026-11-16, cities-asset)

현재 `core/road_profile.gd`의 일반2/3차로는 전체12m·아스팔트10.5m, 한쪽 보도0.75m다. 기존 버스 정류장3m는 초과하므로 v1을 보존하고 길이8m/높이3.28m/색·구성을 유지한 깊이0.72m v2(2942tri)로 재배치했다. 새 taxi-stop-01은 보도체6×0.72×3.08m/1716tri, 차양/벤치1개/TAXI 표지/별도 차도 데칼1대분. `tools/build_sidewalk_transit_stops.py`, 새 원본/GLB/PNG/spec 및 카탈로그만 변경. 기존 common/vehicle/roadside/studio(MIT 고정 출처·NOTICE 아래 참조)와 godot-windows-validation 재사용, 설치 없음.

`capture_sidewalk_transit_stops.gd`는 실제 RoadProfile/RoadGeometry/RoadParcels를 사용했다. 일반도로변 버스/택시 및 실제 구획40셀과 파란 경계를 사선/수직뷰로 표시한 `sidewalk-stops-1600.png` 1장, 보도내0.72m·격자비침범·분리데칼24검사항목 통과. 데칼은 차도 쪽 별도 메시여서 보도 점유 치수에서 제외한다. 원점은 **아스팔트-보도 경계(연석)**이며 전체 도로 바깥 경계가 아니다. 이후 배치 구현은 asphalt_width/2 기준과 보도폭 검사를 써야 한다. 메타데이터 zoning_occupancy_cells=0이며 실제 배치/교통/보행 로직은 아직 없다. 기차역57aea50 원본/캡처 유지, 수치·명령은 `SIDEWALK_STOPS_RESULTS.txt`; main/push 없음.

## 기차역 32×24m (2026-11-16, cities-asset)

`tools/build_transit_train_station.py`: 8×6칸/32×24×10.56m,14493tri. 2층 날개·높은 유리 아트리움/시계/역 표식·앞 승하차 광장/드롭오프3칸·뒤32m 승강장/캐노피를 직접 제작해 원본·생성기·spec·GLB·투명 PNG 및 시설 검사 카탈로그에 추가했다. 승강장면1.1m, 역 원본에 선로·차량·연장 모듈은 없다. 기존 road-edge/subway studio/vehicle/common(MIT 고정 출처·NOTICE 아래 참조)와 godot-windows-validation 재사용, 설치/기존 원본 수정 없음.

실제 Godot `train-station-1600.png` 1장에 전면 광장(기존 택시/세단/사람 크기 기준)과 후면 승강장의 선두차v3+객차v3 2량32m 편성을 표시했다. 실제GLB·부지/정면·승강장1.1m·편성연결/32m·승강장간격0.3m16/16 통과. 선로/자갈은 검사 fixture에서만 그렸고 역 소스에 추가하지 않았다. `TRAIN_STATION_RESULTS.txt`에 수치·명령. 실제 배치·회차궤적·운행·승하차·가격/정원·main·push 없음, 1차 검수 대기.

## 지하철 입구·지하 실루엣 (2026-11-16, cities-asset)

`tools/build_transit_subway.py`에서 입구8×8m/3432tri(지상3.71m, 최저-2.88m, 유한한 계단 바닥-2.52m)와 지하 실루엣64×12m/96tri(승강장-12m, 단색 재질1개·단순8박스)를 직접 제작했다. 입구는 실제 개구부·계단/에스컬레이터 형상·유리캐노피·가상M·환기구. 실루엣은 섬식 승강장·양쪽 홈·접근 통로만. 새 원본/생성기/spec/GLB/PNG와 검사 카탈로그만 추가, 기존 원본 보존. 기존 road-edge/vehicle/common(MIT 고정 출처·NOTICE 아래 기록) 및 프로필 godot-windows-validation 재사용, 설치 없음.

Godot GL 실제 `subway-1600.png` 1장: 일반 입구/택시·사람 크기 비교, 지붕 패널만 숨긴 것으로 명시한 별도 검사 컷어웨이, 좌표를 들어 올리지 않은 지하 단색 모델. 부지/원점·유한 바닥/깊이·실루엣-12m/1재질8/8 통과. `SUBWAY_RESULTS.txt`에 수치/명령. 지형 구멍 마스킹·지하보기 연동·승하차·에스컬레이터 작동은 미구현/미검증이며 spec 요구로만 기록했다. 프로필 검증 스킬에 음수 깊이 bounds 카메라·명시적 컷어웨이 인스턴스만 숨김 절차를 추가했다. 게임 코드·경제·main·push 없음.

## 선두차·객차 v3 통일 (2026-11-16, cities-asset)

사용자 v2 인상 피드백·기관차/객차 맞춤 지시에 따라 `tools/build_transit_train_v3.py`에서 두 원본을 신규 제작했다. 선두차4452tri(차체9m/전체10×3×3.8m), 객차4264tri(차체10m/전체11×3×3.8m). 선두차의 앞4.5m가 직선으로 낮아지는 쐐기, 끝폭1.2m/높이1.02m, 길게 누운 앞유리, 대차를 스커트 안으로 재배치, 낮은 팬터그래프는 지붕 recess에 수용. 객차는 한 줄 띠창·둥근 끝/지붕·스커트, 두 차종의 지붕/연결단면/띠선·색을 통일했다. v1/v2 소스·GLB·PNG는 그대로 두고 v3 폴더/새 GLB/스프라이트16장만 등록. 기존 common/vehicle 제작 helper(MIT·아래 기존 고정 출처/NOTICE)와 프로필 godot-windows-validation 재사용, 설치 없음.

실제 Godot `train-v3-consist-1600.png` 한 장에 동일32m 편성의 측면/3·4 시점, 두 차종 로드·연결·폭/높이·정면16/16 통과. 수치·재현 명령 `TRAIN_V3_RESULTS.txt`. 사용자 재검수 대기; 시뮬레이션·main·push 없음. 앞선 버스 스테이션v2 48×20m/5대 캡처는 b8de232에 별도 보존했다.

## 버스 스테이션 v2 확대 (2026-11-16, cities-asset)

기획 1차 반려 후 사용자 최신 확대값48×20m·30°5베이로 `tools/build_bus_station_v2.py`에서 재제작. 앞3.5m 일방향 주행로·입출구 화살표, 뒤4.2m 대합 승강장 전체 캐노피, 작은 대합실 포함. 3831tri. 원본v1 보존, v2 폴더/GLB/PNG로 카탈로그 교체. 앞선32×16m 미승인 결과는 작업 트리 밖 scratch에 보존하고 제출하지 않는다. 기존 road-edge/vehicle/common(MIT 고정판·NOTICE 아래 참조)와 godot-windows-validation 재사용, 설치 없음.

`bus-station-v2-1600.png` 한 장에 기존 버스5대 정차, 실제GLB 로드·부지/원점·주행로 침범/인접 차체 겹침12/12 통과. 수치·명령 `BUS_STATION_V2_RESULTS.txt`. 화살표는 설계 표시이며 실제 회차 궤적·부착·운행·승하차 검증이 아니다. 게임 코드·가격·main·push 없음. 요청서의 다음 기차역32×24m 변경도 원문 그대로 함께 보존한다.

## 고속열차 선두차 v2 (2026-11-16, cities-asset)

사용자 "트럭 같다" 반려와 갱신 요청서를 적용해 `tools/build_transit_loco_v2.py`에서 연속 loft 곡면·노즈 띠창·하부 스커트·팬터그래프 1개로 재제작했다. v1 원본/GLB/스프라이트는 그대로 두고 `assets/vehicle-fleet/train-loco-01/v2`, `train-loco-01-v2.glb`, 새 스프라이트 폴더로 카탈로그만 교체했다. 차체9m/전체10×3×3.8m,3940tri, 8방향 PNG. 기존 common/vehicle 제작 helper(MIT, 기존 고정판/NOTICE 아래 기록)와 godot-windows-validation 재사용, 설치 없음. 별도 생성기는 `--output-root <새 빈 폴더>` 지원.

실제 Godot `loco-v2-consist-1600.png` 1장에 동일 객차v2 2량 편성을 측면/3·4 시점으로 표시했고 연결·32m·치수·정면 12/12 통과. 객차 원본은 수정하지 않았다. 선두차 지붕3.66m/전체3.8m와 기존 객차 지붕4.0m 사이 높이차는 요청 치수대로 유지하고 spec rear_interface에 명시했다. 상세 `LOCO_V2_RESULTS.txt`; 사용자 재검수 대기. 본게임 운행·push·main 없음. 도로 부착형 3종은 앞선 로컬 커밋6f41a95에 이미 보존되어 재제작하지 않았다.

## 도로 부착형 대중교통 3종 (2026-11-16, cities-asset)

`tools/build_transit_roadside.py`: 정류장 8×3m/1660tri, 버스 스테이션 32×12m/2918tri, 택시 스테이션 24×8m/2368tri. 직접 제작 원본·스크립트·spec·투명 PNG·GLB 및 시설 검사 카탈로그 추가. `placement=road_edge`, 도로 접촉 변 중앙 원점, Blender -Y / glTF +Z 정면, 보도 점유 폭 기록. 노란 정차 표시는 독립 메시, 벤치 등받이 지지대 포함. 기존 build_vehicle_fleet/common(MIT, 아래 기존 고정 출처·LICENSE/NOTICE)와 프로필 godot-windows-validation 재사용, 신규 설치 없음. 원본 보존을 위해 기존 폴더에는 생성기가 덮어쓰기를 거부하며 재현은 `--output-root <새 빈 폴더>` 사용.

실제 Godot GLB 캡처 `transit-validation/roadside-1600.png` 1장에 버스 4대·택시 4대와 사람 크기 기준을 배치했다. 로드·원점/경계·분리 데칼·버스3칸/택시4칸 크기 맞음 20/20. `ROADSIDE_RESULTS.txt`에 수치·명령 기록. 검사는 정적 형상/주차 칸만 확인하며 실제 회차 궤적·보도 부착 로직·승하차/운행·시뮬레이션·가격은 미구현/미검증. 원본 차량/기존 시설은 수정하지 않았고 push·main 없음.

## 대중교통 차량 첫 묶음 (2026-11-16, cities-asset)

`assets/transit-20261116`, 별도 `D:/project/simcity-transit`에서 요청서 최신판 적용. 기관차/객차/평판차/20ft 컨테이너의 직접 제작 지오메트리·원본·GLB·8방향 PNG와 검사 카탈로그만 추가했다. Blender4.3.2 기존 실행파일 재사용, 설치 없음. `tools/build_transit_vehicles.py`는 기존 `tools/build_vehicle_fleet.py`의 팔레트·primitive·Cycles24/430×245/30° 렌더러를 호출한다. 상류 `.agents/skills/vehicle/blender/common.py` 및 MIT LICENSE/NOTICE는 수정하지 않았다(기존 인계 고정판 zstack `74f7786e9931b9ced858a0e2df880f23e4c2430e`, 출처 `https://github.com/duolahypercho/zstack/tree/74f7786e9931b9ced858a0e2df880f23e4c2430e/skills/vehicle`). 재현은 생성기에 `--output-root <새 빈 폴더>` 지정; 저장된 소스가 있으면 덮어쓰지 않고 거부, 수정은 `--revision` 새 경로로 생성한다.

적용: 사용자 제공 asset-production SKILL/CONTRACTS/RECIPES/VERIFICATION을 원격 브랜치 `skills/asset-production-20261116`에서 읽었으며 설치하지 않았다. 프로필 `godot-windows-validation` 적용. 창/문의 공면은 첫 실제 GLB 캡처에서 발견해 객차 `v2`의 외피/씰/유리 깊이를 분리하고 새 GLB/스프라이트 경로로 등록했다. 첫 미승인 산출물은 작업 트리 밖 scratch로 격리해 덮어쓰지 않았다. 현재 최종 Godot GL 캡처 `transit-validation/vehicles-v2-1600.png`: 4종 로드, 연결기 접촉·32m 편성·적재 기준 5/5, 버스/택시/1.75m 기준 비교. 수치는 `transit-validation/RESULTS.txt`. 지도 배치·운행·가격/용량·main·push 없음. 표준 Godot 편집기 import는 C# 기반 main의 PopulationCore/HappinessCore 로더 오류를 출력했으므로 전체 게임 검증으로 주장하지 않는다; 독립 검사 fixture 실행은 오류 없이 통과했다.

## A: 7차로 카드·폭 등급·갓길·가로 스크롤 (2026-11-13)

승인 문서 `1fbcde2` 원문 기준으로 2/3=3폭, 4/5=5폭, 6/7=7폭, 8=8폭 적용. 짝수 2·4·6 갓길은 실선 표시만 추가(주차·속도 시뮬 미변경), 복원 도로 폭·구획은 재계산하되 ID/점/기존 건물은 삭제·이동하지 않는다. 2·4·6·7 실제 대각선 썸네일 재렌더, 기존 3·5·8 PNG와 원본 렌더러 보존.
카드 전용 재사용 ScrollContainer: 넘칠 때만 #38515e/#36b7ff 가로 바, 실제 손잡이 드래그·카드 위 휠·맵 줌 분리·키보드 포커스 확인. 폭 44/44, 스냅 39/39, 구획 18/18, 카드 54/54, 스크롤 19/19, 도구 26/26. 최종 로그/단일 960×640 중간 스크롤 캡처 `road-grade-a-validation/`.

## 교차로 아닌 도로 측면 접촉 거부 (2026-11-13)

`road_construction.gd`에서 면적 0인 경계 접촉과 기존 boxed 교차/폭 전환 노면까지 확인하고 실제 중심선 연결 없는 접촉을 거부한다. 플레이 시공 검사만 변경했으며 저장된 기존 도로의 복원/재구성은 자동 삭제하지 않는다.
기설치 디버깅/TDD/Godot 절차 적용. 추가 사용자 3차선 사례까지 포함한 2·3·5차선 측면 접촉·기존 기록 보존·3차선 정상 T 연결 실제 GL 입력 46/46. 시공 코드는 변경 없이 앞 T 접속 26/26·headless 겹침 정책 22/22 결과 재사용. 최종 로그 `road-side-contacts-validation/`; 캡처·전체 회귀·전수 대조·RED/중간 파일·main 푸시 없음.

## 직선 연장의 도로 종류 제한 (2026-11-13)

기설치 Godot/TDD 절차로 `road_construction.gd`에 동종 직선 접속 검사를 추가했다. 2→8/8→2 직선 연장·다른 차로 덧씌우기는 거부하고, 동종 연장 및 혼합 폭 T·십자·직각 끝점 접속은 허용한다. 기존 저장 도로/내부 authored 생성은 변경하지 않았다.
정상 GL 게임 창의 실제 카드·마우스 입력 `test_road_profile_connections.gd` 50/50, 기존 겹침 정책 22/22. 최종 로그 `road-profile-connections-validation/`; 캡처·전체 회귀·전수 대조·RED/중간 파일·main 푸시 없음.

## 도로 중간 T 접속 오판 수정 (2026-11-13)

기설치 `systematic-debugging`·`test-driven-development`·`godot-windows-validation` 및 `.agents/skills/cities-do-construction/SKILL.md`를 적용했다(재설치/출처·라이선스 변경 없음). `road_construction.gd`의 국소 교차 공제에만 기존 topology 정밀도를 적용하고, 실제 카드·마우스 회귀 `test_road_midpoint_connections.gd`를 추가했다.
현재 실행: Godot 4.6.3의 정상 GL 게임 창에서 중간 양쪽/끝점 접속 26/26, headless 겹침 정책 22/22. 최종 로그 `road-midpoint-connections-validation/`; 새 검수 수준에 따라 캡처·전수 대조·전체 회귀·RED/중간 결과 파일 없이 마쳤다. main 병합/푸시 없음.

최종 기록: 2026-11-12 KST. 사용자의 요청으로 이후 작업에서도 계속 갱신한다.
**새 담당자는 이 문서 → AGENTS.md → [mistake.md](../mistake.md) → 관련 SKILL.md → 실제 코드와 검증 기록 순으로 확인한다.**
“배웠다”는 말은 모델에 영구 설치했다는 뜻이 아니다. Git에 보존한 지침·코드·출처와
검증 기록을 읽어 같은 작업을 이어갈 수 있다는 뜻이다. 자동 스킬 탐색 여부와
원본 파이프라인 전체 실행 여부도 구분한다.


## 최신 주차장 게임 반영: 승인된 빈 원본4종

main1395ded 기반 feature/empty-parking에서 승인 원본8f6d8d5를 병합하고 게임 GLB/PNG 및 카드 썸네일4종만 재생성했다. 원본 blend/spec/preview/제작기는 실행 중 저장·수정하지 않았다. 기존 render 함수만 AST로 추출하고 기존 combined-mesh export 및 thumbnail entry 루프를 재사용했다. 보호 입력1462개 해시 일치, 부지/정면/좌표계·카탈로그/가격/용량 불변. 신규16/16·관련4/4·구조9/9, 실제1920 캡처1장. G 보류는 완료됐으며 과거 근거는 보존했다. docs/parking-vehicle-inspection/REPORT_KO.md 및 docs/empty-parking-game-validation/ 참조. main 푸시 없음.

## 이전 수정 K: 도로 건설8m · 불도저 철거4m

**후속 사용자 결정(기존 비8m 연결 거부 정책 대체):** 독립 신설은 기본8m 단위를 유지하되 기존 도로의 연장/연결은4m 단위로 허용한다. 직선/곡선/자유 곡선 모두4m 미리보기와 확정 좌표를 공유하며 기존 양 끝점 사이4m 구간도 연결할 수 있다. 자동 시공하지 않고 플레이어가 클릭해야 확정한다. 시작점의1칸 스냅 반경 때문에4m 연장이 시작점으로 되감기는 현상도 방지했다. 불도저4m와 기존 도로 좌표는 유지. 후속 관련3/3·길이42/42 통과, RED/최종 근거는 docs/road-connection-four-validation/. 아래는 최초 K 구현 당시 기록이다.

기존 road_drawing.path는 임의 길이, city_model.demolish의 road 분기는 전체 삭제여서 두 단위 모두 미적용이었다. road_length_units.gd를 추가해 플레이3방식(직선/곡선/자유 곡선)의 실제 중심선 길이를2칸 단위로 맞추고 미리보기와 저장 점을 공유한다. 기존 끝점/첫·끝 접선은 보존하며, 사용자가 승인한 대로 비8m 고정 끝점 직선은 빨간 미리보기로 거부한다. 곡선은 접점/접선을 고정한 내부 호 길이 보정 후 기존 충돌 검사를 거친다. S자 모드는 추가하지 않았다.
플레이 불도저는 원본 호 길이 기준1칸 구간만 선택/철거한다(기존4m 미만 끝 조각은 해당 잔여분 삭제). 분할 후 원본 기준 구획 좌표/ID를 유지하고 교통 그래프를 재구성하며 절단부는 flat cap으로 표시한다. 기존 authored 좌표와 내부 전체 삭제 API는 호환용으로 유지하며 플레이 경로는 별도 단위 검사를 사용한다.
신규35/35·도로 관련11/11 통과. docs/road-length-units-validation/에 RED/초기 결과/최종 결과 보존. TDD/godot-windows-validation/requesting-code-review 자체 리뷰, 캡처·main 푸시 없음. 마지막 검증 이후 코드는 변경하지 않고 마무리했다.

## 이전 수정 J: 구획 깊이4 · 두 도로4+4에서만 신규8×8

I64973b0 후속. 복구 원본39~40행을 확인했다. 최초 프로토타입1591a93에서 들어온 zoning_depth8이 그대로 남은 것이 원인이다. growth_config.gd 기본/상한을4로 바꾸고 city_model.gd 생성도 상한을 적용했다.
zoning_grid.gd는 실제 셀의 네 꼭짓점과 앞/뒤 도로의 반대 outward·0~3 깊이 행으로8×8을 검사한다. 한 frame에64칸이 있어야 한다는 종전 제한 대신 양쪽4칸 띠의 실제 셀을 모으며, 작은 공백/반 칸 shift/1°왜곡을 허용하지 않는다. geometry frame 생성·충돌·정렬/소유 규칙·경제/수요 수치는 그대로다. 성장/직접 카탈로그 새8×8도 공통 검사한다.
기존8×8 건물 기록은 보존한다. main.gd는 오래된8깊이 캐시가 있는 장면 복귀 시 격자만 재구성한다. 기존 한 도로8칸 fixture는 맞은편 도로로 보정했고 bottom_ui_preview의 두8×8 예시는 기존 위치를 유지한 채 실제 뒤쪽 도로를 추가했다(플레이 도시 초기 상태 변경 없음).
신규52/52·관련9/9(부지86·구획38·도로로컬18·외관27·기존도시24 포함). docs/zoning-depth-four-validation/four-depth-opposed-eight-1920.png 실제1920:4칸 띠/맞닿은8칸/실제8×8 드래그 미리보기. native는 확정64=앞32+뒤32 및 신축4×4→5단계8×8을 확인했다. 원본/AGENTS/프로젝트 설정 불변·main 푸시 없음.
TDD/godot-windows-validation/requesting-code-review 자체 리뷰. RED·기존 fixture 초기 실패·복귀 캐시 RED와 최종 로그 보존. 캡처 최초 실패는 카테고리 layout 대기/칠하기 도구 클릭을 보완해 해결했다. 새 파일 저장/불러오기 구현은 범위 밖이다.

## 이전 수정 I: 화면 축 키보드 카메라 이동

H2dcfe19 후속. core/keyboard_camera.gd를 main.gd의 독립 real-time 자식 Node로 연결했다. WASD/방향키는 화면 축 이동, 대각선 정규화, Shift2배다. ‘멀리 볼 때 빠르게’ 요구에 따라 zoom1 기준400 screen px/s를 줌으로 나눈다. UI 일시정지/배속의 simulated delta는 카메라에 전달하지 않는다.
LineEdit/TextEdit(조상 포함) 포커스와 Ctrl/Alt/Meta 조합은 차단하지 않고 이동키 상태만 비운다. 창 focus_exited에서도 상태를 비우며, 입력창을 나온 뒤 이미 눌린 Shift modifier도 인식한다. R/ESC와 마우스 팬/휠은 원래 처리에 전달한다. 기존 플레이 WASD 바인딩은 없었다. 방향키는 텍스트 밖에서 HUD 포커스 이동보다 카메라를 우선한다(Tab/Enter 유지).
기존 main에는 팬 경계 clamp가 없었다. 새 키보드 경로에만 viewport 중심을 맵 world 범위 안으로 제한하고 기존 마우스 팬/줌 정책은 변경하지 않았다. InputMap/프로젝트 설정/원본 변경 없음.
신규36/36·관련5/5(HUD72·공공UI19·도로29·구획32) 통과. 실제 root 키 입력, 입력창 문자 전달, 포커스 상실, 실제 독립 process의 일시정지 중 이동, R회전/ESC취소를 검사했다. docs/keyboard-camera-validation/에 RED/Shift회귀/최종 로그 보존. TDD/godot-windows-validation/requesting-code-review 자체 리뷰 적용, 요청대로 캡처/푸시 없음.

## 이전 수정 H: 구획 완료 칸 수 문구 숨김

main.gd의 finish_zoning은 성공 시 HUD message를 비우고 실패 이유는 보존한다. 모델의 changed/reason 데이터·칠하기/해제·반투명 범위 그리기는 그대로다. test_grid_zoning_drag의 실제 완료 경로에서 텍스트가 비는 회귀6개를 RED 확인 후 적용했고 관련2/2(격자32/32·덧칠22/22) 통과했다. docs/zoning-count-hidden-validation/에 결과 보존. TDD/자체 리뷰 적용, 요청대로 캡처 없음·main 푸시 없음.

## 이전 검사 G: 주차장 차량은 병합 메시 — 제거 미적용

F9586278 후속. 소형/중형/대형/타워4종 GLB가 모두 FacilityCombinedMesh 하나이며 실제 Godot MeshInstance3D도1개다. 차량별 노드는 없고 car색/glass/metal material surface로 합쳐져 있다. 사용자 조건에 따라 숨김/표면 마스킹/메시 분해/원본 재생성을 적용하지 않았다. 사용자의 빈 원본 또는 차량 분리 노드 제공 대기이며 제거 완료가 아니다.
tools/inspect_parking_models.gd 읽기 전용9/9, 기존 관련3/3(시설70·공공배치524·가림15) 통과. tools/capture_parking_inspection.gd는 실제4건 배치 후 현재 차량이 남은 상태를1920으로 캡처했다. docs/parking-vehicle-inspection/REPORT_KO.md·structure.json·current-parking-models-1920.png/state/log가 증거다.
추가 태양광 자료도 확인했다. 기존 A의 평면 시설 정렬 오류 수정은 유지하며, 실제 Lot 범위16x16m는4x4부지와 일치했다. 사용자 원래 장면 좌표가 없으므로 그 장면의 실제 도로 침범/잔여 가림은 미확정이다. 원본·게임 런타임·AGENTS·프로젝트 설정 변경 없음, main 푸시 없음.
systematic-debugging/godot-windows-validation/requesting-code-review의 구조 조사·실제 로드·native 검사·자체 리뷰를 적용했다. 이 기록과 도구는 기능 구현이 아닌 보류 근거다.

## 이전 수정 F: 이웃 연결 양방향 화살표 (로컬 전용)

E9af4fc4 후속. core/boundary_links.gd의 표시 전용 기하를 main.gd 도로/기존 power_overlay.gd·water_overlay.gd에 연결했다. 도로는 RegionalExchange의 실제 맵 경계 끝점, 지하는 연결된 이웃 포트 adjacency만 표시하며 해당 탭에서만 보인다. 흰색 반투명 노면 양방향 화살표 외 새 글자는 없다.
road_geometry.gd가 보도/노면과 offset 차선 dash를 맵 경계로 잘라 둥근 외부 cap을 제거한다. 원본 도로·교통·서비스/계량 규칙은 불변. 지역 교류/상하수 관련 문서를 읽고 기존 포트·표시 gating을 재사용했다.
신규49/49·관련8/8. docs/boundary-links-validation/neighbor-arrows-1920.png 실제1920 및 state/log: 실제 power/water 탭 클릭에서 각 glyph 흰 픽셀8개, 닫힘0개, 양수 전력/급수 공급 불변, 도로 화살표 상시/경계 밖 노면 없음 확인. E 이음30/30도 재검증했다.
godot-windows-validation/requesting-code-review 자체 리뷰. 적용 스킬의 Road continuity evidence에 2-arm 분리/경계 clip/utility 실제 픽셀 검사 절차를 보완했다. AGENTS/원본/프로젝트 설정 불변, import churn 제외, main 푸시 없음. 상세: REGIONAL_BOUNDARY_MARKS_KO.md.

## 이전 수정 E: 교차로 없는 도로 이음 (로컬 전용)

b10709d 후속. road_junctions.gd는 2-arm joins와 3+ junctions를 분리한다. traffic_network.gd는 꺾임/차로변경 연결은 유지하되 joins의 connector에는 junction=-1을 주어 교차로 예약/신호 없이 통과한다. 직선 동폭 이음과 단일 닫힌 루프는 기존 직접 연결을 유지한다.
road_geometry.gd의 연속 렌더 경로를 도로 변경 때 city_model.gd에 캐시한다. main.gd는 이를 사용해 보도·노면·중앙선·점선 위상을 이어 그리며 실제 건설 객체·철거 ID·원본 점은 보존한다. 이음부의 기존 충돌/구획 제외 패치는 보존한다.
신규30/30·관련7/7(교차로52·교통44·이어그리기20 포함), 실제1920 캡처 docs/road-seams-validation/continuous-seams-1920.png 확인. 초기 straight seam에 불필요한 connector가 생긴 회귀는 직선 직접 연결 보존으로 수정했고 초기 실패 로그를 따로 남겼다.
godot-windows-validation/requesting-code-review 적용, 자체 리뷰(독립 에이전트 미사용). 원본/AGENTS/프로젝트 설정 불변, import churn 제외, 푸시 없음.

## 이전 수정 D: 로컬 도로 접선 각도 스냅 (로컬 전용)

Cf72a58a 후속. core/road_angle_snap.gd의 임시10° 보조를 road_drawing.gd 경로 생성에 연결했다. 기존 선분 접선 기준 직각/끝점 바깥쪽 평행 연장만 보조하며, 곡선/자유곡선의 실제 첫·끝 샘플도 맞춘다. 범위 밖/비접속 사선은 보존한다.
커브 제어점은 미리보기와 같은 점으로 저장하며, 보조 후 다시 임의 위치 스냅하지 않도록 이미 완성된 경로를 preview/commit 양쪽에 동일하게 넘긴다. 기존 거리 스냅·차로/교통 검사는 재사용한다.
기존 도로 자체는 불변. 두 연결점이면 중심선 교점을 풀고 authored 끝점은 고정한다. 두 고정 끝점이90°와 양립하지 않으면 연결점 보존을 우선하며, 점유 중간 도로를 평행 덧그리지 않는다.
신규18/18(3모드·시작/도착·대각/곡선 접선·10/11°·양끝 연결/고정점), 관련8/8. docs/road-angle-snap-validation/ 실제1920 초록 미리보기1장과 실제 클릭 확정 좌표/교차로 동일 확인. C격자26/26도 재검증했다.
TDD/Windows Godot validation/자체 리뷰 적용. 기존 경제·구획 모델·AGENTS·프로젝트 설정 불변, main 푸시 없음.

## 이전 수정 C: 앵커 로컬 격자 드래그 (로컬 전용)

ab33747 후속. main.gd는 최초 누른 실제 parcel의 로컬 frame/u/v를 보존하고, 끝 커서를 그 축에 투영해 양 끝 칸을 포함하는 사각형을 만든다. 화면 사각형 선택은 제거했다. 구획 없는 시작점은 무시하며 기존 취소/HUD 해제·덧칠 금지는 유지한다.
신규26/26(수평/대각/곡선의 회전 frame·역방향·다른 곡선 블록 위에서도 축 고정·혼합 구획), 관련6/6. docs/grid-zoning-drag-validation/ 실제1920 캡처는 대각선 로컬6x4 반투명 미리보기이며, 실제 놓기 후 기존 주거4칸/새 상업20칸을 확인했다.
TDD/systematic-debugging/Windows Godot validation/자체 리뷰 적용. 구획 모델 규칙·가격·AGENTS·기존 프로젝트 설정 불변. D 도로 각도 스냅은 별도 커밋으로 진행한다. main 푸시 없음.

## 이전 수정 B: 기존 구획 덧칠 금지 (로컬 전용)

A1417734 후속 별도 작업. city_model.gd의 paint_zones에서 비어 있지 않은 기존 구획은 다른 색 붓에서 건너뛰며, 같은 색은 무변경이고 해제는 기존대로다. 변경하려면 해제 후 칠한다.
신규22/22(수평/대각·혼합범위·같은용도·해제/재칠·금액 보존), 관련 구획/성장/시설8/8 통과. 이전 혼합 fixture와 상업→주거 fixture는 실제 해제 단계를 추가해 새 규칙을 따른다. 성장·수요 로직은 바꾸지 않았다.
docs/zoning-no-overpaint-validation/ 실제1920 캡처1장: 상업 도구 실제 드래그가 기존 주거16칸을 유지하고 빈150칸만 상업으로 지정한 상태/입력 로그 확인. 정적/대각 부지 테스트는 각각 기존4칸+새12칸을 검증한다.
TDD/systematic-debugging/Windows Godot validation/자체 리뷰 적용. 원본 보호 해시 보존, 전체 회귀·main 푸시 없음.

## 이전 수정 A: 공공시설 앞뒤 정렬 (로컬 전용)

00eca05 후속 사용자 버그. 태양광/앞쪽 공원의 부지 최전방 x+y가 모두70인 실제 렌더에서 뒤 태양광 이미지가 앞 공원의 지붕/가장자리를 덮는 것을 재현했다. GLB 원본8재질은 OPAQUE이며 원본 애셋은 고치지 않았다.
core/isometric_order.gd는 같은 화면 가로 투영선의 볼록 부지 교차 깊이로 앞뒤 의존성을 만들고 위상순서로 그린다. 기하/ID 시그니처가 같으면 정렬 인덱스를 재사용한다. main.gd와 공공 선택도 같은 순서를 역으로 사용한다.
태양광·풍력·공원·직사각 주차장·회전 부지·생성순서 반전·동일 ID 레코드 교체15/15, 관련 시설6/6 통과. 실제1920 전/후: docs/facility-depth-validation/. 동일 fixture 상태에서 변경 픽셀은 공원 겹침 부위(1016,361)-(1128,428)뿐이다.
TDD/systematic-debugging/Windows Godot validation/자체 리뷰 적용. 리소스·AGENTS·기존 프로젝트 설정 총593파일의 기준 해시 보존. 전체 회귀·main 푸시 없음. 구획 덧칠 금지는 별도 B 커밋으로 진행한다.

## 이전 수정: 건물 성장만 개발 모드에 한정 (로컬 전용)

2fd5a11 후속 사용자 수정. 건물 성장 버튼은 일반 플레이에서 숨기되 OS.is_debug_build()와 명시적인 --developer-tools 사용자 인수가 모두 있을 때만 구획 탭에 생성한다. 나머지4개 삭제는 유지한다. 켜는 법: 디버그 Godot 실행 명령 끝에 `-- --developer-tools` 추가.
기본 UI8/8, 개발 인수 실제 실행의 정책/버튼/성장19/19·전 탭 목록28/28: docs/developer-growth-validation/. 정식 빌드 조건false에서 인수가 있어도 거부하는 정책 분기를 검사했으며 실제 release export는 실행하지 않았다.
성장 엔진/내부 helper·다른 코어·프로젝트 설정 불변. TDD·자체 리뷰·game-ui-ux·Windows Godot validation 적용. 외부 설치·전체 회귀·main 푸시 없음.

## 이전 수정: 사용자 확정 잔여 버튼5개 삭제 (로컬 전용)

feature/money-ui의c504c58 후속. 하단 choices에서 상하수도 설정·도로 주행·건물 성장·도시 초기화·전력 탭 시설 선택5개만 제거했다. 수도 탭 시설 선택과 실제 연결/구획/도로/건물 C카드는 유지했다.
버튼을 만들지 않아 해당 pressed UI 바인딩도 생성되지 않는다. 코어 소스 및 내부 activate_tool 성장/초기화/주행·설정 helper는 그대로 유지했고, 삭제 버튼을 누르던 검사는 내부 fixture 호출과 버튼 부재 검사로 전환했다.
관련 UI·영향 검사14/14, 전 탭 inventory28/28, 실제 전력1920 캡처1장(전력선 도구1개+실제 카드6개): docs/remove-five-buttons-validation/. 성장·초기화 실행 및 도로 reset fixture도 실제 통과했다.
TDD·자체 리뷰·game-ui-ux·godot-windows-validation 적용. 가격/원본/아이콘/숫자 폰트/망 표시 정책 불변. 외부 설치·전체 회귀·main 푸시 없음.

## 이전 수정: 정보 말풍선 숫자 폰트 복구 (로컬 전용)

feature/money-ui의f777aec 후속. bottom_ui.gd의 숫자 전용 Consolas/Courier New SystemFont 생성과 override만 제거하여 기존 HUD Open Sans SemiBold를 그대로 상속한다.3열/숫자 우측·단위 좌측 정렬/최소18px/자체 SVG는 유지했다.
실제18px HUD 폰트의0~9 advance가 모두11px임을 확인했으므로 별도 폰트·OpenType override를 추가하지 않았다. 폰트가 달라져도 같은 HUD 폰트와 우측 정렬을 우선한다.
관련 UI9/9·아이콘/폰트12/12,1920/1280/960 경계 검사, 실제 풍력1920 캡처1장/숫자4칸 Open Sans SemiBold 메타데이터: docs/hover-font-validation/.
적용: test-driven-development, requesting-code-review(자체), game-ui-ux, godot-windows-validation. 새 폰트 설치·수치/아이콘/망 표시 정책 변경·전체 회귀·main 푸시 없음.

## 이전 수정: 전력·수도망 탭별 표시 (로컬 전용)

feature/money-ui의1a72be2 후속. 기획2문서는30002f3에 원문 보존했다.
bottom_ui.gd의 sync_utility_visibility를 선택 변경과 실제 drawer.visibility_changed에 연결했다. 열린 전력/수도 탭의 망·연결점·범위만 표시하고 다른 탭/닫힘/ESC/접기/불도저/시설카드로 닫힐 때 양쪽을 즉시 숨긴다. 기존 CanvasItem 명령도 queue_redraw로 지운다.
선/관 배치 중 해당 망은 계속 보이며, 탭을 닫으면 미완성 연결 프리뷰를 취소한다. 지상 발전소·취수·하수시설 모델은 기존대로 유지했다. 기존 선택 정책상 숨겨진 지하망은 불도저 선택을 가로채지 않는다(불도저는 기존대로 서랍을 닫음).
관련 UI·전력/수도·철거10/10, 신규53/53. 초기 철거2실패는 ‘불도저가 서랍을 닫아도 관이 보임’이라는 이전 UI 기대를 새 숨김 정책에 맞춰 수정한 뒤48/48이다. 모델의 종류별 철거 검사는 그대로 유지했다.
실제1920 캡처3장/동일 도시 공급 상태/선 RGB 비교/닫은 뒤 잔상 제거: docs/network-tabs-validation/. 물 공급량이 양수인 실제 fixture에서 숨김/표시의 동시간 계량도 동일하다. 생산·공급·연결·계량 코드와 아이콘·숫자 폰트 불변을 기준 해시로 확인했다.
적용: TDD, systematic-debugging, requesting-code-review(자체), game-ui-ux, godot-windows-validation. 외부 설치·추가 에이전트·전체 회귀·main 푸시 없음. 다음 숫자 폰트 복구는 이번 작업에 포함하지 않았다.

## 이전 수정: 시험용 버튼·설명 제거 (로컬 전용)

feature/money-ui의f64c166 후속. 기획6문서는8d8671d에 내용 수정 없이 별도 보존했다.
bottom_ui.gd에서 무료 발전/취수/하수 프로토타입, 전력 설정,7개 전시/실습/예시 진입, 성장 수치+100 총12개 버튼과 관련 데모 UI 디스패치를 제거했다. traffic_controller.gd의 성공 설명만 비웠으며 교통 계산은 그대로다.
모든 실제 건물 C카드·구획·도로/차로/그리기3방식·검사·연결선/관·불도저 유지. 상하수도 설정/건물 성장/도시 초기화/도로 주행은 실제 조작 기능인지 경계가 있어 삭제하지 않고 판단 대기로 보고한다.
TDD test_play_tools28/28, 관련 UI/영향받는 씬 검사15/15, 실제1920 전력/도로 캡처2장: docs/play-tools-validation/. 첫 등록 검사 실패4개는 핵/석유 카드의 구매 예산 fixture 누락이었다. CSV 실제 최대 건설비로 테스트 예산만 준비하고632/632 재검증했다.
제거된 전시 버튼을 참조하던 테스트는 씬을 직접 여는 fixture로 전환하여 실제 모델/복귀 검사를 유지했다. 원본·가격/용량·AGENTS·프로젝트 설정 불변, 기존 변경은 보존/제외. 전체 회귀·main 푸시 없음.
적용: test-driven-development, systematic-debugging, requesting-code-review(자체), godot-windows-validation 및 game-ui-ux. 외부 의존성/새 에이전트/폰트 변경 없음. 전력/수도망 표시·숫자 폰트 복구는 다음 별도 승인 작업이며 이번 변경에 포함하지 않았다.

## 이전 수정: 자체 화폐 이미지 A · 숫자3열 정렬 (로컬 전용)

feature/money-ui의9b32980 후속. 승인 원본3파일은d883426 docs 커밋에 원문 보존했다. SVG를 assets/ui/currency-icon-A.svg로 바이트 그대로 복사했다.
currency_label.gd는 글리프 대신 승인 Texture2D를 글자 높이로 그리며 자금·수지·정보·기존 유틸리티 금액에 공통 적용한다. 내부 U+FFFC는 이미지 자리표시자일 뿐 화면에 글리프로 그리지 않는다.
정보는 GridContainer3열(항목좌/숫자우/단위좌), 실제 Consolas 고정폭 숫자로 끝자리를 맞춘다. 숫자0~9 실제폭·열끝 좌표·아이콘 포함 최소폭과960px 양수 수지 겹침까지 검사했다.
관련 UI9/9, 신규12/12, 실제1920 캡처1장/상태/로그: docs/money-ui-validation/currency-icon-a/. 캡처의 수지+1200은 승인 시안의 표시 전용 fixture이며 새 세입 엔진이 아니다.
가격·용량 CSV/AGENTS/원본 SVG 불변, 신규 폰트 설치·전체 회귀/전체 감사·main 푸시 없음. TDD/자체 리뷰/Windows Godot validation 적용, 외부 의존성 추가 없음.

## 이전 작업: 잔고 부족·애셋 정보·₫ UI (로컬 전용)

feature/money-ui는518560e 위에서 시작. 승인 DECISION_KO.md 2·3절/공식 돈 아이콘, 시안2-B/3-A 적용.
건설비가 가용 잔액을 넘는 C카드는 흐리게 유지하되 disabled로 만들지 않고, 클릭 시 고스트 진입을 막고 카드 위 말풍선/빨간 테두리를 실제2초 표시한다.
마우스 올림은 원본 PNG/이름과 CSV 건설비·유지비·시설별 핵심값을 표시한다. 평균/정격 발전을 구분하며 없는 값은 생략한다.
core/asset_money_info.gd는 표시용 행, currency_label.gd는 기존 Label 텍스트/레이아웃을 유지하며 ₫ 글리프만#36b7ff로 그린다. 내부 doth 코드·가격·용량·정산 값은 그대로다.
전력/수도 설정의 소수 금액도 같은 표기로 바꾸고 기존 소수 정밀도는 보존했다. 실제 Open Sans SemiBold Font에서 U+20AB 지원/실제 PNG 확인, 새 폰트 설치·원본 변경 없음.
TDD·자체 리뷰·game-ui-ux/Windows Godot validation 적용. 관련 UI8/8, 신규 잔고15/15·정보20/20,1920/1280/960 화면 경계·실제 클릭·타이머 검증.
실제1920 PNG2장/상태/원시 로그는 docs/money-ui-validation/. 기존 설명 ‘우측통행 · 앞차 간격 유지’ 미변경. 전체 회귀/전체 해시 감사·main 푸시 없음.
외부 패키지/라이선스/추가 에이전트 없음. 이전 HUD 문자열·무료 손 드래그 기대는 현재 승인 표시와 명시적 legacy fixture로 갱신했다.

## 이전 작업: 도로 클릭3방식·1-B 선택 버튼 (로컬 전용)

feature/road-draw-modes는0905bfa 위에서 시작했다. 승인 시안 mockups.html/DECISION_KO.md는55afa2e docs 커밋에 원문 보존했다.
core/road_drawing.gd가 직선2클릭(연속 끝점), 제어점 포함2차 곡선3클릭, 시작 접선을 잇는 자유 곡선2클릭/미연결 직선 폴백을 담당한다.
기존 끝점·중간 스냅/교차로·교통 그래프/기하 검사를 재사용하고 초록·빨강 반투명 미리보기·ESC/우클릭 취소를 연결했다.
손 드래그 코드는 삭제하지 않고 hidden legacy로 남기며 이전 회귀만 명시적으로 이 모드를 사용한다. 플레이어 버튼은 승인된3개뿐이다.
bottom_ui.gd의 도로 탭 전용1-B 팔레트는 앵커+컨테이너, 아이콘만/정확한 승인색/키보드 포커스를 사용한다.1920·1280·960에서 잘림/겹침 검증.
TDD/자체 리뷰/Godot validation 및 game-ui-ux 규약 적용. 관련11/11, 신규 동작29/29·UI14/14. 실제1920 캡처2장/상태/원시 로그: docs/road-draw-modes-validation/.
도로 가격은 기존 무료 정책 그대로이며 신규 요금·잔고 메시지·hover 정보·₫ 표기는 적용하지 않았다. 원본 애셋·AGENTS 불변, 전체 회귀/전체 해시 감사·main 푸시 없음.
외부 패키지·라이선스·추가 에이전트 없음. 다음 UI 작업은 별도 지시 대기.

## 이전 작업: 도로 스냅·이어 그리기 (승인된 두 동작만)

feature/road-snap-continue, main d4530e6 기준. A: 기존 공공 배치 컨트롤러의 실제 고스트/배치에 일반도로 로컬 프레임 스냅을 적용했다.
앞면 약2셀 획득 범위와 기존1.5m 접도 검증은 별개이며, 고속도로 제외/R은 도로 상대 방향/원격 자유 이동/기존 배치 불이동을 유지한다.
프로필 test-driven-development/systematic-debugging/godot-windows-validation 및 프로젝트 cities-do-construction 규칙, 기존 validator/GLB 렌더 적용.
A 관련3/3(신규22/22, 공공524/524, UI19/19). 실제 C카드·마우스 캡처/상태는 docs/road-snap-continue-validation/.
B: 실제 자유 드래그 양 끝만1셀 내 기존 끝점/중심선에 정확히 투영한다. 기존 교차로 분석기의 파생 구간 분할·안정 도로ID·교통 연결을 재사용한다.
작은 꺾임/2↔4차로 연결도 기존 connector로 이어지며 단일 곡선의 폐곡선 이음매는 바꾸지 않는다. 연결부에 보도 끝캡이 아스팔트를 덮지 않게 도로 렌더 패스 순서만 정리했다.
최종 관련11/11, 신규 공공22/22·이어 그리기20/20, 실제1920 캡처 각1장. B 캡처는 실제4드래그·주행 경로·16차량·연결부 실제 픽셀을 검증한다.
전체 회귀/전체 해시 감사/새 그리기 모드·UI는 이번에 실행·추가하지 않았다. 결과/초기 실패 로그는 같은 증거 폴더에 분리 보존했다.
원본 애셋·AGENTS·UI/그리기 방식/잔고 메시지 변경 없음. 외부 패키지·라이선스 추가 없음. main 푸시 금지.


## 주차 시설4종 차량만 제거 · 원본 애셋 브랜치 (2026-11-12 KST)

main d4530e6에서 assets/empty-parking-20261112. [전후·미리보기·검증·범위](empty-parking/README_KO.md).
사용자 요청대로 평면3종/4층 타워에서 장식 차량15대의65메시만 제거했고 나머지219메시와 spec 전체 바이트를 보존했다.
크기/정면/주차선/경계석/주차4개 층/램프/P표식/용량/가격은 그대로다. 같은 스튜디오로 PNG를 재렌더했다.
적용 스킬 cities-do-modular-facilities, 기존 build_facilities/facility_layout과 vehicle common helper 규약.
상류 zstack MIT 고정판74f7786e9931b9ced858a0e2df880f23e4c2430e, 기존 LICENSE/NOTICE 그대로다.
새 empty_parking_sources.py의 일회성 제거/AST 스튜디오 추출을 사용했다. 기존 제작기는 차 배치 두 루프만 삭제했다.
Blender4.3.2 CPU Cycles24샘플. 제거 전후 평가 형상/법선/재질/변환 해시36검사와 저장 후 재개방을 확인했다.
verify_empty_parking.py는 새 소스 폴더 GLB4개를 재import해16검사 통과했다. 원래 공원/주차8종 검사도 True다.
PNG4장의 투명/크기/프레임을 확인하고 기존 Pillow/Noto 시스템 폰트로 보고서 검토표만 배치했다.
새 외부 스킬/업스트림/패키지/에이전트 없음. 게임 cities_do 등록 GLB/PNG/카탈로그는 변경하지 않았다.
원본/PNG/후속 적용용 GLB·검증·인계를 별도 애셋 브랜치에 커밋·푸시한다. 게임 주행/성능/main 통합은 이번 범위가 아니다.

## 이전 작업: 1B 공공시설 실제 배치 · 로컬 승인 대기

main e6d3890에서 feature/1b-public-placement. 미커밋 행복도 단계표/대출 메모2문서는40f030b에 원문 보존했다.
추가 사용자 승인으로 기존 C카드→초록/빨강 GLB 고스트→좌클릭 배치/R90도 회전/ESC·우클릭 취소를 연결했다.
새 HUD/패널/카드 레이아웃 없음. 공원·주차 포함34종, 수력댐은 검사창 유지다.
단일 원본 docs/economy-balance/ECONOMY_BALANCE.csv의 기존 가격68행은 수치 보존/임시 승인 상태로,
CAPACITY의 용량85행은 임시 승인2026-11-11·단위·출처와 함께 추가했다. 런타임이 원본 CSV를 직접 읽는다.
tools/sync_public_economy.py의 생성 복사본은 내보내기용 fallback이며 별도 편집하지 않는다. 내보내기 패키지 검증은 하지 않았다.
core/public_balance.gd / public_facilities.gd / public_placement_controller.gd와 기존 도시/방향 GLB 렌더/불도저를 재사용했다.
공공 모델은 민간 인구·성장 배열과 분리하고 WeakRef로 도시를 참조한다. 공통 접도/충돌/정면,6×6·직사각·대각선 도로 지원.
배치 시 건설비, 게임 하루(=1달) 경계 유지비 실제 차감. 발전5/취수/하수2만 기존 공급 엔진 연결.
급수탑/쓰레기2·서비스/공원/주차는 배치·비용·용량 등록만. 저장·쓰레기·서비스 효과/연료·대출 엔진 없음.
[적용34종 가격/용량표·전체30/30·신규524/524+19/19·실제1920 3장·원본848 보존·기존 도구 중복/한계](1b-public-placement-validation/README_KO.md).
기존 무료 power_plant/water_supply/water_treatment 프로토타입 도구는 삭제하지 않았다. 유료 실제 C카드와 병존하며 통합은 사용자 결정 대기.
프로필 TDD/Windows validation/systematic-debugging/자체 리뷰, 프로젝트 modular-facilities 규약 및 기존 validator 도구 적용.
추가 외부 패키지·업스트림·라이선스·독립 에이전트 없음. 기존 출처·라이선스 기록은 아래 유지한다.
배포 CSV 복사본은.csv.txt로 두어 Godot 번역 자동 임포트를 피한다. fallback 가격/용량 일치까지 실제 검사했다.
검증 도구 tools/capture_public_placement.py/.gd, audit_public_placement.py. 원본 제작기/Blender 재실행 없음.
**AGENTS.md 수정 금지 준수. 로컬 커밋까지만이며 main 병합·푸시 금지. 이후 추가 범위 없음.**

## 이전 승인: 결정적 신축·성장 부지 규칙 / main 통합

성장 외관4077e44 사용자 승인 후 같은 feature/growth-appearance에서 부지 규칙2개를 구현했다.
기획4파일은 원문 보존, 실제 변경2파일은02f505c docs 커밋이며 이미 추적된 의미 불변2파일은 그대로다.
자동 신축은4×4 우선/2×2 폴백/둘 다 불가 시 미건설이다. 한 블록·같은 용도·접도·정면·충돌 공통 판정.
수동 성장은1~4단계 최대4×4, 5단계8×8 우선, 불가 시4×4/현재 부지 유지다. 축소·타 건물 철거 없음.
단계5가 최종이며 기존 조기8×8 저장 데이터의 large 외관은 유지한다. 무작위 부지 추첨 함수는 삭제했다.
기존 가구/일자리 면적 비례와 수요·가격·용량·행복도·연쇄 수치는 그대로다. 행복도 자동 성장/새 UI 없음.
[전체28/28·신규86/86·원본/수치 보존·실제1920 3장·기존 동수 기반 수요식 한계](growth-appearance-validation/lot-rules/README_KO.md).
기존8×8 소형/중형6셀은 현재 후보 표에서 도달 불가로 표시하고 legacy 후보만 남겼다.
도구 tools/capture_lot_rules.py/.gd와 audit_lot_rules.py는 기존 validator/실제 게임·HUD를 재사용한다.
프로필 TDD/Windows validation/GitHub 통합/자체 리뷰 절차 적용, 추가 패키지·라이선스·에이전트 없음.
AGENTS.md는 수정하지 않는다. 전부 통과한 현재 트리를 main 통합·origin/main 푸시하도록 사용자 승인받았다.
아래 로컬 전용 제한은 이전 단계의 기록이며 이번 명시적 main 통합 승인으로 대체된다.

## 이전 작업: 성장 외관42종 연결 · 로컬 승인 대기

현재 범위는 feature/growth-appearance의 외관 연결이다. 이전 main 통합3건과 구별한다.
풍력 A안 문서 원문은 f660b94, 원격 성장14종 afe0bfe 병합은 3d6a4d9에 보존했다.
신규14 GLB/spec/PNG/썸네일과 기존28을 합쳐 주거14·상업14·공업14를 활성화했다.
용도/동일 부지/단계밀도(1·2 small,3·4 medium,5 large)로 매칭하며 같은 부지 최근접 밀도, 동률 낮은 밀도를 쓴다.
맨션4×4/4층/min_level2 보존. 8×8 small/medium의6밀도셀은 large로 대체한다. 새 성장/신축 규칙은 구현하지 않았다.
city_model에는 최초 외관 assign2줄만 추가했다. 행복도·경험치·부지 확률·수요·가격/용량 수치는 그대로다.
[45조합 후보ID·실측·27/27·신규302/302·실제1920 캡처6장·검토 fixture 경계](growth-appearance-validation/README_KO.md).
중간 범위 혼동으로 scratch 격리했던 산출물을 이번 사용자 재개 승인으로 선별 복원했다.
캡처6장은 이전 실제 framebuffer와 상태 JSON을 그대로 복원하고 해시/현재 후보를 재검증했다. 이번 재개에서는 import와 전체27개를 두 배치로 새로 실행했다.
도구: tools/export_growth_14.py, capture_growth_appearance.py/.gd, audit_growth_appearance.py.
기존 emergency exporter/validator/Pillow/Blender4.3.2/Godot4.6.3, construction 규약 및 프로필 godot-windows-validation을 재사용했다.
신규 외부 패키지/업스트림/라이선스/에이전트 없음. 기존 도구 출처·고정판·라이선스 기록은 아래 그대로 보존한다. 자체 리뷰다.
AGENTS.md는 이번 지시대로 수정하지 않는다. 최신 사용자 승인 범위가 과거 비활성 서술보다 우선한다.
**로컬 커밋까지만. main 병합·푸시 및 후속 범위 금지.**

## 이전 승인 반영: 원본30종·크기표 main 통합 (2026-11-11 KST)

사용자 승인으로 원격12d714e 크기표를 병합했다. 인계장 충돌1건은 양쪽 본문을 보존했다.
기획9파일 원문을 보존했고 신규/변경6파일을 f3913d2에 별도 커밋했다. 기존 추적3파일은 그대로다.
소방/경찰6개 metadata는 footprint_status만 사용자 지정으로, 풍력은 지정3필드로4×4/16×16m를 반영했다.
등록 spec/카탈로그/30종 인덱스를 동기화했으나 모델/GLB104개는 바이트 불변이다. 발전량/가격/용량과 성장 외관은 변경하지 않았다.
기존 tools/build_asset_size_index.py 머리말을 지정 문장으로 교체하고 Windows에서도 기존 '/' 링크를 유지했다.
[이번63종 크기표/30종 일치·7행 diff·전체26/26·신규635/635·승인 필드/해시](register-30-assets-validation/approved-main-merge/README_KO.md).
기존 감사 도구는 승인 metadata before/after 해시를 엄격히 대조하고 --output=로 별도 증거를 저장하도록 보완했다.
원래209파일 불변 기록·PNG/렌더/로그는 과거 단계 그대로 보존했다. 프로필 Windows validation/자체 리뷰 절차를 적용했으며 외부 도구/에이전트 추가 없음.
이번 승인은 main 통합·origin/main 푸시까지이며 이후 추가 작업은 하지 않는다.

## 이전 작업: 원본30종 검사 등록 · 로컬 승인 대기 (2026-11-11 KST)

`main 12dbc38`에서 `feature/register-30-assets`를 만들었다. [검증/실측/예외/실제 이미지/재현 명령](register-30-assets-validation/README_KO.md).
상업10·공업8·발전6·상하수도4·쓰레기2를 실제 GLB/spec/기존 PNG 복사/파생 썸네일로 30/30 등록했다.
전력6·수도4·환경2는 기존 C카드/검사창, 상업·공업18은 growth_enabled:false인 건물 카탈로그와 기존 vehicle_showcase의
`--asset-group=commercial_industrial` 데이터 옵션을 쓴다. 새 메뉴/레이아웃·도시 배치·자동 성장/가격/용량 적용은 없다.
이번 import/전체26/26와 신규635/635, 실제 Blender4장/Godot HUD4장/기존 전시2장, 원본209파일 해시 불변을 검증했다.
풍력 로터 오버행·수력 null 고정부지/60×32m 시연틀·석탄/해안 지하부는 원형을 유지했다.
발전6+급수탑은 명명된 사람 출입구를 확인 못 해 +Z 검사 규약만 기록했다. 실제 접도/차량 통과 검증으로 간주하지 않는다.
`tools/audit_remaining_asset_sources.py`, `export_remaining_assets.py`, `render_remaining_assets.py`,
`capture_registered_assets.py`, `capture_registered_gallery.gd`, `audit_registered_delivery.py`를 추가했다.
기존 emergency export/render/validator/썸네일 도구를 재사용했다. 원본 제작기나 archive 코드는 실행/덮어쓰기하지 않았다.
외부 설치/새 upstream·라이선스 추가 없음: 프로젝트 내부 도구이며 기존 인계의 Blender4.3.2/Godot4.6.3/Pillow와
modular-facilities/vehicles 규약, 프로필 godot-windows-validation·TDD·systematic-debugging·requesting-code-review(MIT)를 적용했다.
이들의 기존 고정 출처/라이선스/NOTICE 기록은 아래에서 보존한다. 새 독립/병렬 에이전트는 없고 자체 리뷰다.
CUDA 타임아웃은 로그를 보존하고 실제 EEVEE Next 렌더로 대체했다. 큰 장면 카메라 far/프러스텀 검사를 보완했다.
프로필 Godot 검증 스킬의 references/derived-asset-validation.md에 원본 지면 기준/미검증 출입구 구분/렌더 클리핑·백엔드 검증 교훈을 기록했다.
**승인은 로컬 커밋까지만. main 병합/푸시 금지.** 재임포트 churn·기존 uid8·병행 기획/mistake 변경은 제외한다.

## 애셋 브랜치 부분 수정: 공업 간판10·13·14 (2026-11-11 KST)

사용자 요청대로 MICRO LAB 출입구 가림, LOGISTICS의 낮은 대비, METAL WORKS 차양 가림만 수정했다.
기존 생성기 industrial의 electronics/logistics/metalshop 분기만 고치고 세 모델·PNG만 재생성했다.
[전후 가시율/대비/보존·검증](growth-14/SIGN_FIX_KO.md). 간판 외 평가 메시 해시 일치,
다른11종36파일 바이트 보존, 기존182기하 검사 및 PNG 재검사를 통과했다.
Blender CPU Cycles로 실제 재렌더했고 3개 수정 PNG와 갱신 공업 검토 이미지를 확인했다.
새 외부 스킬/출처·가격·규격·게임 적용·main 병합은 없다. 기존 제작 방식은 유지하고
전후 ray cast/재질 명도/형상 보존은 tools/verify_growth_signs.py로 재현한다.
assets/growth-14-20261111에 부분 수정과 검증/인계 기록을 함께 커밋·푸시한다.

## 애셋 브랜치 작업: 성장 건물14종 시안 (2026-11-11 KST)

브랜치 assets/growth-14-20261111. 사용자 요청은 게임 미적용 상태에서 별도 애셋 브랜치에 즉시 업로드다.
외부 AI의26종 요청 중 소형/중형8×8 12종은 사용자가 취소했다. 8×8은 성장5단계 최종 테크 전용이며
기존 대형8×8은 유지한다. 주거4·상업4·공업6만 생성했다. [14개 이미지·실측·층수·원본](growth-14/README_KO.md).

기존 cities-do-construction/SKILL.md의 단위/성장과 외관 분리/정면 지침, 원래 study 스크립트의
저채도 팔레트·Blender(-Y정면/+Z위)·Godot(+Z정면)·층고3.05m·바닥판±0.12m·30도 정투영을 적용했다.
새 외부 스킬/모델/텍스처/생성 API는 사용하지 않았다. 이전 제작 코드를 참고해 tools/build_growth_14.py에
직접 지오메트리를 작성했으며 시스템 DejaVu 폰트 라이선스를 각 growth 폴더에 보존했다.
metadata의 front는 Godot 좌표계이며 front_blender/up_blender를 함께 기록한다.

Blender4.3.2 CPU Cycles48샘플로 900×1100 투명 PNG14장을 렌더했다. 소스 .blend14개를 다시 열어
평가된 메시/폰트 전체의 부지/경계·실측·층수·정면·카메라·외부 텍스처 부재를 검증한다.
검사결과는 growth-14/geometry-validation.json·image-validation.json. 실제 렌더3장에 번호·크기·층수를 합쳤다.
초기 기본 폰트 pack 오류를 실제 폰트 파일만 pack하도록 고쳤고, 필로티에 떨어져 보이던 문과
옥상 출입 높이를 수정했다. 간판 측정은 회전 전 로컬 XY 치수를 사용하도록 수정해 재렌더했다.
금속가공/물류는 단층 높은 작업장, 사일로/증류탑은 거주층0인 설비이며 높이는 별도 보고한다.

게임 코드/자산 카탈로그·밀도/성장 로직·메뉴는 수정하지 않았다. main 병합과 자동 성장 적용도 없다.
기존 게임 회귀를 재실행한 결과로 주장하지 않는다. 신규 원본/PNG/metadata·제작/검증 스크립트·검토 문서만
이 브랜치에 커밋·푸시하고 원격 SHA를 확인한다. 실내/LOD/충돌·건축 구조 검증은 별도 미검증이다.
민간 자동 신축 시정부0doth 규칙을 유지하며, 용량/민간운영 제안은 growth-14/BALANCE_PROPOSALS_KO.md에
미적용으로 분리했다. 외형 제작과 별개로 승인이 필요하며 신규 시정부 과금은 넣지 않았다.

## 최신 작업: 건물·시설 크기 통합표 (2026-11-11 KST)

사용자가 2×2/4×4 등의 크기를 어디 기록했는지와 GitHub 업로드를 요청했다.
[63종 크기표·원본 규격 링크](asset-sizes/README_KO.md), CSV/JSON을 추가했다.
tools/build_asset_size_index.py가 주거·각 study metadata의 footprint_cells와
공원/주차/화장터 spec의 width/depth를 읽는다. 기존 게임 등록 카탈로그와
치수 일치, 모든 등록 항목의 원본 존재, ID 중복 없음, 1칸=4m를 확인했다.
6×6·직사각형·수력댐 가변 크기를 원본대로 표시하며 시안과 사용자 지정 상태를 구분한다.
이 표는 런타임 로더/새 규칙 승인이 아니다. 원본·게임 코드·카탈로그·경제 수치는 수정하지 않았다.
새 스킬/외부 출처/애셋을 도입하지 않았다. Python 생성과 원본 대조 및 문서 링크 검증만
실행하며 전체 게임 테스트·Blender 재제작을 실행한 결과로 주장하지 않는다.
관련 표·생성기·README·인계장을 함께 커밋·푸시한다.

## 이전 작업: 승인 fix-C 썸네일/포커스/정렬과 main 통합 승인 (2026-11-10 KST)

feature/bottom-bar-v2 022408b에서 이어서 사용자 승인 fix-C를 적용했다.
[실제 25/25·새 HUD143/143·3해상도 캡처·시안 비교·원본 보존·남은 아이콘 목록](bottom-bar-v2-validation/fix-c/README_KO.md).
기존 PNG23개에서 축소/중심 cover/둥근 알파 썸네일을 파생했으며 공통 C형 카드·18px 이름 띠로 표시한다.
공원/주차8개도 읽기 전용 검사창으로 연결했다. 선택/점선 키보드 포커스를 구분하고 일시정지 아이콘을 중앙으로 맞췄다.
core/asset_thumbnail_button.gd, bottom_ui.gd, service_asset_preview.gd의 검사 높이 fallback과 관련 검사/도구만 변경했다.
기존 모델/원본/카탈로그/가격/시뮬레이션 규칙과 이전 A2 원본 캡처·로그는 보존한다. 1B는 하지 않았다.
MAP_SIZE_KO.md와 VEHICLE_SPAWN_DESPAWN_KO.md는 내용 수정 없이 별도 docs 커밋 d8db5d5에 넣었다.
game-ui-ux/프로필 TDD/Windows validation/자체 리뷰/GitHub 절차를 적용했다(정확한 경로·고정 출처/라이선스는 아래 기존 기록).
개인 godot-windows-validation(MIT)에는 실제 마우스 press/release·선택과 포커스 모양 분리·빈 텍스트 아이콘 정렬 검증 규칙을 보완했다.
새 외부 스킬/의존성 설치나 병렬 리뷰 에이전트는 없다. 원본 보존 파생 PNG/실제 버튼 인벤토리/추가 캡처·증거 도구를 레포에 기록했다.
사용자 피드백 원인은 mistake.md M-009에 확인된 코드/RED/실제 캡처로 기록했다.
수정 e7f8cab에 원격 abd0cc1 원본30종/역사 자료를 보존 병합했다(6d661cc). 인계장/mistake 충돌2개는 양쪽 본문을 보존했다.
현재 게임 코드는 수정 커밋과 같으며 archive 속 코드를 실행하거나 원본30종을 게임에 새로 등록하지 않았다.
main fast-forward 후 import/전체25/25를 새로 실행했다: [별도 main 검증](bottom-bar-v2-validation/fix-c/main-merge/results.json).
현재 승인은 main 통합·origin/main 푸시까지다. .import churn과 기존 미추적 .uid8개는 제외한다.

## 병행 원격 작업: 나머지 원본30종·도로/도시 전시장 역사 보존 (2026-11-11 KST)

사용자가 어제 누락 조회 후 업로드를 끝내지 않은 점을 지적했다. 최신 원격을 확인하고
이전 stash의 untracked/변경 tracked 버전을 현재 main의 Git blob과 비교했다.
상업10·공업8·발전6·상하수도4·쓰레기2의 편집 원본/PNG/metadata/제작코드를 원래 assets 경로로,
나머지 동일 바이트가 없는 과거 코드·도로/나들목/54종 도시 전시장/문서/시안은
archive/cloud-work-2026-10-31로 보존했다. 기존 버스·택시 모델 제외는 유지한다.
[전체 목록·해시·원본 링크](remaining-original-assets/README_KO.md).

새 스킬·새 모델·출처·가격·운영 변경은 없다. 현재 게임 파일/카탈로그는 수정하지 않았다.
기존 원본을 Blender에서 읽기 전용으로 열어 30/30 메시·유한 좌표, Pillow에서 PNG60장을
검사했다. 전체 게임 테스트·새 렌더·옛 코드의 최신 호환 검증을 실행했다는 뜻은 아니다.
과거 스킬/규칙은 archive 안의 역사 자료이며 현재 지침으로 적용하지 않는다.
이전 전체 백업·stash는 보존하고, 이 회수 파일과 인덱스/검증/인계장을 함께 커밋·푸시한다.

## 이전 작업: 승인 A2 하단바 v2 (2026-11-10 KST)

파트1 feature/emergency-assets 9c10c646c0b8925ab82dfe4deadb9cc22d3652e7에서 feature/bottom-bar-v2로 분기했다.
기획자 A2 승인 기록/시안 폴더를 그대로 포함하며 [구현·명령·실제 검증·한계](bottom-bar-v2-validation/README_KO.md)를 확인한다.
11분류/수도/경찰 내 교도소, 날짜 너비와 같은 재생 버튼, 중앙 도시명 편집/실제 인구·자금·수요를 연결했다.
city_model과 city_clock에는 HUD용 신호·도시명만 더했으며 계산식/시간 배율/가격/원본 애셋은 바꾸지 않았다.
행복도/수지는 미구현 상태인 —를 유지하고 미래 월 집계 연결점만 만들었다. 도시명은 기존 세션 모델 참조로 보존한다.
기존 `.agents/skills/game-ui-ux/SKILL.md`(고정 출처/Apache-2.0는 아래 1A 기록)와 개인 프로필 TDD/Windows validation/자체 리뷰 지침을 적용했다.
개인 스킬 경로는 `C:/Users/wlgml/AppData/Local/hermes/profiles/cities-gpt/skills/software-development/` 아래
`{test-driven-development,godot-windows-validation,requesting-code-review}/SKILL.md`다.
개인 godot-windows-validation(MIT, 별도 고정 SHA 미제공)의 windows-capture 참고문서에
테마 구분선 최소 높이 진단/원본 캡처와 별도 상태 JSON 검증/비교본 해시 분리 규칙을 보완했다. 외부 원본 스킬 변경/새 설치는 없다.
실제 전체 24/24, HUD v2 72/72, 본게임 140/140, 검토 HUD43/43, emergency79/79 통과.
실제 Godot 원본 캡처 6장(필수 5장+기존 검토 도시 1장), A2 비교본 2장을 구분해 저장했다.
최초 22/24 실패는 구분선 기본 최소 높이로 dock이 화면 밖으로 넘친 것이며 1px divider로 고친 뒤 전체 재실행했다.
1B/가격/사운드/실제 행복도·월별 재정은 미구현, 원본 소형소방서 높이 한계는 사용자 결정 대기다.
변경 목록은 각 validation 폴더 changed-files.txt다. 로컬 커밋까지만이며 main 푸시하지 않는다.

## 이전 작업: 응급·치안·교정 7종 검사창 등록 (2026-11-10 KST)

main 21d36db에서 feature/emergency-assets로 분기했다. 원본 51파일 해시 보존,
7개 GLB/원본 PNG/spec/카탈로그와 ready 슬롯을 연결했다. 도시 건설/운영/가격 적용은 없다.
[실측·실제 공통 축척 렌더·전체 23/23 및 신규 79/79](emergency-assets-validation/README_KO.md).
소형소방서 문 높이 3.40m < 기존 소방차 3.53m(약 −0.13m)은 원본 한계로 남기며 사용자 결정 대기다.
원본 .blend/metadata/빌드 스크립트를 수정하거나 빌드 스크립트를 재실행하지 않았다.
기존 recovered exporter는 metadata 쓰기가 있어 실행하지 않고 새 읽기 전용 파생 exporter를 사용했다.
개인 프로필 godot-windows-validation/test-driven-development/requesting-code-review(MIT, 별도 고정 SHA 미제공)와
기존 저장소 facilities/vehicles/게임 UI 스킬의 단위·검증 범위를 적용했다. 외부 스킬/라이선스 변경 없음.
검토는 자체 diff/정적 검사이며 독립 에이전트 리뷰가 아니다. 파생 도구와 실제 명령/로그는 위 보고서에 있다.
로컬 커밋만 승인됐으며 main 푸시는 하지 않는다. 하단바 v2 승인 문서/시안은 다음 브랜치에 분리한다.

## 이전 작업: 승인된 1A와 원본 회수 병합·main 반영 (2026-11-10 KST)


현재 체크아웃 `D:/project/simcity`(사용자 요청으로 이동, 이전 경로 `C:/Users/wlgml/projects/simcity`).
사용자 승인으로 1A a367fac와 origin/main a4913a2를 병합했다. 인계장 충돌 1개는 UI 기록과 원본 회수 기록을 모두 보존해 해결했다.
기획자가 작성한 AGENTS/mistake/하단바v2/경제루프 문서는 내용 수정 없이 별도 docs 커밋했다.
GitHub 병합 절차와 개인 프로필 godot-windows-validation 지침(자체 MIT)을 적용했으며 새 스킬 설치/수정은 없다.
Godot 4.6.3 임포트 후 전체 22개 스크립트를 이 경로에서 새로 실행해 22/22 통과했다.
[이번 실행·명령·원본 로그](1a-main-merge-validation/results.json). 이전 검증 수치/로그는 보존했다.
이제 main fast-forward 및 원격 푸시가 승인된 범위다. pending 7슬롯·게임 코드·서비스 카탈로그는 변경하지 않는다.
하단바 v2 구현·건물 변환/등록·사운드 등록·가격 적용은 하지 않으며 .import churn/기존 미추적 .uid8개를 제외한다.

## 이전 작업: 본게임 하단 HUD 통합·소방/경찰/교정 빈 슬롯 1A (2026-11-10 KST)

실제 Windows 공용 체크아웃은 현재 `D:/project/simcity`(사용자 요청으로 이동, 이전 경로 `C:/Users/wlgml/projects/simcity`), main/origin/main e8fff35에서
`feature/bottom-ui-main-integration`로 작업했다. [범위·재현·실패/최종 로그·화면](bottom-ui-main-validation/README_KO.md).
현재 지시는 로컬 브랜치 커밋까지만이며 원격 푸시/머지는 하지 않는다.
마무리 fetch에서 origin/main a4913a2의 원본 7종 회수를 확인했다. 이 브랜치에는 병합하지 않았으며
슬롯의 pending_asset은 게임 연결 대기를 뜻한다. 원본 부재로 간주하거나 재제작하지 않는다.
`ECONOMY_LOOP_SPEC_KO.md`는 수정/포함하지 않고 기획자가 준 FIRE_POLICE 슬롯 문서는 근거로 포함한다.

읽고 적용한 저장소 스킬: `.agents/skills/{cities-do-construction,game-ui-ux,godot-gdscript,godot-gdscript-headless-testing}/SKILL.md`.
construction은 프로젝트 자체 지침이며 별도 외부 SHA/라이선스를 부여하지 않는다.
나머지 세 원본은 https://github.com/gamedev-skills/awesome-gamedev-agent-skills,
고정 `19d93f97c9c1ea0f8b306e77aa81e0d3e352d3e9`, Apache-2.0이며 기존 LICENSE/NOTICE/UPSTREAM을 보존했다.
anchor/container·포커스 추적·명시적 실패 집계·종료 코드+오류 로그 검사를 적용했다.
환경 프로필의 `software-development/{test-driven-development,systematic-debugging,requesting-code-review}/SKILL.md`도
읽어 실패→구현→재검사/원인 추적/자체 diff·정적 점검에 사용했다. 해당 제공본은 MIT이며 별도 upstream 고정 SHA는
제공되지 않았다. 레포에 새로 설치하거나 원본을 변경하지 않았으며 독립/병렬 리뷰 에이전트를 실행했다고 주장하지 않는다.

변경: main의 UI 생성 메서드 분리와 `main.tscn`의 공유 `bottom_ui.gd` 연결,
검토 장면에는 예제 도시만 유지, pending_slots.json의 7칸·12분류·기존 기능 하단 경로,
test_main_bottom_ui와 기존 UI/전력/수도/전시/차량/구획 검사 진입 경로, Python 검증기·README/백로그·경제 CSV 상태 설명.
서비스 카탈로그·기존 원본/GLB/PNG·시뮬레이션 규칙·가격 수치는 변경하지 않았다.
빈 경로/pending 상태는 직접 신호를 보내도 비활성이며 ready+실제 spec 경로만 애셋 보기로 활성화한다.
이 활성화는 도시 배치를 뜻하지 않는다. 기존 보건·교육 모델도 계속 애셋 보기이며 1B 도시 배치는 미구현이다.

이번 실제 Windows 실행: Godot 4.6.3 표준, 전체 22스크립트 통과·본게임 HUD146/146·검토 HUD46/46.
초기 전체18/22와 실패4개 로그는 보존했고 지연 포커스/구획 도구 수 검사를 수정한 뒤 전체를 새로 실행했다.
1920×1080 네 장과 1280×820 한 장은 실제 GL Compatibility / RTX 2070 SUPER 창의 뷰포트다.
Windows borderless 작업영역 제한은 fullscreen 재촬영으로 해결했으며 이미지 확대/합성을 하지 않았다.
Blender 4.3.2 공식 ZIP 포터블은 앞 환경 검증에서 설치·버전 확인했지만 이번 1A에는 Blender 제작을 실행하지 않았다.
실행 도구 경로·명령은 보고서, tests/captures JSON에 있다. 설치는 개인 프로필 tools 아래이며 시스템 PATH를 변경하지 않았다.
재임포트 .import churn과 이전 .uid8개는 커밋에서 제외하고 이번 새 .gd2개의 .uid만 포함한다.
Git 작성자 기본 설정은 없으므로 현재 인증 GitHub 계정/ID 기반 noreply를 명령 한정 `git -c`로 사용한다.
전역/저장소 작성자 설정이나 시스템 PATH를 바꾸지 않았다.
대규모 성능/모바일/물리 게임패드·시설 배치/출동·경제 운영·사용자 건물 인수는 하지 않았다.

## 최신 작업: 소방·경찰·교도소 7종 원본 업로드 (2026-11-10 KST)

환경 복구 후 사용자가 이전에 요청한 GitHub 업로드를 재개했다. fetch로 main e8fff35를 확인하고
기존 체크아웃을 fast-forward했다. GitHub에는 해당 원본 폴더가 없었으며 이전 stash의 untracked
트리에서 assets/fire-study·police-study·prison-study 51파일을 바이트 그대로 회수했다.
[7종 이름/ID/부지/원본·이미지/검증](recovered-emergency-assets/README_KO.md).

cloud-environment-runtime 지침으로 환경/네트워크를 조회했다. 새 제작 스킬·외부 모델·스킬 변경은 없다.
원본 직접 제작/DejaVu FONT_LICENSE와 편집 Blend·PNG·metadata·생성 스크립트를 보존했다.
이번에는 Blender 4.3.2로 원본7개를 읽어 유한 메시/metadata 경계, Pillow로 PNG14장,
51파일 SHA/원본 바이트 일치를 검사했다. tools/verify_emergency_sources.py로 재현한다.
전체 게임 회귀/새 렌더/시설 운영·배치·가격 적용은 수행하지 않았다. 게임 코드와 기존 차량·보건/교육
등록은 수정하지 않고 관련 원본/인덱스/검증/이 인계장만 커밋·푸시한다.

## 최신 작업: 병원·진료소와 기존 공공 애셋/탭 재확인 (2026-11-04 KST)

사용자가 이미 된 작업을 먼저 확인하라고 정정했다. 로컬 cdca2de와 원격 4651283을
비교하고 fetch/fast-forward하여 기존 모델·보건/교육 탭을 보존했다.
[이번 현재 상태·화면·명령](service-recheck-validation/README_KO.md)을 확인한다.
미리보기는 도시 건설/의료·교육/출동 운영이 아니다. 기존 기타 탭에는 항목이 없었고 현재 제거돼 있다.

기존 cities-do-vehicles(원본 zstack 74f7786e9931b9ced858a0e2df880f23e4c2430e, MIT)의
단위·검증 범위와 construction/GDScript/headless-testing 지침을 읽고 적용했다.
새 외부 스킬/애셋·가격 도입, 원본 모델 재제작·Blender 전체 제작 파이프라인 실행은 없다.
제품 코드와 기존 모델을 변경하지 않았다. 검사에서 버튼 부재를 건너뛰던 경로를 없애고
교육/보건 각 4개 버튼·대응 창 제목·실제 메시를 모두 검사하도록 보강했다.
AGENTS에 새 환경에서 원격 비교 후 미구현 여부를 판단하는 지침도 남겼다.

이번 실행은 전체 21스크립트 통과, 회수/메뉴59/59·서비스9/9·차량308/308·하단UI36/36이다.
공공차량 3종의 PNG24장 알파/크기를 확인했다. tools/capture_service_recheck.gd는 실제 버튼을
눌러 보건·교육 탭과 병원·진료소·대형병원·화장터 창을 캡처하며 도시34개를 보존한다.
전시 화면도 새로 촬영했다. Xorg dummy/llvmpipe 사용; 그래픽 캡처와 headless를 구분한다.
기존 SERVICE_ASSETS 문서의 비활성 설명은 역사 기록으로 표시하고 최신 상태로 연결했다.
관련 검사·문서·실제 이미지를 같은 작업으로 Git main에 커밋·푸시한다.

## 최신 작업: 기존 차량 보존·원본 18종 및 교육/의료 회수 (2026-11-04 KST)

기존 오프라인 환경이 복구됐다. 전체 디렉터리/.git 백업+해시 확인과 stash 뒤 기존 체크아웃을
main e4a8c1d로 fast-forward했다. [실제 변경·재현·한계·검증](recovered-assets-validation/README_KO.md).
원본과 현재 등록본을 동일 카메라/조명/쌍별 축척으로 비교해 20쌍이 다른 모델임을 확인했다.
사용자 결정은 기존 23종 유지, 원본 버스·택시 제외, 나머지 원본 18종 추가이며 최종 사용자 요청으로 커밋·푸시한다.

기존 cities-do-vehicles/SKILL.md, vehicle/SKILL.md·rig-contract, cities-do-construction,
godot-gdscript 및 godot-gdscript-headless-testing 지침을 읽고 적용했다. 외부 원본 스킬은 수정하지 않았다.
vehicle 출처 https://github.com/duolahypercho/zstack, 고정 74f7786e9931b9ced858a0e2df880f23e4c2430e, MIT.
GDScript 두 스킬의 기존 고정 출처/Apache-2.0 NOTICE는 그대로다. 새 외부 스킬 설치는 없다.
이번에는 기존 제작된 18종을 회수·등록·방향 렌더링했으며 common.py 제작 파이프라인/실차IoU/
문개폐/충돌 게이트를 새로 실행한 것이 아니다. 교육·의료는 회수 .blend를 열어 GLB로 내보냈다.

새 경로 assets/original-vehicle-fleet, tools/{capture_original_vehicle_sprites.gd,
register_original_vehicle_sprites.py,export_recovered_services.py}, vehicles original-*와 services 7종.
메뉴/전시/traffic civilian 후보/검증기를 연결했다. 카탈로그41·Blender41·GLB41·PNG328 구조 검사,
기존 230파일 해시 보존, 11스크립트 통과(차량308/308·회수애셋38/38), 실제 교육·의료7종 화면 확인.
기존 23종 모델 재제작과 전체 upstream 게이트, 대량 성능/시설운영·도시 배치는 실행/구현하지 않았다.
등록이 가격 승인/새 과금이라는 뜻은 아니다. 기존 미승인 PRICE/CAPACITY 제안은 유지했다.
초기 검사/수정과 명령은 링크한 보고서와 로그를 확인한다. 최종 사용자 지시에 따라 관련 소스·스킬 인계장·검증을 함께 커밋·푸시한다.

## 최신 작업: 사용자 피드백 재발 방지 기록 (2026-11-03 KST)

사용자 요청으로 저장소 루트 [mistake.md](../mistake.md)를 신설했다. 과거 확인된 접도/
정면/교차로/횡단보도/HUD 지적과 미해결 원형 내부 노면 문제를 기존 문서에서 옮겼다.
원인·재발 방지·확인 방법·상태/근거를 구분하고, 새 기능 요청과 작업 선호를 과거 실수로
꾸며 기록하지 않도록 했다. AGENTS.md에서 모든 작업 시작 시 읽기와 피드백 발생 시
같은 작업에서 갱신하기를 지시하고 README에도 연결했다. 새 스킬/애셋/제품 코드 변경은 없다.
검증은 문서 링크·Git diff 확인만 수행하며 게임 검사를 재실행했다고 주장하지 않는다.
관련 문서를 함께 main에 커밋·푸시하고 원격 SHA를 확인한다.

## 최신 작업: 주민·5학력 취업·수요·12일 달력 (2026-11-03 KST)

시작 `/workspace/simcity`, main 9ecfa41 깨끗한 상태. 사용자가 주거만 초기 수요,
입주 후 상업/공업 수요, 5단계 학력별 정원과 ±1 취업, 외부 랜덤 학력/지역 출생 교육,
현실 1시간=1게임일·12일=1년을 확정했다. [구현·임시 기본값·재현·한계](POPULATION_TIME_KO.md),
[이번 실행 증거](population-validation/)를 참고한다. 05~09시는 1배속 현실 10분이다.

프로젝트 자체 cities-do-construction/SKILL.md와 기존 godot-gdscript/SKILL.md,
godot-gdscript-headless-testing/SKILL.md 지침을 적용했다. 전력/수도/요금 규칙도 읽었다.
자체 construction 지침을 현재 API로 갱신했고 외부 스킬·고정 출처·Apache-2.0 라이선스는
변경하지 않았다. 새 외부 설치/애셋 제작·기존 차량/화장터 변경은 없다.

변경: core/city_clock.gd, population.gd, population_config.json, city_model의 수요 허가/
고정 society 틱/철거 정리, main의 통합 시간과 utility 단위 환산, labor_rings.gd의 5개
학력별 충원/정원 표시, bottom_ui_preview의 실제 인구/취업/수요/날짜. 테스트 population과
기존 UI/구획 fixture, tools/validate_population.py·capture_population.gd.
가격 차감은 추가하지 않았고 임시 정원/확률/비율은 경제 CSV와 문서에 동기화했다.

같은 학력 우선/±1 취업·중복 고용 방지·미성년 취업 금지·지역 출생/교육 이수 API·
철거 시 실직/무주택 가구 보존을 구현했다. 학교 메뉴/출석/졸업 엔진·실제 통근·물류/
소비/생산·월 과금·저장 파일은 구현하지 않았다. 교육 이수 API가 실제 학교 운영이라는
뜻은 아니다. 전력/수도는 기존 시험 건물 부하이며 아직 주민 소비량으로 대체하지 않았다.

최종 전체 20개 스크립트 통과·주민/시간/취업 52/52. 전체 회귀 후 기하 전용 fixture와
추가 출생/나이 검사를 선택 재실행했으며 results.json은 합본이다. 캡처 해시는
population-validation/evidence.json에 보존했다. Godot 4.6.3 headless 재임포트와 전체 회귀, 별도 실제 GL Compatibility/Xvfb :99 캡처를
실행했다. 명령 python3 tools/validate_population.py; DISPLAY=:99 godot --path cities_do
--audio-driver Dummy --rendering-method gl_compatibility --script /workspace/simcity/tools/capture_population.gd.
XDG 3경로는 /tmp/cities-do-{data,config,cache}. 실제 화면은 주거4/상업2/공업2,
8가구·16명·취업16, 자금50,000, 게임02:24를 확인했다. 초기 구획 자료는 이전 증거로 유지한다.
초기 검사에서 typed Array 대입 fixture를 append로 수정했고, 기존 대형 주택 성장 이후
신축 검사는 수요와 독립인 기하 fixture임을 명시했다. 스크립트 오류와 종료 코드를 함께
검사한다. 런타임/학교/대규모 성능의 미검증 범위를 보고서에 명시했다. 코드·문서·화면을
같은 작업으로 main에 커밋·푸시하고 원격 SHA를 확인한다.

## 최신 작업: 드래그 구획 지정·해제와 자동 신축 (2026-11-03 KST)

사용자가 주거/상업/공업 드래그 지정 후 자동 신축을 승인했다. `/workspace/simcity`,
main 60dd5aa, 깨끗한 Git 상태에서 시작했다. [규칙·구현·한계·명령](ZONING_DEVELOPMENT_KO.md),
[이번 검사/실제 화면](zoning-validation/)을 확인한다. 앞선 차량·화장터 애셋은 수정/재생성하지 않았다.

기존 `.agents/skills/cities-do-construction/SKILL.md`와 `references/RULES_KO.md`,
`godot-gdscript/SKILL.md`, `godot-gdscript-headless-testing/SKILL.md` 지침을 적용했다.
construction은 프로젝트 자체 작성 지침이므로 이번 API/조작 규칙으로 갱신했다.
외부 GDScript 스킬 원본·고정 출처·Apache-2.0 라이선스는 그대로이며 새 스킬 설치는 없다.
플랫폼 환경 지침은 같은 세션 앞선 작업에서 읽은 것을 재사용했고 새 환경 설정은 하지 않았다.

변경: `city_model.gd`의 zone_designations/paint_zones/advance_development 및 자동 신축
건물의 성장 부지 용도 검사, `growth_config.gd`의 임시 2초/8틱/256검사 상한,
`main.gd`의 드래그 입력·미리보기·시뮬레이션·용도 색, `bottom_ui_preview.gd`의 구획 해제와
취소 연계, 신규 test_zoning_development 및 변경된 test_ui, tools/validate_zoning.py와
capture_zoning.gd. AGENTS/로컬 construction 지침/경제 CSV/README/개발 현황을 동기화했다.

기존 1.5m 공통 접도·정면·충돌 검사로 같은 용도 2×2를 신축한다. 덧칠/해제는 기존
건물을 변경하지 않고 도로 재생성은 살아 있는 안정 격자 ID의 지정만 유지한다.
시간 누적 신축은 실제 수요/주민/일자리/입주/자동 밀도 성장이 아니다. 저장은 메모리뿐이며
파일 저장/불러오기는 만들지 않았다. 2×2 주거 시안 growth_enabled:false를 그대로 유지하고
실제 신축은 기존 용도별 임시 입체 외형을 사용한다. 새로운 애셋·가격 제안은 없다.
구획/민간 신축 무료 수치를 바꾸지 않고 CSV의 적용 범위 설명만 갱신했다.

Godot 4.6.3 재임포트 후 전체 19개 스크립트 통과, 신규 구획 37/37,
도로 간격 49/49·정면 138/138을 이번 실행으로 확인했다. 실제 캡처 204칸 지정·
주거/상업/공업 각 4동 신축·50,000 doth 유지. 결과/캡처 해시는 zoning-validation/evidence.json.
전체 검사 후 입력 취소 검사를 보강해 신규 구획만 선택 재실행했으며 results.json은 그 합본이다.
`python3 tools/validate_zoning.py`는 각 종료 코드와 SCRIPT ERROR/ERROR/FAIL을 함께 검사한다.
실제 그래픽은 같은 세션의 Xvfb :99/Mesa llvmpipe로 실행하며 생성형 이미지를 사용하지 않았다.
`DISPLAY=:99 godot --path cities_do --audio-driver Dummy --rendering-method gl_compatibility --script /workspace/simcity/tools/capture_zoning.gd`
는 실제 지도 드래그로 색칠한 뒤 같은 도시의 신축 시간을 진행해 전/후를 캡처한다.
XDG 경로는 /tmp/cities-do-{data,config,cache}다. 이전 service-assets/adjacent-lot 검사와 구분한다.

초기 검사에서 화면 사각형과 월드 대각선 선택을 혼동한 입력 fixture를 고쳤다. 주거 2×2
시안의 growth_enabled:false도 실제 카탈로그로 확인해 강제 등록하지 않았다.
캡처 전용 임시 도시로 바꾼 후 utility 자식의 이전 draw cache를 명시적으로 갱신했다.
대형 도시/모바일/오프라인 신축·수요 기반 경제 운영은 미검증이다. 관련 코드·화면·
이 인계장을 함께 main에 커밋·푸시하고 원격 SHA를 확인한다.

## 최신 작업: 공공차량 3종·화장터와 보건·교육 (2026-11-03 KST)

실제 `/workspace/simcity`, 로컬 `work`의 깨끗한 상태에서 시작했다. fetch 후 origin/main은
사용자 기준 cdca2de와 동일했다. [작업 보고서·재현](SERVICE_ASSETS_KO.md),
[이번 환경 증거](service-assets-validation/), [코드 대조 개발 백로그](DEVELOPMENT_STATUS_BACKLOG_KO.md)를 참고한다.
‘기타’는 실제로 빈 탭이었다. 병원·진료소·학교는 제안 문서에만 있어 애셋/엔진 부재를 확인했다.

읽고 적용한 로컬 지침: `.agents/skills/cities-do-vehicles/SKILL.md`,
`vehicle/SKILL.md`와 `vehicle/reference/rig-contract.md`, `cities-do-construction/SKILL.md`,
`godot-gdscript/SKILL.md`, `godot-gdscript-headless-testing/SKILL.md`.
`cities-do-modular-facilities/SKILL.md`의 미터/독립 부지 치수·원본/GLB/PNG/spec 보존 규약도
적용했다. 이는 주차 결합 파이프라인을 재실행했다는 뜻이 아니다.
플랫폼 `cloud-environment:cloud-environment-runtime`의 상태/네트워크 지침도 적용했다.
이 환경은 연결됨·정책 unrestricted/enforced, 설정된 secrets/outbound identities 없음이었다.

vehicle 원본 https://github.com/duolahypercho/zstack 의
74f7786e9931b9ced858a0e2df880f23e4c2430e, MIT와 UPSTREAM/LICENSE를 그대로 유지한다.
새 외부 스킬 설치나 원본 수정은 없다. `tools/build_vehicle_fleet.py`에 서비스 형상을 추가해
실제 common.py empty/parent_keep/rounded_box/revolve/tri_count 등을 호출했다.
원본 참조 이미지·cage·IoU·문 개폐·충돌 변형은 실행하지 않았다.

변경/제작: 위 차량 생성기·verify_vehicle_fleet/sources, 새 `tools/build_service_facility.py`,
`assets/vehicle-fleet/{fire-engine-01,police-car-01,hearse-01}`의 blend/spec,
`cities_do/assets/vehicles`의 GLB·8방향 PNG·catalog/manifest,
`assets/service-facilities/crematorium-4x4`의 blend/spec와 `cities_do/assets/services`의 GLB/PNG/catalog.
기존 20종 모델은 재제작하지 않았다. 차량 --only 병합은 ID 순서를 유지하며 순차 실행한다.
`build_facilities.py`/facility_layout/export_building_models는 읽어 비교했으나 전체 재생성하지 않았다.

`bottom_ui_preview.gd`의 빈 기타 탭과 가짜 설정 진입을 제거하고 보건·교육 9분류와
키보드 순환/좁은 화면 높이를 수정했다. 병원·진료소/교육 4종은 준비 중·비활성,
화장터는 `service_asset_preview.gd`의 실제 GLB 창이다. `service_assets_showcase.tscn`에서
신규 네 모델을 함께 보며 차량 전시는 23종이다. 서비스 출동·진료·화장 처리·시설 도시 배치·
주거 성장/공급 소비 등록과 메인 하단 UI 통합은 미구현이다. 기존 1.5m 접도·축척·도시를 유지했다.

가격/유지비/용량/자체 소비는 SERVICE_ASSETS_KO와 PRICE/CAPACITY 문서 및 경제 CSV에
제안·미적용으로 기록했다. 승인된 과금으로 전환하지 않았다.
이번 Godot 4.6.3 신규 임포트·Blender 4.3.2 제작/원본 열기·미터 검사·PNG 구조 검사·
실제 GL Compatibility/llvmpipe 캡처를 실행했다. Xvfb를 Debian 패키지에서 `/tmp`에 풀어
사용했고 시스템 설정은 바꾸지 않았다. XDG 3경로는 /tmp/cities-do-{data,config,cache}다.

이번 결과: 전체 18개 스크립트 통과, 차량 177/177, 하단 UI 36/36, 신규 서비스 애셋 9/9.
원본 23개 열기·파일 구조 blend23/GLB23/PNG184 통과. 이전 환경 17개 통과를 재사용한 수치가 아니다.
초기 하단 UI 34/36에서 960px 높이와 검사 창 식별을 수정했다. 초기 시설 정면 검사는
GLB 노드 원점을 측정해 실패했으므로 실제 메시 AABB 중심이 +Z에 있는지 검사하도록 고쳤다.
각 초기 실패 로그/results-initial도 남겼고 수정된 검사와 영향을 받은 차량/UI를 재검사했다.
전체 회귀를 무조건 반복하지 않았으며 최종 results.json은 같은 작업의 검사/선택 재검사 합본이다.
첫 그래픽 실행의 ALSA 오류는 음성 장치 부재였고 --audio-driver Dummy로 다시 캡처했다.
VSync 미지원 및 기존 Road Generator UID 경고는 남아 있지만 최종 SCRIPT ERROR/ERROR는 없다.

재현 명령은 보고서와 tools/validate_service_assets.py에 있다. 대규모 도시/모바일/배포·
차량 출동·실차 IoU·실내/건축 법규는 미검증이다. 새 애셋·경제 제안·백로그·이 인계장을
같은 작업으로 커밋하고 origin/main에 푸시하며 실제 성공 여부는 원격 SHA로 확인한다.

## 최신 작업: 도로 바로 옆 격자·최대 1.5m 적용 (2026-11-02)

사용자가 도로 바로 옆 격자 배치와 최대 1.5m를 확정했다.
[최신 규칙과 화면](BUILDING_ROAD_ADJACENCY_KO.md)을 따른다. 이전 2.5셀=10m 허용은 폐기됐다.
거리 기준은 보도를 포함한 도로 바깥 경계→부지 앞면이며 모델 안 앞마당은 유지한다.

기존 construction / godot-gdscript / godot-gdscript-headless-testing 지침을 적용했다.
새 스킬·외부 애셋·라이선스 도입은 없다. growth_config 한도를 0.375셀로 바꾸고
building_frontage의 면별 후보(양 끝·중간) 판정을 city_model의 신축·성장·방향에 공유했다.
같은 면은 방향 벡터도 재사용해 성장 후 부동소수점 방향 흔들림을 막는다.

실제 예시도 수정했다: 주거 10종 전시, 34건물 bottom UI, power/water demo,
방향/수도 캡처 배치와 해당 공급원 전선·배관 시작점. 모형 크기·경제·수요량은 유지했다.
기존 검사 예시의 4m 이상 간격과 UI 뒤쪽 클릭을 새 규칙에 맞췄고 한도를 완화하지 않았다.
[전체 17개 스크립트](adjacent-lot-validation/results.json),
[신규 간격 49/49](adjacent-lot-validation/test_road_setback.log),
[정면 138/138](adjacent-lot-validation/test_building_frontage.log) 통과.
실제 네 방향+대각선 양쪽 화면에서 부지 간격은 사실상 0m이며 알파 영역 클릭도 확인했다.

`tools/audit_building_road_gaps.gd`는 이제 현재 규칙과 현재 예시를 측정한다.
기존 road-gap-validation 결과는 과거 진단으로 남기고 최신 결과는 adjacent-lot-validation이다.
`tools/capture_asset_scale.gd`의 주차 기준도 변경된 수평 전시 도로에 맞췄다.
기존 도시 일괄 이동·저장 마이그레이션·모바일/대형 도시 성능 검증은 하지 않았다.
규칙·스킬 적응 지침·코드·검사·실제 이미지를 같은 작업으로 Git main에 커밋·푸시한다.

## 최신 작업: 도로와 건물 사이 빈 공간 원인 조사 (2026-11-02)

사용자는 건물이 도로에서 떨어진 이유를 요청했다. 기존 construction 지침·기하/접근
규칙과 실제 배치를 조사했으며 새 스킬이나 외부 애셋은 도입하지 않았다.
[원인 보고서](BUILDING_ROAD_GAPS_KO.md), `tools/audit_building_road_gaps.gd`와
[실행 결과](road-gap-validation/gaps.json)를 확인한다.

이번 실행: 수평·수직·대각선 양쪽의 깊이 0~3, 총 24사례에서 0/4/8m는 건설 허용,
12m는 거부됐다. `road_access_distance=2.5`셀=10m 근접 허용이며 실제 접도를 검사하지 않는다.
기존 방향 비교 장면의 축 방향 4개 부지는 보도에서 각 4m, 주거 전시 10종은 각 약 3.314m
떨어져 있음을 재생성해 측정했다. 이전의 방향 수정은 접도 구현이 아니다.
모델 안 앞마당 1.9~5.75m는 이전 Blender 측정값을 재사용해 계산했으며 이번에 Blender를
다시 실행한 결과로 표현하지 않는다. 링크한 화면도 이전 캡처다.

이번 작업은 진단이며 제품 코드·허용 거리·성장 조건·모델·기존 도시 위치를 바꾸지 않았다.
권장 후속은 부지 정면의 실제 보도 접도 검증과 비교 장면 갱신이다. v=0 강제·전체 모델
확대·기존 도시 일괄 이동으로 대체하지 않는다. 전체 회귀 검사는 재실행하지 않았다.
규칙 변경 승인/구현 완료로 이 진단을 해석하지 않는다. 보고서·도구·인계 기록을 함께
Git main에 커밋·푸시한다.

## 최신 작업: 건물 정면을 출입 도로로 향하게 연결 (2026-11-02)

사용자 확정: 모든 건물의 정면·주출입구는 그 건물에 접근 가능한 일반도로 쪽이다.
AGENTS.md와 construction 스킬/참조 규칙에 보존했다. 최신 구현과 남은 범위는
[건물 정면 규칙](BUILDING_FRONTAGE_KO.md)에 있다.

기존 `.agents/skills/cities-do-construction/SKILL.md`, `godot-gdscript/SKILL.md`,
`godot-gdscript-headless-testing/SKILL.md`를 적용했다. 새 외부 스킬·애셋 설치는 없다.
자체 구현은 `core/building_frontage.gd`, `core/building_views.gd`, city_model/main 연결,
`tools/export_building_models.py`, `tools/capture_building_frontage.gd`다.
기존 자체 제작 .blend 10개를 GLB로 내보냈으며 원본은 수정하지 않았다.
Blender 절차형 벽돌은 GLB 복사본에서 원래 기본색으로 근사하며 원본 PNG·셰이더는 보존한다.
외부 다운로드나 새 모델 유형이 아니므로 새 가격·수용량·경제 항목을 만들지 않았다.

이번 검사: [정면 138/138](frontage-validation/test_building_frontage.log),
[전체 16개 스크립트 통과](frontage-validation/results.json). UI 검사에서 새 helper 노드로
드러난 자식 순서 의존 접근을 명시적 controls_panel 참조로 고친 뒤 UI도 재검사했다.
[실제 화면](frontage-validation/road-facing.png)은 4방향+대각선 양쪽, GLB 알파 영역 선택을
확인했다. headless 검사와 실제 그래픽 캡처를 구분한다. 명령·로그·제한은 해당 문서에 있다.

주거 카탈로그와 프로토타입 블록에 적용했다. 별도 공원/주차 전시·절차형 utility 임시
시설까지 같은 렌더러로 바꾼 것은 아니다. 보행자·차량 출입 경로와 대도시·모바일 성능은
미검증이며 새 저장 시스템도 만들지 않았다. 향후 저장에는 front_direction/front_road_id를
포함한다. 관련 코드·GLB·규칙·검증 자료를 함께 Git main에 커밋·푸시한다.

## 최신 작업: 자동차 대비 건물 비율 실측 (2026-11-02)

사용자가 횡단보도 배치 규칙의 지속 보존을 재확인했다. 교차 도로의 가장자리 기준으로
진입로마다 횡단보도를 배치하는 규칙은 AGENTS.md / construction 스킬 /
ROAD_JUNCTIONS_KO.md에 이미 저장돼 있으며 이번에도 그대로 유지했다.

기존 `.agents/skills/cities-do-vehicles/SKILL.md`, 원본 vehicle의 단위·rig 계약을
읽고 미터 기준으로 비교했다. 원본은 https://github.com/duolahypercho/zstack 의
`74f7786e9931b9ced858a0e2df880f23e4c2430e`, MIT이며 새 설치·원본 변경은 없다.
적응 지침에 건물과의 공통 축척 확인 항목을 추가했다.

[비율 검토 보고서](ASSET_SCALE_REVIEW_KO.md), [실측 및 화면](scale-validation/)을 확인한다.
`tools/audit_asset_scale_blender.py`로 주거 10·차량 20·공원/주차 시설 8개의 원본을
읽기 전용으로 열어 측정했다. `tools/analyze_asset_scale.py`는 표시 축척과 차량 PNG
160장을 비교한다. 주거/차량 표시 축척 오차 최대 약 0.00014%, PNG 경계 차이 최대 1.96px.
`tools/capture_asset_scale.gd`는 실제 main.tscn과 렌더러로 같은 세단·버스를 배치한
1920×1000, 줌 2.2 화면 3장을 만들었다. 캡처 전용 임시 도시이며 저장 게임을 바꾸지 않는다.
재현 명령과 이번 실행 기록은 보고서 및 scale-validation의 로그에 있다.

전체 축척은 맞으며 작은 2×2 집의 본체는 실제로 약 23㎡의 작은 평면이다.
일괄 확대 대신 소형 주택의 의도 검토를 권했다. 5m 주차선은 4.85m 세단의 길이 여유가
작고 5.05m SUV에는 짧다는 점도 기록했다. 모델·축척·주차 수용량·경제 수치는 변경하지 않았다.
건축 법규/실내 동선/차량 회전 반경, 원본 vehicle 전체 제작·IoU 파이프라인은 검증하지 않았다.
제품 구현 변경이 없어 전체 게임 회귀 검사는 재실행하지 않았다. 이 기록은 과거의 검사 수치와
구분되는 이번 측정 결과다. 관련 파일과 함께 Git main에 커밋·푸시한다.

## 최신 작업: 혼합 차로 횡단보도 간격 축소 (2026-11-02 KST)

사용자는 2/4차로가 만날 때 4차로 횡단보도가 한 격자쯤 밖으로 밀린 이유를 묻고
더 가까이 모으라고 했다. 원인은 main.gd가 모든 방향에 최대 도로 기준 반경을 쓴 것이다.
`core/road_junctions.gd`에 진입로별 `crosswalk_distance()`를 두고 교차 도로의 폭과
횡단보도 반길이/작은 가장자리 간격으로 표시 위치를 계산한다.
`main.gd`의 횡단보도만 이 값을 사용하며 차량 제어 반경/예약과 사각 구획 경계는 유지했다.

기존 construction/GDScript/headless-testing 지침을 적용했고 새 스킬 설치는 없다.
교차로 **52/52**, 전체 **15개 스크립트 통과**. [최신 로그](junction-validation/).
추가 6개 검사는 혼합 차로 양 방향/같은 가장자리 간격/T자/순서 독립/회전 교차로를 확인했다.
[구획 화면](screenshots/junctions-square-zoning.png)과 실제 주행/확대 GIF·해시도 갱신했다.
현재 기준은 [교차로 문서](ROAD_JUNCTIONS_KO.md)의 최신 수정이다.
설명 문구를 게임 HUD에 추가하지 않았고 경제 CSV/단가도 변경하지 않았다.

## 최신 작업: 구획 모서리를 남기는 직각 교차로 (2026-11-02 KST)

사용자는 교차로가 구획을 잘라먹지 않도록 네모반듯하게 수정하라고 했다.
`core/road_junctions.gd`의 convex hull을 도로 폭 직사각 띠의 합집합으로 바꾸고
렌더/충돌/구획 제외가 같은 형태를 사용하게 했다. 형상은 교차로 생성 때 캐시한다.
`core/traffic_network.gd`는 회전 제어점을 접선 교점에 맞춰 줄어든 노면 안으로 조정했다.
기존 예약/통행 제어·도로 ID·경제 수치는 변경하지 않았다.

기존 construction/GDScript/headless-testing 지침을 적용했고 새 스킬 설치/원본 변경은 없다.
기존 도입 검사의 '교차로 바깥 모서리 집 거부'는 최신 사용자 요구에 맞춰
'네 모서리의 실제 road-local 2×2 건설/나중 교차 도로 추가 시 집 보존' 검사로 바꿨다.
노면 점유 거부, 직각 경계/면적, 혼합 차로의 노면 내 회전 경로 검사도 함께 확인했다.
교차로 **46/46**, 전체 **15개 스크립트 통과**. [최신 결과](junction-validation/results.json).
[구획 표시 실제 화면](screenshots/junctions-square-zoning.png)과 기존 주행/확대 GIF를
생성형 이미지 없이 Godot 뷰포트에서 다시 기록했다. `junction_demo`는 이제
`--bottom-tab=build`를 유지해 구획 상태를 직접 캡처할 수 있다.
현재 기준은 [교차로 문서의 최신 수정](ROAD_JUNCTIONS_KO.md)이며 이전 팔각 확장 포장은 재도입하지 않는다.

## 최신 작업: 실제 도로 교차로·회전 경로·통행 제어 (2026-11-02 KST)

사용자가 가로지르는 도로에 실제 교차로를 요구했다.
[현재 동작/제한/실제 영상](ROAD_JUNCTIONS_KO.md)이 기준이다.
`core/road_junctions.gd`에서 중심선 교차를 파생 구간/공유 노드로 만들고,
CityModel의 교차로 캐시·노면 충돌/구획 제외, main의 노면/횡단보도를 연결했다.
traffic_network는 직진/좌·우회전 곡선을 A*에 연결하고, traffic_simulation은
앞차 대기 순서/출구 공간/차체 후미를 고려한 교차로 단독 예약을 구현했다.
모든 도로가 현재 같은 지면이며 입체교차/신호 주기/동시 비충돌 통행은 후속이다.

기존 game-ai/GDScript/headless-testing/construction 지침을 읽어 적용했다.
경로 탐색·의사결정·이동·렌더를 분리했고 캐시된 경로와 30Hz 상태를 유지했다.
추가 외부 스킬/애드온 설치나 원본 코드 수정은 없다. 기존 원본 RoadLane/RoadLaneAgent
어댑터에 실제 회전 곡선을 연결하고 좌표 일치를 검사했다. 출처/SHA/라이선스는 아래 기록과 같다.
기존 교통 검사의 교차로 거부 항목만 새 연결 요구에 맞춰 바꾸고, 중복 도로 거부는 보존했다.

이번 실행: Godot 4.6.3 교차로 **41/41**, 교통 **43/43**, 전체 **15개 스크립트 통과**.
[최신 검사 로그](junction-validation/), [실제 주행 GIF](screenshots/junctions-running.gif),
[확대 GIF](screenshots/junctions-closeup.gif), [증거 메타데이터](screenshots/junctions-evidence.json).
`junction_demo.gd/.tscn`, `tools/build_junction_evidence.py`,
`tools/validate_junction_update.py`로 재현한다.
이미지 생성 없이 실제 뷰포트 약 18초를 기록하고 Pillow로 GIF를 만들었다.
교차로 추가 요금/경제 수치 변경은 없다. 짧은 수용 차로·무한 수요·대규모 성능·
차종별 물리 회전 반경은 검증 범위 밖이며 문서에 구체적 한계를 적었다.

## 최신 작업: 통합 불도저·구획 탭·타일 표시 조건 (2026-11-02 KST)

사용자는 건설을 구획으로 바꾸고 맨 우측 불도저 하나로 철거하며,
도로 옆 배치 타일은 도로/구획 메뉴에서만 보이라고 했다.
[현재 동작·제한·실행 화면](concepts/bottom-ui/DEMOLITION_ZONING_KO.md)을 먼저 확인한다.
기본 모드를 select로 바꾸고 표시 게이트를 추가했다. 타일 데이터는 보존한다.
하단 우측 불도저는 건물/도로/전원/전력선/수도 시설/두 관을 공통 API로 철거한다.
중복된 전력/수도 철거 버튼은 제거했고, 숨겨진 지하 망은 클릭하지 않는다.
도로 삭제 때 남은 도로의 구획 프레임이 뒤바뀌지 않도록 parcel_id를 안정화했다.

기존 construction/game-ui-ux/GDScript/headless-testing 지침을 적용했고 새 스킬 설치는 없다.
주요 변경: `main.gd`, `core/city_model.gd`, `bottom_ui_preview.gd`,
`core/power_overlay.gd`, `core/water_overlay.gd`, `tests/test_demolition.gd`.
Godot 4.6.3 철거/표시 **47/47**, 기존 하단 UI **24/24**, 전체 **14개 스크립트 통과**.
[최신 로그](bottom-ui-validation/), 실제 전력/수도/구획/1280 캡처를 보존했다.
새 경제 수치를 정한 작업이 아니므로 CSV는 변경하지 않았다. 철거 수수료/환급 엔진은 없고
도로/선은 현재 한 건설 경로 단위로 제거한다. 기본 게임은 공통 동작을 공유하지만
하단 메뉴 전체는 아직 별도 검토 장면이다. 미통합 공원·주차 전시까지 철거를 확장하지 않았다.

## 최신 작업: 시티즈 참고 하단 UI·설명 문구 제거 (2026-11-02 KST)

사용자는 Cities: Skylines를 참고하고 반경/간격 같은 게임 내 설명을 모두 지우라고 했다.
[참고 자료·적용 범위](concepts/bottom-ui/SKYLINES_REFERENCE_KO.md)가 최신 기준이다.
Steam 커뮤니티 가이드의 실제 HUD를 읽어 하단 분류/최하단 상태 구조를 확인했다.
타 게임 애셋/아이콘을 복사하지 않고 기존 자체 SVG와 우리 도시 렌더러를 사용했다.
카테고리를 가운데 작은 모음으로, 상태/시간을 최하단으로, 시설 타일을 그 위로 정리했다.
일반 게임 전력/수도 패널과 실습장의 거리·개발용 설명, 메인 상시 디버그 문단도 제거했다.
도구 이름/실제 값/실패·완료 피드백은 남겼다. 설명 삭제는 공급 규칙 변경을 뜻하지 않는다.

기존 game-ui-ux/GDScript/headless-testing과 프로젝트 construction 지침을 적용했다.
후속 담당자가 설명 문구를 HUD에 재삽입하지 않도록 AGENTS/건설 지침에 기록했다.
새 외부 스킬/런타임 설치나 경제 CSV 수정은 없다. 이미지 생성 없이 실제 Godot 캡처를 갱신했다.
Godot 4.6.3에서 하단 UI **24/24**, 전력 **41/41**, 상하수도 **80/80**,
전체 **13개 스크립트 통과**. [현재 결과](bottom-ui-validation/results.json), [로그](bottom-ui-validation/).
1920 전력/수도와 1280 화면도 다시 캡처했다. 하단 레이아웃은 아직 별도 검토 장면이며
기본 main의 전체 메뉴를 교체한 작업은 아니다. 기존 미완성 기능 범위는 앞 기록을 따른다.

## 최신 작업: 실제 게임 배경의 하단 UI 검토 장면 (2026-11-02 KST)

사용자가 가상 도시 그림 대신 우리 게임 바탕을 요청했다.
`cities_do/bottom_ui_preview.gd/.tscn`에 기존 main.gd/CityModel/카탈로그 렌더러를
사용하는 별도 검토 장면을 만들었다. 검증된 배치 API로 주거 34개·도로 6개와 실제
전력/상하수도망을 배치한다. 일반 main UI는 바꾸지 않았다.
[실제 실행 화면·동작 범위·재현](concepts/bottom-ui/ACTUAL_GAME_KO.md)이 현재 검토 기준이다.
이전 concept.png는 생성형 이미지 비교본으로 남긴다.

기존 game-ui-ux, godot-gdscript, godot-gdscript-headless-testing 지침을 적용했다.
하단 anchor/container, 실제 Button, 포커스 이웃, 선택 메뉴별 도구, 명시적 실패 집계를 사용했다.
원본 스킬 파일/출처/SHA/라이선스는 변경하지 않았다. 신규 스킬 설치는 없다.
실루엣 아이콘은 장면 안에 자체 SVG 경로로 정의해 Godot 텍스처로 표시한다.
생성형 이미지 편집 없이 실제 OpenGL 뷰포트에서 1920 전력/수도 및 1280 화면을 캡처했다.

전용 `tests/test_bottom_ui.gd` **23/23**, 기존 `tests/test_ui.gd` 통과.
[로그](bottom-ui-validation/) 보존. 1920×1080/1280×820/960×640 배치,
실제 관로 모드/오버레이 전환, 시뮬레이션 일시정지/3배속, 포커스/접힘을 검사했다.
물리 게임패드·세로 휴대폰·전체 메뉴 구현은 미검증/미완료다.
기존 모델은 이벤트형 HUD가 아니므로 자금/건물 수 변경 확인 방식은 그대로다.
인구/만족도는 가짜 수치 대신 — 표시, 시설/요금/경제 CSV의 가격은 변경하지 않았다.

## 최신 작업: 하단 통합 UI 시안·game-ui-ux 도입 (2026-11-02 KST)

사용자는 기존 실루엣 아이콘을 좋아하며 모든 아이콘을 하단에 배치한 UI 시안과
적합한 스킬 검색·도입을 요청했다. [시안/배치 계획](concepts/bottom-ui/DESIGN_KO.md),
[그림](concepts/bottom-ui/concept.png), [검색 범위·도입 기록](concepts/bottom-ui/SKILL_RESEARCH_KO.md)을 보존했다.
도시 지도는 위로 넓게 두고 8개 카테고리, 상태·자금·인구, 시간·지도·설정을 모두 하단에 모았다.
전력 도구는 선택한 메뉴 위에 얕게 펼친 상태를 그렸다. 실제 Godot UI를 바꾼 것은 아니다.

신규 `.agents/skills/game-ui-ux/SKILL.md`와 references/layout-and-flow.md를 읽어
하단 고정·가변 배치·안전 여백·포커스 및 상태별 도구 흐름의 설계 원칙을 적용했다.
원본 URL/고정 SHA/Apache-2.0/NOTICE는 아래 게임 개발 스킬 출처와 같고
새 폴더의 UPSTREAM.json에 원본 경로와 SHA-256을 저장했다.
원본 파일 4개 해시 일치 확인. frontend-design의 기존 시각 설계 지침도 참고했고,
이미지는 image_gen으로 편집 생성했다. 그림 생성 도구를 로컬 스킬로 세지 않는다.
도시 건설 전용 그림 생성 스킬을 확인했다고 주장하지 않는다. 설치한 것은 범용 게임 HUD 설계 지침이다.

1672×941 PNG를 열어 아이콘/상태의 하단 배치, 도시 지도 영역 확보, 옛 거리 표기 제거를 확인했다.
정적 시안이므로 반응형/게임패드/키보드·실제 버튼 동작은 아직 미구현/미검증이며
게임 변경이 없어 회귀 검사는 재실행하지 않았다. 이후 Godot 구현 시 현재 4.6.3에서 검증한다.

## 최신 작업: 경제 수치 통합 CSV 보관 (2026-11-02 KST)

사용자는 파일을 지금 전달할 필요 없이 저장해두라고 명확히 했다.
`docs/economy-balance/ECONOMY_BALANCE.csv` 한 파일에 재화·시작 자금·무료 구획/민간 건물,
50종 시설/노선의 건설비·유지비 제안, 상하수관 한 쌍, 실제 전기/수도 거래요금,
미정 세율/주민 사용료 및 보류 계약한도를 정리했다.
UTF-8 BOM, 한국어 9열, 141개 항목. 단위·상태·대상·현재 근거·메모를 보존했다.
미정은 빈칸이며 0이 아니다. 사용자 보관 요청 범위에 맞춰 CSV를 직접 읽는 런타임
리팩터링은 하지 않았다. 실제 코드/JSON의 현재 설정 위치는 CSV의 현재근거 열에 있다.
향후 경제 수치 편집은 이 CSV에 먼저 기록하고 적용중 항목은 코드/JSON과 동기화해 검사한다.

Python 표준 csv/json으로 원본 가격표 50종의 누락 없음, 제안 104행,
현재 전기 6/수도 9요금 일치, 중복 ID 없음, 미정 공란 및 CSV 재읽기 동일성을 확인했다.
새 스킬을 설치하지 않았고 외부 원본 지침/라이선스는 바꾸지 않았다.
프로젝트 construction 지침과 AGENTS.md에 CSV 동기화 규칙을 추가했다.
게임 코드·가격·정산 동작은 변경하지 않았으므로 기존 게임 검사를 재실행했다고 기록하지 않는다.
자세한 상태 구분은 `docs/economy-balance/README_KO.md`에 있다.

## 최신 작업: 수도 거래단가 책정·적용 (2026-11-02 KST)

사용자가 요금 책정·적용을 위임했다. [요금표/수정법](WATER_TARIFFS_KO.md),
`cities_do/core/water_tariffs.json`을 먼저 확인한다. 상수 수입/수출·하수 외부 처리의
발전도별 doth/m³ 단가를 적용했으며 주민 청구 요금·시설 공사비/유지비는 별도 미적용이다.
물량×단가, 소수 이월, 정수 자금 정산, 최적 이웃 선택과 실제 흐름 방향을 연결했다.
`city.utility_balance()`가 전기/수도 미정산액을 합산해 중복 지출을 막는다.
흐름 원의 도착과 가격/공급은 계속 독립이다.

적용 지침은 기존 construction/GDScript/headless-testing 스킬이며 새 스킬/외부 코드를 설치하지 않았다.
원본 URL·SHA·라이선스는 아래 항목과 설치 폴더를 그대로 따른다.
변경: `core/water_tariffs.json`, `core/water_grid.gd`, `core/city_model.gd`,
`core/water_overlay.gd`, `tests/test_water.gd`. 건설 스킬의 수도 단가 상태도 갱신했다.
이번 실행: `python tools/validate_water_update.py`, Godot 4.6.3에서 전용 **80/80**,
전체 **12/12 스크립트 통과**. [현재 로그](water-validation/)와 [실제 요금 화면](screenshots/water-tariffs-ui.png).
기존 GIF는 요금 도입 전 캡처이며 흐름 시연용이다. 현재 가격 상태는 새 요금 화면/문서를 따른다.
단가 JSON 수정은 게임 재시작 후 새 모델에 적용된다. 큰 시간 도약/분리 계통의 유한 예산
배분은 전 도시 최적화가 아닌 시험 정책이며 상세 한계는 요금 문서에 있다.

## 최신 작업: 상하수도망 통합 (2026-11-02 KST)

[상하수도 동작·가격/용량 제안·한계](WATER_SEWAGE_KO.md)를 읽는다.
한 번에 푸른 상수관·갈색 하수관 설치/철거, 64m/32m, 독립 공급·처리 상태,
푸른/갈색 원의 반대 흐름과 꿀렁이는 윤곽 효과를 구현했다.
원 도착·변형·표시 토글은 실제 물량과 무관하다. 부족 상수 수입, 잉여 상수 수출,
초과 하수 외부 위탁을 연결 이웃에서 처리한다. 당시 수도 단가/건설비/유지비는 미적용이었다. 이후 위 수도 요금 작업에서 거래단가를 적용했다.

이번에도 `.agents/skills/cities-do-construction/SKILL.md`,
`godot-gdscript/SKILL.md`, `godot-gdscript-headless-testing/SKILL.md`를 읽어 적용했다.
새 외부 스킬을 설치한 것이 아니며 아래 고정 SHA·출처·LICENSE·NOTICE를 그대로 보존했다.
미터 단위 그래프 재사용, 공급/표시 분리, 명시적 실패 집계를 적용했다.
전기 단가나 전력 정산을 물에 재사용하지 않았다.
변경: `core/water_{grid,flow,overlay}.gd`, `core/city_model.gd`, `main.gd`,
`water_demo.gd/.tscn`, `tests/test_water.gd`, `tools/capture_water_main.gd`,
`tools/build_water_evidence.py`, `tools/validate_water_update.py`.
건설 스킬에 현재 수도 API와 시각/실제 물량 분리 규칙을 추가했다.

이번 실행: Godot 4.6.3 상하수도 **60/60**, 전체 **12/12 스크립트 통과**.
명령 `godot --headless --path cities_do --script tests/test_water.gd`,
전체 `tests/test_*.gd` 각각 실행, 75초 제한과 종료 코드/오류 로그 검사를 적용했다.
[이번 결과](water-validation/results.json), [원본 로그](water-validation/),
[실제 게임 GIF](screenshots/water-game-running.gif), [흐름 확대](screenshots/water-flow-closeup.gif),
[일반 건설 화면](screenshots/water-main-ui.png)을 보존했다.
이번 GIF는 실제 Godot 뷰포트→Pillow이며 slack-gif-creator의 자동 파이프라인을 실행했다는 뜻이 아니다.
시설/부하/하수 80%는 시험 수치다. 수원·전원·수압·관경·오염·역류·장기 경제는 미완성이다.

## 최신 작업: 지중 전력 실제 통합 (2026-11-02)

[현재 동작·임시 수치·한계·실행법](UNDERGROUND_POWER_KO.md)을 먼저 읽는다.
64m/32m 전력망, 동시 공급, 순수 표시 흐름, 자동 수출입과 발전도별 kWh 단가를 실제 도입했다.
최신 사용자 요청으로 **거래단가 승인/적용, 계약한도 보류/미적용**이다.
발전소 외관·출력과 건물 수요는 시험값, 공사비/유지비는 승인 전이므로 미차감이다.

적용한 스킬은 `.agents/skills/cities-do-construction/SKILL.md`,
`godot-gdscript/SKILL.md`, `godot-gdscript-headless-testing/SKILL.md`다.
기존 원본 URL·고정 SHA·LICENSE/NOTICE는 아래 출처 항목과 각 폴더 그대로 보존했다.
새 외부 스킬을 추가하지 않았다. 프로젝트 construction 지침에 전력 API와 구분을 갱신했다.
공급/시간 정산/렌더 분리와 명시적 실패 집계를 실제 코드에 적용했다.
변경: `cities_do/core/power_{grid,flow,overlay}.gd`, `core/city_model.gd`,
`main.gd`, `power_demo.gd/.tscn`, `tests/test_power.gd`.

이번 실행 근거: Godot 4.6.3에서 전력 41/41, 전체 테스트 스크립트 11/11 통과.
`godot --headless --path cities_do --script tests/test_power.gd` 및 모든 tests/test_*.gd를
개별 실행했고 종료 코드와 SCRIPT ERROR/ERROR/FAIL 로그를 검사했다.
[결과/원본 로그](power-validation/results.json), [실제 GPU 화면](screenshots/power-game-export.png),
[실행 GIF](screenshots/power-game-running.gif) 보존. GIF는 실제 Godot 뷰포트→Pillow이며
slack-gif-creator 파이프라인을 이번에 재검증했다는 뜻이 아니다.
클라우드 runtime 스킬의 환경상태/네트워크 지침도 확인했다. 별도 온보딩/컨테이너 설치 작업은 하지 않았다.
인구 기반 수요, 발전소 종류별 애셋/연료, 최적 계통 배분, 장기 경제 밸런스는 후속 작업이다.

## 현재 설치 목록: 로컬 21종

아래 경로는 모두 `.agents/skills/<이름>/SKILL.md`다.
설치만 한 스킬을 실제 제작에 적용했다고 간주하지 않는다.

| 이름 | 용도 | 실제 적용·검증 상태 |
|---|---|---|
| academy-guide | Claude 학습 자료 안내 | 설치 확인. 개별 작업 실행 검증 기록 없음 |
| algorithmic-art | p5.js 생성 예술 | 설치 확인. 작품 제작 실행 미검증 |
| brand-guidelines | 브랜드 스타일 지침 | 설치 확인. 개별 적용 품질 미검증 |
| canvas-design | 정적 시각 디자인 | 2026-11-02 디자인 원칙을 지중 전력망 설명 시안에 적용. 실제 이미지는 image_gen으로 생성, Godot 캡처나 원본 자동 파이프라인 검증 아님 |
| discernment-nudge | 판단·검토 지침 | 설치 확인. 개별 적용 품질 미검증 |
| frontend-design | 웹 화면 설계 | 이전 공원 예제와 2차 지중 전력 HTML/SVG 시안에 적용. 실제 게임 UI 통합 아님 |
| internal-comms | 내부 문서 작성 | 설치 확인. 개별 적용 품질 미검증 |
| mcp-builder | MCP 서버 제작 | 설치 확인. 실제 서버/API 실행 미검증 |
| skill-creator | 스킬 작성·검사·패키징 | 이전 작업에서 메타데이터 검사·패키징 성공. 자동 평가/개선은 Claude CLI 의존 |
| slack-gif-creator | GIF 생성·검사 | 이전 작업에서 공식 도우미로 12프레임 GIF 검사 성공. 이번 주행 GIF는 Godot 캡처/Pillow 경로 |
| theme-factory | 테마 적용 | 설치 확인. 개별 작업 실행 미검증 |
| web-artifacts-builder | 웹 초기화·빌드·단일 HTML | 이전 작업에서 Vite/TypeScript/Parcel 실행 기록. 최신 의존성 보정 필요 |
| webapp-testing | Playwright 웹 테스트 | 이전 웹 검사에 더해 2차 전력 시안의 흐름/소멸/모드/모바일/동작 줄이기/JS 오류를 Chromium으로 검사 |
| cities-do-construction | 이 게임의 건설·성장·구획 | 로컬 프로젝트 지침. 기존 Godot 도시·UI·애셋·도로·구획·전시 검사에 적용 |
| cities-do-modular-facilities | 공원·직사각형 주차 시설·연결 단지 | 자체 작성. 평면 주차장 결합/내부 경계 제거/철거 분리/한 결합 메시를 69개 검사로 검증 |
| vehicle | Blender 차량 모델링·리그 | 원본 재설치. common.py의 도형·피벗 헬퍼를 차량 20종 생성기에 실제 사용 |
| cities-do-vehicles | 차량 원본 스킬의 게임용 적응 | 이번 대화에서 새로 작성. 미터 단위·좌표계·우측통행·출력·출처·검증 규약 적용 |
| game-ui-ux | 게임 HUD·메뉴·안전 영역·포커스 설계 | 하단 시안과 실제 Godot 검토 장면에 적용. 데스크톱 3해상도/입력·포커스 검사; 물리 게임패드·휴대폰 미검증 |
| game-ai | 상태·경로·이동 분리, A* | 차선 그래프/교통 상태/렌더 어댑터 분리와 경로 재사용에 적용 |
| godot-gdscript | GDScript 구현 지침 | 교통 모듈·장면·버튼 구현에 적용. 원본 4.7 예시를 현재 4.6.3에서 검증 |
| godot-gdscript-headless-testing | 명시적 종료 코드·헤드리스 검사 | 주행 검사에서 실패 집계·비정상 종료·로그 확인·시간 제한을 적용 |

Anthropic 13종의 과거 실행 근거는 [validation/RESULTS.md](../validation/RESULTS.md)다.
새 환경에서 그 13종의 런타임을 전부 재실행한 결과가 아니다. 당시 `/workspace/skill-validation`
임시 출력이 현재도 존재한다고 가정하지 않는다. 메타데이터 검사를 작업 품질 검증으로 확대하지 않는다.

## 출처·라이선스와 실제로 익힌 내용

### Anthropic 공개 스킬 13종

위 표의 academy-guide부터 webapp-testing까지다.
출처: https://github.com/anthropics/skills

고정 SHA: `ca45fc496a3436251f191354091d557da31c15b5`, Apache-2.0.
각 폴더의 LICENSE.txt 등 제공된 출처 파일을 보존한다.
TypeScript 7의 baseUrl 제거, UI 라이브러리 API, pnpm 네이티브 빌드 승인,
Parcel 리소스 처리 등 보정 기록은 validation/RESULTS.md에 있다.
Claude 로그인 없는 문서 읽기·로컬 실행 경로와 Claude CLI 전용 자동 평가를 구분한다.
docx/pdf/pptx/xlsx 같은 별도 라이선스 스킬은 설치 목록에 없다.

### CITIES_DO 프로젝트 스킬 3종

- [cities-do-construction](../.agents/skills/cities-do-construction/SKILL.md): 기존 저장소의 자체 지침.
  건설/성장 로직과 렌더 분리, 회전 부지, 난수 분리, 기존 검사 보존을 다룬다.
  별도 LICENSE 파일은 없으며 외부 라이선스를 임의로 부여하지 않는다.
  오래된 기획·임시 수치보다 최신 사용자 합의와 실제 코드 상태를 우선한다.
- [cities-do-vehicles](../.agents/skills/cities-do-vehicles/SKILL.md): 2026-11-01 재작성본.
  이전 환경의 수정본을 회수한 것이 아니다. 새 스킬을 작성했다는 사실과 원본 재설치를 구분한다.

- [cities-do-modular-facilities](../.agents/skills/cities-do-modular-facilities/SKILL.md): 이번 요청으로 자체 작성. procedural-gen/godot-tilemap은 검토한 참고 지침이며 설치하지 않았다. [제작·69개 시설 검사·한계](PARKS_PARKING_KO.md), [검색 출처](design/MODULAR_FACILITY_RESEARCH_KO.md)를 따른다. skill-creator는 작성 원칙만 참고했고 자동 에이전트 평가를 실행하지 않았다.

### vehicle: 로컬 Blender로 차량 20종

출처: https://github.com/duolahypercho/zstack/tree/74f7786e9931b9ced858a0e2df880f23e4c2430e/skills/vehicle

MIT, Copyright 2026 duolahypercho. 원본 SKILL.md·스크립트·템플릿·참고자료·LICENSE와
[UPSTREAM.json](../.agents/skills/vehicle/UPSTREAM.json)의 파일 해시를 보존한다.

실제 사용: common.py의 `empty`, `parent_keep`, `rounded_box`, `revolve`, `tube`, `tri_count`.
Blender -Y 전방/+X 왼쪽/+Z 위 → GLB +Z 전방/+X 왼쪽/+Y 위.
운전석은 +X, 버스 승객 문은 -X. 차체·바퀴 조향/회전·적재 장치 피벗을 분리했다.

구현: [생성기](../tools/build_vehicle_fleet.py), [제작 원본·재현](../assets/vehicle-fleet/README.md),
[제작 기록](../assets/vehicle-fleet/production_log.md), [결과 보고서](VEHICLE_FLEET_20_KO.md).
20개 .blend/GLB, spec, 160장 PNG와 catalog/render_manifest를 Git에 보존했다.
가상 로우폴리 설계이며 실사 레퍼런스 IoU·문 개폐·충돌 변형 전체 검증은 하지 않았다.
원본의 모든 기능을 배웠거나 통과했다고 주장하지 않는다.

### 게임 AI/GDScript/검사/UI 스킬 4종

출처: https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/19d93f97c9c1ea0f8b306e77aa81e0d3e352d3e9

Apache-2.0. 각 설치 폴더의 SKILL.md·하위 참고자료·LICENSE·NOTICE·UPSTREAM.json을 보존한다.
경로/의사결정/이동을 분리하고, AStar2D 차선 탐색과 30Hz 고정 시뮬레이션을 구현했다.
실제 구현·검증·제약은 [도로 주행 보고서](TRAFFIC_AI_KO.md)를 따른다.

## 스킬과 구분해야 할 도구·참고 코드

| 항목 | 설치·출처 | 실제 활용과 한계 |
|---|---|---|
| Godot Road Generator 0.9.5 | `cities_do/addons/road-generator/`, TheDuckCow/godot-road-generator, `7cbefde04e57a84499c5d8ba636c9cb4fd7d22c0`, MIT | 실제 RoadLane/RoadLaneAgent/RoadManager로 주행 위치 계산. 원본 코드 보존, Godot가 재생성한 21개 .import 변경은 UPSTREAM.json에 별도 기록. 스킬 자체가 아님 |
| city-traffic-sim | `third_party/city-traffic-sim/`, kristofsw/city-traffic-sim, `cd0e2b82f74851821d33d93e17b05b8d9754c84b`, MIT | 앞차 속도·차체 간격 기반 ACC 공식을 미터 단위로 적응. 전체 프로젝트 실행·통합으로 간주하지 않음 |
| Blender 4.3.2 / Godot 4.6.3 | 실행 도구 | 모델 생성/원본 열기와 게임 임포트/테스트/실제 OpenGL 캡처에 사용. 새 환경에서 설치·버전 재확인 |
| 건물 애셋 제작 | `assets/mansion-study/build_mansions.py`, `assets/residential-eight/build_residentials.py` | 로컬 Blender Python 경로가 확인됨. 외부 건물 전용 스킬을 도입했다고 지어내지 말 것. 후보 조사는 docs/asset-skills/RESEARCH_KO.md |

cloud-environment:cloud-environment-runtime과 cloud-environment-onboarding:setup은 플랫폼에서
제공되는 환경 스킬이다. Git의 로컬 21종에 포함하지 않는다. 이번 대화에서는 runtime의
네트워크·연결 진단 지침을 사용했다. setup의 과거 사용 기록이 있지만 이번에 환경 설정을
저장/게시한 것은 아니다. 새 채팅에서 제공 여부를 다시 확인하고 읽는다.

## 공원·주차 시설 후속 작업

공원 4종과 주차 시설 4종, 평면 주차장 결합 로직·전시를 새로 제작했다. Blender/GLB/PNG/생성기/시설 검사를 Git에 보존했다. 일반 도시의 시설 배치·도로 접면·주차 수요·차량 입출고 AI는 아직 연결하지 않았다. 기존 ZIP은 과거 스냅샷이며 새 제작 묶음과 최신 main을 확인한다.

## 검증 상태와 다음 작업

2026-11-02 사용자 명확화: **전력이 충분한 연결 범위에는 동시에 공급**한다.
하얀 흐름 원은 방향을 보여줄 뿐 도착을 기다려 공급하면 안 된다. 생성/도착/소멸/개수/
속도/표시 유무가 실제 공급·소비·수출입·요금에 영향을 주면 안 된다.
[전력 공급/표시 분리 규칙](ELECTRICITY_RULES_KO.md)에 확정 내용과 미래 검사 기준을 기록했다.
현재는 여전히 시안 단계이며 이 원칙이 공급 엔진으로 구현/검증됐다는 뜻이 아니다.

2026-11-02 지중 전력 시안 수정: 반경 **64m**, 접속점 간격 **32m**, 파란 선 위에
간헐적으로 이동하는 하얀 원. 내부 말단/수출 이웃 접속부에서 소멸하며 수입 방향도 표시한다.
[2차 독립 시안](concepts/underground-power-v2/DESIGN_KO.md)과 GIF/HTML/검사 스크립트를 Git에 보존한다.
frontend-design/webapp-testing을 실제 적용해 브라우저 동작을 검사했다. 게임에는 도입하지 않았고
발전/공급/가격 밸런스도 바꾸지 않았다. 아래 1차의 16m/8m 가정은 이번 시각 규칙으로 대체된다.


2026-11-02 사용자가 지중 전력망을 요청했으나 **바로 도입하지 말고 예시부터 보자고 명시**했다.
[시안 PNG·가정](concepts/underground-power/DESIGN_KO.md)과
[kWh 수입/수출 가격 제안](ELECTRICITY_TARIFF_PROPOSAL_KO.md)을 Git에 보존했다.
발전소의 파란 원 시작점, 8m 간격 지중 공급점, 깊이 미지정·설비 중첩 허용,
종단 시설 불필요, 이웃 전력 부족/잉여 교류가 사용자 요청이다.
16m는 시안에서 반경으로 가정했으며 지름 여부는 아직 미확정이다.
단가/초기 거래 상한은 모두 검토 대기이며 실제 전력 건설·공급·교역 코드에 적용하지 않았다.
시안은 생성형 이미지이며 실제 캡처·정밀 축척도와 구분한다. 이미지 생성 도구 자체를
로컬에 설치된 스킬로 세지 않는다. 게임 소스 미변경이므로 기존 검사를 재실행하지 않았다.

2026-11-02 [시설 용량·생산·처리량 제안](CAPACITY_PROPOSALS_KO.md)을 추가했다.
가격과 함께 검토 대기이며 실제 경제/공급/입주 계산에 미적용이다. 급수탑 저장과 생산,
재활용/소각 잔재, 직렬 네트워크 병목을 구분했고 주민 500명 예시의 산술만 확인했다.
기존 주차 모델의 4/8/16/16면은 바꾸지 않았다. 새 애셋에는 가격과 용량·자체 소비·단위를
함께 제안하도록 AGENTS.md에 기록했다. 승인 전 임의의 밸런스 수치로 구현하지 않는다.

2026-11-02 가격 논의: 주거/상업/공업 구획은 무료, 드래그 지정 후 자동 신축이 확정 설계다.
현재 수동 배치 프로토타입을 이 기능의 완성으로 간주하지 않는다.
[가격 제안 1차](PRICE_PROPOSALS_KO.md)는 검토 대기이며 차감 코드에 적용하지 않았다.
앞으로 새 애셋마다 건설비·유지비·근거를 추론해 사용자에게 제시하고 승인 상태를 기록한다.

2026-11-02 재화 규칙: **doth(도쓰)**, 기본 난이도 시작 자금 **50,000 doth**.
`core/economy_config.gd`와 도시 자금 상태·화면 표시·초기화에 적용했다.
[확정 범위](CURRENCY_RULES_KO.md)와 [이번 검사 결과](currency-validation/results.json)를 확인한다.
건설비·유지비·세금·무역 가격은 아직 미정이며 임의로 차감/지급하지 않는다.

2026-11-02에는 기존 cities-do-construction 지침을 적용해
[네 이웃 마을 교류 규칙](REGIONAL_EXCHANGE_RULES_KO.md)을 기록하고 경계 접속 상태를 구현했다.
`region_neighbors.json`의 변별 발전 수준 배치는 임시이며 수치화한 경제 효과는 없다.
도로 데이터 자동 판정, 나머지 다섯 시설의 등록/삭제 API, 독립 채널과 마지막 연결 해제를
검증했다. [새 지역 연결 검사 38/38](region-validation/test_regional_exchange.log),
[회귀 검사 결과](region-validation/results.json)를 참고한다. 이는 아직 철도·전력·상하수도
건설 UI나 실제 공급·교역이 아니며, 다음 담당자가 경계 접속과 서비스 공급을 혼동하지 않게 한다.

2026-11-01의 실제 저장 결과: [8종 검사 모두 통과](traffic-validation/results.json),
[주행 43/43](traffic-validation/test_traffic.log), [차량 외형 156/156](traffic-validation/test_vehicles.log).
원본 .blend 열기·PNG 160장 검사와 실제 주행 GIF도 해당 제작/주행 보고서에 있다.
이 수치는 이후 수정본이나 새 환경을 자동으로 검증한 결과가 아니다.

새 세션에서는 리소스를 임포트하고 관련 검사를 다시 실행한다.

```sh
godot --headless --editor --import --path cities_do --quit
godot --headless --path cities_do --script tests/test_traffic.gd
godot --headless --path cities_do --script tests/test_vehicles.gd
```

사용자와 마지막으로 확인한 미완료 사항:

- 원형 시험장의 원 안쪽이 전부 아스팔트로 채워지는 표시 문제. **아직 수정하지 않았다.**
  최종 의도는 도로 띠만 아스팔트, 내부는 지형/건설 공간이다.
- 교차로 전체 제어·안전한 차선 변경·합류·통근/물류/버스 노선·대형 도시 성능은 미완료.
- 이전 환경의 후속 건물 애셋·도로 수정 어댑터는 미회수. 원본 Road Generator 재설치와
  이전 C2 어댑터 복구를 혼동하지 않는다. [최초 인계문](recovery/ORIGINAL_HANDOFF_KO.txt) 참고.

현재 결과는 [GitHub 자료 안내](GITHUB_DOWNLOADS_KO.md)에서 확인한다.
ZIP은 특정 커밋의 스냅샷이며 이후 인계장 변경이 자동 반영되지 않는다. 최신 내용은 Git main이다.
개인 토큰·인증 헤더는 기록하지 않는다. GitHub 인증 실패 시 완료/미전송 범위를 나눠 보고한다.

## 앞으로 갱신할 양식

스킬/도구를 새로 도입·사용·수정·검증할 때 같은 작업의 커밋에 아래 내용을 추가한다.

1. 날짜, 정확한 이름, 로컬 경로, 스킬/애드온/참고 코드 구분.
2. 원본 URL·고정 SHA·LICENSE/NOTICE, 재설치인지 자체 재작성인지.
3. 실제로 읽고 적용한 기능, 변경한 구현/애셋 파일과 재현 명령.
4. 실행한 검사와 결과 파일, 상속한 과거 기록과 새 실행 결과의 구분.
5. 실행하지 않은 기능·한계·다음 담당자가 이어갈 작업.
6. Git 커밋·푸시 상태. 최종 사용자 안내에는 GitHub 링크 사용.

원본 지침을 임의로 수정해 검증 범위를 넓혀 적지 않는다. 목록을 갱신하고도
스킬 파일·보조 스크립트·라이선스를 Git에서 누락하지 않도록 실제 파일을 대조한다.

## 2026-11-14 고정 월드 렌더 캐시
- 기존 로컬 스킬 `godot-windows-validation`, `requesting-code-review` 적용(MIT 설치 사본; 외부 의존성 도입·업스트림 재설치 없음). 검토는 자체 검토이며 독립 승인으로 표시하지 않는다.
- `cities_do/core/cached_world_renderer.gd`·`main.gd`: 고정 월드 층, 묶은 격자·도색, 건물/차량 공통 y-sort. 도로 미리보기 캐시·닫힌 수도 탭의 보존 캔버스 변환을 적용했다. 시계·시뮬레이션 주기는 변경하지 않았다.
- `tools/capture_perf_cadence.gd`: 같은 정지 도시(도로6/건물24/차량24), 실제 1920×1080 GL, VSync off, 1초 준비+4초 측정. 전후 상태·PNG 6장·최종 로그는 `docs/perf-render-sim-cadence/`에 있다.
- 새 실행: 관련 9개 검사 349/349(실제 그래픽 입력79 포함). 기존 도로 폭과 어긋난 전력/차량·수도 UI fixture만 현재 규칙에 맞췄으며 모델 규칙을 바꾸지 않았다. 전체 회귀·패키지 내보내기는 미실행.
- FPS 기본71.659→202.748 / 구획8.865→46.424 / 줌 아웃8.976→88.550. 건물 가림·위치 유지; 줌 아웃 격자선 생략과 묶음 AA 미세차이는 의도된 차이다. 로컬 `perf/render-sim-cadence` 전용, main 병합·push 없음.

### 2026-11-14 실화면 피드백: 덧씌우기·자투리 잔디띠
- 기존 `systematic-debugging`·TDD·`godot-windows-validation` 적용. 기존 교차로 안에서 잘린 새 꼬리의 면 겹침을 재현·수정하고, 순수 표시용 `roadside_verges.gd`를 고정 층에 연결했다. 외부 도입·원본 애셋 변경 없음.
- 새 관련 검사177/177(실제 입력34 포함), 요청한 실제 PNG2장과 최종 로그: `docs/road-overlay-verge-validation/`. 도로·구획 데이터 불변, 1°/다른 차로 거부·새 교차로 간격 유지. 검토는 자체 검토. 갱신 주기③은 이 작업에서 변경하지 않았고 main 병합·push 없음.
- 추가 피드백③: 공유 원점이 아니라 시공 레코드 말단별 부분 칸 절삭이 원인이었다. `road_grid_snap.gd`·`city_model.gd`에서 실제 동일 폭 중심선 지지를 합산하고 기존 소유권 뒤에 온전한 누락 열만 보충했다. 기존 건물·지정 구역 보존, 철거 틈 미복구.
- 새 최종 관련11개338/338. 실제 입력의 연장 전후 보존·한 번/분할 시공1008칸 동등과 `extended-grid-1920.png` 추가 확인. 앞 두 PNG도 현재 코드에서 재검증했고 바이트가 동일했다. 구형 길이 검사 UI 기대만 승인된 구간 철거로 수정; 시뮬레이션 주기·경제·원본 애셋·main/push는 변경하지 않았다.

### 구획 메시화·인구 틱 측정 — 우선순위 변경 후 현재 결과
- 기설치 TDD·`godot-windows-validation`·`requesting-code-review` 적용(자체 검토, 외부 설치/출처·라이선스 변경 없음). 로컬 Godot 검증 스킬에 색표/정적 LOD 리소스와 중첩 시간 측정 절차를 보완했다. 승인 문서·기존 mistake 변경은 첫 문서 커밋 `ce84aac`에 보존했다.
- `core/zoning_mesh_renderer.gd`는 원래 parcel/frame을 읽어 블록별 MeshInstance2D와 두 정적 ArrayMesh를 만든다. 셀 번호 UV+RGBAF 색표, 줄인 셀과 틈 면, 기존 0.4 LOD·색/알파·잔디띠 유지. 칠하기는 같은 ImageTexture만 갱신하며, 동일 부모 transform의 반복 대입도 생략한다.
- 새 관련 검사116/116(격자 캐시만 바뀌고 도로가 그대로인 무효화 회귀 포함). `tools/capture_zoning_mesh_perf.gd`: 도로6/건물24/정지 차량24·1376칸·1920×1080 GL/VSync off·1초 준비+4초. 체크아웃 변경 없이 원본 `2ea4105` 렌더를 Git에서 읽어 연속 재생했다. 다만 다른 게임의 CPU/GPU 경합과 부하 변동이 확인되어 무부하 FPS 확정은 보류한다. 마지막 잠정 FPS 기본141.77→93.20 / 구획38.86→93.41 / 줌 아웃67.96→106.47; 실제 100칸 드래그 최대85.770→28.672ms, 메시 재생성 없음. 기본/줌 아웃 PNG는 픽셀 동일, 구획·칠하기는 기존 선 대신 틈 표현 차이. 사용자 게임은 종료하지 않았다. 최종 상태·로그·PNG는 `docs/zoning-mesh-validation/`.
- `tools/measure_population_tick.gd`는 생산 코드를 수정하지 않는 측정용 subclass다. 실제 지정32칸·직업 매칭 준비 후 advance_society(2) 1틱: 0/240/1000명 1.174/189.267/3391.226ms. 240/1000명은 demand 64회가 개발 시간 대부분이며 sync는 중첩 매칭을 제외해 기록했다(`population-tick.json`). 성장/인구/utility/주기③ 수정·4~6 작업·전체 회귀·main 병합/push는 하지 않았고 미커밋 depth 테스트는 보존했다.

### 7번 인구 계산 최적화 — 28ebcc7 후속
- 기존 TDD/Godot 검증/자체 코드검토 절차를 적용했다(추가 설치·출처/라이선스 변경 없음). `population.gd`·`city_model.gd`: 틱 범위 수요 캐시, 동기화 중 준비한 집계 재사용, 건물별 이전 정원 스냅샷과 증분 갱신, 집별 가구/학력별 빈 직장 색인. 전체 매칭은 틱당1회이며 기존 실업자를 이주민보다 먼저 처리하는 원래 배정 순서를 보존했다. 캐시 내 건물 변경은 전체 수요를 다시 계산하지 않는다. 시계·성장/utility 주기③·정책 수치는 변경하지 않았다.
- 새 핵심 검사136/136(캐시78·기존 인구52·동일성6). 원본28ebcc7 코드를 UTF-8 텍스트로 고정한 비교에서 두 시드 각각3게임일/5400틱의 모든 건물·주민·가구·일자리·인구 RNG 상태가 일치했다. 8단계 신축을 한 번에 진행해도 수요 소진 후 과잉 건설하지 않음을 확인했다. 기존 인구 UI 검사만 오래된 preview 대신 main+유효 부지 fixture로 바꿨다. 별도 lot_rules는81/84·8×8 fixture 스크립트 오류이며 원본 모델 재생에서도 동일하므로 이번 범위에서 수정하지 않았다.
- `tools/measure_population_optimized.gd`: 0/240/1000/5000명 동일 fixture 1틱(ms) 0.543→0.536 /190.179→1.421 /3108.893→5.773 /79232.133→30.022. 5000명16ms 목표는 미달: 동기화13.334ms·전체 매칭13.114ms가 남아 있다. demand64회는 최초 집계1회로, 매칭은2회(0명 신축은3회)에서1회로 줄었다.
- `tools/validate_population_live.gd`: 실제1920×1080 GL/VSync off, 합법적 주택60채·240명·1x로30.001초 WASD 이동. 최대63.317ms(19.342초의 단발1회), p99 6.251ms, 사회 갱신 최대2.711ms; 나머지 순간 정지의 세부 원인은 미확정이다. 정지된 같은24건물 기본 화면의 원본2ea4105→메시28ebcc7은238.64→233.58FPS로 이전141→93급락은 재현되지 않았다. 요청되지 않은 PNG는 만들지 않았다. 최종 로그/상태는 `docs/population-optimization-validation/`; 미커밋 depth 테스트·타인 변경 보존, main/push 없음.

### 승인 순서 1: C# 이전 전 부지 테스트 기준선 정리
- 기설치 TDD/Godot 검증 절차 적용, 외부 도입·라이선스 변경 없음. `test_lot_rules.gd`·`test_zoning_depth_four.gd`의 도로 중심 간격이 옛 폭을 가정해 실제 빈 땅이 8칸이 아니었고 정수 authored 부지와 반 칸 phase도 달랐다. 실제 보도 포함 폭으로 도로 중심 좌표를 계산해 기존 4+4 구획·8×8 성공 fixture만 바로잡았다. 부지/성장/인구 생산 코드와 기대 정책은 변경하지 않았다.
- 새 실행 부지86/86·깊이52/52, 합138/138; 과거 fixture 스크립트 오류와 3실패 제거. 음성·원본·캡처·전체 회귀·main/push 없음. 최종 로그 `docs/pre-csharp-test-baseline/`. 기존 인구136/136·3일 동일성 근거는 생산 코드가 같아 재실행하지 않았다.
- 승인된 성능 메모의 다음1~7 순서·30만/C# 결정 및 MAP_SIZE/VEHICLE_SPAWN_DESPAWN 수정 원문을 이 단계 첫 커밋에 함께 보존한다. 미커밋 depth 테스트는 다음2단계용으로 남겼으며 GDScript 5000명 미세 최적화와 C# 설치는 하지 않았다.

### 승인 순서 2: 유지형 건물·공공 주차장 가림 순서
- 기설치 TDD/Godot 검증 적용, 자체 검토·외부 설치 없음. painter_order는 옳았으나 0.0001 Y 차이가 엔진에서 근사 동률일 때 늦게 만든 뒤 건물이 위로 그려졌다. `cached_world_renderer.gd`에서 캐시 정렬 시 sibling 순서만 painter 순서로 맞췄다. 공통 y_sort·차량 좌표·건물 그림 위치·원본/배치 데이터는 유지한다.
- 보존된 `test_retained_depth_order.gd`를 2×2/4×4/8×8·4방향 및 평면 주차장/창고4방향으로 확장했다. 새 실행 retained32·시설16·캐시/차량26=74/74. 원래의 '근사 Y가 반드시 달라야 한다' 구현 가정 대신 실제 엔진의 sibling 동률 처리 결과를 검사한다.
- `tools/validate_retained_depth_native.gd`: 실제 1920×1080 GL 자산 렌더의 겹침 불투명19픽셀 앞 건물 일치0→19, 뒤 건물 일치19→0. 전후4PNG·상태·최종 로그는 `docs/retained-depth-validation/`. 크기/표시 배율을 바꾸거나 주차장을 강제로 지면 층에 보내지 않았다. 전체 회귀·main/push 없음.

### 승인 순서 3: 경계 도로 화살표·주차장 앞 진입 포장
- 기존 TDD/Godot 검증·자체 검토 적용, 외부 설치 없음. 격자 끝점이 경계 안쪽 반 칸에서 멈추던 경우를 재현했다. 기존 접속점·공유 격자는 유지하고 새 말단만 도로 방향으로 최대 1셀 안의 실제 경계에 붙인다. 표시 조건을 완화해 가짜 연결을 만들지 않는다.
- `entrance_accessways.gd`: 원본 Blender를 읽기만 해 확인한 주차장4종의 앞 연석 틈/입구 캐노피 폭만 포장한다. 실제 부지·가격·구획 소유권은 불변이고 다른 띠는 잔디 유지. 차량 통행 폭/새 진입 규칙이 아닌 표시용이며 입구 정보 없는 건물은 임의 포장하지 않는다. 도로/부지 변경 때만 고정 월드 층을 갱신한다.
- 이전 턴 최종 관련6검사193/193과 실제 입력·1920×1080 GL 근거를 코드 변경 없이 재사용했다. 경계 x=100 정확 접속·화살표 방향 표본2개·보이는 포장2곳·부지 위치 불변, `docs/boundary-accessway-validation/`. 이번 재개에서는 diff/최종 로그를 확인하고 미커밋분을 정리한다. C#·성장75묶음·전체 회귀·main/push 없음.

### 승인 순서 4: 전기·수도 48게임초 계산, 24게임초 위상 차
- 기설치 TDD/Godot 검증·자체 검토 적용. `utility_cadence.gd`는 소비자/망/공급 계산만 48게임초마다 수행하고 수도 첫 계산은 24게임초다. 시설·출력/용량·선·관·건물 변경은 dirty로 두며 기존 deadline을 앞당기지 않는다. main은 이미 배속·정지를 적용한 delta를 전달한다. 명시적 진단 API power_state/water_state와 직접 계량 API는 유지하되 플레이 중 조회/철거/탭 refresh에서는 강제 계산하지 않는다.
- 고정 주기 사이에도 캐시된 계통의 거래율을 매 프레임 적분한다. 원래 전기→수도 가용 잔액 우선순위, 각 단가·소수 이월·잔액 제한을 보존한다. 변경된 연결/수요는 승인된 다음 계산 시점부터 공급과 계량에 함께 반영한다. 입출력 변화의 지연 자체를 예전 즉시 반영과 같다고 주장하지 않는다. 오버레이 수치도 계산 snapshot/generation을 따른다.
- 최종 관련 cadence26·전기41·수도80·표시53=200/200. 수입/수출 각각1게임일의 매 프레임 계산과 총액·kWh/m³ 동등, 30/60 FPS 잔액 고갈 우선순위·2배속·정지·숫자 latch 확인. `test_water.gd`/수도 실습장의 옛 도로 폭 fixture 실패는 5e3b7a0에서도 재현했고 부지/시설 좌표를 유지한 채 도로 중심만 44→44.5, 38→38.5로 맞췄다.
- 실제 뷰포트 마우스 드래그로 전력선 설치 후 즉시 계산하지 않고 48.39804게임초에 동시 공급됨을 확인했다(프레임 경계 오차 포함). 최종 로그 `docs/utility-cadence-validation/`. 도시 교체 시 같은 generation 번호로 예전 숫자가 남는 경우를 추가 RED로 재현하고 도시 ID도 캐시 키에 넣었다(추가 cadence26·표시53 새 실행, 나머지 기존 통과 근거 재사용). 캡처0, C#·성장75묶음·전체 회귀·main/push 없음.

### 승인 순서 5: 240명 단발 63ms — 진단 자료, 원인 미확정
- 기설치 systematic-debugging/Godot 검증·자체 검토 적용, 로컬 검증 스킬에 프레임 정렬·미재현 보고/계량 캐시 절차를 보완했다. `tools/trace_population_frame_spike.gd`만 테스트용 subclass로 사회/인구/일자리/수요/utility/월드 동기화/그리기/키보드 구간을 계측한다. process_frame 시작부터 다음 시작까지의 wall과 그 안의 구간을 같은 프레임에 묶었으며 중첩 구간을 합산하지 않는다. 생산 코드에 추측성 지연 수정은 넣지 않았다.
- 측정 생산본 fa04104, 실제1920×1080 GL/VSync off·동일 시드/60주택/240명·45초 WASD: 캐시 방식15,483프레임 최대17.473ms/p99 4.442ms, 비교용 기존 utility 매 프레임 호출만 재생10,214프레임 최대16.842ms/p99 6.588ms. 전체 과거 리비전 재생이 아니다. 현재 방식 최대 프레임의 계측 스크립트 구간 합0.227ms(사회0.010ms 포함), 남은17.246ms는 미귀속이며 GPU/OS/다른 엔진 구간 중 하나라고 확정하지 않는다. 인구 advance 구간 최대2.045ms. 차량 시뮬레이션은 실행되지 않았고 차량0이다.
- 두 실행 모두 원래63.317ms 미재현으로 원래 지연을 인구/화면 어느 쪽으로도 확정할 수 없다. 5번은 미해결로 남기며 재발 프레임의 추적이 필요하다. 최종 원시 프레임·로그·집계는 `docs/frame-spike-validation/`; 기본 trace는 renderer setup 보조 항목을 추가하기 전 결과를 그대로 보존했고 비교 trace에만 그 보조 값이 있다. 이후 도시 교체 숫자 캐시 보완4f0e4e3은 단일 도시 측정과 별도다. 추가 캡처0, C# 착수/설치·성장75묶음·main/push 없음.

### 승인된 C# 이전 1: D: 도구 설치·실행 환경
- 사용자 승인 후 Godot4.6.3 mono·SDK10.0.404의 공식 ZIP을 D:/tools/downloads에 받고 공식 SHA256/SHA512를 검증했다. 압축 해제 실제 바이트 Godot259057362·SDK812144112. 실행파일은 `D:/tools/godot-dotnet/Godot_v4.6.3-stable_mono_win64/Godot_v4.6.3-stable_mono_win64_console.exe`, `D:/tools/dotnet/dotnet.exe`.
- `tools/dotnet_env.py`·`run_dotnet.py`: DOTNET_ROOT/CLI_HOME, NuGet·HTTP·plugin 캐시, APPDATA/LOCALAPPDATA·TEMP/TMP를 자식 프로세스에서만 D:로 지정한다. 전역 PATH/프로그램 설정 변경 없음. 새 Godot 옆 `_sc_`와 D: editor_data 실제 생성 확인; C: 추가 설치 없이 기존 VC++ 사용. `install_approved_dotnet.py`는 승인한 두 ZIP만 설치하고 기존 비어 있지 않은 경로는 덮어쓰지 않는다.
- 실제 SDK10.0.404/MSBuild18.9.15·런타임10.0.15·Godot4.6.3.mono 버전 조회, D:의 net10.0 콘솔 빌드/실행, 별도 빈 검증 프로젝트의 에디터 초기화 통과. 최종 로그 `docs/dotnet-installation-validation/`. 기존 C: NuGet 사용자 설정은 생성되지 않았고 주 프로젝트 소스/임포트는 이 단계에서 변경하지 않았다. 기존 로컬 Godot 검증 스킬 적용, 도구 자체 작성; 외부 스킬 추가 없음.
- 사용자 승인 HAPPINESS_KO 확정 원문·mistake M-009 재발3 원문을 첫 설치 커밋에 함께 보존한다. 최신 순서는 현행 규칙 그대로 C# 이전·정확 동일성 검증 후 별도 행복도14요소+성장75 연결이며, 이전 계획의 행복도 입력 미정 판단은 이 확정 지시로 대체됐다. 전체 회귀·캡처·main/push 없음.

### 승인된 C# 이전 2: .NET 프로젝트·언어 간 브리지
- `CitiesDo.csproj/.sln`, SDK10.0.404 `global.json`, Godot4.6.3 로컬 NuGet feed·D: 패키지 폴더를 고정했다. net10.0 빌드 경고0/오류0, 산출물은 주 프로젝트 `.godot/mono/temp/` 아래다. 프로젝트의 C# feature/assembly만 의미상 추가하고 이전 에디터 자동 서식 미커밋분은 별도로 보존한다.
- `PopulationCore.cs` RefCounted를 실제 GDScript에서 생성·호출하고 native Godot RNG20회 값/상태까지 일치하는22/22를 확인했다. 아직 인구 계산을 이 브리지로 전환하지 않았고 현행 성장/화면/데이터는 그대로다. 최종 로그 `docs/csharp-bridge-validation/`. C: NuGet 설정 생성 없음, Godot managed 패키지4종 모두 D:에서 복원, 추가 설치/캡처/main/push 없음.

### 승인된 C# 이전 3: 현행 인구 코어 이전·동일성·실행 검증
- PopulationState/PopulationCore가 인구·가구·일자리·수요를 소유하며 population.gd는 어댑터다. native Godot RNG와 원래 고용 순서·현행 성장 규칙을 보존한다. 건물은 PackedInt64Array로 일괄 전달하고 캐시 수요 조회에는 재포장하지 않는다. 기존 가변 dictionary fixture는 명시적 호환 뷰로 지원하되 HUD는 단일 직장 조회로 전체 인구 복제를 켜지 않는다. 기존 Godot/TDD·자체 검토 적용, 새 설치 없음.
- 새 실행: 브리지22·어댑터5·캐시78·인구52·3일동일성6·부지86·깊이52 통과, 빌드 경고/오류0. e3a7c84 인구/모델 UTF-8 동결 참조와 시드42/20261114 각각5400틱의 건물·주민·가구·직업·인구 RNG가 정확히 같았다. pre-csharp-test-baseline은 불변이며 승인 행복도/mistake 원문은 이미8a0893a에 포함됐다.
- 동일 fixture 새 5회 중앙값 GD→C#(ms), 0명0.659→0.681 /240명1.846→0.988 /1000명7.155→1.413 /5000명36.880→4.273. 20쌍의 최종 상태도 정확 일치. setup/JIT 제외, 실제 advance_society(2) 전체·개발 포함, 지역 컴퓨터 측정이며 모든 부하 조건의 보장은 아니다.
- 실제1920×1080 GL: 240명·주택60+상점1, 마우스 직장 선택/고용 패널·30초 WASD 확인. 5166프레임, 이동4760, 720.225게임초, 사회 최대2.569ms(프레임 최대44.377/p99 11.346ms는 별도). 최종 근거 docs/csharp-population-validation/. 캡처0·현행 성장 유지·main/push 없음. 다음은 별도 행복도/성장 연결이며 미확정 거리·초기값·정원 배정은 임의 결정하지 않는다.

### 승인된 행복도·자동 성장 연결
- `HappinessCore`/`happiness.gd`가 실제 managed 주민·종사자 집계, 14요소(기본 별도), 도로 최단 거리·일별 정원 배정·공원 선분 완충·일별 ±5와 ID%75의 75목록 판정을 연결한다. 신규 첫 목표값으로 시작하며 무급수/무전력은0, 50/60/70/80을 연속 하루 유지한 건물만 기존 단일 공간 검증 `_upgrade`를 호출한다. 실패 시 부지/이웃을 강제 변경하지 않는다. 주거/직장 구성원을 기준으로 집계하며 학교는 6~12/12~18/18~20/20~22세 구간(기존 교육 완료 연령 설정)을 사용한다.
- 임시 생필품+10·출퇴근/쓰레기/세금0과 소방 사건→건물100 계수는 happiness_config.json. 의료는 등록된 일일 외래 정원, 경찰은 population_capacity, 소방은 simultaneous_incidents×설정값, 학교는 students를 사용하며 등록 CSV/가격/원본은 불변이다. HAPPINESS_KO 마지막 사용자 확정 절을 그대로 포함한다. 내부 수동 연쇄 API와 새로운 자동 성장을 구분하도록 construction 스킬/성장 문서를 갱신했다.
- 새 관련 검증은 최종 logs의 개별 RESULT 기준이다. 요소·거리 경계·정원·연속 시간·전체 단계·무공급65, 실제 managed 연령/고용과 생산 연결12, 기존 인구52·캐시78·부지86·깊이52·utility26 통과. 기존 인구 시간 fixture의 누락 x/y만 보충했다. 포트 동등성 oracle은 새 정책을 명시적으로 끈 모드로 분리했으며 두 시드 3일6도 다시 통과(새 행복도 정책 동등성 주장 아님).
- 실제 GL 시나리오는 같은 고용/공급 조건의 세 구역에 합법적 시설을 배치하고 기존 전력·급수·하수 엔진을 통과시켜 4게임일 자동 진행했다. 노동 학력 부족을 비교 변수에서 제외하도록 시나리오에만 동일한 이주 학력 프로필을 지정했으며 운영 규칙은 변경하지 않았다. 무시설/시설/시설+공원 완충의 목표40/70/80·레벨1/4/5·오염−10/−10/−5를 실제 확인했다. 요청한 캡처1장 `docs/happiness-validation/facilities-park-buffer-1920.png`(1920×1080), 최종 로그/상태 같은 폴더. 자체 검토, 전체 회귀·30만 명 성능 검증·main/push 없음.

### 지도 시설 이름 제거·하단 도시 행복도 연결
- 겹친 작은 이름은 검증용 영어 설명이 아니라 실제 power_overlay/water_overlay의 탭 닫힘 검사 전 draw_string 호출이었다. 발전소·취수장·하수처리장의 해당 이름만 제거하고 기존 시설 도형·탭/공급/선·관은 유지한다.
- HappinessCore는 주거 건물의 실제 행복도에 주민 수를 곱한 도시 평균을 같은 시뮬레이션 tick에서 캐시한다. 사업장 중복 인원은 제외하고 주민0/미계산은 null이다. GD 어댑터가 정수로 반올림해 발행하고, bottom_ui의 기존 웃는 얼굴/HappinessValue가 이벤트 snapshot 변경 때만 숫자 또는 —로 갱신한다. 매 프레임 집계·UI 레이아웃 변경 없음.
- 새 관련 HUD/지도이름13·행복도65·생산연결12·HUD v2 72·utility표시53 통과. 실제1920×1080에서 주민12·행복도63과 이름 없는 시설 묶음을 확인했다. 캡처1장 `docs/happiness-hud-validation/resident-happiness-1920.png`, 최종 로그/상태 같은 폴더. FPS·프레임 시간·헤드리스 틱 비용 측정은 하지 않았다(사용자 측정 금지 준수).
- 기존 Godot/TDD·자체 검토와 HUD 스킬의 생산자 캐시 원칙 적용. transit worktree/브랜치·ASSET_REQUEST_TRANSIT_KO.md·타인 변경·원본/경제 데이터는 건드리지 않으며 전체 회귀·main/push 없음.

### 규모 최적화 1 — 공간 후보 색인
- 600m 격자에 공장·주거·대형 오염원·공원 polygon bounds와 도로 anchor 투영점을 색인한다. 공원/서비스는 중심점이 아닌 실제 기존 도로 투영점으로 broad phase를 구성해, 멀리 떨어진 lot centres라도 같은 도로 위치로 투영되는 기존 fixture 결과를 보존한다. 최종 거리/선분/정원 정렬은 기존과 같다. 비음수 오염 합계는 기존 상한15에 도달하면만 조기 종료한다.
- a3a945c 행복도 원본을 이름만 바꾼 테스트 oracle로 동결하고, 음수 셀/경계·원거리 road anchor·다중 셀 공원·도로 변경·시설/건물 제거/단계/주민/공급 변경의 Tick 전체 반환 및 Preview를 비교했다. 격리된 D:/tools/validation/SpatialCorrectness에서 빌드0경고0오류, 관련362/362 정확 일치. 생산 인구 증분 작업과 분리해 oracle population도 a3a945c를 사용했다. 최종 3일/성장 시나리오·전후 규모 측정은 후속 단계에서 수행한다.

### 규모 최적화 2 — 목표 캐시·인구 증분
- 목표값은 실제 점수 입력 record가 바뀔 때만 재평가하며 정적 오염/공원은 기하 변화의 주변만 무효화한다. 도로 topology는 공원 접근성에 비국소 영향이 있어 해당 park cache를 보수적으로 무효화한다. 서비스 정원 재배정의 거리/ID 순서와 일별 시점, 매일 ±5/이웃1, 성장 연속 시간은 보존한다.
- 인구 정원/직장 record와 가구 색인은 틱 사이에 유지하며 변경된 slots만 조정한다. 주민 역할 집계는 출생/이주/이사/고용/연령 경계에서 증감하고 import/config 변경 때 재구축한다. 매칭 우선순위/RNG·수요식은 불변이다. 전체 MatchJobs 검증 경계는 정확성을 위해 유지한다.
- 새 집계16·동적 GD 원본 대조206, 인구 캐시78·두 시드 각3일6·행복도65·생산통합12·HUD13·공간/캐시 원본 대조11165 모두 정상 종료. 두 시드 행복도 원본 Tick도 각5400회/3일 정확 일치. 실제 공급/합법적 시설 시나리오를 헤드리스 4일 진행해 목표40/70/80→레벨1/4/5·오염−10/−10/−5 유지. 요청 없는 캡처는 하지 않았다.
- 직접 생성한 C# fixture와 동적 GDScript oracle을 한 프로세스에서 혼합한 새 테스트는 종료 중 native finalizer 오류가 발생했다. 두 독립 검증을 별도 테스트 프로세스로 분리한 최종 집계/대조는 각각 정상 exit0이다. 이 혼합 harness 종료 문제를 생산 알고리즘 오류로 단정하지 않으며 실패 로그는 보존하지 않는다. 전후 성능 최종본은 다음 측정 단계에서 확정한다.

### 규모 최적화 3 — 읽기 전용 묶음 병렬화
- 증분 단계의 30만 명 최초 순회 묶음138.90ms가16ms를 넘어, 128건 이상 묶음은 최대8 worker로 분산한다. lazy 도로 route는 fan-out 전 확정하며 worker는 월드/상태/캐시를 읽기만 하고 각각 독립 결과를 만든다. join 후 원래 bucket 순서로 cache/actual/연속시간/업그레이드 목록을 단일 스레드 반영한다. RNG 사용·정원 배정·하루 갱신은 직렬 유지한다.
- 병렬 경로 강제 원본 대조11241와 행복도65/생산12/HUD13 정상 종료. 공개 Inspect factors를 바꿔도 private cache/다음 Preview가 오염되지 않게 factor dictionary를 복사하며, 해당 회귀 RED→GREEN76개를 포함한다. 실제 공급 시나리오도 병렬 경로를 강제해4일 목표40/70/80·레벨1/4/5 유지했다. 최종 최초 순회 30만 묶음85.86/126.16ms(중앙값/최대), 고용 확정 후75묶음 캐시 정상상태60.38/95.44ms이다. 16ms 미달성으로 남는다. 전체 전후 표와 raw는 docs/scale-measurement 최종본에 보존하며 전체 게임 프레임 비용과 구별한다. 자체 검토이며 외부 승인 아님. 로컬 작성 MIT 스킬 godot-scale-regression(현 프로필 skills/godot-scale-regression/SKILL.md, 외부 upstream 없음)에 투영점 broad phase·mutable factor 격리·worker join 포함 계측·warm 고용 확정·종료 오류 확인 절차를 저장했다.

### 백그라운드 행복도 발행 — 기능 검증, 프레임 기준 미달
- C# 단일 pending Task가 읽기 전용 월드/공급/주민 집계 스냅샷으로 행복도·성장 묶음을 계산한다. main은 완료한 결과를 주기 경계에서만 발행하고, 새 논리 인구 틱 전에 직전 성장 결과를 적용해 순서를 보존한다. 2/1/약0.67초 배속 경계, busy 입력 폐기·논리 시계 동결·디버그 society_frozen_cycles, scene exit 작업 join을 연결했다. Task fault는 숨기지 않는다.
- UI는 C# 발행 평균을 단건 조회하고 백그라운드 경로는 공급 변경분만 보낸다. 전체 GD 공급 포장과 building 행복도 materialize는 동기 비교/명시적 fixture 경로에만 남긴다. 수도/전력 논리 시간은 수락한 게임 시계 credit까지만 계량해 busy 시간에 앞서가거나 청구하지 않는다.
- 실제 background snapshot21617(두 시드 각5400틱)·society22(시드별 건물/주민/가구/직장/RNG 3일, 배속별 강제 busy, utility 동결) 통과. 실제 공급 4일40/70/80→1/4/5 유지. 관련 행복도65/통합12/HUD13/집계16/캐시78/공간11241/HUD v2 72 정상 exit0. HUD burst catch-up fixture는 완료한 두 논리 경계로 변경했다. 외부 검토 아닌 자체 검토다.
- 사용자의 측정 보류 중 비용 계측은 하지 않았고, 해제 후 1/5/30만·1/2/3배 각각8초의 실제 headless SceneTree에서 advance_society main callback과 frame 진입 간격을 기록했다. 30만 main callback 최대195.107ms, headless 간격 최대195.161ms로 16ms 미달성이다. 렌더/HUD/utility를 제외한 하한 검사조차 실패했으므로 전체 게임 프레임 통과를 주장하지 않는다. 현재 인구 advance/고용/개발과 인구용 GD 전체 건물 포장은 main에 남아 후속 이전이 필요하다. 측정/준비 첫 job과 초기 로딩을 구분했고 최종 근거는 docs/scale-measurement/background/. 수요식·통근은 미착수/문서 미커밋 보존, main/push 없음.

### 후속 작업 순서 예약 — 사용자 확정
- 순서: 현재 백그라운드 스레드/30만 프레임 기준 검증 → 수요식·통근 → T1 → T2 → T3 → T4. 세금 코드는 선행 단계 완료 전 착수하지 않는다. 수요식·통근에는 LABOR_BALANCE_KO.md의 학력 ±1 후보 중 집에서 도로 거리 최단 직장 배정도 포함한다.
- T1: 주거/상업/공업 × 단계1·2/3·4/5의 세율9칸(0~20%, 기본9%), 게임 하루 경계 정산, 저단계 수요 배율/고단계 성장 기준 가산, 하단 실제 수지. TAX_BUDGET_KO.md의 임시 수치는 설정 파일로 분리한다.
- T2: 확정 mockup-a2.html·DECISION_KO.md 그대로, 예산 탭만 활성, 내부 수요/성장 수치 비표시, 대출 게이지는 T4 전 비활성. 1920 캡처1장은 T2에만.
- T3: 가구 현금·1인8 D/일 생필품·체납, 생필품/세금 행복도 연결, 출퇴근 요소 삭제로13요소, HAPPINESS_KO.md 끝 이사/빈 건물 규칙. 지각 일급 감소는 별도 지시 전 제외.
- T4: LOAN_RULES_KO.md의 대출·이자·파산. 단계마다 별도 커밋/5줄 이내 SHA·통과 수·해당 캡처 보고, push/main/.import/.uid 금지.
- 현재 미커밋 docs/design/TAX_BUDGET_KO.md, HAPPINESS_KO.md, LABOR_BALANCE_KO.md, ROAD_DRAWING_KO.md 및 docs/concepts/tax-budget-20261116/는 소유자 변경을 보존하며 해당 구현 단계에서 포함한다. 이 예약 기록 자체로 구현/승인 문서 커밋 완료를 주장하지 않는다.


### 인구 건물 변경분 전송 단계(재개 검증)
- godot-scale-regression/requesting-code-review 적용, self-review. `PopulationState.Geometry.cs` 및 facade/model 변경통지: 전체 포장은 활성화 1회와 누락 복구만, HUD 통계/수요는 관리 캐시. 관련 455+22+78=555 통과; 의도한 4→5 복구 경고 1건.
- 3배속 8초 headless callback 최대 1만/5만/30만 = 59.941/97.149/320.321ms. 이전 세션보다 높아 무회귀·16ms 완료 주장 없음. 별도 30만 구간 계측은 `docs/scale-measurement/transport/summary.json`(첫 준비 tick 제외): 인구/종료 집계가 여전히 main에 있음.
- 다음: scratch/full-city-stage2의 실제 worker-owned CityModel backend 통합. 3일·성장 동일성과 main callback 다시 검증한 뒤 수요식·통근, T1~T4. 보호 원본·타인 변경·push/main 미접촉.
- 단계 커밋 `0a6d591` 확정. 이후 미커밋 2단계: runtime 7파일을 root로 옮겼고 `CitySimulationWorker.Resume`는 private model/미발행 결과를 보존한다. 실제 root C# 빌드 경고0/오류0, lifecycle/queued-checkpoint 10/10 정상 종료. 모델/main/public시설 경계·입력 FIFO·중복 청구 방지 hook 연결. 아직 통합 플레이/5400틱/40·70·80/규모별 callback 검증 전.
- 위임 `deleg_79b72435` 통합 완료. 현재 root 실제 검증: backend 54,006 + main Model 두 시드 각5400틱 140,407 + facade41 + lifecycle10 + HUD13/72 + 실제 OpenGL 게임창 입력7 = 194556 통과. 실제 공급 7350틱/26경계에서40·70·80→1·4·5, 편집/재개/월청구 중복 방지 정상. 캡처0.
- 인구·고용·개발·행복도는 detached CityModel/Godot Thread 전용, main은 변경 건물과 immutable 조회만 발행. 별도 Legacy 종료/재개와 미발행 결과 보존. CLR 상태를 매 프레임 조회하던 부분을 제거했지만 30만2배속의 드문 callback35.776ms 1건은 남음(원인 GC 추정일 뿐 확정 아님). 1만/5만 최대0.135/0.156ms, 30만 전체속도 최대35.776ms, 나머지30만0.166/0.106ms. `docs/scale-measurement/full-worker/summary.json`, headless callback만 측정·전체 frame16ms 미달.
- 후속 활성 위임 `deleg_b10ada6d`(`sa-0-956b100f`): scratch 출력만 소유, main 경계의 managed 진입을 없애는 native Mutex/Semaphore mailbox 실제 prototype. 부모 root는 건드리지 않음. 완료 통지 후 통합/실측; 아직 수요식·통근/T1~T4 미착수. Godot/dotnet은 반드시 run_dotnet.py, 직접 실행 금지(hostfxr 팝업 방지).

### Native mailbox 통합(2026-11-17 새벽)
- `5736a31` 뒤 prototype는 절전으로 결과 전달이 오류 종료됐지만 D:/tools/validation/native-mailbox-20261116 실제 소스/로그를 복구해 root 통합·검증함. Native Mutex/Semaphore 단일 슬롯 + scalar native 조회 + worker측 버퍼 회수, 기존 C# API 보존.
- root 빌드0경고/0오류, 관련 226877 검사 통과, 두 시드3일 exact·7350틱40/70/80→1/4/5 유지. 실제 OpenGL 입력7/7, 캡처0.
- 1/2/3배속 9회, scalar HUD reader 포함 callback 최대 30만/5만/1만 = 0.177/0.249/0.944ms. callback16ms 통과; frame-start gap은16ms 초과라 전체 프레임 완료 아님. 근거 docs/scale-measurement/native-mailbox/summary.json.
- 다음 작업은 승인 순서대로 수요식·이웃 통근·집에서 도로 최단 일자리 배정, 이어 T1~T4. 지각은 출발 후 게임4시간 기준이며 일급 감소는 T3 뒤 별도.

## 사용자 확인 대기 (2026-11-17 아침)
- [x] 사용자 확정: callback 현재 수준으로 충분하며 전체 프레임16ms 추가 최적화는 보류, 기능 작업 진행.
- 밤사이 승인 필요 행동(push/main/rm/reset --hard/AGENTS.md 수정/설치)은 하지 않으며, 미정 수치는 임시 설정으로 분리해 이 목록에 기록한다.
- [x] 사용자 확정: 수요식·통근 → 세금T1~T4 → 대중교통(역/정류장 배치·운행·환승, transit 애셋, ROAD_DRAWING 차선 정차 규칙) → 지각 일급 순서. 대중교통 전에는 도로 fallback.
- [x] 사용자 확정: 기존 취업자 유지, 이사 또는 실직 시에만 학력±1/도로 최단 재구직, 동거리 안정 순서. 이사 시 재배정 검사를 추가해 통합 중.
- [x] 사용자 확정: 일급30/40/55/75/100 D, 종전 LABOR 제안 폐기. T1에서 정식 설정값으로 반영.
- [x] 재부팅 후 기획 승인: initial_housing_target8은 가구 정원으로 보존→기본 신축4채, 이웃 숨은 성장/학력 숫자는 현행 임시 설정 그대로 진행.
- 재개 지시: 8fd6aae/1107dda 확인. 통근 차량 도착시각 일치·주차탐색·주행중 도로변경은 지각 단계로 이관,1107dda 비활성 유지. 세금T1→T2→T3→T4 단계별 커밋, T2에만1920캡처1장. 임금30/40/55/75/100 확정. 결정 필요사항은 가역적 임시값으로 진행하고 목록/보고에 기록.
- T1 scratch `deleg_7724185f` 완료: D:/tools/validation/tax-t1-core/delivery/ 소스, 계약 문서는 상위 INTEGRATION.md. 격리164/164는 자식 보고이며 root 통합 검증과 구분. HEAD1107dda 확인 후 `deleg_15690c0d`에 root 런타임·일경계 적립·FIFO 세율 변경·복원·행복도 hold·실제 수지 및 관련 검증을 배정, 커밋/stage 금지. 부모는 설계/경제 CSV·검토·커밋 담당.
- [x] 사용자 확정(2026-11-18): 임시값 그대로 유지, 플레이하며 조정. T1 임시 판단: 유입 직원 학력이 없으므로 실제 예약 일자리 단계 일급 사용; 수요 건물 수×배율은 내림(1채×0.34→0채); 명시적 누락 일수 정산은 현재 소득/세율 기준. 정상 실행은 각 논리 일 경계 정산, 구 저장자료 이전 기간과 비활성 기간은 소급 청구하지 않음. TAX_BUDGET_KO에 기록.
- 세율9칸·일급30/40/55/75/100·수요/성장 임시 계수를 경제 CSV에 등록, tools/sync_public_economy.py로 runtime mirror 동기화. CSV 9열/ID유일/byte동일 검증. 설계문서의 구 임금·3세율·사업장 수요만 적용 문구를 최신 지시와 정합화.
- T1 root 통합 검증 수신: D:/tools/validation/tax-t1-root/root-delivery-manifest.json의30파일 해시와 현재root 일치,18개 최종 로그 직접 확인. 빌드0경고/0오류, 계수582검사+별도worker-edits suite 통과. tax60/성장연속8/실제model28/경제수지22 포함. 캡처0, 통근실험 비활성 유지. 독립 코드 검토 deleg_ffe4cd96 통과(passed=true, 논리/보안 지적 없음). 부모 정적 검사·diff check 통과, T1 로컬 커밋 대상 확정; push/main 없음.
- T2 연결 API: city.configure_tax_policy(options), city.tax_status(), city.economic_status(). 수지는 완료된 게임일(=월) 실제 거래/세금/유지비 합계이며 과거 거래 자료 없으면 unavailable. 기존 /월 표시 유지, 대출이자는T4까지0.

### 후속 진행 상태
- Native mailbox 단계 `c4eb3f6` 커밋 확인. 다음 수요식·도로 최단 배정/이웃 통근 구현은 `deleg_78a94444`의 두 작업자가 scratch 출력만 소유해 진행 중. 부모는 root model/worker protocol/renderer 통합·빌드·커밋 소유.
- 외부 rail/metro 등 연결 추가/삭제를 worker world journal에 전달하도록 부모 root 3파일을 연결함(미커밋, 해당 수요/통근 단계 포함 예정). 신규 commuting transport6/6 및 관련 regional46/46 정상 종료. 지역 통근 core/실제 표시·수요식 전체 완료를 주장하지 않는다.
- 노동 C# 배송본은 격리71검사 통과. root 통합은 `deleg_d21052cb`가 C# partial/View/checkpoint/이사 재배정 테스트만 소유, 부모는 GD facade/모델/adapter를 연결함. C# coherent 완료 전 root 빌드 보류. root labor model opt-in 신규 검사는 기능부재 RED 확인, 아직 GREEN 실행 전.
- 이웃 planner의 이전 결과는 파일 덮어쓰기 guard로 미완성(기존 on-disk expanded12검사2실패)임을 확인. `deleg_7e2629a1`이 scratch에서 교육별 실제 예약·개별 외부 배정·여행/저장 API를 재구현 중. 완료 통지 후 합쳐 검증하며, 미완성 상태를 통근 완료로 보고하지 않는다.

### 사용자 직접 완료 알림
- 사용자는 재부팅을 고려했으나 현재 작업은 중단하지 말고 계속하라고 했음. 현재 진행 중인 통근 차량 runtime/표시 연결까지 검증 가능한 체크포인트로 마친 뒤, cities-claude가 아니라 사용자 Bot Chat에 직접 완료를 알릴 것. 다음 큰 단계 착수 전에 현재 결과·미커밋/커밋·재부팅 준비 상태를 짧게 보고.
- 현재 root 실제 노동 model4/4·도로경계5/5·이웃 component130/130·실제 양방향 고용/연결삭제6/6·native계약47/47 및 두 시드3일129607 검사 통과, 공급시나리오40/70/80→1/4/5 유지. C# 노동/체크포인트/View 통합 빌드0경고0오류, 관련104검사 통과. 도로 통근차량 runtime만 `deleg_ebaaec25` scratch 출력에서 진행 중. 정책 변경으로 90tick seed fixture는 공업2→1채(총8→7), 주거4/상업2·주민16은 유지됨.

### 재부팅 전 검증 체크포인트 (사용자 직접 알림)
- 실제 root 빌드0경고/0오류. 노동·수요·통근 고용 코어 129913 검사 통과(두 시드 각3일129607 포함), native input7/7. 실제 공급7350tick/26경계에서40/70/80→1/4/5 유지. 데이터 기반 inbound 슬롯/외부 고용·단절취소·이사 재배정·native View/체크포인트·외부 직원UI 연결.
- 수요 규칙 변경으로90tick fixture는 주거4/상업2/공업2(8채)→주거4/상업2/공업1(7채), 주민16·전원취업 유지. CSV의旧 주민비율은 호환 전용 표시,1.05/60% 신규기준과runtime mirror 동기화.
- 차량 runtime5파일/관련테스트3개를 보존하고 root 실제 headless46/46 통과. 아직 production Model에서 생성/활성화하지 않음. canonical 거시도착과ACC물리도착 일치·주차 탐색/유한노상정원·주행중 도로수정 재탐색 미해결이므로 차량표시 전체완료 주장 금지. 자료 D:/tools/validation/commuting-traffic-20261117/API_NOTES.md.
- 현재 실행된 검증은 모두 정상종료, 모든 위임결과 수신. 사용자 재부팅 대기 문맥에 따라 다음 큰 T1 작업을 시작하기 전에 여기까지 직접 보고할 것. T1~T4/대중교통/지각일급은 아직 미착수.

### T2 예산 창 검증
- T1 3c5f101 이후 A2 예산 창·경제 진입 버튼·세율9칸·실제 발행 세수/수지·비활성 대출을 연결. 창 작을 때 스크롤, 표시 수치는 변경될 때만 갱신. 전기·수도 실제 비용 행을 추가해 수지 합계를 일치시킴(임시 표시 판단).
- 빠른 세율 되돌림의 구 발행값 덮어쓰기 문제를 재현 후 수정: 값 일치와 해당 논리 tick 발행을 함께 확인. 닫기/재열기에도 최신 의도 유지. 독립 재검토 deleg_eb043feb passed=true.
- 관련232검사 통과(예산 native126/HUD72/화폐12/경제22). 기존 main HUD138/140의2실패는3c5f101에서도 동일 재현되어 신규 회귀와 분리; push 없음.
- 실제 Godot 캡처1장 D:/tools/validation/tax-t2-ui/budget-1920.png,1920x1080 확인/육안검토. 최종 로그 budget-ack-native-final.log 및 INTEGRATION.md는 같은 폴더. 원본 캡처 이후 수정은 발행 확인 로직/테스트만이며 레이아웃 변경 없음.
- 사용자 지시: 오늘 완료 보고는 cities-claude가 아닌 사용자 Bot Chat에 직접. T3 가구현금·생필품·체납·행복도/이사는 다음 단계.

### T3 검증 완료
- 가구 소득→납세→생필품8D/인/일→저축, 실제 납세만 시정부 적립, 행복도13요소+기본, 이사/빈집과 checkpoint 연결. 17파일 해시 확인,14suite1588검사와 빌드0경고0오류 최종로그 확인. 독립검토 deleg_84a0ee64 통과. 캡처0.
- [x] 사용자 확정(2026-11-18): 임시값 그대로 유지, 플레이하며 조정. 임시값: 초기 가구현금0; 변두리 접근1000m, 인프라 가중치 일자리/상업/전기/수도/도로/교육/의료/경찰/소방/공원=20/10/10/10/10/8/8/8/8/8; 사업장3일 연속 미달시20% 올림 이동. 체납은 마지막 미납평가이며 누적채무/이자는T4범위 아님.
- 근거 D:/tools/validation/tax-t3-root/delivery-manifest.json 및 INTEGRATION.md. 사용자 오늘 직접보고 조건 유지.

### T4 완료 검증
- 대출/상환·인구한도·구간이자·초과원금10%·3일 경고/6일 파산 정지 연결. 기존 피드백 사용, 전용 게임오버 화면은 별도 기획.
- FIFO 금융→건설 순서 오류 RED 재현 후 발행 경계로 수정. zero-time 명령 반영은 논리시간을 추가하지 않음. 독립 재검토 deleg_af3ef0ee passed=true.
- 중복제외1419검사+worker-edits 통과, 빌드0경고0오류. root/fifo MANIFEST의19파일 해시·로그를 부모 확인. 실제 GL 대출UI28/예산126 포함, 캡처0.
- 근거 D:/tools/validation/tax-t4-root/MANIFEST.json 및 D:/tools/validation/tax-t4-fifo/MANIFEST.json. 초기 GL 입력누락 원인은 미확정이며 최종실행 통과.
- 대중교통/지각일급 미착수, push/main 없음. 완료는 사용자 채팅에 직접 보고.

### 대중교통 단계 분할 (2026-11-18 승인 재개)
- P1: 승인 애셋 병합과 철도/metro 독립 경로 데이터·그리기/철거·복선/곡률·건널목·지하 보기·이웃 채널. 원본 불변, 기존 도로그리기 UI 재사용.
- P2: 버스정류장/역 배치·기차역v2 내장선로/접속·StationFront/Rear 가림 순서·대형공원 등록, 기존 시설배치 UI 재사용.
- P3: 우측통행 열차/지하철·버스 실제 운행/정차 및 짝수갓길·홀수바깥차선 적용.
- P4: 도보접근/환승·철도지하철 우선 통근·자동차fallback·worker 저장/복원과 관련통합검증. 각단계별 커밋.
- 신규 화면 필요목록: 노선 생성/정류장 순서 편집/운행정보를 모은 노선관리 창. cities-claude 시안 전 새화면 제작하지 않으며 기존UI 최소조작만 사용.
- 미정 해금단계/중앙역랜드마크/마일스톤9·10은 가역설정으로 분리하여 확인대기에 남김. 화물기관차v3는 애셋커밋 도착 후 추가병합.
- 사용자 게임 PID49292 실행 중: 성능측정 금지, 게임종료 금지. DLL 잠금 빌드 실패시 기다림.

### 대중교통 후속 범위 추가 (2026-11-18 사용자 결정)
- P3 철도 운행 이후 전차선·전주를 별도 커밋으로 코드 렌더링한다. 지상 선로에만 표시하고 지하 터널/지하 보기에는 숨긴다. ASSET_REQUEST_RAIL_PARK_KO.md §5 11번의 높이·간격·색 규격 추가 전에는 착수하지 않는다.
- 건널목 경보기·차단기/보행자 신호등 애셋은 cities-asset 제작 중. ASSET_REQUEST_STREET_PROPS_KO.md §5를 따르며, 애셋 도착 후 위치·진입 폭 기준 코드 차단기 팔·경보/작동 시간을 연결한다.
- P1 후속 데이터 보강: 건널목별 도로 진입 방향과 진입 폭을 보존하여 경보기 부착에 사용한다. P1 7a68f0a 완료 후 추가 요구로 기록하며, 해당 데이터 보강 완료를 아직 주장하지 않는다.

## 2026-11-18 cities-claude 인수인계

- 최종 상태: `D:/project/simcity`, `perf/render-sim-cadence`, HEAD `bb6ca4c`(E1), 인덱스 비어 있음. P5는 아래 독립 검토 차단 2건 때문에 미커밋 작업 트리 그대로 남김(되돌리지 않음). 캡처 없음. E2·E3 미착수. 종료 확인 시 검증용 Godot/dotnet 프로세스 없음; 사용자 게임에 종료 명령을 내리지 않았다.
- P5 구현 파일: 종점 X 건넘선·회차·운행/렌더링/통근. `cities_do/core/{city_model,terminal_crossover,rail_catenary,transit_commuting,transit_line_planner,transit_operations,transit_view}.gd`, `cities_do/tests/{test_terminal_turnback,test_terminal_turnback_native,test_rail_catenary,test_transit_operations}.gd`, `artifacts/p5-terminal-turnback/`.
- 독립 검토 BLOCK 1(기존 suite에서 미검출): 회차 노선 생성→편성 운행→물리 고리 추가→정차 시간만 수정하면 `city_model.gd:84–96`이 고리 노선을 성공 처리하면서 건넘선을 제거하고 `transit_operations.gd:34–37`이 기존 편성을 영구 동결할 수 있다. 기존 FIFO 검사는 열차 생성 전 수정만 검사한다. 운행 중 동일 경로 수정과 경로 변경의 처리 계약이 필요하며, 실제 운행 편성을 둔 회귀를 추가한다.
- 독립 검토 BLOCK 2(기존 suite에서 미검출): 지상 역 포트가 정확히 32m 간격으로 마주 보면 `terminal_crossover.gd:76–93,115–116`은 건넘선을 허용하지만 반대편 끝 전주가 역 1m 이격 규칙에 걸려 `rail_catenary.gd:49–51,65–69`에서 X 전선이 누락될 수 있다. 32m 최소 허용과 역 전주 이격을 함께 만족시키는 지지 방식 또는 배치 기준은 기획 결정이 필요하다. 두 건 해소 후 관련 검증 및 실제 열차가 X를 건너는 캡처 1장, 통과 시 P5 별도 커밋.
- E1 `bb6ca4c` 재검토 3건은 모두 수정·독립 재검토 통과: 실제 마지막 교각 기준 48m 허용/49m 원자적 거절(철거 잔존부 포함), 그리드 OFF 확정 양끝 유지(165m 거절·164m 미리보기 그대로 시공), 신규·변경 교차로만 정확 충돌/철거 판정에 포함(무관한 기존 교차로 제외). 최종 헤드리스 319개·native 61개, `artifacts/e1-elevated-20261118/manifest.json`.
- E1 이어받기: `core/road_height.gd`의 `height_at`, `minimum_ramp_m`, `supports`, `usable_under_deck`; `core/road_drawing.gd`의 `height_profile`, `layer_roads_at`(도구의 높이별 연결과 경사 프로필); `core/city_model.gd`의 `add_elevated_road`, `_polygon_error`, `road_demolition_selection`, `demolish_road_selection`(높이별 최종 지오메트리, 확인 대상 및 철거 잔존부); `core/elevated_road_renderer.gd`의 `rebuild`, `build_road`, `build_junction`, `project`, `side`, `build_pier`, `lift_vehicle`(상판/옆면과 차량 높이). 도로 레코드의 `points`와 같은 인덱스에 `heights_m`를 저장하며 `road_height.gd`의 `height_at`이 선분상 높이를 보간한다. 원본 애셋과 보호 문서는 덮어쓰지 않는다.
- P5 검증 인수: `artifacts/p5-terminal-turnback/manifest.json`의 소스 11개와 실제 로그 해시 일치 확인. 10개 suite **576개 통과, 실패 0**: `test_terminal_turnback` 65, `test_terminal_turnback_native` 11, `test_rail_catenary` 87, `test_rail_catenary_render` 48, `test_transit_commuting` 36, `test_transit_geometry` 227, `test_transit_operation_safety` 15, `test_transit_operations` 39, `test_transit_operations_fifo` 20, `test_transit_render` 28. 경로가 바뀌는 노선 수정 시 운행 중 편성은 기존 동결 정책을 유지한다(실시간 재경로/순간이동 없음).
- 정확한 재현 명령(작업 폴더에서): native 이외 각 suite는 `python tools/run_dotnet.py --timeout 45 godot --headless --path cities_do --script res://tests/<로그 파일명에서 .log를 뺀 이름>.gd`. Native는 `python tools/run_dotnet.py --timeout 35 godot --path cities_do --rendering-method gl_compatibility --rendering-driver opengl3 --max-fps 30 --resolution 1280x820 --script res://tests/test_terminal_turnback_native.gd`. 캡처는 같은 명령에 `-- --p5-capture=D:/project/simcity/artifacts/p5-terminal-turnback/turnback-1280.png`를 붙일 때만 저장한다. 독립 검토는 위 두 건으로 차단됐으며, 캡처와 커밋은 하지 않았다.








