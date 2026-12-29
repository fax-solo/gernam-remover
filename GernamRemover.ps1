<#
.SYNOPSIS
  Finds and removes the Grenam ("Gernam") .exe virus and puts the original programs back.

.DESCRIPTION
  Grenam renames  game.exe  to  ggame.exe , hides it, and puts a copy of itself in place as  game.exe .

  Scan     Read-only. Lists what was found and saves a report.
  Clean    All steps, one full stage at a time: scan, stop the virus, back up all originals,
           remove ALL infected files, check that the virus does not come back, and only then
           restore all originals from the backup. Ends with a second scan.
  Remove   Only the removal: back up the originals (if not done yet) and quarantine all
           infected files. Restore the programs afterwards with Restore.
  Backup   Puts all the hidden g*.exe originals into one zip. Changes nothing else.
  Restore  Puts programs back from a backup zip (also reads the old G_exes_backup.zip).

  Infected files are never deleted. They are moved to the Quarantine folder and renamed to
  *.infected so they cannot run. To undo one: move it back and remove ".infected".

.EXAMPLE
  .\GernamRemover.ps1                                  Menu
.EXAMPLE
  .\GernamRemover.ps1 -Mode Scan -Path D:\Games        Scan one folder
.EXAMPLE
  .\GernamRemover.ps1 -Mode Backup -BackupTo G:\     Back up all originals to a USB drive
.EXAMPLE
  .\GernamRemover.ps1 -Mode Restore -Zip .\G_exes_backup.zip
#>
[CmdletBinding()]
param(
    [ValidateSet('Menu', 'Scan', 'Clean', 'Restore', 'Backup', 'Remove')] [string]$Mode = 'Menu',
    [string[]]$Path,                      # Folders or drives. Default: every fixed and removable drive.
    [string]$Zip,                         # Backup zip for -Mode Restore.
    [string]$BackupTo,                    # Folder for the zip of -Mode Backup. Default: Backups in the data folder.
    [string]$RestoreTo,                   # Restore into this folder instead of the original locations.
    [string[]]$KnownSize = @('534016'),     # Published size of the virus. Add others if you meet a new variant.
    [string]$DataDir,                     # Where backups, quarantine and reports are stored.
    [switch]$SkipSystem,                  # Do not check AppData, startup entries and the registry.
    [switch]$NoBackup,                    # Clean without making a backup zip first.
    [switch]$AssumeYes,                   # No questions. Only acts on confirmed infections.
    [switch]$IncludeLikely,               # With -AssumeYes: also clean "likely" infections.
    [switch]$RemoveLeftovers,             # With -AssumeYes: also delete the verified hidden g-copies.
    [switch]$LoadOnly                     # Load the functions and stop (used by the window).
)

Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

if (-not $DataDir) { $DataDir = Join-Path $PSScriptRoot 'GernamRemover-Data' }
$DataDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DataDir).TrimEnd('\')
# powershell -File passes "1,2" as one string, so split it here.
[long[]]$script:VirusSizes = @($KnownSize -split ',' | Where-Object { $_.Trim() } | ForEach-Object { [long]$_.Trim() })
$script:Stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$script:Log = New-Object System.Collections.Generic.List[string]
$script:VirusHashes = New-Object 'System.Collections.Generic.HashSet[string]'
$script:DropPattern = '(?i)(\\AppData\\Roaming|%AppData%)\\(Ground|paint)\.exe'

# ---------------------------------------------------------------- output

function Say([string]$Text = '', [string]$Color = 'Gray') {
    Write-Host $Text -ForegroundColor $Color
    $script:Log.Add($Text)
}

function Ask([string]$Question, [bool]$Auto) {
    if ($AssumeYes) { Say "$Question  -> $(if ($Auto) { 'yes' } else { 'no' }) (automatic)"; return $Auto }
    while ($true) {
        $a = (Read-Host "$Question [Y/N]").Trim()
        if ($a -match '^(y|yes)$') { $script:Log.Add("$Question  -> yes"); return $true }
        if ($a -match '^(n|no)$') { $script:Log.Add("$Question  -> no"); return $false }
    }
}

function Format-Size([long]$Bytes) {
    if ($Bytes -ge 1GB) { return '{0:N2} GB' -f ($Bytes / 1GB) }
    if ($Bytes -ge 1MB) { return '{0:N1} MB' -f ($Bytes / 1MB) }
    return '{0:N0} bytes' -f $Bytes
}

# Confirmed virus hashes are remembered, so a file missed today is still recognised in the next run.
$script:HashFile = Join-Path $DataDir 'known-virus-hashes.txt'
function Import-VirusHashes {
    if ([IO.File]::Exists($script:HashFile)) {
        foreach ($l in [IO.File]::ReadAllLines($script:HashFile)) { if ($l -match '^[0-9A-Fa-f]{64}$') { [void]$script:VirusHashes.Add($l.ToUpper()) } }
    }
}
function Export-VirusHashes {
    if ($script:VirusHashes.Count) { [void][IO.Directory]::CreateDirectory($DataDir); [IO.File]::WriteAllLines($script:HashFile, @($script:VirusHashes)) }
}

function Save-Report([string]$Name) {
    $dir = Join-Path $DataDir 'Reports'
    [void][IO.Directory]::CreateDirectory($dir)
    $file = Join-Path $dir "$($script:Stamp)_$Name.txt"
    [IO.File]::WriteAllLines($file, $script:Log, (New-Object Text.UTF8Encoding $true))
    Write-Host "Report: $file" -ForegroundColor Cyan
}

# ---------------------------------------------------------------- file helpers

# Long-path form, so files deeper than 260 characters work too.
function Get-LongPath([string]$P) { if ($P.StartsWith('\\')) { $P } else { '\\?\' + $P } }

function Get-StreamHash([IO.Stream]$Stream) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Stream)).Replace('-', '') } finally { $sha.Dispose() }
}

function Get-Sha([string]$File) {
    $fs = New-Object IO.FileStream((Get-LongPath $File), [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]'ReadWrite,Delete'))
    try { return Get-StreamHash $fs } finally { $fs.Dispose() }
}

function Test-IsExe([string]$File) {
    try {
        $fs = New-Object IO.FileStream((Get-LongPath $File), [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]'ReadWrite,Delete'))
        try { return ($fs.ReadByte() -eq 0x4D -and $fs.ReadByte() -eq 0x5A) } finally { $fs.Dispose() }
    } catch { return $false }
}

function Test-Signed([string]$File) {
    try { return ((Get-AuthenticodeSignature -LiteralPath $File).Status -eq 'Valid') } catch { return $false }
}

function Get-Version([string]$File) {
    try { return [Diagnostics.FileVersionInfo]::GetVersionInfo($File) } catch { return $null }
}

