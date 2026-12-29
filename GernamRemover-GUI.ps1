<#
  Window for Gernam Remover. All the work is done by GernamRemover.ps1 in the same folder;
  this file only shows buttons, results and questions.
#>
param(
    [string]$Folder,        # Folder to select at start. Default: all drives.
    [string]$DataDir,       # Where backups, quarantine and reports are stored.
    [switch]$SkipSystem     # Do not check AppData, startup entries and the registry.
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
$engine = Join-Path $PSScriptRoot 'GernamRemover.ps1'
if (-not (Test-Path -LiteralPath $engine)) {
    [void][Windows.MessageBox]::Show('GernamRemover.ps1 must be in the same folder.', 'Gernam Remover', 'OK', 'Error'); exit 2
}
if (-not $DataDir) { $DataDir = Join-Path $PSScriptRoot 'GernamRemover-Data' }

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Gernam Remover" Width="1040" Height="720" MinWidth="820" MinHeight="560" WindowStartupLocation="CenterScreen"
        Background="#F4F6F8" FontFamily="Segoe UI" FontSize="14" Foreground="#1D2733">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Padding" Value="18,9"/><Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Background" Value="White"/><Setter Property="Foreground" Value="#1D2733"/>
      <Setter Property="BorderBrush" Value="#C5CED8"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="5" Padding="{TemplateBinding Padding}">
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.85"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#0F5FA8"/><Setter TargetName="b" Property="BorderThickness" Value="2"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.45"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Grid Margin="22,18">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <DockPanel Grid.Row="0" Margin="0,0,0,14">
      <Button x:Name="Admin" DockPanel.Dock="Right" Margin="0" Content="Restart as administrator" ToolTip="Needed to check protected folders and other users"/>
      <StackPanel>
        <TextBlock Text="Gernam Remover" FontSize="24" FontWeight="SemiBold"/>
        <TextBlock Text="Finds the Grenam .exe virus and brings your original programs back" Foreground="#566373"/>
      </StackPanel>
    </DockPanel>

    <DockPanel Grid.Row="1" Margin="0,0,0,12">
      <TextBlock Text="Where to look" VerticalAlignment="Center" Margin="0,0,12,0"/>
      <Button x:Name="Browse" DockPanel.Dock="Right" Margin="8,0,0,0" Content="Choose folder..."/>
      <ComboBox x:Name="Where" Padding="10,8" VerticalContentAlignment="Center" AutomationProperties.Name="Where to look"/>
    </DockPanel>

    <DockPanel Grid.Row="2" Margin="0,0,0,14">
      <Button x:Name="Stop" DockPanel.Dock="Right" Margin="0" Content="Stop" IsEnabled="False"/>
      <StackPanel Orientation="Horizontal">
        <Button x:Name="Scan" Content="Scan" Background="#0F5FA8" BorderBrush="#0F5FA8" Foreground="White" FontWeight="SemiBold" ToolTip="Only looks. Changes nothing."/>
        <Button x:Name="Backup" Content="Back up originals" ToolTip="Puts all the hidden g*.exe originals into one zip. Changes nothing else."/>
        <Button x:Name="Clean" Content="Clean and restore" ToolTip="Backs up, quarantines the virus and brings the originals back. Asks before each step."/>
        <Button x:Name="Restore" Content="Restore from backup..." ToolTip="Puts programs back from a backup zip."/>
      </StackPanel>
    </DockPanel>

    <Border x:Name="Banner" Grid.Row="3" Background="White" BorderBrush="#D5DCE4" BorderThickness="1" CornerRadius="6" Padding="16,12" Margin="0,0,0,12">
      <StackPanel>
        <TextBlock x:Name="Status" Text="Ready. Start with a scan; it changes nothing." FontSize="16" FontWeight="SemiBold" TextWrapping="Wrap"/>
        <TextBlock x:Name="Detail" Foreground="#566373" Margin="0,3,0,0" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
        <ProgressBar x:Name="Bar" Height="5" Margin="0,10,0,0" IsIndeterminate="True" Visibility="Collapsed" BorderThickness="0" Foreground="#0F5FA8" Background="#E3E8EE"/>
      </StackPanel>
    </Border>

    <DataGrid x:Name="Results" Grid.Row="4" AutoGenerateColumns="False" IsReadOnly="True" HeadersVisibility="Column" GridLinesVisibility="Horizontal"
              HorizontalGridLinesBrush="#E6EBF0" Background="White" BorderBrush="#D5DCE4" RowHeight="32" SelectionUnit="FullRow" AutomationProperties.Name="Results">
      <DataGrid.RowStyle>
        <Style TargetType="DataGridRow">
          <Setter Property="ToolTip" Value="{Binding Full}"/>
          <Style.Triggers>
            <DataTrigger Binding="{Binding Level}" Value="bad"><Setter Property="Background" Value="#FDE9E7"/></DataTrigger>
            <DataTrigger Binding="{Binding Level}" Value="warn"><Setter Property="Background" Value="#FFF5DC"/></DataTrigger>
          </Style.Triggers>
        </Style>
      </DataGrid.RowStyle>
      <DataGrid.CellStyle>
        <Style TargetType="DataGridCell">
          <Setter Property="BorderThickness" Value="0"/>
          <Setter Property="Template"><Setter.Value>
            <ControlTemplate TargetType="DataGridCell"><Border Background="{TemplateBinding Background}" Padding="8,0"><ContentPresenter VerticalAlignment="Center"/></Border></ControlTemplate>
          </Setter.Value></Setter>
        </Style>
      </DataGrid.CellStyle>
      <DataGrid.ColumnHeaderStyle>
        <Style TargetType="DataGridColumnHeader"><Setter Property="Padding" Value="8,8"/><Setter Property="Background" Value="#EDF1F5"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
      </DataGrid.ColumnHeaderStyle>
      <DataGrid.Columns>
        <DataGridTextColumn Header="Result" Binding="{Binding Label}" Width="155"/>
        <DataGridTextColumn Header="Program" Binding="{Binding Name}" Width="180"/>
        <DataGridTextColumn Header="Size" Binding="{Binding Size}" SortMemberPath="Bytes" Width="80"/>
        <DataGridTextColumn Header="What it means" Binding="{Binding Reason}" Width="2*"/>
        <DataGridTextColumn Header="Folder" Binding="{Binding Folder}" Width="*"/>
      </DataGrid.Columns>
    </DataGrid>

    <Expander x:Name="LogBox" Grid.Row="5" Header="Details" Margin="0,12,0,0">
      <TextBox x:Name="Log" Height="150" Margin="0,8,0,0" IsReadOnly="True" FontFamily="Consolas" FontSize="12" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" Background="White" BorderBrush="#D5DCE4" AutomationProperties.Name="Details log"/>
    </Expander>

    <DockPanel Grid.Row="6" Margin="0,12,0,0">
      <Button x:Name="Open" DockPanel.Dock="Right" Margin="0" Content="Open backups and reports"/>
      <TextBlock Text="Infected files are moved to quarantine, never deleted." Foreground="#566373" VerticalAlignment="Center"/>
    </DockPanel>
  </Grid>
</Window>
'@

$window = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $xaml))
$ui = @{}
foreach ($n in 'Admin', 'Where', 'Browse', 'Scan', 'Backup', 'Clean', 'Restore', 'Stop', 'Banner', 'Status', 'Detail', 'Bar', 'Results', 'LogBox', 'Log', 'Open') { $ui[$n] = $window.FindName($n) }

