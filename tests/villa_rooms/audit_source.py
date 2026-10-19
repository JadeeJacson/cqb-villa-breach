"""Run inside Blender after opening the delivered editable source."""
import bpy,json,sys,hashlib
from pathlib import Path
out=Path(sys.argv[sys.argv.index('--')+1]);
images=[im for im in bpy.data.images if im.source=='FILE']
report={'blender':bpy.app.version_string,'objects':len(bpy.context.scene.objects),'meshes':len([o for o in bpy.context.scene.objects if o.type=='MESH']),'images':len(images),'packed':sum(bool(im.packed_file) for im in images),'unpacked':[im.name for im in images if not im.packed_file],'collections':[c.name for c in bpy.data.collections]}
assert len(images)>=15 and not report['unpacked']
assert any('DrapedDuvet' in o.name for o in bpy.context.scene.objects)
report['source_sha256']=hashlib.sha256(Path(bpy.data.filepath).read_bytes()).hexdigest()
out.write_text(json.dumps(report,indent=2)+'\n');print('EDITABLE_SOURCE_AUDIT_OK',json.dumps(report))
