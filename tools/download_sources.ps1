# Lädt die Quelldaten der Spielwelt nach data/source.
# Danach: Godot_console.exe --headless --path . res://tools/world_import/import_world.tscn
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$target = Join-Path (Split-Path $PSScriptRoot) "data\source"
New-Item -ItemType Directory -Force "$target\osm" | Out-Null

# Acht kleine Ausschnitte nacheinander, wie es die Nutzungsregeln der OSM-API verlangen.
$longitudes = "7.360", "7.3925", "7.425", "7.4575", "7.490"
$latitudes = "50.330", "50.354", "50.378"
foreach ($row in 0..1) {
    foreach ($column in 0..3) {
        $box = "$($longitudes[$column]),$($latitudes[$row]),$($longitudes[$column + 1]),$($latitudes[$row + 1])"
        Write-Host "OpenStreetMap $box"
        Invoke-WebRequest "https://api.openstreetmap.org/api/0.6/map.json?bbox=$box" `
            -UserAgent "osm-extract-script/1.0" -OutFile "$target\osm\t_${row}_$column.json" -UseBasicParsing
        Start-Sleep -Seconds 1
    }
}

Write-Host "Copernicus GLO-30"
$tile = "Copernicus_DSM_COG_10_N50_00_E007_00_DEM"
Invoke-WebRequest "https://copernicus-dem-30m.s3.amazonaws.com/$tile/$tile.tif" `
    -OutFile "$target\copernicus_dem.tif" -UseBasicParsing