# ---------------------------------------------------------------- worker: runs the engine in the background

$sync = [hashtable]::Synchronized(@{
        Queue = [Collections.Queue]::Synchronized((New-Object Collections.Queue)); Progress = ''; Percent = -1
        Findings = $null; Question = $null; Answer = $null; Cancel = $false; Done = $false; Job = $null; Result = $null; Scan = $null
    })
$space = [RunspaceFactory]::CreateRunspace()
$space.ApartmentState = 'STA'; $space.ThreadOptions = 'ReuseThread'; $space.Open()
$space.SessionStateProxy.SetVariable('sync', $sync)
$space.SessionStateProxy.SetVariable('boot', @{ Engine = $engine; DataDir = $DataDir; SkipSystem = [bool]$SkipSystem })

$setup = {
    . $boot.Engine -LoadOnly -DataDir $boot.DataDir -SkipSystem:$boot.SkipSystem
    Import-VirusHashes

    # Same engine, but text, progress and questions go to the window instead of the console.
    function Write-Host($Object, $ForegroundColor) { $sync.Queue.Enqueue([string]$Object) }
    function Write-Progress($Activity, $Status, $CurrentOperation, $PercentComplete = -1, [switch]$Completed) {
        if ($Completed) { $sync.Progress = ''; $sync.Percent = -1; return }
        if ($sync.Cancel) { throw 'Stopped by you' }
        $sync.Progress = "$Activity   $Status   $CurrentOperation"; $sync.Percent = $PercentComplete
    }
    function Ask([string]$Question, [bool]$Auto) {
        $sync.Answer = $null; $sync.Question = $Question
        while ($null -eq $sync.Answer) { Start-Sleep -Milliseconds 80 }
        $script:Log.Add("$Question  -> $(if ($sync.Answer) { 'yes' } else { 'no' })")
        return [bool]$sync.Answer
    }
    $script:EngineScan = ${function:Invoke-Scan}
    function Invoke-Scan([string[]]$Roots) {
        $r = & $script:EngineScan $Roots
        $sync.Findings = $r
        return $r
    }
}
$work = {
    $script:Stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
    $script:Log.Clear(); $script:Failed = $false; $script:Remaining = $false
    $job = $sync.Job; $message = ''
    try {
        switch ($job.Mode) {
            'Scan' { $sync.Scan = Invoke-Scan $job.Roots; Show-Scan $sync.Scan }
            'Clean' { $old = $sync.Scan; $sync.Scan = $null; Invoke-Clean $job.Roots $old }
            'Backup' { $BackupTo = $job.Target; Invoke-Backup $job.Roots }
            'Restore' { $RestoreTo = $job.Target; Invoke-ZipRestore $job.Zip }
        }
    } catch { $message = $_.Exception.Message; $script:Failed = $true; Say "ERROR: $message" }
    try { Export-VirusHashes; Save-Report $job.Mode } catch { Say "The report could not be saved: $($_.Exception.Message)" }
    $sync.Result = @{ Mode = $job.Mode; Failed = $script:Failed; Remaining = $script:Remaining; Error = $message; Log = @($script:Log) }
    $sync.Done = $true
}
$shell = [PowerShell]::Create(); $shell.Runspace = $space
[void]$shell.AddScript($setup)
try { [void]$shell.Invoke() } catch { [void][Windows.MessageBox]::Show("The tool could not start: $($_.Exception.Message)", 'Gernam Remover', 'OK', 'Error'); exit 2 }

