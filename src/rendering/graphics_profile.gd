class_name GraphicsProfile
extends Resource
## Eine Qualitätsstufe. Die Werte liegen als Ressourcen in [code]config/graphics[/code].

@export var display_name: String = ""

@export_group("Auflösung und Kantenglättung")
@export_range(0.5, 1.0, 0.01) var render_scale: float = 1.0
@export var scaling_mode: Viewport.Scaling3DMode = Viewport.SCALING_3D_MODE_BILINEAR
@export var msaa: Viewport.MSAA = Viewport.MSAA_DISABLED
@export var screen_space_aa: Viewport.ScreenSpaceAA = Viewport.SCREEN_SPACE_AA_DISABLED
@export var anisotropy: Viewport.AnisotropicFiltering = Viewport.ANISOTROPY_4X

@export_group("Schatten")
@export var directional_shadow_size: int = 4096
@export var directional_shadow_distance: float = 200.0
## Gleicht grobe Schattenauflösung aus: höher gegen Streifen, niedriger für Kontakt.
@export var shadow_normal_bias: float = 1.2
@export var positional_shadow_size: int = 4096
@export var shadow_filter: RenderingServer.ShadowQuality = RenderingServer.SHADOW_QUALITY_SOFT_LOW
@export var contact_shadows: bool = false

@export_group("Umgebungslicht und Reflexionen")
@export var ssao: bool = false
@export var ssao_quality: RenderingServer.EnvironmentSSAOQuality = (
	RenderingServer.ENV_SSAO_QUALITY_MEDIUM
)
@export var ssil: bool = false
@export var ssil_quality: RenderingServer.EnvironmentSSILQuality = (
	RenderingServer.ENV_SSIL_QUALITY_MEDIUM
)
@export var ssr: bool = false
@export var ssr_max_steps: int = 64
@export var ssr_half_size: bool = true
@export var sdfgi: bool = false

@export_group("Atmosphäre")
@export var glow: bool = true
@export var volumetric_fog: bool = false
@export var volumetric_fog_size: int = 64
@export var volumetric_fog_depth: int = 64

## Abtastschritte je Sehstrahl durch die Wolken.
@export var cloud_steps: int = 32
## Tropfen oder Flocken im Umkreis der Kamera.
@export var precipitation_count: int = 14000
## Straßenlaternen in der Nähe, die ihre Umgebung wirklich beleuchten.
@export var lamp_lights: int = 24
## Wie viele davon Schatten werfen.
@export var lamp_shadows: int = 2
@export_group("Geometrie")
## Größter zulässiger LOD-Fehler in Pixeln. Kleiner heißt feiner.
@export_range(0.25, 8.0, 0.25) var mesh_lod_threshold: float = 1.0
## Entfernung feiner Bäume gegenüber der Grundeinstellung; höchstens 1,5.
@export_range(0.25, 1.5, 0.05) var tree_detail: float = 1.0
## Umkreis der Grasbüschel in Metern; 0 schaltet sie ab.
@export var grass_distance: float = 40.0
## Abstand der Büschel nahe der Kamera in Metern.
@export var grass_spacing: float = 0.36
## Bildhöhe der Außenspiegel in Pixeln; 0 schaltet ihr Spiegelbild ab.
@export var mirror_height: int = 256
## Sichtweite der Kamera in Metern.
@export var view_distance: float = 3000.0
