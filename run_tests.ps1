# Führt alle Testgruppen gleichzeitig aus.
# Aufruf: .\run_tests.ps1 -Godot "C:\Pfad\zu\Godot_console.exe"   (oder $env:GODOT setzen)
param([string]$Godot = $env:GODOT)

if (-not $Godot) { Write-Error "Pfad zu Godot fehlt (-Godot oder `$env:GODOT)."; exit 2 }

# Einmaliger Import vorab, damit die parallelen Läufe nicht gleichzeitig importieren.
& $Godot --headless --path $PSScriptRoot --import | Out-Null

$runs = foreach ($suite in "unit", "integration") {
    $log = Join-Path ([IO.Path]::GetTempPath()) "bus-sim-tests-$suite.log"
    $arguments = "--headless --path `"$PSScriptRoot`" res://tests/test_runner.tscn -- --tests --suite=$suite"
    $process = Start-Process $Godot $arguments -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $process.Handle  # Sonst bleibt ExitCode in PowerShell 5.1 leer.
    [pscustomobject]@{ Suite = $suite; Process = $process; Log = $log }
}

$failed = $false
foreach ($run in $runs) {
    if (-not $run.Process.WaitForExit(120000)) {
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