# True when the program itself says its real name is $Name (example: git.exe really is called git.exe).
function Test-OwnName([string]$File, [string]$Name) {
    $v = Get-Version $File
    if (-not $v) { return $false }
    $base = [IO.Path]::GetFileNameWithoutExtension($Name)
    foreach ($n in $v.OriginalFilename, $v.InternalName) {
        if ($n -and ([IO.Path]::GetFileNameWithoutExtension($n.Trim()) -eq $base)) { return $true }
    }
    return $false
}

function Test-SameProduct([string]$A, [string]$B) {
    $va = Get-Version $A; $vb = Get-Version $B
    if (-not $va -or -not $vb) { return $false }
    foreach ($p in 'OriginalFilename', 'ProductName') {
        if ($va.$p -and $va.$p.Trim() -and ($va.$p.Trim() -eq "$($vb.$p)".Trim())) { return $true }
    }
    return $false
}

function Clear-Attributes([string]$File) { [IO.File]::SetAttributes((Get-LongPath $File), [IO.FileAttributes]::Archive) }

function Join-DrivePath([string]$Root, [string]$File) {
    # Root + D:\Games\a.exe -> Root\D\Games\a.exe
    return Join-Path $Root ($File.Substring(0, 1) + $File.Substring(2))
}

# Copies through a temporary file, so a broken copy never ends up under the real name.
# $From is a file path or an entry of a backup zip. The target must not exist.
function Copy-Verified($From, [string]$To, [string]$Hash) {
    $tmp = "$To.restoring"
    try {
        if ($From -is [IO.Compression.ZipArchiveEntry]) {
            $in = $From.Open()
            try {
                $out = New-Object IO.FileStream((Get-LongPath $tmp), [IO.FileMode]::Create)
                try { $in.CopyTo($out, 1MB) } finally { $out.Dispose() }
            } finally { $in.Dispose() }
            [IO.File]::SetLastWriteTime((Get-LongPath $tmp), $From.LastWriteTime.DateTime)
        } else { [IO.File]::Copy((Get-LongPath $From), (Get-LongPath $tmp), $true) }
        Clear-Attributes $tmp
        if ((Get-Sha $tmp) -ne $Hash) { throw 'the copy does not match the original' }
        [IO.File]::Move((Get-LongPath $tmp), (Get-LongPath $To))
    } finally {
        if ([IO.File]::Exists((Get-LongPath $tmp))) { [IO.File]::Delete((Get-LongPath $tmp)) }
    }
    if ((Get-Sha $To) -ne $Hash) { throw 'the restored file changed right after it was written; the virus may still be running' }
}
function Move-ToQuarantine([string]$File, [string]$Reason) {
    $root = Join-Path (Join-Path $DataDir 'Quarantine') $script:Stamp
    $dest = (Join-DrivePath $root $File) + '.infected'
    [void][IO.Directory]::CreateDirectory((Get-LongPath ([IO.Path]::GetDirectoryName($dest))))
    $n = 1; $base = $dest
    while ([IO.File]::Exists((Get-LongPath $dest))) { $n++; $dest = $base -replace '\.infected$', ".$n.infected" }
    $size = (New-Object IO.FileInfo (Get-LongPath $File)).Length
    $hash = Get-Sha $File
    Clear-Attributes $File
    [IO.File]::Move((Get-LongPath $File), (Get-LongPath $dest))
    [pscustomobject]@{ OriginalPath = $File; QuarantinePath = $dest; Size = $size; SHA256 = $hash; Reason = $Reason } |
        Export-Csv -LiteralPath (Join-Path $root 'quarantine.csv') -Append -NoTypeInformation -Encoding UTF8
}

# ---------------------------------------------------------------- scan

function New-Finding([string]$Kind, [string]$File, [string]$Original, [long]$Size, [long]$OriginalSize, [string]$Reason) {
    [pscustomobject]@{ Kind = $Kind; File = $File; Original = $Original; Size = $Size; OriginalSize = $OriginalSize; Reason = $Reason; Result = '' }
}

function Get-ScanRoots {
    [IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and ($_.DriveType -eq 'Fixed' -or $_.DriveType -eq 'Removable') } |
        ForEach-Object { $_.RootDirectory.FullName }
}

function Get-ProfileDirs {
    Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction SilentlyContinue |
        ForEach-Object { [Environment]::ExpandEnvironmentVariables([string]$_.GetValue('ProfileImagePath')) } | Where-Object { $_ }
}

function Test-KnownVirus([string]$File, [long]$Size) {
    if ($script:VirusSizes -contains $Size) { return $true }
    return ($script:VirusHashes.Count -gt 0 -and $script:VirusHashes.Contains((Get-Sha $File)))
}

# Decides what a hidden/renamed "gX.exe" means. $Twin is X.exe in the same folder, or $null.
function Get-PairFinding($G, $Twin) {
    $hidden = [bool]($G.Attributes -band [IO.FileAttributes]::Hidden)
    $system = [bool]($G.Attributes -band [IO.FileAttributes]::System)
    $target = Join-Path ([IO.Path]::GetDirectoryName($G.Path)) $G.Name.Substring(1)

    if (-not $Twin) {
        if (-not $hidden) { return }
        if (-not (Test-IsExe $G.Path)) { return New-Finding 'Review' $target $G.Path 0 $G.Size 'Hidden g-file, but it is not a valid program' }
        if ($script:VirusSizes -contains $G.Size) { return New-Finding 'Review' $target $G.Path 0 $G.Size 'The hidden g-file itself has the size of the virus' }
        if (Test-OwnName $G.Path $G.Name) { return }
        if (-not $system) { return New-Finding 'Review' $target $G.Path 0 $G.Size 'Hidden g-file without a partner; it may just be a hidden program' }
        return New-Finding 'Orphan' $target $G.Path 0 $G.Size 'Original is still hidden; the infected file is gone (often removed by antivirus)'
    }

    $known = ($script:VirusSizes -contains $Twin.Size)
    if (-not $hidden -and -not $known) { return }     # vim.exe + gvim.exe and similar normal programs

    if ($G.Size -eq $Twin.Size -and (Get-Sha $G.Path) -eq (Get-Sha $Twin.Path)) {
        if (-not $hidden) { return }
        if ($known -and -not (Test-Signed $Twin.Path)) {
            return New-Finding 'Review' $Twin.Path $G.Path $Twin.Size $G.Size 'Both files are identical and have the size of the virus; the original may be lost'
        }
        return New-Finding 'Leftover' $Twin.Path $G.Path $Twin.Size $G.Size 'Already restored; the hidden copy is identical'
    }
    if (Test-Signed $Twin.Path) {
        if ($hidden) { return New-Finding 'Review' $Twin.Path $G.Path $Twin.Size $G.Size 'The visible file has a valid signature, so it is not the virus (probably updated later)' }
        return
    }
    if (-not (Test-IsExe $G.Path)) { return New-Finding 'Review' $Twin.Path $G.Path $Twin.Size $G.Size 'The hidden original is not a valid program' }
    if ($script:VirusSizes -contains $G.Size) { return New-Finding 'Review' $Twin.Path $G.Path $Twin.Size $G.Size 'The hidden original also has the size of the virus' }
    if ($known) { return New-Finding 'Infected' $Twin.Path $G.Path $Twin.Size $G.Size 'Known virus size, with the original beside it' }
    if (Test-KnownVirus $Twin.Path $Twin.Size) { return New-Finding 'Infected' $Twin.Path $G.Path $Twin.Size $G.Size 'Identical to a confirmed infected file from an earlier scan' }
    if (Test-SameProduct $G.Path $Twin.Path) {
        return New-Finding 'Review' $Twin.Path $G.Path $Twin.Size $G.Size 'Different files from the same product (probably updated later)'
    }
    return New-Finding 'Likely' $Twin.Path $G.Path $Twin.Size $G.Size 'Hidden original beside a different, unsigned file'
}