# ---------------------------------------------------------------- window logic

$script:Busy = $false; $script:Asking = $false; $script:Handle = $null; $script:ScanKey = ''; $script:ScanTime = [datetime]::MinValue
$brush = New-Object Windows.Media.BrushConverter
$labels = @{
    Infected = @('Infected', 'bad', 0); VirusFile = @('Virus file', 'bad', 1); Startup = @('Virus startup entry', 'bad', 2)
    Likely = @('Likely infected', 'warn', 3); LikelyVirusFile = @('Likely virus file', 'warn', 4); Orphan = @('Hidden original', 'warn', 5)
    Review = @('For you to check', 'info', 6); Leftover = @('Leftover hidden copy', 'info', 7)
}

function Format-Bytes([long]$b) { if ($b -ge 1GB) { '{0:N2} GB' -f ($b / 1GB) } elseif ($b -ge 1MB) { '{0:N1} MB' -f ($b / 1MB) } elseif ($b) { '{0:N0} KB' -f [Math]::Ceiling($b / 1KB) } else { '' } }

function Set-Status([string]$Text, [string]$Level) {
    $ui.Status.Text = $Text
    $c = @{ good = @('#E6F4EA', '#1B6B35'); bad = @('#FDE9E7', '#A32318'); warn = @('#FFF5DC', '#7A5200'); info = @('#FFFFFF', '#1D2733') }[$Level]
    $ui.Banner.Background = $brush.ConvertFromString($c[0]); $ui.Status.Foreground = $brush.ConvertFromString($c[1])
}

