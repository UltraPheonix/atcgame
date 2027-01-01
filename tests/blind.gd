extends Node
## Draws every picture without handing it to the window (--blind). While the screen of a Mac is locked, no window gets a place for its picture, and Godot would wait a whole second for it each time.
## Pictures, screens and the speed test are the same without it: what is missing is only the last step, the copy to the screen.
## One thing is not (seen on the Mac, 1 January 2027): when a circle or a rounded box is drawn anew for every picture, as the HUD does, a picture takes twice as long here, 18 ms and not 9.
## In a real window it does not. So measure the speed with the HUD in a window.
func _ready() -> void: RenderingServer.render_loop_enabled = false; process_priority = 1 << 20
func _process(d: float) -> void: RenderingServer.force_draw(false, d)
func _exit_tree() -> void: RenderingServer.render_loop_enabled = true
