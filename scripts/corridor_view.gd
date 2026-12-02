class_name CorridorView
extends Control

## First-person dungeon corridor renderer built from stackable transparent
## 180x180 layers. Layers are composited back-to-front, so any combination of
## side doors / wall can be shown (e.g. 1L + 1R + wall).
##
## Quadrants (distance ahead of the player, in cells):
##   Q1 = the cell the player stands in     -> corridor_1L / corridor_1R
##   Q2 = the cell directly ahead           -> corridor_2L / corridor_2R, minotaur_close
##   Q3 = two cells ahead                   -> minotaur_far
## "Wall" = the cell directly ahead is blocked (wall between Q1 and Q2).

const ART_DIR: String = "res://assets/Art/"

const TEX_CORRIDOR: Texture2D = preload("res://assets/Art/corridor.png")
const TEX_1L: Texture2D = preload("res://assets/Art/corridor_1L.png")
const TEX_1R: Texture2D = preload("res://assets/Art/corridor_1R.png")
const TEX_2L: Texture2D = preload("res://assets/Art/corridor_2L.png")
const TEX_2R: Texture2D = preload("res://assets/Art/corridor_2R.png")
const TEX_WALL: Texture2D = preload("res://assets/Art/corridor_wall.png")
const TEX_MINOTAUR_CLOSE: Texture2D = preload("res://assets/Art/minotaur_close.png")
const TEX_MINOTAUR_FAR: Texture2D = preload("res://assets/Art/minotaur_far.png")

## Optional transparent overlay for the goal. If the file does not exist yet,
## a simple placeholder is drawn so the game stays winnable.
const GOAL_OVERLAY_PATH: String = "res://assets/Art/corridor_goal.png"
var _tex_goal: Texture2D = null

## The goal is only drawn when it is this many cells ahead or closer.
## 1 = only the cell directly ahead (Q2), like the wall.
const GOAL_MAX_DIST: int = 1

var maze: MazeData = null
var _shake_offset: Vector2 = Vector2.ZERO
var _shake_timer: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if AccessibilityManager != null:
		AccessibilityManager.settings_changed.connect(queue_redraw)


func set_maze(maze_ref: MazeData) -> void:
	maze = maze_ref
	queue_redraw()


func refresh() -> void:
	queue_redraw()


func trigger_bump_feedback() -> void:
	if AccessibilityManager != null and AccessibilityManager.reduced_motion:
		return
	_shake_timer = 0.18
	set_process(true)


func _process(delta: float) -> void:
	if _shake_timer <= 0.0:
		_shake_offset = Vector2.ZERO
		set_process(false)
		queue_redraw()
		return
	_shake_timer = maxf(0.0, _shake_timer - delta)
	var amp := 6.0 * (_shake_timer / 0.18)
	_shake_offset = Vector2(sin(_shake_timer * 75.0) * amp, 0.0)
	queue_redraw()


func _draw() -> void:
	var pal := AccessibilityManager.get_palette() if AccessibilityManager != null else {
		"bg": Color.BLACK,
		"border": Color.WHITE,
		"accent": Color(1.0, 0.48, 0.0),
		"text": Color.WHITE,
		"err": Color(1.0, 0.48, 0.48),
	}

	draw_rect(Rect2(Vector2.ZERO, size), pal["bg"])
	if maze == null:
		return

	var side: float = minf(size.x, size.y)
	var origin := Vector2(floorf((size.x - side) * 0.5), floorf((size.y - side) * 0.5)) + _shake_offset
	var view_rect := Rect2(origin, Vector2(side, side))

	var monster_los: int = maze.get_monster_line_of_sight_distance()
	var goal_los: int = maze.get_goal_line_of_sight_distance()

	# --- Wall checks ---------------------------------------------------------
	# Wall between Q1 and Q2: the cell ahead is not walkable.
	var wall_ahead: bool = not maze.is_open_relative(0)

	# --- Back-to-front layer stack ------------------------------------------
	# 1) base corridor
	draw_texture_rect(TEX_CORRIDOR, view_rect, false)

	if not wall_ahead:
		# 2) Q2 side openings (side exits of the cell directly ahead)
		if _is_side_open_ahead(1, 3):
			draw_texture_rect(TEX_2L, view_rect, false)
		if _is_side_open_ahead(1, 1):
			draw_texture_rect(TEX_2R, view_rect, false)

		# 3) goal (only visible when close)
		if goal_los > 0 and goal_los <= GOAL_MAX_DIST:
			_draw_goal(view_rect, goal_los)

		# 4) minotaur (mutually exclusive). Line of sight already guarantees
		#    every cell up to the monster is walkable (wall checks Q1|Q2 and Q2|Q3).
		if monster_los == 1:
			draw_texture_rect(TEX_MINOTAUR_CLOSE, view_rect, false)  # Q2
		elif monster_los == 2:
			draw_texture_rect(TEX_MINOTAUR_FAR, view_rect, false)    # Q3

	# 5) Q1 side openings (side exits of the player's own cell)
	if maze.is_open_relative(3):
		draw_texture_rect(TEX_1L, view_rect, false)
	if maze.is_open_relative(1):
		draw_texture_rect(TEX_1R, view_rect, false)

	# 6) wall in front (topmost; also hides Q2 and everything behind it)
	if wall_ahead:
		draw_texture_rect(TEX_WALL, view_rect, false)

	draw_rect(view_rect, pal["border"], false, 2.0)
	_draw_hud_badges(view_rect, pal, monster_los)


