#!/usr/bin/env python3
"""Fail-closed Windows export. A valid export is not Windows/runtime acceptance.

python tools/release/build_windows.py --godot /path/to/4.7.2 --output /outside/project/build-attempt
Requires a complete clean Git checkout and official 4.7.2 Windows export templates.
No downloads, credentials, source edits, automatic commits or success from old artifacts.
"""
from __future__ import annotations
import argparse, configparser, hashlib, json, os
from pathlib import Path
import re, shutil, struct, subprocess, tempfile, time
ROOT = Path(__file__).resolve().parents[2]
ERROR = re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|(?m:^ERROR:)')
PRESET = 'Windows Desktop'

class BuildError(Exception):
    pass

def revision(project: Path) -> str:
    try:
        commit = subprocess.check_output(['git','-C',str(project),'rev-parse','--verify','HEAD'],
                                         text=True, encoding="utf-8",stderr=subprocess.PIPE,timeout=15).strip()
        dirty = subprocess.check_output(['git','-C',str(project),'status','--porcelain','--untracked-files=normal'],
                                        text=True, encoding="utf-8",stderr=subprocess.PIPE,timeout=15).strip()
    except (subprocess.SubprocessError, OSError) as ex:
        raise BuildError('A complete Git checkout is required; a text reconstruction is not a release source') from ex
    if not re.fullmatch(r'[0-9a-f]{40,64}',commit):
        raise BuildError('Invalid source revision')
    if dirty:
        raise BuildError('Source is dirty: commit source/UID changes before exporting')
    return commit

def check_preset(path: Path) -> str:
    cfg=configparser.ConfigParser(interpolation=None,strict=True)
    cfg.read(path,encoding='utf-8')
    matches=[s for s in cfg.sections() if cfg.get(s,'name',fallback='').strip('"')in (PRESET, "Windows")]
    if len(matches)!=1:
        raise BuildError('Exactly one Windows Desktop preset is required')
    s=matches[0];options=s+'.options'
    if cfg.get(s,'platform',fallback='').strip('"')!=PRESET:
        raise BuildError('Windows preset platform mismatch')
    if cfg.get(options,'binary_format/architecture',fallback='').strip('"')!='x86_64':
        raise BuildError('x86_64 is required')
    if cfg.get(options,'binary_format/embed_pck',fallback='')!='true':
        raise BuildError('This build contract requires an embedded PCK')
    return cfg.get(s, 'name').strip('"')

def check_executable(path: Path) -> dict:
    if not path.is_file() or path.is_symlink():
        raise BuildError('Exporter did not create a regular executable')
    size=path.stat().st_size
    if size<1024:
        raise BuildError('Executable is truncated')
    with path.open('rb') as f:
        header=f.read(64)
        if header[:2]!=b'MZ':raise BuildError('Not a Windows PE executable')
        offset=struct.unpack_from('<I',header,0x3c)[0]
        if offset<64 or offset+26>size:raise BuildError('Invalid PE offset')
        f.seek(offset);pe=f.read(26)
        if pe[:4]!=b'PE\0\0' or struct.unpack_from('<H',pe,4)[0]!=0x8664:
            raise BuildError('Not an AMD64 PE executable')
        if struct.unpack_from('<H',pe,24)[0]!=0x20b:
            raise BuildError('Not a PE32+ executable')
        f.seek(-12,2);footer=f.read(12)
        pack_size=struct.unpack_from('<Q',footer)[0]
        if footer[-4:]!=b'GDPC' or pack_size<16 or pack_size>size-12:
            raise BuildError('Embedded Godot pack footer missing/invalid')
        f.seek(size-12-pack_size)
        if f.read(4)!=b'GDPC':raise BuildError('Embedded pack header missing')
    digest=hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda:f.read(1024*1024),b''):digest.update(chunk)
    return dict(file=path.name,bytes=size,sha256=digest.hexdigest(),architecture='x86_64',embedded_pack=True)

def run_step(name: str, command: list[str], output: Path, budget: int, env: dict) -> dict:
    start=time.monotonic();log=output/(name+'.log');timed_out=False
    with log.open('wb') as stream:
        try:code=subprocess.run(command,stdout=stream,stderr=subprocess.STDOUT,timeout=budget,env=env).returncode
        except subprocess.TimeoutExpired:code=124;timed_out=True
    text=re.sub(r'\x1b\[[0-9;]*m','',log.read_text(encoding='utf-8',errors='replace'))
    errors=len(ERROR.findall(text));warnings=len(re.findall(r'(?m)^WARNING:',text))
    result=dict(step=name,exit_code=code,timeout=timed_out,engine_errors=errors,warnings=warnings,
                seconds=round(time.monotonic()-start,2),log=log.name)
    (output/(name+'.json')).write_text(json.dumps(result,indent=2)+'\n')
    if code!=0 or timed_out or errors:raise BuildError(name+' failed; see '+log.name)
    return result