function Show-Findings($Scan) {
    $rows = @(foreach ($f in $Scan.Files) {
            $l = $labels[$f.Kind]; $bytes = if ($f.Size) { $f.Size } else { $f.OriginalSize }
            [pscustomobject]@{ Label = $l[0]; Level = $l[1]; Order = $l[2]; Name = [IO.Path]::GetFileName($f.File); Folder = [IO.Path]::GetDirectoryName($f.File); Bytes = $bytes; Size = (Format-Bytes $bytes); Reason = $f.Reason; Full = "$($f.File)`n$($f.Reason)" }
        })
    $rows += @(foreach ($s in $Scan.Startup) {
            [pscustomobject]@{ Label = $labels.Startup[0]; Level = 'bad'; Order = 2; Name = $s.Name; Folder = $s.Location; Bytes = 0; Size = ''; Reason = "Starts the virus: $($s.Data)"; Full = $s.Location }
        })
    $ui.Results.ItemsSource = @($rows | Sort-Object Order, Folder, Name)
}

function Get-Count($Scan, [string[]]$Kinds) { @($Scan.Files | Where-Object { $Kinds -contains $_.Kind }).Count }

function Show-Result($R) {
    $s = $sync.Findings
    if ($R.Error -match 'Stopped by you' -or ($R.Log -match 'Stopped by you')) { Set-Status 'Stopped. No programs were changed after you pressed Stop.' 'warn'; return }
    if ($R.Error) { Set-Status "Something went wrong: $($R.Error)" 'bad'; $ui.LogBox.IsExpanded = $true; return }
    switch ($R.Mode) {
        'Scan' {
            $bad = (Get-Count $s 'Infected', 'VirusFile') + @($s.Startup).Count; $likely = Get-Count $s 'Likely', 'LikelyVirusFile'
            $hidden = Get-Count $s 'Orphan'; $left = Get-Count $s 'Leftover'
            if ($R.Failed) { Set-Status 'Some places could not be scanned. See the details below.' 'bad'; $ui.LogBox.IsExpanded = $true }
            elseif ($bad) { Set-Status "Virus found: $bad infected items$(if ($likely) { ", and $likely that look infected" }). Choose Clean and restore." 'bad' }
            elseif ($likely) { Set-Status "$likely programs look infected. Check the list, then choose Clean and restore." 'warn' }
            elseif ($hidden) { Set-Status "No active virus found, but $hidden programs are still hidden. Clean and restore brings them back." 'warn' }
            elseif ($left) { Set-Status "No virus found. $left hidden copies are left over and only use space." 'good' }
            else { Set-Status 'No virus found in the places that were scanned.' 'good' }
        }
        'Backup' {
            if ($R.Log -match 'Backup made and checked') { Set-Status "Backup made and checked.$(if ($R.Remaining) { ' Some items need your attention; see the details.' })" 'good' }
            elseif ($R.Log -match 'nothing to back up') { Set-Status 'No hidden originals were found, so there is nothing to back up.' 'info' }
            else { Set-Status 'No backup was made.' 'warn' }
            if ($R.Remaining) { $ui.LogBox.IsExpanded = $true }
        }
        default {
            $line = @($R.Log -match '^Restored: \d+')[-1]
            if ($R.Failed) { Set-Status "Finished with problems. $line" 'bad'; $ui.LogBox.IsExpanded = $true }
            elseif ($R.Remaining -and -not $line) { Set-Status 'Nothing was cleaned, because you answered No.' 'warn' }
            elseif ($R.Remaining) { Set-Status "Finished. $line   Items you did not choose are still there." 'warn' }
            elseif ($line) { Set-Status "Finished. $line" 'good' }
            else { Set-Status 'Finished. Nothing had to be restored.' 'good' }
        }
    }
}