function Invoke-FileScan([string[]]$Roots) {
    $findings = New-Object System.Collections.Generic.List[object]
    $sized = New-Object System.Collections.Generic.List[object]
    $dirs = 0; $exes = 0; $script:Denied = 0
    $clock = [Diagnostics.Stopwatch]::StartNew(); $next = 0
    $skip = '(?i)(^[A-Z]:\\\$Recycle\.Bin$|^[A-Z]:\\System Volume Information$|\\Windows\\WinSxS$)'

    foreach ($root in $Roots) {
        $stack = New-Object System.Collections.Generic.Stack[string]
        $stack.Push($root)
        while ($stack.Count) {
            $dir = $stack.Pop()
            if ($dir -match $skip -or $dir -eq $DataDir) { continue }
            $dirs++
            if ($clock.ElapsedMilliseconds -ge $next) {
                $next = $clock.ElapsedMilliseconds + 400
                Write-Progress -Activity 'Scanning (nothing is changed)' -Status "$dirs folders, $exes programs, $($findings.Count) findings" -CurrentOperation $dir
            }
            $byName = @{}
            try {
                $info = New-Object IO.DirectoryInfo (Get-LongPath $dir)
                foreach ($d in $info.EnumerateDirectories()) {
                    $full = Join-Path $dir $d.Name
                    # Follow normal and cloud folders, but not links, which would loop or scan twice.
                    if ($d.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                        $link = Get-Item -LiteralPath $full -Force -ErrorAction SilentlyContinue
                        if (-not $link -or $link.LinkType) { continue }
                    }
                    $stack.Push($full)
                }
                foreach ($f in $info.EnumerateFiles('*.exe')) {
                    if ($f.Extension -ne '.exe') { continue }
                    $byName[$f.Name] = [pscustomobject]@{ Name = $f.Name; Path = (Join-Path $dir $f.Name); Size = $f.Length; Attributes = $f.Attributes }
                }
            } catch { $script:Denied++ }
            $exes += $byName.Count

            foreach ($f in @($byName.Values)) {
                try {
                    if ($f.Name -match '^g.+\.exe$') {
                        $r = Get-PairFinding $f $byName[$f.Name.Substring(1)]
                        if ($r) { $findings.Add($r) }
                    }
                    if ($script:VirusSizes -contains $f.Size) { $sized.Add($f) }
                    elseif ($f.Name -match '^(paint|ground)\.exe$' -and $dir -match '^[A-Z]:\\$' -and
                        (New-Object IO.DriveInfo $dir).DriveType -eq 'Removable' -and -not (Test-Signed $f.Path)) {
                        $findings.Add((New-Finding 'LikelyVirusFile' $f.Path '' $f.Size 0 'Unsigned file with a name Grenam uses to spread on USB drives'))
                    }
                } catch { $findings.Add((New-Finding 'Review' $f.Path '' $f.Size 0 "Could not be checked: $($_.Exception.Message)")) }
            }
        }
    }
    Write-Progress -Activity 'Scanning (nothing is changed)' -Completed

    # An unknown variant shows itself: the same file size standing in for 3 or more different programs.
    foreach ($grp in @($findings | Where-Object { $_.Kind -eq 'Likely' } | Group-Object Size)) {
        if (@($grp.Group | Select-Object -ExpandProperty OriginalSize -Unique).Count -ge 3) {
            foreach ($x in $grp.Group) { $x.Kind = 'Infected'; $x.Reason = "Unsigned files of exactly $($x.Size) bytes have replaced $($grp.Count) different programs" }
        }
    }
    foreach ($x in $findings) { if ($x.Kind -eq 'Infected') { try { [void]$script:VirusHashes.Add((Get-Sha $x.File)) } catch { } } }

    # Proven virus files whose original is unusable: nothing to restore, but they must not stay either.
    foreach ($x in @($findings | Where-Object { $_.Kind -eq 'Review' })) {
        foreach ($p in $x.File, $x.Original) {
            try {
                if ($p -and [IO.File]::Exists((Get-LongPath $p)) -and $script:VirusHashes.Contains((Get-Sha $p))) {
                    $findings.Add((New-Finding 'VirusFile' $p '' (New-Object IO.FileInfo (Get-LongPath $p)).Length 0 'Identical to a confirmed infected file; its original is missing or damaged'))
                    [void]$findings.Remove($x)
                }
            } catch { }
        }
    }

    $listed = @{}; foreach ($x in $findings) { $listed[$x.File] = 1; if ($x.Original) { $listed[$x.Original] = 1 } }
    foreach ($f in $sized) {
        if ($listed.ContainsKey($f.Path)) { continue }
        try {
            if ($script:VirusHashes.Contains((Get-Sha $f.Path))) {
                $findings.Add((New-Finding 'VirusFile' $f.Path '' $f.Size 0 'Identical to a confirmed infected file; no original beside it'))
            } elseif (-not (Test-Signed $f.Path)) {
                $findings.Add((New-Finding 'Review' $f.Path '' $f.Size 0 'Has the size of the virus, but nothing else confirms it'))
            }
        } catch { }
    }
    $script:Unreadable = @($Roots | Where-Object { try { [void]@((New-Object IO.DirectoryInfo (Get-LongPath $_)).GetFileSystemInfos()); $false } catch { $true } })
    if ($script:Unreadable.Count) { $script:Failed = $true }
    $script:ScanStats = "Checked $exes programs in $dirs folders in $([int]$clock.Elapsed.TotalSeconds) seconds. Folders without access: $($script:Denied)."
    return $findings
}

function Get-DropFindings([string[]]$Profiles) {
    foreach ($p in $Profiles) {
        foreach ($n in 'Ground.exe', 'paint.exe') {
            $file = Join-Path $p "AppData\Roaming\$n"
            if ([IO.File]::Exists((Get-LongPath $file)) -and -not (Test-Signed $file)) {
                New-Finding 'VirusFile' $file '' (New-Object IO.FileInfo (Get-LongPath $file)).Length 0 'Main virus file in the known Grenam location'
            }
        }
    }
}

