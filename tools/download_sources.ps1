# Lädt die Quelldaten der Spielwelt nach data/source.
# Danach: Godot_console.exe --headless --path . res://tools/world_import/import_world.tscn
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$target = Join-Path (Split-Path $PSScriptRoot) "data\source"
New-Item -ItemType Directory -Force "$target\osm", "$target\surroundings" | Out-Null
$agent = "osm-extract-script/1.0"

# Kleine Ausschnitte nacheinander, wie es die Nutzungsregeln der OSM-API verlangen.
$longitudes = "7.360", "7.3925", "7.425", "7.4575", "7.490", "7.5225", "7.550"
$latitudes = "50.330", "50.354", "50.378", "50.402", "50.4155"
foreach ($row in 0..($latitudes.Count - 2)) {
    foreach ($column in 0..($longitudes.Count - 2)) {
        $box = "$($longitudes[$column]),$($latitudes[$row]),$($longitudes[$column + 1]),$($latitudes[$row + 1])"
        Write-Host "OpenStreetMap $box"
        Invoke-WebRequest "https://api.openstreetmap.org/api/0.6/map.json?bbox=$box" `
            -UserAgent $agent -OutFile "$target\osm\t_${row}_$column.json" -UseBasicParsing
        Start-Sleep -Seconds 1
    }
}

# Das Umland bis zum Horizont braucht nur wenige Arten von Objekten; die Overpass-API filtert sie.
$wide = "50.24,7.22,50.505,7.69"
$near = "50.307,7.3236,50.4365,7.584"
$land = '["landuse"~"^(forest|residential|industrial|commercial|retail|farmland|vineyard|quarry)$"]'
$nature = '["natural"~"^(wood|water)$"]'
$queries = [ordered]@{
    roads     = 'way["highway"~"^(motorway|trunk|primary|secondary|tertiary)$"]' + "($wide);"
    areas     = "way$land($wide);relation$land($wide);way$nature($wide);relation$nature($wide);"
    buildings = "way[""building""]($near);"
    places    = 'node["place"~"^(town|village|suburb)$"]' + "($wide);"
}
foreach ($name in $queries.Keys) {
    Write-Host "OpenStreetMap Umland: $name"
    $query = "[out:json][timeout:240];($($queries[$name]));out body;>;out skel qt;"
    Invoke-WebRequest "https://overpass-api.de/api/interpreter" -Method Post -Body @{ data = $query } `
        -UserAgent $agent -TimeoutSec 300 -OutFile "$target\surroundings\$name.json" -UseBasicParsing
    Start-Sleep -Seconds 5
}

Write-Host "Copernicus GLO-30"
$tile = "Copernicus_DSM_COG_10_N50_00_E007_00_DEM"
Invoke-WebRequest "https://copernicus-dem-30m.s3.amazonaws.com/$tile/$tile.tif" `
    -OutFile "$target\copernicus_dem.tif" -UseBasicParsing
