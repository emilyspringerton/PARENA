# Starts the editor from its finished Windows folder, the way a person who
# unzipped it would, and checks that its own window opens.
#
# Why this is more than "is it still running": SDL2.dll is now sdl2-compat,
# which loads SDL3.dll by name while the program starts. When SDL3.dll is
# missing it puts up an error box, and the program sits there "running"
# behind it. So this looks at what the program has loaded and at its window.
#
#   pwsh scripts/check_windows_bundle.ps1 -Folder dist
param([Parameter(Mandatory)][string]$Folder)
$ErrorActionPreference = 'Stop'

function Test-Bundle([string]$dir) {
    $dir = (Resolve-Path $dir).Path
    $oldPath = $env:PATH
    try {
        # Only Windows itself on the PATH: a DLL that the build tools happen to
        # have must not hide one that the folder is missing.
        $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
        $p = Start-Process -FilePath "$dir\editor-demo.exe" -WorkingDirectory $dir -PassThru
    } finally { $env:PATH = $oldPath }
    $title = ''; $sdl3 = $null
    foreach ($i in 1..20) {
        Start-Sleep -Milliseconds 500
        $p.Refresh()
        if ($p.HasExited) { break }
        $title = $p.MainWindowTitle
        $sdl3 = $p.Modules | Where-Object { $_.ModuleName -ieq 'SDL3.dll' } | Select-Object -First 1
        if ($title -and $sdl3) { break }
    }
    # The window opens before the font does, and a missing font ends the program.
    if (-not $p.HasExited) { Start-Sleep -Seconds 2; $p.Refresh() }
    $exited = $p.HasExited
    $code = if ($exited) { $p.ExitCode } else { $null }
    if (-not $exited) { $p.Kill(); $p.WaitForExit() }
    $from = if ($sdl3) { $sdl3.FileName } else { 'not loaded' }
    Write-Host "  window title: '$title'  SDL3.dll: $from  exited early: $exited $code"
    return (-not $exited) -and ($title -like 'PARENA editor*') -and $sdl3 -and
           $sdl3.FileName.StartsWith($dir, [StringComparison]::OrdinalIgnoreCase)
}

Write-Host "The finished folder:"
Get-ChildItem $Folder | ForEach-Object { Write-Host "  $($_.Name)" }
if (-not (Test-Bundle $Folder)) { throw "The editor did not open its window from $Folder" }

# The check has to be able to fail. Take SDL3.dll away and it must say so.
Write-Host "The same folder without SDL3.dll (this one must fail):"
$broken = Join-Path ([IO.Path]::GetTempPath()) "editor-without-sdl3"
if (Test-Path $broken) { Remove-Item -Recurse -Force $broken }
Copy-Item -Recurse $Folder $broken
Remove-Item (Join-Path $broken 'SDL3.dll')
if (Test-Bundle $broken) { throw "This check passed a folder with no SDL3.dll, so it proves nothing" }
Write-Host "The editor opens from its own folder."
