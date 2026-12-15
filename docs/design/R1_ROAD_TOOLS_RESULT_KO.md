# R1 도로 도구 — 열린 트렌치와 도로 미리보기

기준: S1 병합 `ee5df2f` · [트렌치 규칙](TRENCH_ROAD_MINUS5_KO.md) · [시험 범위 §0-0](ROADMAP_SUBPLAN_20261215_KO.md)

## 도로 그리기

- 일반 양방향 도로의 −5m는 지상 화면에서 선택한다. `road_height_controls.gd`의 지상 버튼은 0m, 지하 버튼은 −10m다. −/+ 또는 PgDn/PgUp으로 중간 높이를 고른다. 중앙 도구의 10m 단계, 지상 편도 제한과 철도 조작은 별개다.
- `road_drawing.gd`에서 같은 높이의 접점과 직접 선택한 높이가 우선한다. 자동 접속은 현재 포인터를 상대 노면에 다시 투영해 찾는다. 지상 0m → −5m와 역방향은 64m, 지하 −10m → 0m는 128m 경사로다. 지하에서는 지상 도로가 보이지 않으므로 현재 높이에서 같은 평면 좌표를 가리켜도 접속한다. 지상 0m에서 숨은 터널을 자동 선택하지 않는다. 경사로로 잇지 않고 겹치면 10m 미만은 빨강이다.
- `road_height.gd`와 `city_model.gd`에서 −5m 평탄부를 허용하고 경사 중간의 교차로는 거부한다. 평탄부 비용 계수는 2.00으로 혼합 경로는 길이 가중한다. 비용 계수와 기존 자금 차감 시점은 별개다.

## 승인된 기존 시험 변경

1. `test_underground_roads` — 규칙 1: 일반 도로·고속도로의 −5m 평탄 설치와 0/−5/−5/−10m 경로의 평탄부를 거부에서 허용으로 변경했다. 미리보기에는 도로와 ID가 늘지 않고 설치 확정 때만 늘어난다. −10m 이하 터널 및 경사 중간의 금지 검사는 유지한다.
2. `test_underground_road_ui` — 규칙 1: −10m에서 + 비활성, PgUp/PgDn 건너뛰기, −5m 직접 선택 금지를 각각 −5m 선택·지상 표시·지하 보기 해제로 바꿨다. 기존 0 → −10m 경사로 시험은 −5m를 거쳐 두 번 내린다. 규칙 2는 **자동** 접속을 금지하며 명시적으로 지하로 전환한 경우는 기존과 같다.

## 표시와 입력

`trench_layout.gd`와 `underground_road_renderer.gd`에서 이어진 트렌치는 교차로와 차량을 같은 영역 안에 그린다. 옹벽은 각 도로의 노면을 모두 그린 뒤에 그린다. 교차로 바깥 잔디에 반대쪽 노면이 새지 않는지 화면 양쪽을 검사했다. 한 경로에 −5m 평탄부와 터널이 같이 있어도 지하 보기에서는 평탄부를 숨기고 터널 입구는 남긴다. `cached_world_renderer.gd`의 화면 갱신과 `transit_view.gd`의 철거 선택도 같은 구분을 쓴다.

#251은 창에서 정지한 포인터 좌표를 다시 보내면 최신 도로 미리보기가 덮이는 문제였다. `main.gd`는 도로를 그리는 중에 창에서 같은 위치·이동량 0으로 반복된 입력만 거른다. 최초 실패 당시 OS 이벤트 종류는 확인되지 않았다. 별도 재현에서 13.99m의 `(56.31692, 55.3513)`가 `(43.4975, 60)`으로, 14m의 `(56.31793, 55.35255)`가 `(43.5, 60)`으로 돌아왔다. 실제 이동, 클릭, HUD, 화면 이동도 확인했다.

## 관련 시험과 화면

Windows Godot .NET 4.6.3 격리본. 아래는 `test_`를 생략한 이름과 통과 수다. 관련 시험 17개, 검사 1,254개 통과. 전수 회귀·성능 측정은 하지 않았다.

| 실행 | 시험 |
|---|---|
| 헤드리스 | `r1_trench` 56, `r1_trench_save` 1(S1 저장·복원 뒤 교차로·차선 경로), `underground_roads` 103, `road_cursor` 18, `road_draw_modes` 30, `road_grid_snap` 39, `road_length_units` 42 |
| 실제 창: R1·입력 | `r1_trench_render` 35, `r1_trench_ui` 50, `r1_road_pointer` 16, `road_junction_spacing_input` 95 |
| 실제 창: 기존 도로·지하 보기 | `underground_road_ui` 118, `road_grade_flow` 79, `road_profile_connections` 50, `elevated_road_ui` 61, `center_flyover_ui` 384, `underground_rail_ui` 77 |

검토에서 발견한 두 경계 사례를 실제 창에서 재현하고 수정했다. `[0, −5, −5, −10]`의 평탄부는 지하에서 숨고, `[−10, 0, 0]`의 출구 이후 지상 구간은 옹벽이나 지하 철거 대상에 포함되지 않는다. 두 경우 모두 터널 입구는 남는다.

기존 #251 시험 파일은 원본 그대로다. 실제 창에서 입력·접점 55/55와 도색·뷰포트 40/40을 합쳐 95/95로 종료했다. `center_flyover_ui`는 처음 창 크기 조건이 맞지 않아 1920×1080 전체 화면에서 확인했다. 고가·철도 등의 기존 PNG 직접 로드 경고로 일부 묶음 실행기가 실패를 표시했다. 개별 종료 코드 0, 두 로그의 완료 수치와 경고 경로를 따로 확인한 결과다. 내보내기 빌드는 검사하지 않았다.

`python tools/run_dotnet.py godot --path cities_do --script res://tests/test_r1_trench_ui.gd -- --capture-dir=<빈 폴더>`로 캡처한다. #251과 포인터·중앙고가 시험은 `--rendering-method gl_compatibility --rendering-driver opengl3 --max-fps 30 --resolution 1920x1080 --fullscreen` 옵션으로 실행했다.

실제 화면: [교차로](../../artifacts/r1-road-tools-20261215/intersection.png) · [경사로](../../artifacts/r1-road-tools-20261215/ramp.png) · [지하 보기 끔](../../artifacts/r1-road-tools-20261215/surface.png) · [지하 보기 켬](../../artifacts/r1-road-tools-20261215/underground.png)
