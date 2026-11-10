class_name MapCamera
extends RefCounted
## Zoom and pan for the hex map. The view fits the whole map to its area first;
## the camera then scales that layout about the area's center and slides it, so
## zoom 1.0 is "whole map visible" and larger values magnify. Pure math: no
## nodes, so the gesture rules can be tested.

const MIN_ZOOM := 1.0
const MAX_ZOOM := 4.0

var zoom := 1.0
## How far the map's center is from the area's center, in pixels.
var pan := Vector2.ZERO

## Set by the view before each use: the space the map may fill, and the size of
## the whole map when it just fits (zoom 1.0).
var area := Rect2()
var extent := Vector2.ZERO


func reset() -> void:
	zoom = 1.0
	pan = Vector2.ZERO


## The fitted layout, magnified and moved. Also keeps the pan in range.
func apply(fitted: HexLayout) -> HexLayout:
	_clamp_pan()
	var center := area.get_center()
	var out := HexLayout.new(fitted.size * zoom)
	out.origin = center + (fitted.origin - center) * zoom + pan
	return out


## Magnify by `factor` while keeping the map point under `focus` where it is.
func zoom_at(focus: Vector2, factor: float) -> void:
	var new_zoom := clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	var k := new_zoom / zoom
	var from_center := focus - area.get_center()
	pan = from_center - (from_center - pan) * k
	zoom = new_zoom
	_clamp_pan()


func pan_by(delta: Vector2) -> void:
	pan += delta
	_clamp_pan()


## The map may not slide away from the area: where it is larger than the area
## its edges stay at or beyond the area's edges; where it is smaller it stays
## centered.
func _clamp_pan() -> void:
	var over := extent * zoom - area.size
	var limit := Vector2(maxf(over.x, 0.0), maxf(over.y, 0.0)) / 2.0
	pan = pan.clamp(-limit, limit)