# Startup entries that launch Ground.exe / paint.exe from AppData, plus the virus's registry marker.
function Get-StartupFindings([string[]]$RunKeys, [string[]]$MarkerKeys, [string[]]$StartupDirs, [switch]$Tasks) {
    foreach ($k in $RunKeys) {
        $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue
        if (-not $key) { continue }
        foreach ($name in $key.GetValueNames()) {
            $data = [string]$key.GetValue($name, '', 'DoNotExpandEnvironmentNames')
            if ($data -match $script:DropPattern) { [pscustomobject]@{ Type = 'RunValue'; Location = $k; Name = $name; Data = $data; Result = '' } }
        }
    }
    foreach ($k in $MarkerKeys) {
        $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue
        if ($key -and ($key.GetValueNames() -contains 'Ground') -and "$($key.GetValue('Ground'))" -eq '1') {
            [pscustomobject]@{ Type = 'Marker'; Location = $k; Name = 'Ground'; Data = '1'; Result = '' }
        }
    }
    $shell = New-Object -ComObject WScript.Shell
    foreach ($d in $StartupDirs) {
        foreach ($l in @(Get-ChildItem -LiteralPath $d -Filter '*.lnk' -Force -File -ErrorAction SilentlyContinue)) {
            try { $t = $shell.CreateShortcut($l.FullName); $data = "$($t.TargetPath) $($t.Arguments)" } catch { continue }
            if ($data -match $script:DropPattern) { [pscustomobject]@{ Type = 'Shortcut'; Location = $l.FullName; Name = $l.Name; Data = $data; Result = '' } }
        }
    }
    if ($Tasks) {
        foreach ($t in @(Get-ScheduledTask -ErrorAction SilentlyContinue)) {
            foreach ($a in @($t.Actions)) {
                if ($a.PSObject.Properties['Execute'] -and "$($a.Execute) $($a.Arguments)" -match $script:DropPattern) {
                    [pscustomobject]@{ Type = 'Task'; Location = $t.TaskPath; Name = $t.TaskName; Data = "$($a.Execute) $($a.Arguments)"; Result = '' }
                }
            }
        }
    }
}

