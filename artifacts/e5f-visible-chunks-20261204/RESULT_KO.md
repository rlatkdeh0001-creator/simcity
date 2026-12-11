# E5f 검증 결과 — 미통과, 로컬 보존

제품 커밋 `7048093edbdc3354df8eb17201c6beca79174ad3` (`feature/e5f-visible-chunks`). `main` 병합·push하지 않았다.

| 기준 | 10만 (판정) | 30만 (기존 수치, 참고) |
|---|---|---|
| 0° 평상 평균 ≤10 ms / p95 ≤16.7 ms | **미달**. 평균/p95 중앙값 54.280/61.699 → 9.771/11.665; 평균 2/3, p95 3/3 통과. 3번째 평균 11.841 ms | 120.445/123.006 → 8.629/9.184 ms |
| 이동·줌 p95 ≤16.7 ms | **미달**. 이동 14.516–23.794 (2/3), 줌 42.642–53.129 (0/3), 합산 34.223–47.169 (0/3) ms | 이동 17.133–19.572, 줌 45.146–46.924, 합산 36.375–37.760 ms |

### 규모 변경과 별개로 유지한 기준

| 기준 | 판정 |
|---|---|
| 네이티브 RGBA8 동일 | **통과**: 30만 0°, D27 Scene A, 고가, 지하. 16개 비교에서 변경 픽셀 0 |
| 첫 화면 (+5% 이내) | **통과**: 첫 표시 37.408→33.633초, 안정 표시 43.988→39.737초 |
| D27 Scene A 누적 (+10% 이내) | **통과**: 3쌍 평균 +0.42%, p95 +4.46% |
| 회전 (+5% 이내) | **미달**: 11회 모두 +10.70~+32.63%, 최장 47.998→62.684초. 회전 사전 확인은 통과 |
| 전수 (기대값·시간 제한 유지) | **미달**: 269/270 통과, 미실행 0. 헤드리스 213/213, 네이티브 56/57 |

네이티브 `test_budget_window`는 원본 전수에서 클릭·모달·슬라이더 단언이 실패했다. 같은 시험과 120초 제한으로 기준 `3b611d6` 및 후보 `7048093`를 각각 다시 실행해 둘 다 137/137 통과했다. 재현되지 않아 원인은 미확정이며 원본 실패는 지우지 않았다. 회전 최초 계측은 GLES3 초기화 오류로 무효였다. 제품 변경 없이 짧은 격리 경로로 도구를 고친 계측이 586.995초 / 8 GiB 미만으로 완료됐다. 아래 지연은 프로세스 시간이 아닌 회전 표시까지의 시간이다.

### 10만 네이티브 3쌍 (B 기준 / C 수정, 단위 ms)

주민 100,000 / 가구 50,000 / 부지 37,500. 1920×1080, VSync 해제, 일시정지, 카메라와 입력 경로 동결. 중단 후 유효 순번만 유지했다. #01은 종료 시 실행 충돌로 무효, #04는 종료 상태 검사 미통과로 2건 무효(정확한 원인 미확정). 마지막 쌍은 동일한 입력 바이트와 제한을 새 격리 복제본에서 실행했다. 30만 평상·이동·줌은 다시 재지 않았다.

| 쌍/버전 | 평상 평균/p95 | 이동 평균/p95 | 줌 평균/p95 | 합산 평균/p95 |
|---|---:|---:|---:|---:|
| 1 / B | 48.964 / 51.941 | 62.845 / 73.254 | 83.586 / 114.623 | 69.758 / 98.960 |
| 1 / C | 9.771 / 11.665 | 13.177 / 14.516 | 24.254 / 42.642 | 16.870 / 34.289 |
| 2 / C | 8.894 / 9.839 | 13.131 / 14.596 | 24.874 / 44.568 | 17.045 / 34.223 |
| 2 / B | 59.443 / 77.783 | 66.803 / 73.376 | 76.943 / 90.729 | 70.183 / 84.919 |
| 3 / B | 54.280 / 61.699 | 68.229 / 84.777 | 74.764 / 95.180 | 70.407 / 86.143 |
| 3 / C | 11.841 / 15.364 | 18.711 / 23.794 | 31.682 / 53.129 | 23.035 / 47.169 |