## True if the cell `ahead` steps in front of the player has an open side.
## rel_side: 1 = right, 3 = left (same convention as MazeData.is_open_relative).
func _is_side_open_ahead(ahead: int, rel_side: int) -> bool:
	var fwd: Vector2i = MazeData.DIR_VECTORS[maze.player_dir]
	var cell: Vector2i = maze.player_pos + fwd * ahead
	if not maze.is_walkable(cell):
		return false
	var side_vec: Vector2i = MazeData.DIR_VECTORS[maze.rel_index(rel_side)]
	return maze.is_walkable(cell + side_vec)


func _draw_goal(view_rect: Rect2, dist: int) -> void:
	if _tex_goal == null and ResourceLoader.exists(GOAL_OVERLAY_PATH):
		_tex_goal = load(GOAL_OVERLAY_PATH) as Texture2D
	if _tex_goal != null:
		draw_texture_rect(_tex_goal, view_rect, false)
		return
	# Placeholder: golden diamond, smaller the farther away it is.
	var c := view_rect.position + view_rect.size * Vector2(0.5, 0.55)
	var r: float = view_rect.size.x * (0.20 / float(dist))
	var poly := PackedVector2Array([
		c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0),
	])
	draw_colored_polygon(poly, Color(1.0, 0.85, 0.2, 1.0))


func _draw_hud_badges(view_rect: Rect2, pal: Dictionary, monster_los: int) -> void:
	var font := get_theme_default_font()
	if font == null:
		return
	var fsize := clampi(AccessibilityManager.get_scaled_font_size(12) if AccessibilityManager != null else 12, 11, 16)
	var o := view_rect.position
	var s := view_rect.size.x

	# Top-left compass + zone short badge
	var dir_txt := "%s · %s" % [MazeData.DIR_NAMES[maze.player_dir], maze.get_zone_name()]
	var box_w := minf(s - 20.0, maxf(120.0, float(dir_txt.length()) * float(fsize) * 0.60 + 16.0))
	var badge := Rect2(o + Vector2(8, 8), Vector2(box_w, float(fsize) + 12.0))
	draw_rect(badge, Color(0, 0, 0, 0.84))
	draw_rect(badge, pal["border"], false, 2.0)
	draw_string(font, badge.position + Vector2(8, float(fsize) + 2.0), dir_txt, HORIZONTAL_ALIGNMENT_LEFT, box_w - 12.0, fsize, pal["text"])

	# Top-right danger badge
	var danger := maze.get_danger_level()
	if danger >= 2 or monster_los > 0:
		var warn_txt := "⚠ Monstro (%d)" % monster_los if monster_los > 0 else "⚠ PERIGO"
		var wb_w := maxf(104.0, float(warn_txt.length()) * float(fsize) * 0.64 + 12.0)
		var warn_rect := Rect2(o + Vector2(s - wb_w - 8.0, 8), Vector2(wb_w, float(fsize) + 12.0))
		draw_rect(warn_rect, Color(0.28, 0.0, 0.0, 0.90))
		draw_rect(warn_rect, pal["err"], false, 2.0)
		draw_string(font, warn_rect.position + Vector2(8, float(fsize) + 2.0), warn_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, pal["err"])
