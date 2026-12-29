#!/usr/bin/env python3
"""창을 띄우지 않고 장면을 실제 GPU로 그린다. 사용자의 앞 창을 건드리지 않는다.

사용법: tools/render.py <제한 초> <장면 경로> [게임 인자...]
Godot 맥판의 내장(embedded) 모드는 디버그 연결이 있어야 켜져서, 받기만 하는 로컬 서버를 함께 띄운다.
장면 쪽에서는 RenderingServer.force_draw(false)로 그리고 끝나면 get_tree().quit()을 부른다.
"""
import os, socket, subprocess, sys, threading
from pathlib import Path

GODOT = "/Applications/Godot.app/Contents/MacOS/Godot"
ROOT = Path(__file__).resolve().parent.parent


def drain(server):
    try:
        conn, _ = server.accept()
        while conn.recv(65536):
            pass
    except OSError:
        pass


def main():
    limit, scene, extra = float(sys.argv[1]), sys.argv[2], sys.argv[3:]
    server = socket.create_server(("127.0.0.1", 0))
    threading.Thread(target=drain, args=(server,), daemon=True).start()
    cmd = [GODOT, "--path", str(ROOT), "--audio-driver", "Dummy", "--embedded",
           "--remote-debug", f"tcp://127.0.0.1:{server.getsockname()[1]}",
           "--wid", "1", "--editor-pid", str(os.getpid()), scene, "--", *extra]
    try:
        r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=limit)
        out, code = r.stdout, r.returncode
    except subprocess.TimeoutExpired as e:
        out, code = e.stdout or b"", 124
    text = out.decode("utf-8", "replace")
    print(text[-6000:])
    if code == 0 and ("SCRIPT ERROR" in text or "Parse Error" in text):
        code = 1
    print(f"종료 코드 {code}")
    sys.exit(code)


main()
