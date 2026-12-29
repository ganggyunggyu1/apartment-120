#!/usr/bin/env python3
"""소리 없는 15초 영상 두 개를 만든다. 창은 안 뜬다.

사용법: tools/make_clips.py <프레임을 둘 빈 임시 폴더> [running] [tainting]
프레임은 tools/final_shots.gd가 토막으로 나눠 그리고, 여기서 ffmpeg로 묶은 뒤 지운다.
"""
import subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FPS, PARTS, FRAMES = 30, 3, 450


def main():
    folder = Path(sys.argv[1]).resolve()
    folder.mkdir(parents=True, exist_ok=True)
    for clip in sys.argv[2:] or ["running", "tainting"]:
        jobs = [subprocess.Popen(["python3", str(ROOT / "tools/render.py"), "58", "res://tools/final_shots.tscn",
                                  "frames", clip, str(part), f"--out={folder}"], stdout=subprocess.PIPE, text=True)
                for part in range(PARTS)]
        for job in jobs:
            text = job.communicate()[0]
            if job.returncode:
                sys.exit(text)
        frames = sorted(folder.glob(f"{clip}_*.jpg"))
        if len(frames) != FRAMES:
            sys.exit(f"{clip}: 프레임이 {len(frames)}장이에요. {FRAMES}장이어야 해요")
        target = ROOT / "shots" / f"clip_{clip}.mp4"
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", str(folder / f"{clip}_%04d.jpg"),
                        "-an", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", "-movflags", "+faststart", str(target)], check=True)
        for frame in frames:
            frame.unlink()
        print(target, f"{target.stat().st_size / 1e6:.1f}MB")


main()
