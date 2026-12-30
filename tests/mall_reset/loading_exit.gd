extends Node


func _ready() -> void:
    _run.call_deferred()


func _run() -> void:
    var mall := get_parent()
    if mall == null or not mall.get_script().resource_path.ends_with("mall_reset_runtime.gd"):
        _fail("loading exit controller is not attached to the mall runtime")
        return
    for _frame in 2:
        await get_tree().process_frame
    if mall.build_finished or mall.player != null:
        _fail("the mall finished before a loading exit could be tested")
        return
    print("MALL_LOADING_EXIT checks=1 failed=0")
    AudioManager.notification(NOTIFICATION_WM_CLOSE_REQUEST)


func _fail(message: String) -> void:
    push_error(message)
    print("MALL_LOADING_EXIT checks=1 failed=1")
    AudioManager.request_quit(1)