function Set-Busy([bool]$On) {
    $script:Busy = $On
    foreach ($n in 'Scan', 'Backup', 'Clean', 'Restore', 'Browse', 'Where', 'Admin') { $ui[$n].IsEnabled = -not $On }
    $ui.Stop.IsEnabled = $On
    $vis = if ($On) { 'Visible' } else { 'Collapsed' }
    $ui.Bar.Visibility = $vis; $ui.Detail.Visibility = $vis; $ui.Detail.Text = ''
}

function Get-Roots {
    if ($ui.Where.SelectedIndex -le 0) { return @([IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and 'Fixed', 'Removable' -contains $_.DriveType } | ForEach-Object { $_.RootDirectory.FullName }) }
    return @([string]$ui.Where.SelectedItem)
}

function Start-Work([string]$Mode, [string]$Target, [string]$Zip) {
    $roots = @()
    if ($Mode -ne 'Restore') {
        $roots = @(Get-Roots)
        foreach ($r in $roots) { if (-not [IO.Directory]::Exists($r)) { Set-Status "Folder not found: $r" 'bad'; return } }
    }
    # Clean may use the scan already on screen if it is recent and for the same place.
    $key = $roots -join '|'
    if ($Mode -ne 'Clean' -or $key -ne $script:ScanKey -or ((Get-Date) - $script:ScanTime).TotalMinutes -gt 10) { $sync.Scan = $null }
    $sync.Job = @{ Mode = $Mode; Roots = $roots; Target = $Target; Zip = $Zip }
    $sync.Cancel = $false; $sync.Done = $false; $sync.Result = $null
    if ($Mode -ne 'Clean' -or -not $sync.Scan) { $sync.Findings = $null; $ui.Results.ItemsSource = $null }
    $ui.Log.Clear(); Set-Busy $true
    Set-Status @{ Scan = 'Scanning. Nothing is changed.'; Clean = 'Cleaning. You will be asked before each step.'; Backup = 'Making a backup. Your programs are not changed.'; Restore = 'Restoring from the backup.' }[$Mode] 'info'
    $script:ScanKey = if ($Mode -eq 'Scan') { $key } else { '' }
    $shell.Commands.Clear(); $shell.Streams.ClearStreams(); [void]$shell.AddScript($work)
    $script:Handle = $shell.BeginInvoke()
}

function Select-Folder([string]$Text, [string]$Start) {
    $d = New-Object Windows.Forms.FolderBrowserDialog
    $d.Description = $Text; $d.ShowNewFolderButton = $true; if ($Start) { $d.SelectedPath = $Start }
    if ($d.ShowDialog() -eq 'OK') { return $d.SelectedPath }
}