function Get-SystemStartupFindings([string[]]$Profiles) {
    $hives = @('Registry::HKEY_LOCAL_MACHINE\SOFTWARE', 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node')
    $hives += @(Get-ChildItem 'Registry::HKEY_USERS' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' } |
            ForEach-Object { "Registry::HKEY_USERS\$($_.PSChildName)\SOFTWARE" })
    $run = foreach ($h in $hives) { "$h\Microsoft\Windows\CurrentVersion\Run"; "$h\Microsoft\Windows\CurrentVersion\RunOnce" }
    $startup = @(foreach ($p in $Profiles) { Join-Path $p 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup' })
    $startup += Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Startup'
    Get-StartupFindings -RunKeys $run -MarkerKeys $hives -StartupDirs $startup -Tasks
}

function Invoke-Scan([string[]]$Roots) {
    Say "Scanning: $($Roots -join ', ')" 'Cyan'
    $drop = @(); $startup = @()
    if (-not $SkipSystem) {
        $profiles = @(Get-ProfileDirs)
        $drop = @(Get-DropFindings $profiles)
        foreach ($d in $drop) { try { [void]$script:VirusHashes.Add((Get-Sha $d.File)) } catch { } }
        $startup = @(Get-SystemStartupFindings $profiles)
    }
    $files = @(Invoke-FileScan $Roots)
    $known = @{}; foreach ($d in $drop) { $known[$d.File] = 1 }
    $files = @($drop) + @($files | Where-Object { -not $known.ContainsKey($_.File) })
    return [pscustomobject]@{ Files = $files; Startup = $startup }
}

function Select-Kind($Scan, [string[]]$Kind) { @($Scan.Files | Where-Object { $Kind -contains $_.Kind }) }

function Show-Scan($Scan) {
    Say; Say $script:ScanStats
    if ($script:Denied -and -not $script:IsAdmin) { Say 'Run as administrator to check the folders that were not accessible.' 'Yellow' }
    $sections = @(
        @('Infected', 'INFECTED (confirmed; the original can be restored)', 'Red'),
        @('VirusFile', 'VIRUS FILES (no original beside them)', 'Red'),
        @('Likely', 'LIKELY INFECTED (please look at the list before cleaning)', 'Yellow'),
        @('LikelyVirusFile', 'LIKELY VIRUS FILES', 'Yellow'),
        @('Orphan', 'HIDDEN ORIGINALS (infected file already gone; can be restored)', 'Yellow'),
        @('Review', 'FOR YOU TO CHECK (this tool will not touch these)', 'Cyan'),
        @('Leftover', 'LEFTOVER HIDDEN COPIES (program is fine; the copy only uses space)', 'Gray'))
    foreach ($s in $sections) {
        $items = @(Select-Kind $Scan $s[0])
        if (-not $items.Count) { continue }
        Say; Say "$($s[1]): $($items.Count)" $s[2]
        foreach ($i in $items) {
            Say "  $($i.File)$(if ($i.Size) { "  [$(Format-Size $i.Size)]" })"
            if ($i.Original) { Say "      original: $([IO.Path]::GetFileName($i.Original))  [$(Format-Size $i.OriginalSize)]" }
            if ($s[0] -ne 'Leftover') { Say "      $($i.Reason)" }
        }
    }
    if ($Scan.Startup.Count) {
        Say; Say "VIRUS STARTUP ENTRIES: $($Scan.Startup.Count)" 'Red'
        foreach ($i in $Scan.Startup) { Say "  $($i.Type): $($i.Location)  $($i.Name) = $($i.Data)" }
    }
    Say
    $bad = @(Select-Kind $Scan 'Infected', 'VirusFile', 'Likely', 'LikelyVirusFile', 'Orphan').Count + $Scan.Startup.Count
    foreach ($r in $script:Unreadable) { Say "NOT SCANNED, the folder could not be read: $r" 'Red' }
    if (-not $bad -and -not $script:Unreadable.Count) {
        Say 'No Grenam infection was found in the places that were scanned.' 'Green'
        if ($script:Denied) { Say "$($script:Denied) folders could not be opened, so they were not checked." 'Yellow' }
    }
}

# ---------------------------------------------------------------- clean

# Processes that run from an infected file, or from any unsigned file of the same size as the virus.
function Get-VirusProcess($Items) {
    $paths = @{}; $sizes = @{}
    foreach ($s in $script:VirusSizes) { $sizes[[long]$s] = 1 }
    foreach ($i in $Items) { $paths[$i.File] = 1; if ($i.Size) { $sizes[[long]$i.Size] = 1 } }
    $unsigned = @{}
    foreach ($p in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
        $exe = $p.ExecutablePath
        if (-not $exe) { continue }
        if ($paths.ContainsKey($exe)) { $p; continue }
        if (-not $unsigned.ContainsKey($exe)) {
            $unsigned[$exe] = $false
            try { $unsigned[$exe] = ($sizes.ContainsKey((New-Object IO.FileInfo (Get-LongPath $exe)).Length) -and -not (Test-Signed $exe)) } catch { }
        }
        if ($unsigned[$exe]) { $p }
    }
}

function Stop-Virus($Items) {
    foreach ($p in @(Get-VirusProcess $Items)) {
        try {
            $proc = Get-Process -Id $p.ProcessId -ErrorAction Stop
            $proc.Kill(); [void]$proc.WaitForExit(5000)
            Say "  Stopped: $($p.ExecutablePath) (process $($p.ProcessId))"
        } catch { Say "  Could not stop $($p.ExecutablePath): $($_.Exception.Message)" 'Yellow' }
    }
}

# Moves every infected file away. Nothing is restored until this has finished for all of them.
function Remove-Infected($Items) {
    foreach ($i in $Items) {
        try {
            if ((New-Object IO.FileInfo (Get-LongPath $i.File)).Length -ne $i.Size) { throw 'the file changed after the scan; scan again' }
            Move-ToQuarantine $i.File $i.Reason
            if ([IO.File]::Exists((Get-LongPath $i.File))) { throw 'the file came back or is in use' }
            $i.Result = 'removed'
            Say "  Removed: $($i.File)" 'Green'
        } catch { $i.Result = 'failed'; Say "  FAILED to remove: $($i.File) - $($_.Exception.Message)" 'Red' }
    }
}

# Waits a moment, then makes sure that no virus process runs and no removed file has come back.
function Test-VirusGone($Items) {
    $removed = @($Items | Where-Object { $_.Result -eq 'removed' })
    if ($removed.Count) { Say; Say 'Checking that the virus does not come back...' 'Cyan'; Start-Sleep -Seconds 4 }
    $gone = $true
    foreach ($p in @(Get-VirusProcess $Items)) { Say "  Still running: $($p.ExecutablePath)" 'Red'; $gone = $false }
    foreach ($i in $removed) {
        if ([IO.File]::Exists((Get-LongPath $i.File))) { Say "  Came back: $($i.File)" 'Red'; $i.Result = 'failed'; $gone = $false }
    }
    if ($gone) { return $true }
    Say
    Say 'RESTORE ON HOLD: the virus is still active, so no program was restored; it would only be infected again.' 'Red'
    Say 'Your originals are safe. Restart the PC (Safe Mode is best), then scan and remove again.' 'Yellow'
    $script:Failed = $true
    return $false
}
function New-Backup($Items, [string]$Dir = (Join-Path $DataDir 'Backups'), [string]$Name = 'Originals') {
    [void][IO.Directory]::CreateDirectory($dir)
    $need = [long]($Items | Measure-Object OriginalSize -Sum).Sum
    try { $free = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($dir))).AvailableFreeSpace } catch { $free = [long]::MaxValue }
    if ($free -lt $need + 200MB) { throw "not enough free space for the backup: up to $(Format-Size $need) needed, $(Format-Size $free) free" }

    $final = Join-Path $dir "${Name}_$($script:Stamp).zip"
    $part = "$final.partial"
    Say "Backing up $($Items.Count) original programs (up to $(Format-Size $need))..." 'Cyan'
    $rows = New-Object System.Collections.Generic.List[object]
    try {
        $zipFile = [IO.Compression.ZipFile]::Open($part, 'Create')
        try {
            $n = 0
            foreach ($i in $Items) {
                $n++
                Write-Progress -Activity 'Backing up originals' -Status "$n of $($Items.Count)" -CurrentOperation $i.Original -PercentComplete (100 * $n / $Items.Count)
                $entry = $zipFile.CreateEntry((Get-EntryName $i.Original), 'Fastest')
                $time = [IO.File]::GetLastWriteTime((Get-LongPath $i.Original))
                if ($time.Year -ge 1980 -and $time.Year -le 2107) { $entry.LastWriteTime = $time }
                $in = New-Object IO.FileStream((Get-LongPath $i.Original), [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]'ReadWrite,Delete'))
                try { $out = $entry.Open(); try { $in.CopyTo($out, 1MB) } finally { $out.Dispose() } } finally { $in.Dispose() }
                $rows.Add([pscustomobject]@{ Entry = $entry.FullName; RestoreAs = $i.File; Size = $i.OriginalSize; SHA256 = (Get-Sha $i.Original) })
            }
            $m = $zipFile.CreateEntry('manifest.csv')
            $w = New-Object IO.StreamWriter($m.Open(), (New-Object Text.UTF8Encoding $true))
            try { foreach ($line in ($rows | ConvertTo-Csv -NoTypeInformation)) { $w.WriteLine($line) } } finally { $w.Dispose() }
        } finally { $zipFile.Dispose() }

        $zipFile = [IO.Compression.ZipFile]::OpenRead($part)
        try {
            foreach ($r in $rows) {
                Write-Progress -Activity 'Checking the backup' -Status $r.Entry
                $s = $zipFile.GetEntry($r.Entry).Open()
                try { if ((Get-StreamHash $s) -ne $r.SHA256) { throw "the backup of $($r.Entry) is damaged" } } finally { $s.Dispose() }
            }
        } finally { $zipFile.Dispose() }
        [IO.File]::Move($part, $final)
    } finally {
        Write-Progress -Activity 'Backing up originals' -Completed
        Write-Progress -Activity 'Checking the backup' -Completed
        if ([IO.File]::Exists($part)) { [IO.File]::Delete($part) }
    }
    $hashes = @{}; foreach ($r in $rows) { $hashes[$r.Entry] = $r.SHA256 }
    $script:LastBackup = @{ Path = $final; Hashes = $hashes }
    Say "Backup made and checked: $final" 'Green'
}

function Remove-StartupEntry($E) {
    try {
        switch ($E.Type) {
            'Shortcut' { Move-ToQuarantine $E.Location 'Startup shortcut to the virus' }
            'Task' { [void](Disable-ScheduledTask -TaskPath $E.Location -TaskName $E.Name) }
            default { Remove-ItemProperty -LiteralPath $E.Location -Name $E.Name -Force }
        }
        $E.Result = 'done'
        Say "  Removed startup entry: $($E.Location)  $($E.Name) = $($E.Data)" 'Green'
    } catch { $E.Result = 'failed'; Say "  FAILED startup entry $($E.Name): $($_.Exception.Message)" 'Red' }
}

