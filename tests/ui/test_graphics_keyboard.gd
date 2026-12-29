extends Node3D
const PanelScript=preload("res://scripts/ui/graphics_panel.gd")
var checks:=0
var failed:=0
func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _ok(ok:bool,text:String)->void:
	checks+=1
	if not ok:failed+=1;print("KEYBOARD_FAIL ",text)
func _key(which:Key,shift:=false,to:Viewport=null)->void:
	var receiver:=to if to!=null else get_viewport()
	var e:=InputEventKey.new()
	e.keycode=which;e.physical_keycode=which;e.shift_pressed=shift;e.pressed=true
	receiver.push_input(e)
	var release:=e.duplicate() as InputEventKey;release.pressed=false
	receiver.push_input(release)
	await get_tree().process_frame
func _focused()->Control:return get_viewport().gui_get_focus_owner()
func _button_named(n:Node,caption:String)->Button:
	for b in n.find_children("*","Button",true,false):
		if (b as Button).text.replace(" ","")==caption:return b
	return null
func _run()->void:
	GameState.auto_start=false
	var main:Node=(load(String(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
	add_child(main)
	for i in 18:await get_tree().process_frame
	var menu:=main.get("menu") as Node
	var panel:=menu.get_node("画质与性能") as PanelScript
	var entry:=_button_named(menu,"画质与性能")
	_ok(entry!=null and entry.focus_mode==Control.FOCUS_ALL,"real main-menu entry accepts keyboard focus")
	var startup_owner:=_focused()
	if startup_owner:startup_owner.release_focus()
	LoadingGate.begin("加载中的菜单")
	LoadingGate.hold()
	await _key(KEY_TAB)
	_ok(_focused()==null,"the real menu cannot bootstrap a first Tab underneath a held loading overlay")
	LoadingGate.finish()
	await get_tree().create_timer(0.55).timeout
	_ok(not LoadingGate.visible,"test has fully revealed the real menu before checking navigation")
	if _focused():_focused().release_focus()
	for i in 24:
		await _key(KEY_TAB)
		if _focused()==entry:break
	_ok(entry!=null and _focused()==entry,"entry can be reached from the real menu by Tab, not by forcing focus")
	if entry!=null and entry.focus_mode==Control.FOCUS_ALL:entry.grab_focus()
	await _key(KEY_ENTER)
	_ok(panel.visible,"Enter on the entry opens the actual panel")
	if not panel.visible:panel.open_panel() # Continue collecting independent baseline failures.
	await get_tree().process_frame
	_ok(_focused()!=null and panel._root.is_ancestor_of(_focused()),"opening moves keyboard focus into the modal")
	var close:=_button_named(panel,"关闭")
	var first:=panel._preset_buttons[0]
	var custom:=panel._preset_buttons[-1]
	var list:Array[BaseButton]=[]
	for b in panel._content.find_children("*","BaseButton",true,false):
		var item:=b as BaseButton
		if not item.disabled:list.append(item)
	_ok(list.size()>11,"real visible rows and navigation controls exist")
	var accepts:=true;var ring:=true
	for button in list:
		accepts=accepts and button.focus_mode==Control.FOCUS_ALL
		var style:=button.get_theme_stylebox("focus") as StyleBoxFlat
		ring=ring and style!=null and not style.draw_center and style.border_width_top>=2 and style.border_color.a>.8
	_ok(accepts,"every enabled preset, section, value and footer action is reachable")
	_ok(ring,"keyboard target has an explicit visible outline without hiding its selected state")
	_ok(custom.disabled and custom.focus_mode==Control.FOCUS_NONE,"read-only Custom badge is skipped")
	if first.focus_mode==Control.FOCUS_ALL:first.grab_focus()
	var seen:={}
	var contained:=true
	for i in list.size():
		var current:=_focused()
		if current==null or not panel._root.is_ancestor_of(current):contained=false
		else:seen[current.get_instance_id()]=true
		await _key(KEY_TAB)
	_ok(contained and seen.size()==list.size() and _focused()==first,"real Tab input walks exactly all enabled controls then wraps")
	await _key(KEY_TAB,true)
	_ok(_focused()==close,"Shift+Tab wraps to the visible close button")
	_ok(panel._hint.text.contains("Tab"),"footer clears a stale value hint and displays keyboard instructions")
	if first.focus_mode==Control.FOCUS_ALL:first.grab_focus()
	await _key(KEY_RIGHT)
	_ok(_focused()==panel._preset_buttons[1],"Right moves to adjacent preset, without applying it")
	await _key(KEY_DOWN)
	_ok(_focused() in panel._tab_buttons,"Down reaches the next visual navigation row")
	var target:Button=panel._tab_buttons[1]
	if target.focus_mode==Control.FOCUS_ALL:target.grab_focus()
	await _key(KEY_ENTER)
	_ok(panel._active_group==String(PanelScript.Gfx.GROUPS[1]["id"]),"Enter activates the selected settings section")
	var val:BaseButton=null
	for b in panel._rows.find_children("*","BaseButton",true,false):
		if not (b as BaseButton).tooltip_text.is_empty():val=b;break
	_ok(val!=null,"the selected section contains a real described setting")
	if val!=null:
		if val.focus_mode==Control.FOCUS_ALL:val.grab_focus()
		_ok(panel._hint.text==val.tooltip_text,"focused value displays the same explanation as pointer hover")
		var id:=val.name
		panel.refresh()
		await get_tree().process_frame
		_ok(_focused()!=null and _focused().name==id and panel._rows.is_ancestor_of(_focused()),"rebuilding rows preserves the focused setting identity")
	else:
		_ok(false,"focused value description");_ok(false,"row identity preserved after refresh")
	var checkbox:CheckButton=null
	for g in PanelScript.Gfx.GROUPS:
		panel._pick_group(String(g["id"]))
		var found:=panel._rows.find_children("*","CheckButton",true,false)
		if not found.is_empty():checkbox=found[0];break
	if checkbox!=null:
		var old:=checkbox.button_pressed
		if checkbox.focus_mode==Control.FOCUS_ALL:checkbox.grab_focus()
		await _key(KEY_SPACE)
		var key:=String(checkbox.get_parent().name).trim_prefix("行-")
		_ok(checkbox.button_pressed!=old and bool(PanelScript.Gfx.value_of(key,old))==checkbox.button_pressed,"real Space toggles the actual selected check setting")
	else:_ok(false,"real toggle control")
	var option:OptionButton=null
	for g in PanelScript.Gfx.GROUPS:
		panel._pick_group(String(g["id"]))
		for node in panel._rows.find_children("*","OptionButton",true,false):
			if (node as OptionButton).item_count>=2:option=node;break
		if option!=null:break
	if option!=null:
		if option.focus_mode==Control.FOCUS_ALL:option.grab_focus()
		await _key(KEY_ENTER)
		var popup:=option.get_popup()
		_ok(popup.visible,"Enter opens a real value dropdown")
		if popup.visible:await _key(KEY_ESCAPE)
		_ok(not popup.visible and panel.visible,"Escape dismisses only the dropdown first")
		if option.focus_mode==Control.FOCUS_ALL:option.grab_focus()
		await _key(KEY_ENTER)
		var old_selection:=option.selected
		if popup.visible:
			await _key(KEY_DOWN if old_selection<option.item_count-1 else KEY_UP)
			await _key(KEY_ENTER)
		var key:=String(option.get_parent().name).trim_prefix("行-")
		_ok(not popup.visible and option.selected!=old_selection and int(PanelScript.Gfx.value_of(key,-1))==option.selected and panel.visible,"arrows and Enter select an option without closing settings")
	else:
		for label in ["real dropdown","nested Escape","select actual option"]:_ok(false,label)
	await _key(KEY_ESCAPE)
	_ok(not panel.visible,"Escape closes the dialog")
	_ok(_focused()==entry and entry!=null,"closing returns focus to the real invoking link")
	if entry and entry.focus_mode==Control.FOCUS_ALL:entry.grab_focus()
	await _key(KEY_ENTER)
	_ok(panel.visible and _focused()!=null and panel._root.is_ancestor_of(_focused()),"Enter can reopen after closing without touching the mouse")
	if panel.visible:panel.close_panel()
	var pause:=preload("res://scripts/ui/pause_menu.gd").new()
	add_child(pause)
	get_tree().paused=true
	menu.visible=false;pause.visible=true
	var resumes:=[0]
	pause.resume_requested.connect(func()->void:resumes[0]+=1)
	await get_tree().process_frame
	var pentry:=_button_named(pause,"画质与性能")
	var ppanel:=pause.get("_graphics_panel") as PanelScript
	_ok(pentry!=null and pentry.focus_mode==Control.FOCUS_ALL,"pause menu exposes its own keyboard entry")
	if _focused():_focused().release_focus()
	LoadingGate.begin("加载中的暂停菜单")
	LoadingGate.hold()
	await _key(KEY_TAB)
	_ok(_focused()==null,"first Tab cannot focus a hidden pause menu while the tree is paused")
	await _key(KEY_ESCAPE)
	_ok(resumes[0]==0,"Escape during the transition does not resume the covered pause menu")
	LoadingGate.finish()
	await get_tree().create_timer(0.55).timeout
	if pentry!=null and pentry.focus_mode==Control.FOCUS_ALL:pentry.grab_focus()
	await _key(KEY_ENTER)
	_ok(ppanel.visible and _focused()!=null and ppanel._root.is_ancestor_of(_focused()),"pause entry opens its own modal")
	if ppanel.visible:
		await _key(KEY_ESCAPE)
	_ok(not ppanel.visible and pause.visible and _focused()==pentry and pentry!=null and resumes[0]==0,"Escape returns to the pause entry, not gameplay")
	pause.visible=false
	get_tree().paused=false
	pause.queue_free()
	main.queue_free()
	await get_tree().process_frame
	print("[GRAPHICS-KEYBOARD] checks=%d failed=%d"%[checks,failed])
	get_tree().quit(1 if failed else 0)