function Add-Place([string]$Path) {
    if ($ui.Where.Items -notcontains $Path) { [void]$ui.Where.Items.Add($Path) }
    $ui.Where.SelectedItem = $Path
}

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(120)
$timer.Add_Tick({
        if ($sync.Queue.Count) {
            $lines = New-Object Text.StringBuilder
            while ($sync.Queue.Count) { [void]$lines.AppendLine($sync.Queue.Dequeue()) }
            $ui.Log.AppendText($lines.ToString()); $ui.Log.ScrollToEnd()
        }
        if ($script:Asking) { return }
        if ($script:Busy) {
            $ui.Detail.Text = $sync.Progress
            $ui.Bar.IsIndeterminate = ($sync.Percent -lt 0); if ($sync.Percent -ge 0) { $ui.Bar.Value = $sync.Percent }
        }
        if ($sync.Findings -and $sync.Findings -ne $script:Shown) { $script:Shown = $sync.Findings; Show-Findings $script:Shown }
        if ($sync.Question) {
            $q = $sync.Question; $sync.Question = $null; $script:Asking = $true
            $icon = if ($q -match 'delete') { 'Warning' } else { 'Question' }
            try { $a = [Windows.MessageBox]::Show($window, $q, 'Gernam Remover', 'YesNo', $icon, 'No') } finally { $script:Asking = $false }
            $sync.Answer = ($a -eq 'Yes')
        }
        if ($script:Busy -and ($sync.Done -or ($script:Handle -and $script:Handle.IsCompleted)) -and -not $sync.Queue.Count) {
            try { [void]$shell.EndInvoke($script:Handle) } catch { if (-not $sync.Result) { $sync.Result = @{ Mode = $sync.Job.Mode; Failed = $true; Remaining = $false; Error = $_.Exception.Message; Log = @() } } }
            Set-Busy $false; $script:ScanTime = Get-Date
            Show-Result $sync.Result
        }
    })

$ui.Scan.Add_Click({ Start-Work 'Scan' })
$ui.Clean.Add_Click({ Start-Work 'Clean' })
$ui.Backup.Add_Click({
        $dir = Join-Path $DataDir 'Backups'; [void][IO.Directory]::CreateDirectory($dir)
        $to = Select-Folder 'Where should the backup zip be saved? Another drive is safest.' $dir
        if ($to) { Start-Work 'Backup' $to }
    })
$ui.Restore.Add_Click({
        $d = New-Object Microsoft.Win32.OpenFileDialog
        $d.Title = 'Choose a backup zip'; $d.Filter = 'Backup zip (*.zip)|*.zip'
        $dir = Join-Path $DataDir 'Backups'; if (Test-Path -LiteralPath $dir) { $d.InitialDirectory = $dir }
        if (-not $d.ShowDialog($window)) { return }
        $a = [Windows.MessageBox]::Show($window, "Put the programs back in their original folders?`n`nYes: original folders`nNo: choose a separate folder", 'Gernam Remover', 'YesNoCancel', 'Question')
        if ($a -eq 'Yes') { Start-Work 'Restore' '' $d.FileName }
        elseif ($a -eq 'No') { $to = Select-Folder 'Where should the programs go?' ''; if ($to) { Start-Work 'Restore' $to $d.FileName } }
    })
$ui.Stop.Add_Click({ $sync.Cancel = $true; $ui.Stop.IsEnabled = $false; Set-Status 'Stopping at the next safe point...' 'info' })
$ui.Browse.Add_Click({ $p = Select-Folder 'Choose the folder to look in' ''; if ($p) { Add-Place $p } })
$ui.Open.Add_Click({ [void][IO.Directory]::CreateDirectory($DataDir); Start-Process explorer.exe "`"$DataDir`"" })
$ui.Admin.Add_Click({
        try {
            Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -File `"$PSCommandPath`" -DataDir `"$DataDir`""
            $window.Close()
        } catch { Set-Status 'Administrator rights were not given. You can continue without them.' 'warn' }
    })
$window.Add_Closing({
        param($s, $e)
        if ($script:Busy) { $e.Cancel = $true; [void][Windows.MessageBox]::Show($window, 'Work is still running. Press Stop and wait for it to finish, then close.', 'Gernam Remover', 'OK', 'Information') }
    })

$admin = (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($admin) { $ui.Admin.Visibility = 'Collapsed' }
[void]$ui.Where.Items.Add('All drives, including USB')
foreach ($d in [IO.DriveInfo]::GetDrives()) { if ($d.IsReady -and 'Fixed', 'Removable' -contains $d.DriveType) { [void]$ui.Where.Items.Add($d.RootDirectory.FullName) } }
$ui.Where.SelectedIndex = 0
if ($Folder) { Add-Place $Folder.TrimEnd('"') }

$timer.Start()
[void]$window.ShowDialog()
$timer.Stop(); $shell.Dispose(); $space.Dispose()
