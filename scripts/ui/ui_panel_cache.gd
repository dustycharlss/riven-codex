## Renders a menu panel into a cached transparent texture, redrawn only when the panel changes.
## The controls remain in their original scene tree, preserving mouse, touch, keyboard and controller input.
class_name UiPanelCache
extends Control

const MARGIN_TOP := 20.0
const MARGIN := Vector2(4.0, MARGIN_TOP)

var host: Control
var panel: Control
var viewport: SubViewport
var holder: Node2D
var _dirty := 2
var _last_render_state: Array = []
var render_count := 0

func setup(p_host: Control) -> void:
	host = p_host
	name = "_panel_cache"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_mode = Node.PROCESS_MODE_ALWAYS
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = mat
	viewport = SubViewport.new()
	viewport.name = "_cache_viewport"
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(viewport)
	holder = Node2D.new()
	viewport.add_child(holder)
	host.add_child(self)
	get_tree().node_added.connect(_on_node_added)
	Settings.ui_theme_changed.connect(invalidate)
	host.visibility_changed.connect(invalidate)

func invalidate() -> void:
	_dirty = 2

func attach(p: Control) -> void:
	panel = p
	_watch(panel)
	for n in panel.find_children("*", "CanvasItem", true, false):
		_watch(n as CanvasItem)
	RenderingServer.canvas_item_set_parent(panel.get_canvas_item(), holder.get_canvas_item())
	invalidate()
	_sync()

func _on_node_added(n: Node) -> void:
	if is_instance_valid(panel) and n is CanvasItem and panel.is_ancestor_of(n):
		_watch(n as CanvasItem)
		invalidate()

func _watch(c: CanvasItem) -> void:
	if c.has_meta("_ui_cache_watched"):
		return
	c.set_meta("_ui_cache_watched", true)
	c.draw.connect(invalidate)
	c.item_rect_changed.connect(invalidate)
	c.visibility_changed.connect(invalidate)

func _sync() -> void:
	if not is_instance_valid(panel) or not is_instance_valid(host) or not host.is_inside_tree():
		return
	var active := host.is_visible_in_tree() and panel.visible
	if visible != active:
		visible = active
	if not active:
		return

	# The last position also moves the cached display; only rerender if that position is needed
	# for a fresh render. Store a fixed-origin image below.
	var tr := host.get_global_transform_with_canvas()
	var sc := tr.get_scale().x
	var logical_size := panel.size + Vector2(MARGIN.x * 2.0, MARGIN.y + 4.0)
	var wanted := Vector2i((logical_size * sc).ceil())
	if wanted.x <= 0 or wanted.y <= 0:
		return
	if viewport.size != wanted:
		viewport.size = wanted
		invalidate()

	var render_state := [panel.size, sc, panel.modulate, panel.self_modulate, panel.position]
	if render_state != _last_render_state:
		_last_render_state = render_state
		invalidate()

	holder.transform = Transform2D(Vector2(sc, 0), Vector2(0, sc), (MARGIN - panel.position) * sc)
	position = panel.position - MARGIN
	if size != logical_size:
		size = logical_size

func _process(_delta: float) -> void:
	_sync()
	if _dirty > 0 and visible and is_instance_valid(host) and host.is_visible_in_tree():
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		render_count += 1
		_dirty -= 1
		queue_redraw()

func _draw() -> void:
	if viewport:
		draw_texture_rect(viewport.get_texture(), Rect2(Vector2.ZERO, size), false)

func _exit_tree() -> void:
	if is_instance_valid(panel) and is_instance_valid(host):
		RenderingServer.canvas_item_set_parent(panel.get_canvas_item(), host.get_canvas_item())
