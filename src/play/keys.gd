extends RefCounted
## 조작키 표 하나. 자판을 이름으로 바꾸는 일도, 메뉴의 도움말도 이 표에서 읽는다. 마우스와 트랙패드는 hands.gd가 읽는다.
## 한글 입력 상태에서도 되게 글자가 아니라 자판 자리로 본다.

const CMD := 1        ## Mac은 Command, 나머지는 Ctrl
const SHIFT := 2

## 도구 칸의 차례. 1~9
const TOOLS: Array[StringName] = [
	&"belt", &"tunnel", &"splitter", &"molder", &"winder", &"assembler", &"tester", &"filter", &"trash",
]

## [부를 일, 넘길 값, 자판, 같이 누르는 것]. 부를 일은 Main.act()의 이름이다.
const TABLE: Array[Array] = [
	[&"pick_same", null, KEY_Q, 0],
	[&"rotate", 1, KEY_R, 0],
	[&"rotate", -1, KEY_R, SHIFT],
	[&"flip", null, KEY_F, 0],
	[&"erase", null, KEY_X, 0],
	[&"remove_picked", null, KEY_DELETE, 0],
	[&"remove_picked", null, KEY_BACKSPACE, 0],
	[&"undo", null, KEY_Z, 0],
	[&"undo", null, KEY_Z, CMD],
	[&"redo", null, KEY_Z, CMD | SHIFT],
	[&"redo", null, KEY_Y, CMD],
	[&"copy", null, KEY_C, CMD],
	[&"paste", null, KEY_V, CMD],
	[&"pause", null, KEY_SPACE, 0],
	[&"speed", null, KEY_TAB, 0],
	[&"follow", null, KEY_T, 0],
	[&"hide_text", null, KEY_H, 0],
	[&"fullscreen", null, KEY_F11, 0],
	[&"turn_view", -1, KEY_BRACKETLEFT, 0],
	[&"turn_view", 1, KEY_BRACKETRIGHT, 0],
	[&"zoom", 1, KEY_EQUAL, 0],
	[&"zoom", -1, KEY_MINUS, 0],
	[&"home_view", null, KEY_0, 0],
	[&"escape", null, KEY_ESCAPE, 0],
]

## 누르고 있는 동안 화면을 옮기는 자판
const WAYS := {
	KEY_W: Vector2(0, -1), KEY_S: Vector2(0, 1), KEY_A: Vector2(-1, 0), KEY_D: Vector2(1, 0),
	KEY_UP: Vector2(0, -1), KEY_DOWN: Vector2(0, 1), KEY_LEFT: Vector2(-1, 0), KEY_RIGHT: Vector2(1, 0),
}

## 메뉴에 늘 크게 보이는 것. 이 넷이면 한 판을 끝까지 할 수 있다
const FIRST_HELP: Array[Array] = [
	["좌클릭", "놓기, 드래그로 벨트 잇기"],
	["우클릭", "치우기"],
	["R", "돌리기"],
	["Space", "멈추고 짓기, 계속하기"],
]
## 메뉴에서 펼쳐 보는 도움말. [누르는 것, 하는 일]
const HELP: Array[Array] = [
	["1 ~ 9", "도구 선택"],
	["좌클릭", "놓기, 드래그로 벨트 잇기"],
	["우클릭, X", "치우기"],
	["R, Shift+R", "돌리기"],
	["Q", "가리킨 것과 같은 도구 선택"],
	["F", "판별기 뒤집기"],
	["Shift+드래그(벨트)", "기계 밑으로 지나가기"],
	["빈손으로 드래그", "기계 옮기기"],
	["Shift+드래그(빈손)", "여러 개 선택"],
	["Z", "되돌리기"],
	["{cmd}+Shift+Z", "다시 실행"],
	["{cmd}+C, {cmd}+V", "복사, 붙여넣기"],
	["Space, Tab", "멈춤, 배속"],
	["W A S D, 두 손가락 스크롤", "화면 이동"],
	["휠, 두 손가락 벌리기", "확대, 축소"],
	["{alt}+드래그, [ ]", "화면 회전"],
	["0", "시점 초기화"],
	["T", "가리킨 물건 따라가기"],
	["H", "UI 숨기기"],
]


static func key_of(event: InputEventKey) -> Key:
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode


## 누른 자판이 뜻하는 일 [이름, 값]. 없으면 빈 배열. 도구는 [&"tool", 종류]
static func read(event: InputEventKey) -> Array:
	var key := key_of(event)
	var mods := (CMD if event.is_command_or_control_pressed() else 0) | (SHIFT if event.shift_pressed else 0)
	if mods == 0 and key >= KEY_1 and key <= KEY_9:
		return [&"tool", TOOLS[key - KEY_1]]
	for row in TABLE:
		if row[2] == key and row[3] == mods:
			return [row[0], row[1]]
	return []


## 이 컴퓨터에서 Cmd 자리에 쓰는 자판 이름
static func command() -> String:
	return "Cmd" if OS.get_name() == "macOS" else "Ctrl"


static func help() -> Array[Array]:
	var alt := "Option" if OS.get_name() == "macOS" else "Alt"
	var out: Array[Array] = []
	for row in HELP:
		out.append([String(row[0]).format({"cmd": command(), "alt": alt}), row[1]])
	return out
