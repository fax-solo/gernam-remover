# Opens Gernam Remover with one command:
#   irm https://raw.githubusercontent.com/fax-solo/gernam-remover/main/run.ps1 | iex
# It downloads the two script files to  <your user folder>\GernamRemover  and opens the window.
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $base = 'https://raw.githubusercontent.com/fax-solo/gernam-remover/main'
    $dir = Join-Path $env:USERPROFILE 'GernamRemover'
    $files = 'GernamRemover.ps1', 'GernamRemover-GUI.ps1'
    try {
        Write-Host 'Downloading Gernam Remover...' -ForegroundColor Cyan
        [void][IO.Directory]::CreateDirectory($dir)
        foreach ($f in $files) {
            Invoke-WebRequest -Uri "$base/$f" -OutFile "$dir\$f.new" -UseBasicParsing
            $problems = $null
            [void][Management.Automation.Language.Parser]::ParseFile("$dir\$f.new", [ref]$null, [ref]$problems)
            if ($problems.Count) { throw "$f was not downloaded correctly. Please try again." }
        }
        foreach ($f in $files) { Move-Item -LiteralPath "$dir\$f.new" -Destination "$dir\$f" -Force }
    } catch {
        Write-Host "Download failed: $($_.Exception.Message)" -ForegroundColor Red
        if (-not (Test-Path -LiteralPath "$dir\GernamRemover-GUI.ps1") -or -not (Test-Path -LiteralPath "$dir\GernamRemover.ps1")) { return }
        Write-Host 'Opening the copy that is already on this PC.' -ForegroundColor Yellow
    }
    $start = @{ FilePath = 'powershell.exe'; WindowStyle = 'Hidden'; ArgumentList = "-NoProfile -STA -ExecutionPolicy Bypass -File `"$dir\GernamRemover-GUI.ps1`"" }
    try { Start-Process @start -Verb RunAs }
    catch {
        Write-Host 'Opening without administrator rights. Some folders cannot be checked.' -ForegroundColor Yellow
        Start-Process @start
    }
    Write-Host "Opened. Backups and reports are saved in $dir\GernamRemover-Data"
}
