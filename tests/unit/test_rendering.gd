extends TestCase


func test_profiles_increase_in_quality() -> void:
	for level: int in range(1, Graphics.Quality.size()):
		var lower: GraphicsProfile = Graphics.profile_for((level - 1) as Graphics.Quality)
		var higher: GraphicsProfile = Graphics.profile_for(level as Graphics.Quality)
		var step: String = "%s → %s" % [lower.display_name, higher.display_name]
		check(higher.view_distance > lower.view_distance, "Sichtweite " + step)
		check(higher.mesh_lod_threshold < lower.mesh_lod_threshold, "LOD " + step)
		check(higher.shadow_filter > lower.shadow_filter, "Schattenfilter " + step)
		check(
			higher.directional_shadow_distance > lower.directional_shadow_distance,
			"Schattenweite " + step
		)


func test_quality_detection() -> void:
	check_equal(
		Graphics.detect_quality(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU),
		Graphics.Quality.HIGH, "Dedizierte Grafikkarte"
	)
	check_equal(
		Graphics.detect_quality(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU),
		Graphics.Quality.LOW, "Integrierte Grafik"
	)


func test_selection_applies_to_viewport() -> void:
	var before: int = Settings.get_int(SettingKeys.GRAPHICS_PROFILE)
	for level: int in Graphics.Quality.size():
		Graphics.select_quality(level as Graphics.Quality)
		var profile: GraphicsProfile = Graphics.profile_for(level as Graphics.Quality)
		check_equal(Graphics.profile, profile, "Aktives Profil")
		check_equal(get_viewport().msaa_3d, profile.msaa, "MSAA " + profile.display_name)
		check_near(
			get_viewport().scaling_3d_scale, profile.render_scale, 0.001,
			"Skalierung " + profile.display_name
		)
	Settings.change(SettingKeys.GRAPHICS_PROFILE, before)


func test_sunlight_physics() -> void:
	check_near(Sunlight.air_mass(90.0), 1.0, 0.001, "Luftmasse im Zenit")
	check_near(Sunlight.air_mass(30.0), 2.0, 0.01, "Luftmasse bei 30°")
	check_near(Sunlight.air_mass(0.0), 38.0, 1.0, "Luftmasse am Horizont")
	check(Sunlight.intensity(50.0) > Sunlight.intensity(10.0), "Hohe Sonne ist heller")
	check_equal(Sunlight.intensity(-1.0), 0.0, "Kein Licht nach Sonnenuntergang")
	var low: Color = Sunlight.color(4.0)
	check(low.r > low.g and low.g > low.b, "Tiefe Sonne ist rötlich")


func test_sun_direction() -> void:
	var south: Vector3 = EnvironmentRig.direction_to_sun(0.0, 180.0)
	var east: Vector3 = EnvironmentRig.direction_to_sun(0.0, 90.0)
	check(south.is_equal_approx(Vector3.BACK), "Süden ist +Z")
	check(east.is_equal_approx(Vector3.RIGHT), "Osten ist +X")
	check(EnvironmentRig.direction_to_sun(90.0, 0.0).is_equal_approx(Vector3.UP), "Zenit")


func test_mesh_lods_are_generated() -> void:
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radial_segments = 96
	sphere.rings = 48
	check(MeshLodBuilder.lod_count(sphere) >= 3, "Mindestens drei Detailstufen")
	var result: ArrayMesh = MeshLodBuilder.with_lods(sphere)
	check_equal(result.get_surface_count(), 1, "Oberflächen")
	check(result.get_aabb().is_equal_approx(sphere.get_aabb()), "Abmessungen unverändert")
