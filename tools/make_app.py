#!/usr/bin/env python3
"""더블클릭으로 켜는 120세대.app을 만든다. 엔진을 담지 않고 /Applications/Godot.app으로 이 폴더를 여는 작은 묶음이다.

사용법: python3 tools/make_app.py [--icon]
--icon을 주면 앱 그림도 게임 그림으로 다시 만든다(assets/app_icon.png). 창은 안 뜬다.
다른 컴퓨터에 주는 판이 아니다. 그러려면 Godot 내보내기 틀을 받아 내보내야 한다.
"""
import plistlib, shlex, shutil, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "120세대.app"
ICON = ROOT / "assets/app_icon.png"
SIDE, BODY, CORNER = 1024, 824, 185     # 맥 앱 그림의 칸: 1024 안에 824짜리 둥근 네모

RUN = """#!/bin/zsh
# 이 폴더의 게임을 Godot으로 켠다. 앱을 프로젝트 밖으로 옮겨도 찾을 수 있게 원래 자리도 적어 둔다.
project="${0:A:h:h:h:h}"
[[ -f "$project/project.godot" ]] || project=%s
godot=/Applications/Godot.app/Contents/MacOS/Godot
if [[ ! -x "$godot" ]]; then
  osascript -e 'display alert "Godot 없음" message "응용 프로그램 폴더에 Godot 4.8이 있어야 실행돼요."'
  exit 1
fi
if [[ ! -f "$project/project.godot" ]]; then
  osascript -e 'display alert "게임 폴더 없음" message "120세대.app을 interphone-120 폴더에 넣고 다시 실행하세요."'
  exit 1
fi
have="$("$godot" --version 2>/dev/null)"
if [[ "$have" != 4.8* ]]; then
  osascript -e 'display alert "Godot 4.8 필요" message "응용 프로그램 폴더의 Godot을 4.8로 바꾸고 다시 실행하세요."'
  exit 1
fi
# 그림과 소리를 엔진이 읽는 꼴로 바꿔 둔다. 다 끝난 뒤에만 표시를 남긴다. 하다가 꺼졌거나 엔진이나 재료가 바뀌었으면 다시 한다.
done_mark="$project/.godot/app_ready"
if [[ ! -f "$done_mark" || "$(<"$done_mark")" != "$have" || -n "$(find "$project/assets" -type f -newer "$done_mark" -print -quit)" ]]; then
  osascript -e 'display notification "첫 실행을 준비하고 있어요. 1분쯤 걸려요." with title "120세대"'
  rm -f "$done_mark"
  log="${TMPDIR:-/tmp}/interphone120-import.log"
  "$godot" --headless --path "$project" --import >"$log" 2>&1
  result=$?
  want=$(find "$project/assets" -name '*.import' | wc -l)
  got=$(find "$project/.godot/imported" -name '*.md5' 2>/dev/null | wc -l)
  if (( result != 0 || got < want )); then
    osascript -e 'display alert "게임 준비 실패" message "디스크 여유 공간이 1GB 이상인지 확인하고 다시 실행하세요."'
    exit 1
  fi
  print -r -- "$have" > "$done_mark"
fi
exec "$godot" --path "$project" "$@"
"""


def draw_icon():
    from PIL import Image, ImageDraw, ImageFilter, ImageOps
    with tempfile.TemporaryDirectory() as folder:
        done = subprocess.run([sys.executable, str(ROOT / "tools/render.py"), "50", "res://tools/app_icon.tscn", folder], capture_output=True, text=True)
        if done.returncode:
            sys.exit(done.stdout)
        town = Image.open(folder + "/town.png").convert("RGB")
        phone = Image.open(folder + "/phone.png").convert("RGBA")
    body = town.resize((BODY, BODY), Image.LANCZOS)
    odd = (386, 108, 436, 131)               # 창 하나만 다른 색. 제목 글자와 같은 뜻이다
    pink = Image.new("RGB", (odd[2] - odd[0], odd[3] - odd[1]), (255, 84, 170))
    body.paste(Image.blend(ImageOps.autocontrast(body.crop(odd).convert("L")).convert("RGB"), pink, .62), odd[:2])
    body = body.filter(ImageFilter.GaussianBlur(1.8)).convert("RGBA")
    # 아래쪽을 어둡게 눌러 인터폰이 떠 보이지 않게 한다.
    shade = Image.linear_gradient("L").resize((BODY, BODY)).point(lambda v: int(max(0, v - 70) * 1.25))
    body = Image.composite(Image.new("RGBA", body.size, (14, 22, 26, 255)), body, shade)
    box = phone.getbbox()
    phone = phone.crop(box)
    wide = int(BODY * 1.02)
    phone = phone.resize((wide, int(phone.height * wide / phone.width)), Image.LANCZOS)
    at = (int((BODY - wide) * .5), int(BODY * 1.03) - phone.height)
    dark = Image.new("RGBA", body.size, (0, 0, 0, 0))
    dark.paste((0, 0, 0, 190), (at[0], at[1] + 26), phone.getchannel("A"))
    body.alpha_composite(dark.filter(ImageFilter.GaussianBlur(22)))
    stand = Image.new("RGBA", body.size, (0, 0, 0, 0))
    stand.paste(phone, at)
    body.alpha_composite(stand)
    big = Image.new("L", (BODY * 4, BODY * 4), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, BODY * 4 - 1, BODY * 4 - 1), CORNER * 4, fill=255)
    out = Image.new("RGBA", (SIDE, SIDE), (0, 0, 0, 0))
    out.paste(body, ((SIDE - BODY) // 2,) * 2, big.resize((BODY, BODY), Image.LANCZOS))
    out.save(ICON)
    print("그림", ICON)


def pack_icon(target):
    with tempfile.TemporaryDirectory() as folder:
        pack = Path(folder) / "app.iconset"
        pack.mkdir()
        for side in (16, 32, 128, 256, 512):
            for times in (1, 2):
                name = f"icon_{side}x{side}{'@2x' if times == 2 else ''}.png"
                subprocess.run(["sips", "-z", str(side * times), str(side * times), str(ICON), "--out", str(pack / name)], check=True, capture_output=True)
        subprocess.run(["iconutil", "-c", "icns", str(pack), "-o", str(target)], check=True)


def main():
    if "--icon" in sys.argv or not ICON.exists():
        draw_icon()
    if APP.exists():
        shutil.rmtree(APP)
    (APP / "Contents/MacOS").mkdir(parents=True)
    (APP / "Contents/Resources").mkdir()
    run = APP / "Contents/MacOS/run"
    run.write_text(RUN % shlex.quote(str(ROOT)))
    run.chmod(0o755)
    pack_icon(APP / "Contents/Resources/app.icns")
    (APP / "Contents/Info.plist").write_bytes(plistlib.dumps({
        "CFBundleName": "120세대", "CFBundleDisplayName": "120세대", "CFBundleIdentifier": "local.interphone120",
        "CFBundleExecutable": "run", "CFBundleIconFile": "app", "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "0.2.0", "CFBundleVersion": "2", "CFBundleDevelopmentRegion": "ko",
        "CFBundleInfoDictionaryVersion": "6.0", "LSMinimumSystemVersion": "11.0", "NSHighResolutionCapable": True,
        "LSApplicationCategoryType": "public.app-category.simulation-games",
        # 실행 파일이 스크립트라 맥이 어느 칩용인지 몰라 로제타를 찾는 일이 있다. 칩을 적어 막는다.
        "LSArchitecturePriority": ["arm64", "x86_64"], "LSRequiresNativeExecution": True,
    }))
    print(APP)


main()
