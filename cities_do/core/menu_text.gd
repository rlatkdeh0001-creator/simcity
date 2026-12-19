extends RefCounted
## F7a: every on-screen string of the main menu, Esc menu and save/load card, in one table
## so the F7b translation pass can swap this file (DECISION_KO.md B, user choice 2026-12-09).
const T := {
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
}

static func text(key: String) -> String:
	return T.get(key, key)
