#!/usr/bin/env python3
"""Read-only coverage gate, not visual acceptance and never a ledger writer."""
from pathlib import Path
import csv,json,sys
ROOT=Path(__file__).resolve().parents[2]
def verify(rows):
    matrix=list(csv.DictReader((ROOT/'docs/qa/villa-round1/inspection-matrix.csv').open()))
    expected={x['check_id'] for x in matrix if x['kind'] in ('region','door')}
    originals=[x for x in rows if not x.get('door_open',False)]
    opened=[x for x in rows if x.get('door_open',False)]
    assert len(rows)==448 and len({x['id'] for x in rows})==448,'448 unique views required'
    assert len(originals)==388 and {x['check_id'] for x in originals}==expected,'original visual coverage mismatch'
    assert len(opened)==60 and len({(x['portal_id'],x['portal_side']) for x in opened})==60,'30 doors x2 open sides required'
    assert all(x['id'].startswith('open--') and 'NO inspection torch' in x.get('purpose','') for x in opened),'normal open-light scope not explicit'
    assert all(0<float(x.get('fov',75))<150 and x['position']!=x['target'] for x in rows),'invalid camera'
    return len(expected),len(opened)
def main():
    rows=json.loads((ROOT/'data/qa/villa_round1_acceptance_views.json').read_text(encoding="utf-8"))
    print('CAPTURE-PLAN original=%d open=%d; coverage only, NOT acceptance'%verify(rows))
    for label,damaged in [('missing-open',rows[:-60]),('duplicate',rows+[rows[0]]),('missing-original',rows[1:])]:
        try:verify(damaged)
        except AssertionError:print('negative control correctly rejected:',label)
        else:raise AssertionError('negative control silently accepted: '+label)
    print('CAPTURE-PLAN passed=4 failed=0')
if __name__=='__main__':main()