### 10만 줌 구간별 병목 (공식 무계측 p95와, 별도 원인 계측)

| 실제 줌/조작 | 프레임/회 | 공식 후보 3회 p95 | 계측 1회 p95 | 보임 판정 평균(내부 조회 포함) | 계측 밖 평균 |
|---|---:|---:|---:|---:|---:|
| pan_0.9 | 96 | 14.516 / 14.596 / 23.794 | 17.509 | 1.298 | 8.102 |
| wheel_0.9 | 4 | 13.906 / 14.556 / 22.847 | 17.105 | 2.427 | 7.856 |
| wheel_[.4,.9) | 40 | 34.502 / 34.479 / 49.617 | 40.020 | 4.342 | 17.292 |
| wheel_<.4 | 4 | 46.279 / 45.295 / 69.219 | 52.424 | 7.290 | 34.965 |

0.4 미만뿐 아니라 0.4~0.9 구간도 세 번 모두 16.7 ms를 넘었다. 같은 프레임에서 `visibility` 전체와 선택 조회를 포함하는 `main` 전체를 비용 0으로 빼도 진단 p95는 각각 44.148 / 32.005 ms였다(실제 최적화 예측이 아닌 상한 검산). 계측 밖 시간이 가장 크지만 이를 GPU, Godot 내부 렌더링 또는 특정 후속 단계 탓으로 단정할 수 없다. 확인된 범위에서 보임/선택만 더 고쳐 기준을 맞출 근거가 없어 제품을 추가 수정하지 않았다. 진단은 0° 395프레임과 이동/줌 144프레임이며, 이동 구간당 실제 draw 두 번을 각각 검증해 합산했다.

### 유효 회전 계측 (초)

| 입력 | 기준 | 후보 | 변화 |
|---|---:|---:|---:|
| turn_01_90deg | 47.998 | 62.684 | +30.60% |
| turn_02_180deg | 37.994 | 42.881 | +12.86% |
| turn_03_270deg | 47.565 | 58.062 | +22.07% |
| turn_04_0deg | 22.963 | 27.743 | +20.81% |
| turn_05_90deg | 34.704 | 38.417 | +10.70% |
| turn_06_180deg | 23.929 | 30.625 | +27.99% |
| turn_07_270deg | 31.935 | 42.172 | +32.06% |
| turn_08_0deg | 22.952 | 28.913 | +25.97% |
| turn_09_90deg | 34.173 | 41.517 | +21.49% |
| turn_10_180deg | 24.367 | 30.888 | +26.76% |
| turn_11_270deg | 33.381 | 44.272 | +32.63% |

### 바뀐 파일

- `cities_do/bottom_ui.gd`
- `cities_do/core/building_visibility_chunks.gd`
- `cities_do/core/cached_world_renderer.gd`
- `cities_do/main.gd`
- `cities_do/tests/test_e5f_building_lookup.gd`
- `cities_do/tests/test_e5f_sparse_zoom.gd`
- `cities_do/tests/test_e5f_visible_chunks.gd`
- `cities_do/tests/test_e5f_workplace_selection.gd`

초기 30만 같은 프레임 계측에서 보임 판정 85.544 ms + 선택 조회 24.685 ms(합계 91.90%)를 확인했다. 제품 변경은 청크 보임 판정과 선택 대상 ID 조회이며 집중 단언은 240/240 통과했다. 이 보고와 `acceptance.zip`은 측정 기록만 추가한다. ZIP 매니페스트의 경로별 SHA-256으로 원본을 대조할 수 있다.

### 사용자 결정

현재 기준으로 E5f는 미통과다. **병합 보류를 권고한다.** 10만 줌·회전 미달을 후속 단계로 넘겨 이 구현을 채택할지는 별도 결정이 필요하다. 10만은 성능 목표이고 인구 상한을 추가하지 않았다. E5g~E5k는 유지하고 E8은 E5h 뒤에 재판정한다.

### 네이티브 실행별 PC 상태

KST, CPU ≥5% / 단일 GPU 엔진 ≥10%를 초과한 공존 프로세스 관측치. 비교 수치 선정·재실행 이유로 사용하지 않았다. 초기 보관본에 기록이 없으면 미관측으로 표시한다.

