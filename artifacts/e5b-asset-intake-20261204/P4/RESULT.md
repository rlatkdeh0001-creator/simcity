# 중앙 고가·지하차도: 견본 미등록

`39ae3b9`의 `assets/structures/center-flyover-sample-01`, `center-flyover-sample-02`, `center-underpass-sample-01`은 모두 `kind: structure_sample`, `status: inspection_only`, `map_placement_implemented: false`이다. 고정 길이 GLB를 시설로 얹으면 플레이어가 그린 길이와 높이를 따라 생성되는 중앙 도로, 옆 차도, 지지대·옹벽·입구와 겹친다. 원본과 런타임 카탈로그에 변경 없음.

`tools/review_e5b_structures.gd`에서 게임의 `add_center_flyover`로 8차선 중앙부가 +10m와 −10m를 거쳐 지상에 돌아오도록 각각 건설했다. 절차형 도로와 지상 편도는 존재하고 공공시설 인스턴스는 0개다. 동일한 장면의 헤드리스 체크 8/8, 실제 GL 실행 10/10(두 원본 프레임 저장 포함). `flyover.png`, `underpass.png`: 1440×900, 현재 소스로 새로 캡처. 전수·성능 측정 없음.
