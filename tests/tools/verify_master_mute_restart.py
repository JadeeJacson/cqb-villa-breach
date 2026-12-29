"""Start the actual project three separate times in an isolated temporary user profile."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[2]

def verify(godot):
    # Keep every profile write separate from the developer/player's real settings.
    with tempfile.TemporaryDirectory(prefix="cqb-audio-restart-") as temp:
        root=Path(temp).resolve()
        (root/".isolated-mute-profile").touch()
        env=dict(os.environ)
        for var,folder in [('HOME','home'),('XDG_DATA_HOME','data'),('XDG_CACHE_HOME','cache'),('XDG_CONFIG_HOME','config'),
                           ('APPDATA','roaming'),('LOCALAPPDATA','local')]:
            path=root/folder;path.mkdir();env[var]=str(path)
        env['CQB_MUTE_TEST_PROFILE']=str(root)
        total=0
        for mode,cnt in [('write-muted',2),('reopen-muted',4),('reopen-audible',3)]:
            r=subprocess.run([godot,'--headless','--path',str(ROOT),'res://tests/ui/test_master_mute.tscn','--',mode],
                             env=env,capture_output=True,text=True,timeout=75)
            log=r.stdout+'\n'+r.stderr
            row=re.search(r'\[MUTE-RESTART\] mode='+mode+r' checks=(\d+) failed=(\d+)',log)
            if r.returncode or 'ERROR:' in log or not row or tuple(map(int,row.groups()))!=(cnt,0):
                raise RuntimeError(mode+': '+log[-3000:])
            print(mode,'PASS',cnt);total+=cnt
        print(f'MASTER_MUTE_THREE_PROCESSES {total}/{total}')

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',default='godot')
    verify(p.parse_args().godot)
