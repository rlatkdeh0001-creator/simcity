extends RefCounted
## F7a/F7b: every on-screen string of the main menu, Esc menu, save/load card and settings
## card, in one table per language (DECISION_KO.md B, roadmap F7 "번역 틀").
## The settings value `language` picks the table (GameSettings.apply sets `language`).
## Only Korean is filled in; the English column is the frame for the F10 translation pass:
## an empty or missing entry falls back to Korean.
const KO := {
	"logo":"CITIES_DO",
	"new_city":"새 도시",
	"continue":"이어하기",
	"load":"불러오기",
	"settings":"설정",
	"quit":"종료",
	"no_saves":"저장된 도시가 없습니다",
	"pause_title":"일시정지",
	"resume":"계속",
	"save":"저장",
	"to_menu":"메인 메뉴로",
	"save_load_title":"저장 / 불러오기",
	"close":"닫기",
	"overwrite":"덮어쓰기",
	"rename":"이름 바꾸기",
	"delete":"삭제",
	"cancel":"취소",
	"confirm":"확인",
	"auto":"자동",
	"population":"인구 %s명",
	"game_date":"게임 날짜 %s",
	"saved_at":"저장 시각 %s",
	"date_format":"%d년 %d일",
	"preview_line":"인구 %s명 · %s",
	"delete_question":"‘%s’를 삭제할까요?",
	"rename_question":"새 이름",
	"manual_full":"수동 저장은 %d칸까지입니다",
	"load_failed":"저장한 도시를 열지 못했습니다.",
	"new_city_failed":"새 도시를 시작하지 못했습니다.",
	"default_name":"도시",
	# F7b settings card (s2-B)
	"tab_display":"화면",
	"tab_sound":"소리",
	"tab_game":"게임",
	"resolution":"해상도",
	"window_mode":"화면 모드",
	"windowed":"창 모드",
	"fullscreen":"전체화면",
	"vsync":"VSync",
	"off":"끔",
	"on":"켬",
	"fps_limit":"FPS 제한",
	"no_limit":"제한 없음",
	"volume_master":"전체 음량",
	"volume_music":"음악",
	"volume_sfx":"효과음",
	"autosave":"자동 저장 주기",
	"minutes":"%d분",
	"language":"언어",
	"defaults":"기본값",
	"apply":"적용",
	"settings_save_failed":"설정을 저장하지 못했습니다.",
	# F9 first-goals card (docs/concepts/f9-tutorial-20261219, B): one short goal line each.
	"tutorial_goals":"튜토리얼 안내",
	"tutorial_step_1":"도로를 고속도로에 잇기",
	"tutorial_step_2":"주거 구획 칠하기",
	"tutorial_step_3":"상업·공업 구획 칠하기",
	"tutorial_step_4":"발전소 짓고 전력선 잇기",
	"tutorial_step_5":"취수장·상하수관 잇기",
	"tutorial_step_6":"인구 500 · 마을",
	"tutorial_progress":"%d / %d",
	"tutorial_population":"%s / %s",
}
## Same keys as KO once translated; a missing or empty entry shows the Korean text.
## Filled before F10 (Steam); not translated in F7b.
const EN := {}
const T := {"ko":KO, "en":EN}
## Language names are shown in their own language, outside the per-language tables.
const LANGUAGES := [["ko", "한국어"], ["en", "English"]]
## Languages the settings card lets the player pick now (English stays disabled until filled).
const ENABLED := ["ko"]

static var language := "ko"

static func table(code: String = language) -> Dictionary:
	return T.get(code, KO)

static func text(key: String) -> String:
	var value: String = str(table().get(key, ""))
	return value if not value.is_empty() else str(KO.get(key, key))