| 네이티브 실행 | 시작 (KST) | 종료 (KST) | CPU | GPU |
|---|---|---|---|---|
| gates/7048093edb/resume/base-result/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/resume/candidate-226/engine.log | 2026-12-11T14:56:26.938+09:00 | 2026-12-11T14:57:36.925+09:00 | MsMpEng.exe 21.38%, python.exe 18.94%, VBCSCompiler.exe 12.63%, chrome.exe 12.58%, Hermes.exe 9.86%, Economy.Tests.exe 8.88%, dotnet.exe 6.65% | nvcontainer.exe 46.1%, dwm.exe 19.17%, chrome.exe 16.6% |
| gates/7048093edb/resume/tail/227-1/engine.log | 2026-12-11T14:58:03.007+09:00 | 2026-12-11T15:11:08.804+09:00 | python.exe 28.58%, MsMpEng.exe 24.77%, chrome.exe 15.4%, Hermes.exe 12.76%, VBCSCompiler.exe 11.46%, Economy.Tests.exe 9.62%, node.exe 9.06%, find.exe 7.66%, WmiPrvSE.exe 7.51%, dotnet.exe 6.6%, RuntimeBroker.exe 6.48%, AggregatorHost.exe 5.9%, MemCompression 5.15% | nvcontainer.exe 51.82%, dwm.exe 18.96%, chrome.exe 15.06%, Hermes.exe 10.34% |
| gates/7048093edb/resume/tail/228-1/engine.log | 2026-12-11T15:11:14.588+09:00 | 2026-12-11T15:11:26.752+09:00 | MsMpEng.exe 11.18%, python.exe 9.64%, Hermes.exe 5.09% | nvcontainer.exe 45.9%, dwm.exe 17.47% |
| gates/7048093edb/resume/tail/229-1/engine.log | 2026-12-11T15:11:33.828+09:00 | 2026-12-11T15:11:52.938+09:00 | python.exe 10.17%, MsMpEng.exe 8.88%, Hermes.exe 7.18%, chrome.exe 6.44% | nvcontainer.exe 44.72%, dwm.exe 16.01% |
| gates/7048093edb/resume/tail/230-1/engine.log | 2026-12-11T15:12:00.854+09:00 | 2026-12-11T15:12:18.846+09:00 | python.exe 12.6%, MsMpEng.exe 7.46% | nvcontainer.exe 41.27%, dwm.exe 15.87% |
| gates/7048093edb/resume/tail/231-1/engine.log | 2026-12-11T15:12:26.118+09:00 | 2026-12-11T15:12:35.628+09:00 | MsMpEng.exe 18.75%, python.exe 7.92% | nvcontainer.exe 42.63%, dwm.exe 15.63% |
| gates/7048093edb/resume/tail/232-1/engine.log | 2026-12-11T15:12:42.075+09:00 | 2026-12-11T15:12:52.679+09:00 | python.exe 10.39%, MsMpEng.exe 7.16%, chrome.exe 6.18% | nvcontainer.exe 40.03%, dwm.exe 15.61% |
| gates/7048093edb/resume/tail/233-1/engine.log | 2026-12-11T15:12:59.067+09:00 | 2026-12-11T15:13:05.302+09:00 | python.exe 11.37%, MsMpEng.exe 9.57%, chrome.exe 5.24% | nvcontainer.exe 42.15%, dwm.exe 13.03% |
| gates/7048093edb/resume/tail/234-1/engine.log | 2026-12-11T15:13:13.855+09:00 | 2026-12-11T15:13:21.916+09:00 | python.exe 10.49%, MsMpEng.exe 8.31% | nvcontainer.exe 41.15%, dwm.exe 16.4% |
| gates/7048093edb/resume/tail/235-1/engine.log | 2026-12-11T15:13:29.286+09:00 | 2026-12-11T15:13:37.019+09:00 | python.exe 9.23%, MsMpEng.exe 8.81% | nvcontainer.exe 42.06%, dwm.exe 11.2% |
| gates/7048093edb/resume/tail/236-1/engine.log | 2026-12-11T15:13:43.154+09:00 | 2026-12-11T15:14:01.003+09:00 | MsMpEng.exe 9.37%, python.exe 8.46% | nvcontainer.exe 40.28%, dwm.exe 11.98% |
| gates/7048093edb/resume/tail/237-1/engine.log | 2026-12-11T15:14:06.306+09:00 | 2026-12-11T15:14:16.211+09:00 | python.exe 10.48%, MsMpEng.exe 9.47%, chrome.exe 6.8% | nvcontainer.exe 44.26%, dwm.exe 11.41% |
| gates/7048093edb/resume/tail/238-1/engine.log | 2026-12-11T15:14:25.655+09:00 | 2026-12-11T15:23:25.031+09:00 | MsMpEng.exe 21.25%, python.exe 20.5%, VBCSCompiler.exe 17.8%, node.exe 11.99%, chrome.exe 9.62%, Hermes.exe 8.93%, MemCompression 8.07%, RiotClientServices.exe 7.59%, dotnet.exe 5.71% | nvcontainer.exe 51.53%, dwm.exe 22.14%, chrome.exe 11.52% |
| gates/7048093edb/resume/tail/239-1/engine.log | 2026-12-11T15:23:30.758+09:00 | 2026-12-11T15:23:56.333+09:00 | python.exe 8.42%, MsMpEng.exe 7.9% | nvcontainer.exe 40.59%, dwm.exe 18.32% |
| gates/7048093edb/resume/tail/240-1/engine.log | 2026-12-11T15:24:01.212+09:00 | 2026-12-11T15:24:07.001+09:00 | python.exe 12.87% | nvcontainer.exe 40.45%, dwm.exe 16.77% |
| gates/7048093edb/resume/tail/241-1/engine.log | 2026-12-11T15:24:13.060+09:00 | 2026-12-11T15:24:18.976+09:00 | MsMpEng.exe 7.64%, python.exe 5.42% | nvcontainer.exe 38.65%, dwm.exe 13.83% |
| gates/7048093edb/resume/tail/242-1/engine.log | 2026-12-11T15:24:24.042+09:00 | 2026-12-11T15:24:28.295+09:00 | 높은 사용률 관측 없음 | nvcontainer.exe 40.21%, dwm.exe 14.43% |
| gates/7048093edb/resume/tail/243-1/engine.log | 2026-12-11T15:24:33.215+09:00 | 2026-12-11T15:25:16.722+09:00 | MsMpEng.exe 18.21%, python.exe 10.41% | nvcontainer.exe 47.8%, dwm.exe 26.14% |
| gates/7048093edb/resume/tail/244-1/engine.log | 2026-12-11T15:25:22.946+09:00 | 2026-12-11T15:25:39.562+09:00 | MsMpEng.exe 12.63%, python.exe 6.99% | nvcontainer.exe 41.97%, dwm.exe 17.21% |
| gates/7048093edb/resume/tail/245-1/engine.log | 2026-12-11T15:25:44.282+09:00 | 2026-12-11T15:25:59.064+09:00 | MsMpEng.exe 8.24%, python.exe 7.14% | nvcontainer.exe 37.9%, dwm.exe 15.16% |
| gates/7048093edb/resume/tail/246-1/engine.log | 2026-12-11T15:26:04.476+09:00 | 2026-12-11T15:26:21.317+09:00 | MsMpEng.exe 11.43%, python.exe 8.59%, VBCSCompiler.exe 7.02%, find.exe 6.25% | nvcontainer.exe 40.38%, dwm.exe 16.94% |
| gates/7048093edb/resume/tail/247-1/engine.log | 2026-12-11T15:26:26.594+09:00 | 2026-12-11T15:26:32.577+09:00 | 높은 사용률 관측 없음 | nvcontainer.exe 37.93%, dwm.exe 17.97% |
| gates/7048093edb/resume/tail/248-1/engine.log | 2026-12-11T15:26:37.730+09:00 | 2026-12-11T15:27:01.415+09:00 | python.exe 13.82%, MsMpEng.exe 7.58% | nvcontainer.exe 42.06%, dwm.exe 18.45% |
| gates/7048093edb/resume/tail/249-1/engine.log | 2026-12-11T15:27:06.646+09:00 | 2026-12-11T15:27:14.603+09:00 | python.exe 9.39% | nvcontainer.exe 39.19%, dwm.exe 16.12% |
| gates/7048093edb/resume/tail/250-1/engine.log | 2026-12-11T15:27:19.806+09:00 | 2026-12-11T15:27:43.722+09:00 | python.exe 5.78% | nvcontainer.exe 43.88%, dwm.exe 18.06% |
| gates/7048093edb/resume/tail/251-1/engine.log | 2026-12-11T15:27:48.225+09:00 | 2026-12-11T15:28:10.454+09:00 | python.exe 10.33%, MsMpEng.exe 7.6% | nvcontainer.exe 43.73%, dwm.exe 18.32% |
| gates/7048093edb/resume/tail/252-1/engine.log | 2026-12-11T15:28:16.540+09:00 | 2026-12-11T15:28:24.389+09:00 | MsMpEng.exe 9.65%, python.exe 8.06% | nvcontainer.exe 40.15%, dwm.exe 15.7% |
| gates/7048093edb/resume/tail/253-1/engine.log | 2026-12-11T15:28:29.113+09:00 | 2026-12-11T15:28:42.980+09:00 | python.exe 11.69%, MsMpEng.exe 7.45% | nvcontainer.exe 41.89%, dwm.exe 17% |
| gates/7048093edb/resume/tail/254-1/engine.log | 2026-12-11T15:28:48.071+09:00 | 2026-12-11T15:28:53.459+09:00 | python.exe 8.01%, MsMpEng.exe 6.01% | nvcontainer.exe 43.57%, dwm.exe 13% |
| gates/7048093edb/resume/tail/255-1/engine.log | 2026-12-11T15:28:58.847+09:00 | 2026-12-11T15:29:30.540+09:00 | python.exe 13.09%, MsMpEng.exe 9.17%, chrome.exe 6.07% | nvcontainer.exe 43.19%, dwm.exe 19.84% |
| gates/7048093edb/resume/tail/256-1/engine.log | 2026-12-11T15:29:36.819+09:00 | 2026-12-11T15:30:06.986+09:00 | MsMpEng.exe 11.69%, python.exe 11.17% | nvcontainer.exe 44.09%, dwm.exe 17.9%, chrome.exe 13.91% |
| gates/7048093edb/resume/tail/257-1/engine.log | 2026-12-11T15:30:12.892+09:00 | 2026-12-11T15:30:20.408+09:00 | 높은 사용률 관측 없음 | nvcontainer.exe 40.39%, chrome.exe 14.91%, dwm.exe 12.66% |
| gates/7048093edb/resume/tail/258-1/engine.log | 2026-12-11T15:30:25.196+09:00 | 2026-12-11T15:30:35.523+09:00 | MsMpEng.exe 8.83%, python.exe 6.03% | nvcontainer.exe 37.53%, dwm.exe 12.77%, chrome.exe 10.56% |
| gates/7048093edb/resume/tail/259-1/engine.log | 2026-12-11T15:30:40.893+09:00 | 2026-12-11T15:30:45.807+09:00 | 높은 사용률 관측 없음 | nvcontainer.exe 39.22%, chrome.exe 11.11%, dwm.exe 10.54% |
| gates/7048093edb/resume/tail/260-1/engine.log | 2026-12-11T15:30:50.753+09:00 | 2026-12-11T15:30:57.430+09:00 | python.exe 8.35%, MsMpEng.exe 6.94% | nvcontainer.exe 39.27%, chrome.exe 12.39%, dwm.exe 11.9% |
| gates/7048093edb/resume/tail/261-1/engine.log | 2026-12-11T15:31:03.165+09:00 | 2026-12-11T15:31:12.525+09:00 | MsMpEng.exe 7.53% | nvcontainer.exe 40.45%, chrome.exe 11.79%, dwm.exe 10.56% |
| gates/7048093edb/resume/tail/262-1/engine.log | 2026-12-11T16:09:46.449+09:00 | 2026-12-11T16:09:52.166+09:00 | chrome.exe 5.43% | nvcontainer.exe 44.48%, dwm.exe 13.42%, chrome.exe 11.47% |
| gates/7048093edb/resume/tail/263-1/engine.log | 2026-12-11T16:09:57.484+09:00 | 2026-12-11T16:10:03.944+09:00 | 높은 사용률 관측 없음 | nvcontainer.exe 39.85%, dwm.exe 13.6%, chrome.exe 11.48% |
| gates/7048093edb/resume/tail/264-1/engine.log | 2026-12-11T16:10:08.639+09:00 | 2026-12-11T16:10:15.690+09:00 | chrome.exe 5.02% | nvcontainer.exe 31.81%, dwm.exe 10.12% |
| gates/7048093edb/resume/tail/265-1/engine.log | 2026-12-11T16:10:20.452+09:00 | 2026-12-11T16:10:30.191+09:00 | 높은 사용률 관측 없음 | nvcontainer.exe 36.98%, chrome.exe 13.38%, dwm.exe 13.09% |
| gates/7048093edb/resume/tail/266-1/engine.log | 2026-12-11T16:10:34.917+09:00 | 2026-12-11T16:10:41.065+09:00 | 높은 사용률 관측 없음 | nvcontainer.exe 37.7%, dwm.exe 13.03%, chrome.exe 12.7% |
| gates/7048093edb/resume/tail/267-1/engine.log | 2026-12-11T16:10:46.018+09:00 | 2026-12-11T16:10:52.496+09:00 | 높은 사용률 관측 없음 | nvcontainer.exe 45.56%, dwm.exe 14.39%, chrome.exe 13.18% |
| gates/7048093edb/resume/tail/268-1/engine.log | 2026-12-11T16:10:57.525+09:00 | 2026-12-11T16:11:16.109+09:00 | MsMpEng.exe 6.59%, explorer.exe 6.15%, python.exe 5.91% | nvcontainer.exe 40.21%, dwm.exe 14.26%, chrome.exe 13.67% |
| gates/7048093edb/resume/tail/269-1/engine.log | 2026-12-11T16:11:21.329+09:00 | 2026-12-11T16:11:35.776+09:00 | VBCSCompiler.exe 14.72%, MsMpEng.exe 12.02%, python.exe 11.2%, Economy.Tests.exe 8.79%, dotnet.exe 5.67% | nvcontainer.exe 40.59%, chrome.exe 14.28%, dwm.exe 13.33% |
| gates/7048093edb/resume/tail/270-1/engine.log | 2026-12-11T16:11:42.563+09:00 | 2026-12-11T16:11:51.228+09:00 | Economy.Tests.exe 7.81%, python.exe 7.3%, chrome.exe 5.48% | nvcontainer.exe 43.78%, dwm.exe 13.63%, chrome.exe 12.11% |
| gates/7048093edb/s/005-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/006-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/015-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/017-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/024-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/026-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/032-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/042-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/044-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/046-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/224-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/225-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/7048093edb/s/226-1/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/l-7048093edb/guard-first/first-display/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/l-7048093edb/guard-rotation/check/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| gates/l-7048093edb/guard-rotation/measure/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| resume/100k/708e9cbb403e/runs/baseline-end-3cd7a0dbf8/trial/engine.log | 2026-12-11T16:16:20.040+09:00 | 2026-12-11T16:17:06.492+09:00 | MsMpEng.exe 16.27%, chrome.exe 7.57%, System 6.72%, python.exe 5.3% | nvcontainer.exe 48.15%, dwm.exe 17.23%, chrome.exe 13.87% |
| resume/100k/708e9cbb403e/runs/diagnostic-fresh-final/trial/engine.log | 2026-12-11T16:21:51.878+09:00 | 2026-12-11T16:22:27.249+09:00 | Hermes.exe 9.81%, chrome.exe 7.46%, python.exe 7.3%, System 5.21% | nvcontainer.exe 39.24%, dwm.exe 16.14%, chrome.exe 12.97% |
| resume/100k/708e9cbb403e/runs/fresh-final-pair/04-timing100-b/engine.log | 2026-12-11T16:19:34.057+09:00 | 2026-12-11T16:20:18.661+09:00 | chrome.exe 8.68%, python.exe 6.89%, Hermes.exe 6.28%, MsMpEng.exe 6.03%, System 5.07% | nvcontainer.exe 45.6%, dwm.exe 17.13%, chrome.exe 14.16% |
| resume/100k/708e9cbb403e/runs/fresh-final-pair/05-timing100-c/engine.log | 2026-12-11T16:20:22.822+09:00 | 2026-12-11T16:20:59.348+09:00 | python.exe 9.65%, MsMpEng.exe 7.48%, VBCSCompiler.exe 7.32%, chrome.exe 5.57%, dotnet.exe 5.01% | nvcontainer.exe 42.79%, dwm.exe 15.27%, chrome.exe 13.89% |
| resume/100k/708e9cbb403e/runs/official1/00-timing100-b/engine.log | 2026-12-11T15:41:25.837+09:00 | 2026-12-11T15:42:09.306+09:00 | python.exe 12.53%, MsMpEng.exe 10.49% | nvcontainer.exe 53.54%, dwm.exe 14.75% |
| resume/100k/708e9cbb403e/runs/official1/01-timing100-c/engine.log | 2026-12-11T15:42:13.553+09:00 | 2026-12-11T15:42:46.685+09:00 | python.exe 9.69%, MsMpEng.exe 8.82% | nvcontainer.exe 51.37%, dwm.exe 15.95% |
| resume/100k/708e9cbb403e/runs/resumed1/01-timing100-c/engine.log | 2026-12-11T16:06:49.972+09:00 | 2026-12-11T16:07:21.633+09:00 | python.exe 8.53%, chrome.exe 8.14%, MsMpEng.exe 6.71%, Hermes.exe 5.28% | nvcontainer.exe 48.54%, dwm.exe 18.76%, chrome.exe 10.24% |
| resume/100k/708e9cbb403e/runs/resumed1/02-timing100-c/engine.log | 2026-12-11T16:07:25.293+09:00 | 2026-12-11T16:07:56.986+09:00 | MsMpEng.exe 10.58%, python.exe 6.88%, Hermes.exe 6.63%, System 5.57% | nvcontainer.exe 39.46%, dwm.exe 16.07%, chrome.exe 14.78% |
| resume/100k/708e9cbb403e/runs/resumed1/03-timing100-b/engine.log | 2026-12-11T16:08:00.360+09:00 | 2026-12-11T16:08:41.319+09:00 | VBCSCompiler.exe 16.66%, python.exe 10.68%, Economy.Tests.exe 7.53%, chrome.exe 7.06%, Hermes.exe 6.16%, dotnet.exe 5.87% | nvcontainer.exe 42.28%, dwm.exe 15.42%, chrome.exe 14.89% |
| resume/100k/708e9cbb403e/runs/resumed1/04-timing100-b/engine.log | 2026-12-11T16:08:45.547+09:00 | 2026-12-11T16:09:27.545+09:00 | MsMpEng.exe 10.74%, python.exe 8.52%, Economy.Tests.exe 8.51%, chrome.exe 8.19%, System 5.47% | nvcontainer.exe 51.29%, dwm.exe 27.01%, chrome.exe 13.83% |
| resume/100k/708e9cbb403e/runs/resumed2/04-timing100-b/engine.log | 2026-12-11T16:13:54.035+09:00 | 2026-12-11T16:14:38.327+09:00 | chrome.exe 10.66%, python.exe 7.8%, MsMpEng.exe 7.22%, System 6.01% | nvcontainer.exe 46.35%, dwm.exe 17.13%, chrome.exe 12.76% |
| resume/rotation/attempt-01/engine.log | 2026-12-11T15:31:30.138+09:00 | 2026-12-11T15:41:16.896+09:00 | python.exe 14.2%, MsMpEng.exe 13.57%, Economy.Tests.exe 8.42%, VBCSCompiler.exe 8.01%, System 6.95%, chrome.exe 6.46% | nvcontainer.exe 59.39%, chrome.exe 28.06%, dwm.exe 22.95% |
| visual/stages/09786bf8d4688ebf/runs/original/00-300k-b/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/01-300k-c/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/02-300k-c/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/03-300k-b/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/04-A-b/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/05-A-c/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/06-A-c/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/07-A-b/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/08-grades-b/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/09-grades-c/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/10-grades-c/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/11-grades-b/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/12-timing-b/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/13-timing-c/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/14-timing-c/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/15-timing-b/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/16-timing-b/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
| visual/stages/09786bf8d4688ebf/runs/original/17-timing-c/engine.log | 기록 없음 | 기록 없음 | 미관측 | 미관측 |