function Get-EntryName([string]$File) { return (Join-DrivePath 'x' $File).Substring(2).Replace('\', '/') }

function Restore-Originals($Items) {
    $zipFile = $null
    if (-not $NoBackup) { $zipFile = [IO.Compression.ZipFile]::OpenRead($script:LastBackup.Path) }
    try {
        foreach ($i in $Items) {
            try {
                if ([IO.File]::Exists((Get-LongPath $i.File))) { throw 'a file with this name appeared after the scan; scan again' }
                if ($zipFile) {
                    $name = Get-EntryName $i.Original
                    Copy-Verified $zipFile.GetEntry($name) $i.File $script:LastBackup.Hashes[$name]
                } else { Copy-Verified $i.Original $i.File (Get-Sha $i.Original) }
                $i.Result = 'restored'
                Say "  Restored: $($i.File)" 'Green'
            } catch { $i.Result = 'failed'; Say "  FAILED: $($i.File) - $($_.Exception.Message)" 'Red' }
        }
    } finally { if ($zipFile) { $zipFile.Dispose() } }
}
function Remove-Leftovers($Items) {
    $freed = 0L; $count = 0
    foreach ($i in $Items) {
        try {
            if ((Get-Sha $i.Original) -ne (Get-Sha $i.File)) { throw 'the two files are no longer identical' }
            Clear-Attributes $i.Original
            [IO.File]::Delete((Get-LongPath $i.Original))
            $freed += $i.OriginalSize; $count++
        } catch { Say "  Kept $($i.Original): $($_.Exception.Message)" 'Yellow' }
    }
    Say "Removed $count hidden copies, $(Format-Size $freed) freed." 'Green'
}

function Invoke-Clean([string[]]$Roots, $Scan, [switch]$RemoveOnly) {
    if (-not $Scan) { $Scan = Invoke-Scan $Roots }
    Show-Scan $Scan

    # ----- questions first, so the work itself runs without waiting
    $infected = @(); $startup = @(); $orphans = @()
    $sure = @(Select-Kind $Scan 'Infected'); $virus = @(Select-Kind $Scan 'VirusFile')
    if ($sure.Count + $virus.Count + $Scan.Startup.Count) {
        if (Ask "Clean the $($sure.Count) confirmed infected programs, $($virus.Count) virus files and $($Scan.Startup.Count) startup entries?" $true) {
            $infected += $sure + $virus; $startup = @($Scan.Startup)
        }
    }
    $likely = @(Select-Kind $Scan 'Likely', 'LikelyVirusFile')
    if ($likely.Count -and (Ask "Also clean the $($likely.Count) LIKELY infections listed above? They go to quarantine, so this can be undone." ([bool]$IncludeLikely))) { $infected += $likely }
    $hidden = @(Select-Kind $Scan 'Orphan')
    if (-not $RemoveOnly -and $hidden.Count -and (Ask "Bring back the $($hidden.Count) hidden originals whose infected file is already gone?" $true)) { $orphans = $hidden }

    $all = @($infected) + @($orphans)
    $skipped = $sure.Count + $virus.Count + $likely.Count + $Scan.Startup.Count - $infected.Count - $startup.Count
    if (-not $RemoveOnly) { $skipped += $hidden.Count - $orphans.Count }
    if ($skipped) { $script:Remaining = $true }
    if ($RemoveOnly -and -not ($all.Count + $startup.Count)) { Say 'Nothing was removed.'; return }

    if ($all.Count + $startup.Count) {
        Say; Say 'Stopping the virus if it is running...' 'Cyan'
        Stop-Virus $infected

        # ----- stage 1: back up every original
        $save = @($all | Where-Object { $_.Original })
        if ($RemoveOnly) { $save += $hidden }
        $missing = @($save | Where-Object { -not $script:LastBackup -or -not [IO.File]::Exists($script:LastBackup.Path) -or
                $script:LastBackup.Hashes[(Get-EntryName $_.Original)] -ne (Get-Sha $_.Original) })
        if ($missing.Count -and -not $NoBackup) {
            Say; Say 'STAGE 1: backing up the originals' 'Cyan'
            try { New-Backup $save }
            catch { Say "BACKUP FAILED: $($_.Exception.Message). No programs were changed." 'Red'; $script:Failed = $true; return }
        }

        # ----- stage 2: remove everything infected
        Say; Say 'STAGE 2: removing all infected files' 'Cyan'
        foreach ($e in $startup) { Remove-StartupEntry $e }
        Stop-Virus $infected
        Remove-Infected $infected
        $gone = Test-VirusGone $infected

        # ----- stage 3: only now restore
        if ($gone -and -not $RemoveOnly) {
            $back = @($all | Where-Object { $_.Original -and ($_.Kind -eq 'Orphan' -or $_.Result -eq 'removed') })
            if ($back.Count) { Say; Say 'STAGE 3: restoring all originals from the backup' 'Cyan'; Restore-Originals $back }
        }

        $failedItems = @(@($all) + @($startup) | Where-Object { $_.Result -eq 'failed' })
        $removed = @($infected | Where-Object { 'removed', 'restored' -contains $_.Result }).Count
        Say
        if ($RemoveOnly) { Say "Removed: $removed   Failed: $($failedItems.Count)" }
        else { Say "Restored: $(@($all | Where-Object { $_.Result -eq 'restored' }).Count)   Quarantined virus files: $removed   Failed: $($failedItems.Count)" }
        if ($failedItems.Count) { $script:Failed = $true; Say 'Restart the PC and run this again for the failed files.' 'Yellow' }
        if ($RemoveOnly -and $gone) {
            Say 'Next step: restore your programs from the backup.' 'Cyan'
            if ($script:LastBackup) { Say "Backup: $($script:LastBackup.Path)" }
        }
        if (-not $gone -or $RemoveOnly) { return }
    }

    $left = @(Select-Kind $Scan 'Leftover') + @($all | Where-Object { $_.Result -eq 'restored' })
    if ($left.Count) {
        $size = [long]($left | Measure-Object OriginalSize -Sum).Sum
        if (Ask "Permanently delete the $($left.Count) hidden g-copies ($(Format-Size $size))? Each one is compared with the restored program first." ([bool]$RemoveLeftovers)) { Remove-Leftovers $left }
    }

    if ($all.Count + $startup.Count) {
        Say; Say 'Scanning again to verify...' 'Cyan'
        $again = Invoke-Scan $Roots
        $bad = @(Select-Kind $again 'Infected', 'VirusFile', 'Likely', 'LikelyVirusFile', 'Orphan')
        if ($skipped -and -not $script:Failed -and ($bad.Count + $again.Startup.Count) -eq $skipped) {
            Say "Verified: everything you chose was cleaned. $skipped found items were NOT cleaned because they were not chosen." 'Yellow'
        } elseif ($bad.Count + $again.Startup.Count + $script:Unreadable.Count) {
            Show-Scan $again; $script:Failed = $true
            Say 'Something is still left (see above). If new infections appeared, the virus is still active: run a full antivirus scan.' 'Red'
        } else { Say 'Verified: no infection left in the scanned places.' 'Green' }
        Say 'Tip: also run a full scan with your antivirus, and scan every USB drive you used.'
    }
}
# ---------------------------------------------------------------- backup only

function Invoke-Backup([string[]]$Roots, $Scan) {
    if (-not $Scan) { $Scan = Invoke-Scan $Roots }
    Say; Say $script:ScanStats
    foreach ($r in $script:Unreadable) { Say "NOT SCANNED, the folder could not be read: $r" 'Red' }
    if ($script:Denied) { Say "$($script:Denied) folders could not be opened, so originals inside them are not in the backup." 'Yellow'; $script:Remaining = $true }

    # Every hidden original, whatever happened to its partner. Files that are the virus themselves stay out.
    $items = @(); $left = @()
    foreach ($i in @($scan.Files | Where-Object { $_.Original })) {
        $lone = ($i.Kind -eq 'Review' -and -not [IO.File]::Exists((Get-LongPath $i.File)))
        try { $ok = (-not $lone -and (Test-IsExe $i.Original) -and -not (Test-KnownVirus $i.Original $i.OriginalSize)) } catch { $ok = $false }
        if ($ok) { $items += $i } else { $left += $i }
    }
    foreach ($v in @(Select-Kind $scan 'VirusFile')) {      # a virus file whose hidden original is unusable
        $o = Join-Path ([IO.Path]::GetDirectoryName($v.File)) ('g' + [IO.Path]::GetFileName($v.File))
        if ([IO.File]::Exists((Get-LongPath $o))) { $left += New-Finding 'Review' $v.File $o 0 0 '' }
    }
    $bad = @(Select-Kind $scan 'Infected', 'VirusFile', 'Likely', 'LikelyVirusFile').Count + $scan.Startup.Count
    if ($bad) { Say; Say "WARNING: $bad infected files or startup entries were found. This option only makes a backup; remove the infected files next." 'Red'; $script:Remaining = $true }
    if ($left.Count) {
        $script:Remaining = $true
        Say; Say "NOT INCLUDED (unreadable, damaged, the virus itself, or not clearly an original): $($left.Count)" 'Yellow'
        foreach ($i in $left) { Say "  $($i.Original)" }
    }
    if (-not $items.Count) { Say; Say 'No hidden g*.exe originals were found, so there is nothing to back up.' 'Green'; return }

    Say; Say "ORIGINALS FOUND: $($items.Count)" 'Cyan'
    foreach ($i in $items) { Say "  $($i.Original)  [$(Format-Size $i.OriginalSize)]" }
    Say
    $dir = Join-Path $DataDir 'Backups'
    if ($BackupTo) { $dir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BackupTo) }
    $size = [long]($items | Measure-Object OriginalSize -Sum).Sum
    if (-not (Ask "Back up these $($items.Count) programs (up to $(Format-Size $size)) into a zip in $dir ?" $true)) { $script:Remaining = $true; return }
    New-Backup $items $dir 'G_exes_backup'
    Say 'Nothing else was changed. To use the backup later, choose Restore in the menu and pick this zip.'
}

# ---------------------------------------------------------------- restore from zip

function Invoke-ZipRestore([string]$ZipPath) {
    $ZipPath = (Resolve-Path -LiteralPath $ZipPath).ProviderPath
    Say "Reading $ZipPath" 'Cyan'
    $work = Join-Path $DataDir "Temp_$($script:Stamp)"
    $plan = New-Object System.Collections.Generic.List[object]
    $done = 0; $same = 0; $bad = 0
    $zipFile = [IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        [void][IO.Directory]::CreateDirectory($work)
        $n = 0
        foreach ($e in $zipFile.Entries) {
            $rel = $e.FullName.Replace('/', '\')
            if ($rel -notmatch '^[A-Za-z]\\(.+\\)?g[^\\]+\.exe$') { continue }
            if ($rel -match '(^|\\)\.\.?(\\|$)' -or $rel -match '[:*?"<>|]') { Say "  Skipped, unsafe path in the zip: $rel" 'Yellow'; continue }
            $n++
            Write-Progress -Activity 'Reading backup' -Status $rel
            # Not .exe while it waits, so an active virus cannot infect it.
            $tmp = Join-Path $work "$n.bin"
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $tmp, $true)
            $gname = [IO.Path]::GetFileName($rel)
            if (-not (Test-IsExe $tmp)) { Say "  Skipped, not a program: $rel" 'Yellow'; continue }
            if ($script:VirusSizes -contains $e.Length) { Say "  Skipped, has the size of the virus: $rel" 'Yellow'; continue }
            if (Test-OwnName $tmp $gname) { Say "  Skipped, 'g' is part of its real name: $rel" 'Yellow'; continue }

            $sub = [IO.Path]::GetDirectoryName($rel.Substring(2)); $drive = $rel.Substring(0, 1)
            if ($RestoreTo) {
                $base = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RestoreTo)
                $folder = Join-Path (Join-Path $base $drive) $sub
            } else { $folder = Join-Path "${drive}:\" $sub }
            $target = Join-Path $folder $gname.Substring(1)
            $state = 'New'
            if (-not $RestoreTo -and -not [IO.Directory]::Exists((Get-LongPath $folder))) { $state = 'NoFolder' }
            elseif ([IO.File]::Exists((Get-LongPath $target))) {
                $size = (New-Object IO.FileInfo (Get-LongPath $target)).Length
                if ($size -eq $e.Length -and (Get-Sha $target) -eq (Get-Sha $tmp)) { $state = 'Same' }
                elseif (Test-Signed $target) { $state = 'Different' }
                elseif (Test-KnownVirus $target $size) { $state = 'Infected' }
                else { $state = 'Different' }
            }
            $plan.Add([pscustomobject]@{ Temp = $tmp; Target = $target; Folder = $folder; State = $state; Hash = (Get-Sha $tmp); Time = $e.LastWriteTime.DateTime })
        }
        Write-Progress -Activity 'Reading backup' -Completed

        $labels = @{ New = 'Missing on disk, can be restored'; Infected = 'Infected on disk, can be replaced'; Same = 'Already correct on disk'
            Different = 'A different file is on disk (updated later, or an unknown infection)'; NoFolder = 'Folder no longer exists, skipped' }
        foreach ($k in 'Infected', 'New', 'Different', 'NoFolder', 'Same') {
            $items = @($plan | Where-Object { $_.State -eq $k })
            if ($items.Count) { Say; Say "$($labels[$k]): $($items.Count)" 'Cyan'; foreach ($i in $items) { Say "  $($i.Target)" } }
        }
        Say
        $same = @($plan | Where-Object { $_.State -eq 'Same' }).Count
        $go = @($plan | Where-Object { 'New', 'Infected' -contains $_.State })
        if ($go.Count -and -not (Ask "Restore $($go.Count) programs?" $true)) { $go = @() }
        $diff = @($plan | Where-Object { $_.State -eq 'Different' })
        if ($diff.Count -and (Ask "Also replace the $($diff.Count) DIFFERENT files with the backup version? The current ones go to quarantine." $false)) { $go += $diff }

        # First take away every file that is in the way, make sure the virus is gone, then write.
        $old = @(foreach ($i in $go) {
                if ([IO.File]::Exists((Get-LongPath $i.Target))) {
                    New-Finding $(if ($i.State -eq 'Infected') { 'Infected' } else { 'Replaced' }) $i.Target '' (New-Object IO.FileInfo (Get-LongPath $i.Target)).Length 0 'Replaced by the backup version'
                }
            })
        $virus = @($old | Where-Object { $_.Kind -eq 'Infected' })
        $ready = $true
        if ($go.Count -and -not $RestoreTo) {
            if (-not $SkipSystem) {
                foreach ($d in @(Get-DropFindings @(Get-ProfileDirs))) { Say "  The virus is still on this PC: $($d.File)" 'Red'; $ready = $false }
                if (-not $ready) { Say 'RESTORE ON HOLD: remove the infected files first, then restore.' 'Red'; $script:Failed = $true }
            }
            if ($ready) { Stop-Virus $virus }
        }
        if ($ready -and $old.Count) { Say; Say 'Removing the files that will be replaced...' 'Cyan'; Remove-Infected $old }
        if ($ready -and $go.Count -and -not $RestoreTo) { $ready = Test-VirusGone $virus }
        if (-not $ready) { $go = @() }
        foreach ($i in $go) {
            try {
                if ([IO.File]::Exists((Get-LongPath $i.Target))) { throw 'the old file is still there' }
                [void][IO.Directory]::CreateDirectory((Get-LongPath $i.Folder))
                Copy-Verified $i.Temp $i.Target $i.Hash
                [IO.File]::SetLastWriteTime((Get-LongPath $i.Target), $i.Time)
                $done++; Say "  Restored: $($i.Target)" 'Green'
            } catch { $bad++; Say "  FAILED: $($i.Target) - $($_.Exception.Message)" 'Red' }
        }    } finally {
        $zipFile.Dispose()
        if ([IO.Directory]::Exists($work)) { [IO.Directory]::Delete($work, $true) }
    }
    if ($bad) { $script:Failed = $true }
    Say; Say "Restored: $done   Already correct: $same   Failed: $bad"
}

# ---------------------------------------------------------------- start

$script:IsAdmin = (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$script:Failed = $false
$script:Remaining = $false
$script:LastBackup = $null      # the zip made in this session: Path, Hashes (by entry name)

if ($LoadOnly) { return }

Write-Host ''
Write-Host '  Gernam (Grenam) Remover' -ForegroundColor Cyan
Write-Host ''
if (-not $script:IsAdmin) { Write-Host '  Not running as administrator: some folders and startup entries cannot be cleaned.' -ForegroundColor Yellow; Write-Host '' }

$interactive = ($Mode -eq 'Menu')
if ($interactive) {
    Write-Host '  1  Scan (changes nothing)'
    Write-Host '  2  Back up all hidden g*.exe originals into a zip'
    Write-Host '  3  Remove all infected files'
    Write-Host '  4  Restore programs from a backup zip'
    Write-Host '  5  Do all four steps, in this order'
    Write-Host '  Q  Quit'
    Write-Host ''
    do { $c = (Read-Host 'Choose').Trim() } until ($c -match '^[12345qQ]$')
    if ($c -match 'q') { exit 0 }
    $Mode = @{ '1' = 'Scan'; '2' = 'Backup'; '3' = 'Remove'; '4' = 'Restore'; '5' = 'Clean' }[$c]
    if ($Mode -ne 'Restore' -and -not $Path) {
        $p = (Read-Host "Folder or drive to scan (press Enter for all drives: $((Get-ScanRoots) -join ' '))").Trim().Trim('"')
        if ($p) { $Path = @($p) }
    }
    if ($Mode -eq 'Backup' -and -not $BackupTo) {
        $b = (Read-Host "Where to save the zip (press Enter for $(Join-Path $DataDir 'Backups'))").Trim().Trim('"')
        if ($b -match '^[A-Za-z]:?$') { $b = $b.Substring(0, 1) + ':\' }
        $BackupTo = $b
    }
    if ($Mode -eq 'Restore' -and -not $Zip) {
        $zips = @(Get-ChildItem -Path (Join-Path $DataDir 'Backups\*.zip'), (Join-Path $PSScriptRoot '*.zip') -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
        for ($i = 0; $i -lt $zips.Count; $i++) { Write-Host "  $($i + 1)  $($zips[$i].FullName)  [$(Format-Size $zips[$i].Length)]" }
        $z = (Read-Host 'Number from the list, or the full path of a zip').Trim().Trim('"')
        $num = 0
        if ([int]::TryParse($z, [ref]$num) -and $num -ge 1 -and $num -le $zips.Count) { $Zip = $zips[$num - 1].FullName } else { $Zip = $z }
        if (-not $RestoreTo -and -not (Ask 'Restore to the original locations? (N = into a separate folder)' $true)) { $RestoreTo = Join-Path $DataDir 'Restored' }
    }
}

$code = 0
Import-VirusHashes
try {
    if ($Mode -eq 'Restore') {
        if (-not $Zip) { throw 'Give the backup file with -Zip' }
        Invoke-ZipRestore $Zip
    } else {
        $roots = @()
        if (-not $Path) { $roots = @(Get-ScanRoots) }
        $Path = @($Path | Where-Object { $_ } | ForEach-Object { if ($_ -match ',' -and -not (Test-Path -LiteralPath $_)) { $_ -split ',' } else { $_ } })
        foreach ($p in $Path) {
            if ($p -match '^[A-Za-z]:?$') { $p = $p.Substring(0, 1) + ':\' }
            if (-not (Test-Path -LiteralPath $p -PathType Container)) { throw "Folder not found: $p" }
            $full = (Resolve-Path -LiteralPath $p).ProviderPath
            if ($full -notmatch '^[A-Za-z]:\\') { throw "Only local drives with a letter are supported: $full" }
            if ($full.Length -gt 3) { $full = $full.TrimEnd('\') }
            $roots += $full
        }
        if ($Mode -eq 'Scan') {
            $scan = Invoke-Scan $roots
            Show-Scan $scan
            if (@(Select-Kind $scan 'Infected', 'VirusFile', 'Likely', 'LikelyVirusFile', 'Orphan').Count + $scan.Startup.Count) { $code = 1 }
        } elseif ($Mode -eq 'Backup') { Invoke-Backup $roots }
        else { Invoke-Clean $roots -RemoveOnly:($Mode -eq 'Remove') }
    }
    if ($script:Remaining) { $code = 1 }
    if ($script:Failed) { $code = 2 }
} catch {
    Say "ERROR: $($_.Exception.Message)" 'Red'
    $script:Log.Add($_.ScriptStackTrace)
    $code = 2
}
try { Export-VirusHashes; Save-Report $Mode } catch { Write-Host "The report could not be saved: $($_.Exception.Message)" -ForegroundColor Yellow }
if ($interactive) { [void](Read-Host 'Press Enter to close') }
exit $code
