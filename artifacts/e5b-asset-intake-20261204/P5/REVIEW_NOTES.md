# P5 중앙분리 도로 카드

`c120586` 격리본에서 기존 `tools/render_road_lane_thumbnails.gd`의 `--center` 모드로 렌더했다. 임포트한 프로젝트에서 실행할 명령은 `python <engine.py> godot --path <snapshot>/cities_do --rendering-method gl_compatibility --rendering-driver opengl3 --script <snapshot>/tools/render_road_lane_thumbnails.gd -- --center`다. 새 가족의 출력 파일이 이미 있으면 덮어쓰지 않는다.

승인 구도 A: 기존 45°/30° 스튜디오, 좌하단→우상단, 양쪽은 실제 지형색, 격자·나무 없음. `City.add_center_flyover`가 만든 +10m 상판과 0m 양쪽 지상도로(상판/양옆 차로: 2/1/1, 4/1/1, 4/2/2), 실제 교각 위치·배리어·빗금·차선을 사용했다. 카드를 바꿔도 도로 시공 동작, 차선 수, 이름, 순서는 그대로다. 기존 도로 PNG와 매니페스트는 보존했다.

- 변경 전: 중앙 카드 필수 그림 단언만 3건 실패(124/127). 최종: `test_center_flyover_ui.gd -- --fixture-check --small-controls` 127/127, `test_road_menu_tabs_ui.gd -- --fixture-check` 114/114. 정상 Godot 임포트 리소스의 경로·256×224 크기·이미지 모드·전체 이름 및 실제 카드 클릭 확인.
- 파일·프로필·보존 검사 22/22. 원본 하부 중앙 빗금까지 렌더한 최종 후보의 실제 GL 화면 검사 21/21. 별도 무저장 리허설은 중복 합산하지 않았다. 일반 게임의 기존 rail/structure PNG export 경고 외 새 엔진 오류 없음. 전체 회귀·성능·export 미실행.
- [최종 1280×820 게임 화면](center-road-cards-1280.png), SHA-256 `55bbe8320fc4e8988178b08c5b9d101715b29a699e0312cbe68b23b6b1e3ebd0`. 중앙분리 탭의 세 카드가 모두 보이고 6차선 선택 상태다. 첫 검토 화면은 빗금 반영 전이므로 최종 근거에서 제외했다.

## 통합 확인

랜드마크·도로 신호가 함께 들어간 게임에서 중앙분리 카드 UI 127/127, 도로 종류 탭 114/114, 실제 1280×820 창의 선택기 20/20이 통과했다. 마지막 검사는 위의 PNG를 중복 촬영하지 않았다. 최초 탭 실행은 1920×1080용 fixture에 1280×820 창을 넘겨 장면 시작 전에 실패했다. fixture가 원래 정한 1920×1080 헤드리스 모드에서 다시 실행했다. 카드 파일·프로필·기존 애셋 검사는 별도 22건이다.

## 확인 대기

없음.
