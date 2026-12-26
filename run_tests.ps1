# Führt alle Testgruppen gleichzeitig aus; lange Gruppen sind nach Dateien aufgeteilt.
# Aufruf: .\run_tests.ps1 -Godot "C:\Pfad\zu\Godot_console.exe"   (oder $env:GODOT setzen)
param([string]$Godot = $env:GODOT)

if (-not $Godot) { Write-Error "Pfad zu Godot fehlt (-Godot oder `$env:GODOT)."; exit 2 }

# Einmaliger Import vorab, damit die parallelen Läufe nicht gleichzeitig importieren.
& $Godot --headless --path $PSScriptRoot --import | Out-Null

$parts = @(
    @{ Suite = "unit"; Only = ""; Share = "1/4" }
    @{ Suite = "unit"; Only = ""; Share = "2/4" }
    @{ Suite = "unit"; Only = ""; Share = "3/4" }
    @{ Suite = "unit"; Only = ""; Share = "4/4" }
    @{ Suite = "integration"; Only = "test_application" }
    @{ Suite = "integration"; Only = "test_drive" }
    @{ Suite = "integration"; Only = "test_line_play" }
    @{ Suite = "integration"; Only = "test_scene_loading" }
    @{ Suite = "driving"; Only = "test_driving" }
    @{ Suite = "driving"; Only = "test_world_drive" }
    @{ Suite = "driving"; Only = "test_road_drive" }
    @{ Suite = "driving"; Only = "test_line_trip" }
    @{ Suite = "driving"; Only = "test_ride" }
    @{ Suite = "driving"; Only = "test_border_drive" }
    @{ Suite = "driving"; Only = "test_bus_sounds" }
    @{ Suite = "driving"; Only = "test_walking" }
    @{ Suite = "driving"; Only = "test_shopping" }
    @{ Suite = "rendering"; Only = "" }
)
# Eine neue Datei in einer aufgeteilten Gruppe darf nicht unbemerkt fehlen.
foreach ($suite in "integration", "driving") {
    foreach ($file in Get-ChildItem (Join-Path $PSScriptRoot "tests\$suite") -Filter "test_*.gd") {
        if (-not ($parts | Where-Object { $_.Suite -eq $suite -and $_.Only -eq $file.BaseName })) {
            Write-Error "$suite/$($file.Name) fehlt in run_tests.ps1."; exit 2
        }
    }
}

$runs = foreach ($part in $parts) {
    $suite = $part.Suite
    $name = "$suite-$($part.Only)$($part.Share)".TrimEnd("-").Replace("/", "von")
    $log = Join-Path ([IO.Path]::GetTempPath()) "bus-sim-tests-$name.log"
    # Fahrtests brauchen keine Echtzeit: fester Zeitschritt, so schnell wie möglich.
    $pace = if ($suite -eq "driving") { "--fixed-fps 20 " } else { "" }
    # Texturen und Shader entstehen auf der Grafikkarte. Der Hauptbildschirm beginnt immer bei (0, 0),
    # damit liegt das Fenster vollständig auf ihm und nicht über zwei Bildschirmen.
    $output = if ($suite -eq "rendering") { "--position 160,60 " } else { "--headless " }
    $arguments = "$output$pace--path `"$PSScriptRoot`" res://tests/test_runner.tscn -- --tests --suite=$suite --only=$($part.Only) --share=$($part.Share)"
    $process = Start-Process $Godot $arguments -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $process.Handle  # Sonst bleibt ExitCode in PowerShell 5.1 leer.
    [pscustomobject]@{ Suite = $name; Process = $process; Log = $log }
}

$failed = $false
foreach ($run in $runs) {
    if (-not $run.Process.WaitForExit(180000)) {
        $run.Process.Kill()
        Write-Host "$($run.Suite): Zeitlimit überschritten"
        $failed = $true
        continue
    }
    Get-Content $run.Log, "$($run.Log).err" -Encoding utf8
    # Skriptfehler beenden Godot nicht, deshalb wird die Ausgabe zusätzlich geprüft.
    $scriptErrors = Select-String -Path "$($run.Log).err" -Pattern "SCRIPT ERROR|Parse Error" -Quiet
    if ($run.Process.ExitCode -ne 0 -or $scriptErrors) { $failed = $true }
}
if ($failed) { Write-Host "`nERGEBNIS: FEHLGESCHLAGEN"; exit 1 }
Write-Host "`nERGEBNIS: BESTANDEN"
