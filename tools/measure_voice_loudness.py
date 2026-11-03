"""语音响度对表工具：量 assets/voice 全部 mp3 的组均值 LUFS，与
audio_manager.gd 的 VOICE_GROUP_TRIM_DB 对照（trim 应等于 -8 + (-23 - 组均值)，
容差 ±2 LU）。新语音文件入库后跑一次；红了就按打印的新值更新增益表。

用法：python3 tools/measure_voice_loudness.py [--target -23.0]
需要 PATH 里有 ffmpeg。退出码：全部对得上 0，有组漂移/缺表 1。
"""
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    target = -23.0
    if "--target" in sys.argv:
        target = float(sys.argv[sys.argv.index("--target") + 1])
    src = (ROOT / "scripts/core/audio_manager.gd").read_text(encoding="utf-8")
    block = src.split("VOICE_GROUP_TRIM_DB := {", 1)[1].split("}", 1)[0]
    table = {k: float(v) for k, v in re.findall(r'"([^"]+)":\s*(-?[\d.]+)', block)}

    groups: dict[str, list[float]] = defaultdict(list)
    for f in sorted((ROOT / "assets/voice").glob("*.mp3")):
        group = re.match(r"(.+)_\d+\.mp3$", f.name).group(1)
        err = subprocess.run(
            ["ffmpeg", "-i", str(f), "-af", "loudnorm=print_format=json", "-f", "null", "-"],
            capture_output=True, text=True).stderr
        groups[group].append(float(re.search(r'"input_i"\s*:\s*"(-?[\d.]+)"', err).group(1)))

    bad = 0
    for g in sorted(set(groups) | set(table)):
        if g not in groups:
            print(f"[漂移] {g}: 增益表里有、磁盘上没有")
            bad += 1
            continue
        if g not in table:
            print(f"[缺表] {g}: 磁盘上有、增益表里没有")
            bad += 1
            continue
        mean = sum(groups[g]) / len(groups[g])
        want = -8.0 + (target - mean)
        drift = table[g] - want
        flag = "" if abs(drift) <= 2.0 else "  <-- 超 ±2 LU，按 want 更新增益表"
        if flag:
            bad += 1
        print(f"{g}: 实测 {mean:.2f} LUFS（{len(groups[g])} 条） 表内 {table[g]:.1f} 应为 {want:.1f}{flag}")
    print("结论：", "全部对得上" if bad == 0 else f"{bad} 组要处理")
    return 0 if bad == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