def stage_templates(output: Path, source: Path | None = None) -> list[dict]:
    # Isolating XDG_DATA_HOME for saves must not hide installed export templates.
    source = (source or Path(os.environ.get('XDG_DATA_HOME', str(Path.home()/'.local/share')))/'godot/export_templates/4.7.2.stable').resolve()
    target=output/'user/godot/export_templates/4.7.2.stable'
    files=['windows_release_x86_64.exe','windows_debug_x86_64.exe']
    for name in files:
        if not (source/name).is_file() or (source/name).is_symlink():
            raise BuildError('Official Windows template missing: '+str(source/name)+'; use --templates DIR')
    target.mkdir(parents=True,exist_ok=True)
    result=[]
    for name in files:
        shutil.copyfile(source/name,target/name)
        result.append(dict(file=name,sha256=hashlib.sha256((target/name).read_bytes()).hexdigest()))
    return result

def build(project: Path, output: Path, godot: str, templates: Path | None = None) -> dict:
    project=project.resolve();output=output.resolve()
    if output.is_relative_to(project):raise BuildError('Output/logs/saves must be outside the project')
    if output.exists() and any(output.iterdir()):raise BuildError('Use a fresh output directory; old artifacts are not evidence')
    output.mkdir(parents=True,exist_ok=True)
    report=dict(protocol=1,status='failed',runtime_acceptance='not_assessed',hardware_acceptance='not_assessed',steps=[])
    try:
        if not (project/'project.godot').is_file():raise BuildError('project.godot missing')
        report['source_revision']=revision(project)
        preset = check_preset(project/'export_presets.cfg')
        executable=shutil.which(godot)
        if executable is None:raise BuildError('Godot executable not found')
        version=subprocess.check_output([executable,'--version'],text=True, encoding="utf-8",timeout=15).strip()
        if not version.startswith('4.7.2.stable.official.'):raise BuildError('Official Godot 4.7.2 stable required, got '+version)
        report['engine']=version
        report['templates']=stage_templates(output, templates)
        env=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',XDG_DATA_HOME=str(output/'user'))
        report['steps'].append(run_step('import',[executable,'--headless','--path',str(project),'--editor','--import','--quit'],output,600,env))
        if revision(project)!=report['source_revision']:raise BuildError('Source changed during import')
        with tempfile.TemporaryDirectory(prefix='export-',dir=output) as directory:
            target=Path(directory)/'VillaBreach.exe'
            report['steps'].append(run_step('export',[executable,'--headless','--path',str(project),'--export-release',preset,str(target)],output,900,env))
            artifact=check_executable(target)
            if revision(project)!=report['source_revision']:raise BuildError('Source changed during export')
            # Keep exporter-produced dependencies (e.g. DLLs), not only the exe.
            report['artifacts']=[]
            for file in sorted(Path(directory).rglob('*')):
                if file.is_symlink():raise BuildError('Export contains a symlink')
                if file.is_file():
                    rel=file.relative_to(directory)
                    report['artifacts'].append(dict(file=str(rel),bytes=file.stat().st_size,sha256=hashlib.sha256(file.read_bytes()).hexdigest()))
            artifact_dir=output/'game'
            shutil.copytree(directory,artifact_dir)
            report['executable']=artifact
            report['status']='exported_not_runtime_tested'
    except (BuildError, OSError, subprocess.SubprocessError, configparser.Error) as ex:
        report['error']=str(ex)
    (output/'build-manifest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    return report

def main() -> int:
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',default='godot');p.add_argument('--project',type=Path,default=ROOT);p.add_argument('--output',required=True,type=Path);p.add_argument('--templates',type=Path,help='Directory containing official 4.7.2 Windows templates (Linux default: XDG_DATA_HOME/godot/export_templates/4.7.2.stable)');a=p.parse_args()
    try:report=build(a.project,a.output,a.godot,a.templates)
    except BuildError as ex:p.error(str(ex))
    print(json.dumps(report,ensure_ascii=False,indent=2))
    return int(report['status']!='exported_not_runtime_tested')
if __name__=='__main__':raise SystemExit(main())