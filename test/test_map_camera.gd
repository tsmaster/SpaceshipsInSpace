extends GdUnitTestSuite
## Zoom and pan math for the hex map.

var camera: MapCamera
var fitted: HexLayout


func before_test() -> void:
	camera = MapCamera.new()
	camera.area = Rect2(0, 0, 400, 200)
	camera.extent = Vector2(400, 200)
	fitted = HexLayout.new(10.0, Vector2(50, 40))


func test_untouched_camera_leaves_the_layout_alone() -> void:
	var layout := camera.apply(fitted)
	assert_float(layout.size).is_equal(10.0)
	assert_vector(layout.origin).is_equal(Vector2(50, 40))


func test_zoom_scales_the_hexes() -> void:
	camera.zoom_at(Vector2(200, 100), 2.0)
	assert_float(camera.apply(fitted).size).is_equal(20.0)


func test_zoom_keeps_the_point_under_the_fingers_in_place() -> void:
	var hex := Vector2i(3, 2)
	var focus := fitted.to_pixel(hex)
	camera.zoom_at(focus, 2.0)
	var after := camera.apply(fitted).to_pixel(hex)
	assert_float(after.x).is_equal_approx(focus.x, 0.01)
	assert_float(after.y).is_equal_approx(focus.y, 0.01)


func test_zoom_stays_between_the_limits() -> void:
	camera.zoom_at(Vector2(200, 100), 100.0)
	assert_float(camera.zoom).is_equal(MapCamera.MAX_ZOOM)
	camera.zoom_at(Vector2(200, 100), 0.0001)
	assert_float(camera.zoom).is_equal(MapCamera.MIN_ZOOM)


func test_a_map_that_fits_cannot_be_panned() -> void:
	camera.pan_by(Vector2(500, 500))
	assert_vector(camera.pan).is_equal(Vector2.ZERO)


func test_a_zoomed_map_pans_only_to_its_edges() -> void:
	camera.zoom_at(Vector2(200, 100), 2.0)
	camera.pan_by(Vector2(5000, 5000))
	assert_vector(camera.pan).is_equal(Vector2(200, 100))
	camera.pan_by(Vector2(-5000, -5000))
	assert_vector(camera.pan).is_equal(Vector2(-200, -100))


func test_zooming_back_out_recenters_the_map() -> void:
	camera.zoom_at(Vector2(100, 50), 3.0)
	camera.pan_by(Vector2(-80, 20))
	camera.zoom_at(Vector2(100, 50), 0.01)
	assert_vector(camera.pan).is_equal(Vector2.ZERO)


func test_reset_returns_to_the_fitted_view() -> void:
	camera.zoom_at(Vector2(100, 50), 3.0)
	camera.reset()
	assert_float(camera.zoom).is_equal(1.0)
	assert_vector(camera.pan).is_equal(Vector2.ZERO)
