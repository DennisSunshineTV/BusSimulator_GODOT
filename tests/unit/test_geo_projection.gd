extends TestCase


func test_origin_maps_to_zero() -> void:
	var projection: GeoProjection = GeoProjection.new(50.355, 7.425)
	check(projection.project(50.355, 7.425).length() < 0.0001, "Ursprung")


func test_axes_and_distances() -> void:
	var projection: GeoProjection = GeoProjection.new(50.355, 7.425)
	var north: Vector2 = projection.project(50.365, 7.425)
	var east: Vector2 = projection.project(50.355, 7.435)
	# Bogenlängen auf dem WGS-84-Ellipsoid bei 50,36° Breite.
	check_near(north.y, -1112.3, 0.5, "0,01° nach Norden")
	check_near(north.x, 0.0, 0.001, "Norden ohne Ostanteil")
	check_near(east.x, 711.7, 0.5, "0,01° nach Osten")
	check_near(east.y, 0.0, 0.1, "Osten ohne Nordanteil")


func test_inverse() -> void:
	var projection: GeoProjection = GeoProjection.new(50.354, 7.425)
	var target: Vector2 = Vector2(-3120.0, 2210.0)
	var geographic: Vector2 = projection.unproject(target)
	check(projection.project(geographic.x, geographic.y).distance_to(target) < 0.5, "Umkehrung")
