"""Build a portable isolated Windows mission candidate from verified runtime sources.
Requires the unmodified official Godot Windows ZIP and its license/notice files.
No credentials, import cache, career saves or signed source URLs are packaged.
"""
from pathlib import Path
import argparse
import hashlib
import json
import shutil
import zipfile
from production_fixture import make_fixture, SCENE

MISSION = 'res://scenes/dev/depot_reset_mission.tscn'
ENGINE_SHA256 = '731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953'
ENGINE_URL = 'https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip'

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def build(source, output, engine_zip, license_path, notices_path):
    if output == source or source in output.parents or output in source.parents:
        raise ValueError('output must not overlap source')
    if output.exists() or output.with_suffix('.zip').exists():
        raise ValueError('output folder and ZIP must both be new')
    if sha(engine_zip)!=ENGINE_SHA256:
        raise ValueError('engine archive differs from the pinned official-release download')
    output.mkdir(parents=True)
    game = make_fixture(source, output / 'game')
    settings = game / 'project.godot'
    settings.write_text(settings.read_text(encoding="utf-8").replace(SCENE, MISSION).replace(
        'renderer/rendering_method="forward_plus"','renderer/rendering_method="gl_compatibility"'))
    for old_launcher in game.glob('*.bat'):
        old_launcher.unlink()
    engines = output / 'engine'
    engines.mkdir()
    with zipfile.ZipFile(engine_zip) as archive:
        names = archive.namelist()
        expected = ['Godot_v4.7.2-stable_win64.exe','Godot_v4.7.2-stable_win64_console.exe']
        if sorted(names) != sorted(expected):
            raise ValueError('unexpected engine ZIP entries')
        for name in expected:
            data = archive.read(name)
            if data[:2]!=b'MZ':
                raise ValueError('not a PE executable: '+name)
            (engines / name).write_bytes(data)
    shutil.copy2(license_path, engines / 'LICENSE.txt')
    shutil.copy2(notices_path, engines / 'COPYRIGHT.txt')
    launcher = '''@echo off
setlocal
cd /d "%~dp0"
echo North Depot Reset - preparing resources. First launch may take a minute.
"%~dp0engine\\Godot_v4.7.2-stable_win64_console.exe" --headless --editor --import --path "%~dp0game" > "%~dp0first-run-import.log" 2>&1
if errorlevel 1 (
  echo Import failed. See first-run-import.log. No fallback map was launched.
  pause
  exit /b 1
)
findstr /c:"SCRIPT ERROR:" /c:"ERROR:" "%~dp0first-run-import.log" >nul
if not errorlevel 1 (
  echo Import reported an engine error. See first-run-import.log.
  pause
  exit /b 2
)
start "North Depot Reset" "%~dp0engine\\Godot_v4.7.2-stable_win64.exe" --path "%~dp0game" -- --depot-seed=%RANDOM%
endlocal
'''
    (output / 'START-DEPOT.bat').write_bytes(launcher.replace('\n','\r\n').encode('ascii'))
    (output / 'README-先读.md').write_text('''# 北仓重置 · 可玩任务验收包

解压后双击 `START-DEPOT.bat`。已包含官方 Godot 4.7.2 Windows 64 位引擎，无需另装 Godot 或 Python。首次启动会导入资源，日志在 `first-run-import.log`。启动器每次生成一个布局种子，同局重开保留种子。

这是独立的新仓库任务，不是整个原游戏仓库的完整副本，也不覆盖原游戏安装或生涯。保存目录为 `VillaBreachDepotResetLab`。

## 任务

制服全部嫌犯（击毙或上铐），收齐三处物证，将两名人质真正护送到西南撤离区，再由玩家返回。割带不等于撤离，八米牵引规则仍有效。档案室上锁，需要先破门。人质死亡或玩家阵亡进入失败结算。

## 操作

WASD 移动、鼠标观察、左键射击、右键瞄准、R 换弹、F 交互、Q/E 倾斜、X 喊话、F1/F2 搭档跟随/待命、Esc 暂停与键位设置、F5 同种子重开。其他操作以暂停菜单为准。

## 证据与边界

原版玩家、敌人、搭档、人质、门、武器、HUD 与结算链路；不是代理胶囊漫游。自动验证报告随工程文档提供。

当前版本是可玩验收候选，不是最终美术或性能发布版：评级时间线为初始设计值；没有真人盲玩记录、Windows 主机实跑记录或目标显卡性能证明。Linux 官方同版引擎运行同一任务，图像使用软件 OpenGL 渲染检查。没有把这些结果冒充 Windows/GPU 验收，也没有改原游戏默认仓库选择。

本包只用于项目内部验收与继续制作。Godot 的许可和第三方声明位于 `engine`；角色资产及字体来源见游戏内 `THIRD_PARTY_NOTICES.md`、`art_sources/characters/v2`、`fonts/OFL.txt`。项目自身与用户库资产的权利仍归原权利人；本包不重新许可整个游戏。
''')
    provenance = {'engine_url':ENGINE_URL,'engine_zip_sha256':sha(engine_zip),
        'scope':'Isolated playable mission candidate; Windows executable not run on this Linux host.',
        'files':{str(p.relative_to(output)):sha(p) for p in sorted(output.rglob('*')) if p.is_file()}}
    (output / 'BUILD-MANIFEST.json').write_text(json.dumps(provenance,ensure_ascii=False,indent=2)+'\n')
    target = output.with_suffix('.zip')
    with zipfile.ZipFile(target,'w',zipfile.ZIP_DEFLATED,compresslevel=5) as archive:
        for path in sorted(output.rglob('*')):
            if path.is_file():
                info = zipfile.ZipInfo(str(Path(output.name) / path.relative_to(output)),date_time=(2026,10,23,0,0,0))
                info.compress_type = zipfile.ZIP_DEFLATED
                info.external_attr = 0o644 << 16
                archive.writestr(info,path.read_bytes())
    return target

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path,default=Path(__file__).resolve().parents[2])
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--engine-zip',type=Path,required=True)
    parser.add_argument('--engine-license',type=Path,required=True)
    parser.add_argument('--engine-notices',type=Path,required=True)
    a = parser.parse_args()
    print(build(a.source.resolve(),a.output.resolve(),a.engine_zip.resolve(),a.engine_license.resolve(),a.engine_notices.resolve()))
