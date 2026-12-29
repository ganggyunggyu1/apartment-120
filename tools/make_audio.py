#!/usr/bin/env python3
"""〈120세대〉 소리 파일 검사. 표준 모듈만 쓴다.

data/sounds.json 의 목록과 data/lines.json 의 대사가 assets/audio 의 파일과 맞는지 본다.
예전의 임시 음성(맥 say) 생성은 진짜 녹음을 덮어쓰지 않게 뺐다.

사용법: tools/make_audio.py
"""
import json
import math
import sys
import wave
from array import array
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "audio"


def check():
    sounds = json.loads((ROOT / "data" / "sounds.json").read_text(encoding="utf-8"))["목록"]
    lines = json.loads((ROOT / "data" / "lines.json").read_text(encoding="utf-8"))["lines"]
    bad = []
    listed = {e["키"] for e in sounds}
    bad += [f"{k}: 대사가 목록에 없음" for k in lines if k not in listed]
    bad += [f"{p.stem}: 파일이 목록에 없음" for p in sorted(OUT.glob("*.wav")) if p.stem not in listed]
    total = 0
    for entry in sounds:
        name = entry["키"]
        path = OUT / f"{name}.wav"
        if not path.exists():
            bad.append(f"{name}: 파일 없음")
            continue
        total += path.stat().st_size
        with wave.open(str(path)) as w:
            sec = w.getnframes() / w.getframerate()
            data = array("h", w.readframes(w.getnframes()))
        if sys.byteorder == "big":
            data.byteswap()
        peak = max(map(abs, data)) / 32767
        rms = math.sqrt(sum(x * x for x in data) / len(data)) / 32767
        if rms < 10 ** (-45 / 20):
            bad.append(f"{name}: 거의 무음")
        if peak > 0.999:
            bad.append(f"{name}: 잘림")
        if name in lines:
            if entry.get("대사") != lines[name]["text"]:
                bad.append(f"{name}: 목록의 글이 lines.json 과 다름")
            if sec > 7.0 and name != "chief_back_open":
                bad.append(f"{name}: {sec:.2f}초 (7초 넘음)")
        if abs(sec - entry["초"]) > 0.05:
            bad.append(f"{name}: 길이 {sec:.2f}초, 목록은 {entry['초']}초")
    print(f"파일 {len(sounds)}개, 대사 {len(lines)}줄, 원본 {total / 1e6:.1f}MB")
    print("문제 " + str(len(bad)), *bad, sep="\n")
    return not bad


if __name__ == "__main__":
    sys.exit(0 if check() else 1)
