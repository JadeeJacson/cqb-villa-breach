extends 'res://scripts/characters/ragdoll/death_field_showcase.gd'
const Tuning=preload('res://scripts/characters/ragdoll/death_tuning.gd')
const Names=['previous','current','strong']
var locked_seed:=100
var manual:=false
var panel:VBoxContainer
var controls:Dictionary={}
func specs()->Array:
 var result:Array=[]
 for i in 3:
  if group=='gun':
   result.append({'name':'Head / seed '+str(locked_seed),'fixture':'flat','part':'head','dir':Vector3.BACK})
   result.append({'name':'Left shin / seed '+str(locked_seed),'fixture':'flat','part':'shin_L','dir':Vector3.BACK})
  else:
   result.append({'name':'Blast near 1.2m','fixture':'flat','origin':Vector3(0,.12,-1.2)})
   result.append({'name':'Blast mid 3.0m','fixture':'flat','origin':Vector3(0,.12,-3.0)})
 return result
func reset_suite(value:int)->void:
 if not manual or tuning==null:tuning=Tuning.preset(Names[clampi(value,0,2)])
 await super.reset_suite(value)
 for row in rows:row.seed=locked_seed
 camera.position=Vector3(1.1,3.1,-9.8);camera.look_at(Vector3(0,.85,0));update_label()
 if not _capture and not is_instance_valid(panel):make_panel()
func update_label()->void:
 if not is_instance_valid(label) or tuning==null:return
 for key in controls:
  if controls[key] is SpinBox:controls[key].set_value_no_signal(float(tuning.values[key]))
 label.text='TUNING | STAGE33 | '+group.to_upper()+' / '+('CUSTOM' if manual else Names[page])+'\nGun '+str(tuning.values.gun_scale)+' / blast '+str(tuning.values.blast_multiplier)+' / seed '+str(locked_seed)+'\nSame pose, seed, camera and hit | bounded impulses'
func make_panel()->void:
 panel=VBoxContainer.new();panel.position=Vector2(740,12);label.get_parent().add_child(panel)
 var names:=OptionButton.new()
 for item in Names:names.add_item(item)
 names.select(1);panel.add_child(names)
 names.item_selected.connect(func(i):
  if not busy:manual=false;reset_suite(i))
 for key in ['gun_scale','blast_multiplier']:
  var title:=Label.new();title.text=key;panel.add_child(title)
  var spin:=SpinBox.new();spin.min_value=0;spin.max_value=4;spin.step=.1;spin.value=2;panel.add_child(spin);controls[key]=spin
  spin.value_changed.connect(func(v):manual=true;var data:Dictionary=tuning.values.duplicate(true);data[key]=v;tuning.configure(data);update_label())
 var seed_spin:=SpinBox.new();seed_spin.min_value=0;seed_spin.max_value=1000000;seed_spin.value=locked_seed;panel.add_child(seed_spin);seed_spin.value_changed.connect(func(v):locked_seed=int(v);update_label())
 for item in ['Restart','Save','Load']:
  var button:=Button.new();button.text=item;panel.add_child(button)
  button.pressed.connect(func():
   if busy:return
   if item=='Save':tuning.save_json('user://death-tuning.json')
   elif item=='Load':
    if tuning.load_json('user://death-tuning.json')=='':manual=true;reset_suite(page)
   else:reset_suite(page))
