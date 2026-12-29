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
        Title="Gernam Remover" Width="1160" Height="760" MinWidth="960" MinHeight="640" WindowStartupLocation="CenterScreen"
        Background="#F3F5F8" FontFamily="Segoe UI" FontSize="14" Foreground="#17212E" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style x:Key="Focus"><Setter Property="Control.Template"><Setter.Value><ControlTemplate><Rectangle Margin="2" StrokeThickness="2" Stroke="#6CB2F5" RadiusX="6" RadiusY="6"/></ControlTemplate></Setter.Value></Setter></Style>

    <Style TargetType="Button">
      <Setter Property="Padding" Value="16,9"/><Setter Property="Background" Value="White"/><Setter Property="Foreground" Value="#17212E"/>
      <Setter Property="BorderBrush" Value="#CBD3DD"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="6" Padding="{TemplateBinding Padding}">
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#2F7DC9"/></Trigger>
            <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.75"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <!-- A step in the side panel. Content = title, ToolTip = explanation, CommandParameter = number, Tag = '', 'next' or 'done'. -->
    <Style x:Key="Step" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/><Setter Property="Margin" Value="0,0,0,6"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="Transparent" CornerRadius="8" Padding="12,11">
            <DockPanel>
              <Border x:Name="c" Width="30" Height="30" CornerRadius="15" Background="#2A3B50" Margin="0,0,13,0" VerticalAlignment="Top">
                <TextBlock x:Name="n" Text="{Binding CommandParameter, RelativeSource={RelativeSource TemplatedParent}}" Foreground="#DCE5EF" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Border>
              <StackPanel>
                <TextBlock Text="{TemplateBinding Content}" Foreground="White" FontSize="15" FontWeight="SemiBold"/>
                <TextBlock Text="{TemplateBinding ToolTip}" Foreground="#A9B8C9" FontSize="12.5" TextWrapping="Wrap" Margin="0,2,0,0"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#22344A"/></Trigger>
            <Trigger Property="Tag" Value="next"><Setter TargetName="b" Property="Background" Value="#24476B"/><Setter TargetName="c" Property="Background" Value="#3C94E8"/><Setter TargetName="n" Property="Foreground" Value="#0B1826"/></Trigger>
            <Trigger Property="Tag" Value="done"><Setter TargetName="c" Property="Background" Value="#3FB56C"/><Setter TargetName="n" Property="Foreground" Value="#0B1826"/><Setter TargetName="n" Property="Text" Value="&#xE73E;"/><Setter TargetName="n" Property="FontFamily" Value="Segoe MDL2 Assets"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.5"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Tile" TargetType="Border">
      <Setter Property="Background" Value="White"/><Setter Property="CornerRadius" Value="8"/><Setter Property="Padding" Value="16,11"/><Setter Property="Margin" Value="0,0,10,0"/>
      <Setter Property="BorderBrush" Value="#E0E6ED"/><Setter Property="BorderThickness" Value="1"/>
    </Style>
    <Style x:Key="Big" TargetType="TextBlock"><Setter Property="FontSize" Value="25"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Text" Value="-"/></Style>
    <Style x:Key="Small" TargetType="TextBlock"><Setter Property="Foreground" Value="#566373"/><Setter Property="FontSize" Value="13"/></Style>

    <Style TargetType="ComboBox">
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ComboBox">
          <Grid>
            <ToggleButton Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
              <ToggleButton.Template><ControlTemplate TargetType="ToggleButton">
                <Border x:Name="b" Background="White" BorderBrush="#CBD3DD" BorderThickness="1" CornerRadius="6"><TextBlock Text="&#xE70D;" FontFamily="Segoe MDL2 Assets" FontSize="11" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,13,0" Foreground="#566373"/></Border>
                <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#2F7DC9"/></Trigger></ControlTemplate.Triggers>
              </ControlTemplate></ToggleButton.Template>
            </ToggleButton>
            <ContentPresenter Content="{TemplateBinding SelectionBoxItem}" IsHitTestVisible="False" Margin="13,0,34,0" VerticalAlignment="Center"/>
            <Popup x:Name="PART_Popup" IsOpen="{TemplateBinding IsDropDownOpen}" Placement="Bottom" AllowsTransparency="True" Focusable="False">
              <Border Background="White" BorderBrush="#CBD3DD" BorderThickness="1" CornerRadius="6" Padding="4" Margin="0,3,0,0" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="320">
                <ScrollViewer VerticalScrollBarVisibility="Auto"><ItemsPresenter/></ScrollViewer>
              </Border>
            </Popup>
          </Grid>
          <ControlTemplate.Triggers><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.5"/></Trigger></ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Cut" TargetType="TextBlock"><Setter Property="TextTrimming" Value="CharacterEllipsis"/></Style>
    <Style TargetType="ComboBoxItem"><Setter Property="Padding" Value="9,7"/></Style>
  </Window.Resources>

  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="290"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>

    <Border Background="#152232">
      <DockPanel Margin="14,22,14,16" LastChildFill="False">
        <StackPanel DockPanel.Dock="Top" Margin="12,0,0,22">
          <TextBlock Text="Gernam Remover" FontSize="22" FontWeight="SemiBold" Foreground="White"/>
          <TextBlock Text="Removes the .exe virus and brings your programs back" Foreground="#A9B8C9" FontSize="12.5" TextWrapping="Wrap" Margin="0,3,0,0"/>
        </StackPanel>
        <StackPanel DockPanel.Dock="Top">
          <Button x:Name="Scan" Style="{StaticResource Step}" CommandParameter="1" Tag="next" Content="Scan" ToolTip="Looks for the virus. Changes nothing."/>
          <Button x:Name="Backup" Style="{StaticResource Step}" CommandParameter="2" Tag="" Content="Back up originals" ToolTip="Saves your real programs in one zip."/>
          <Button x:Name="Remove" Style="{StaticResource Step}" CommandParameter="3" Tag="" Content="Remove infected" ToolTip="Moves all infected files to quarantine."/>
          <Button x:Name="Restore" Style="{StaticResource Step}" CommandParameter="4" Tag="" Content="Restore from backup" ToolTip="Puts your programs back once the virus is gone."/>
        </StackPanel>
        <Button x:Name="Clean" DockPanel.Dock="Top" Content="Do all 4 steps" Margin="0,12,0,0" Padding="16,11" FontWeight="SemiBold" Background="#3C94E8" BorderBrush="#3C94E8" Foreground="#0B1826" ToolTip="Runs the four steps in this order. Asks before changing anything."/>
        <Button x:Name="Open" DockPanel.Dock="Bottom" Content="Open backups and reports" Background="#152232" BorderBrush="#3A4D64" Foreground="#DCE5EF"/>
        <Button x:Name="Admin" DockPanel.Dock="Bottom" Content="Restart as administrator" Margin="0,0,0,8" Background="#152232" BorderBrush="#3A4D64" Foreground="#DCE5EF" ToolTip="Needed to check protected folders and other users"/>
      </DockPanel>
    </Border>

    <Grid Grid.Column="1" Margin="24,22,24,16">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>

      <DockPanel Margin="0,0,0,14" Height="40">
        <TextBlock Text="Where to look" VerticalAlignment="Center" Margin="0,0,12,0" FontWeight="SemiBold"/>
        <Button x:Name="Browse" DockPanel.Dock="Right" Margin="8,0,0,0" Content="Choose folder..."/>
        <ComboBox x:Name="Where" AutomationProperties.Name="Where to look"/>
      </DockPanel>

      <Border x:Name="Banner" Grid.Row="1" Background="White" CornerRadius="8" Padding="18,14" Margin="0,0,0,14" MinHeight="58">
        <DockPanel>
          <Button x:Name="Stop" DockPanel.Dock="Right" Content="Stop" Margin="14,0,0,0" VerticalAlignment="Center" Visibility="Collapsed"/>
          <StackPanel VerticalAlignment="Center">
            <TextBlock x:Name="Status" Text="Ready. Start with step 1; it changes nothing." FontSize="16" FontWeight="SemiBold" TextWrapping="Wrap"/>
            <TextBlock x:Name="Detail" Foreground="#566373" FontSize="13" Margin="0,3,0,0" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
            <ProgressBar x:Name="Bar" Height="5" Margin="0,10,0,0" IsIndeterminate="True" Visibility="Collapsed" BorderThickness="0" Foreground="#2F7DC9" Background="#E3E8EE"/>
          </StackPanel>
        </DockPanel>
      </Border>

      <UniformGrid Grid.Row="2" Rows="1" Margin="0,0,-10,14">
        <Border Style="{StaticResource Tile}"><StackPanel><TextBlock x:Name="N1" Style="{StaticResource Big}" Foreground="#B3261E"/><TextBlock Text="Infected" Style="{StaticResource Small}"/></StackPanel></Border>
        <Border Style="{StaticResource Tile}"><StackPanel><TextBlock x:Name="N2" Style="{StaticResource Big}" Foreground="#8A5A00"/><TextBlock Text="Programs missing" Style="{StaticResource Small}"/></StackPanel></Border>
        <Border Style="{StaticResource Tile}"><StackPanel><TextBlock x:Name="N3" Style="{StaticResource Big}"/><TextBlock Text="For you to check" Style="{StaticResource Small}"/></StackPanel></Border>
        <Border Style="{StaticResource Tile}"><StackPanel><TextBlock x:Name="N4" Style="{StaticResource Big}"/><TextBlock Text="Leftover copies" Style="{StaticResource Small}"/></StackPanel></Border>
      </UniformGrid>

      <Border Grid.Row="3" Background="White" CornerRadius="8" BorderBrush="#E0E6ED" BorderThickness="1" Padding="4">
        <Grid>
          <DataGrid x:Name="Results" AutoGenerateColumns="False" IsReadOnly="True" HeadersVisibility="Column" GridLinesVisibility="Horizontal" HorizontalGridLinesBrush="#EDF0F4"
                    Background="White" RowBackground="White" BorderThickness="0" RowHeight="38" SelectionUnit="FullRow" CanUserResizeRows="False" AutomationProperties.Name="Results">
            <DataGrid.RowStyle><Style TargetType="DataGridRow"><Setter Property="ToolTip" Value="{Binding Full}"/>
              <Style.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#F5F8FB"/></Trigger><Trigger Property="IsSelected" Value="True"><Setter Property="Background" Value="#E4F0FC"/></Trigger></Style.Triggers></Style></DataGrid.RowStyle>
            <DataGrid.CellStyle><Style TargetType="DataGridCell"><Setter Property="Foreground" Value="#17212E"/><Setter Property="Template"><Setter.Value>
              <ControlTemplate TargetType="DataGridCell"><Border Background="Transparent" Padding="8,0"><ContentPresenter VerticalAlignment="Center"/></Border></ControlTemplate></Setter.Value></Setter></Style></DataGrid.CellStyle>
            <DataGrid.ColumnHeaderStyle><Style TargetType="DataGridColumnHeader"><Setter Property="Padding" Value="8,9"/><Setter Property="Background" Value="White"/><Setter Property="Foreground" Value="#566373"/><Setter Property="FontSize" Value="13"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="BorderBrush" Value="#E0E6ED"/><Setter Property="BorderThickness" Value="0,0,0,1"/></Style></DataGrid.ColumnHeaderStyle>
            <DataGrid.Columns>
              <DataGridTemplateColumn Header="Result" Width="165" SortMemberPath="Order"><DataGridTemplateColumn.CellTemplate><DataTemplate>
                <Border x:Name="p" CornerRadius="11" Padding="10,2,10,3" HorizontalAlignment="Left" Background="#E9EDF2"><TextBlock x:Name="t" Text="{Binding Label}" FontSize="12.5" FontWeight="SemiBold" Foreground="#3B4856"/></Border>
                <DataTemplate.Triggers>
                  <DataTrigger Binding="{Binding Level}" Value="bad"><Setter TargetName="p" Property="Background" Value="#FBDDDA"/><Setter TargetName="t" Property="Foreground" Value="#8F1D16"/></DataTrigger>
                  <DataTrigger Binding="{Binding Level}" Value="warn"><Setter TargetName="p" Property="Background" Value="#FFECC2"/><Setter TargetName="t" Property="Foreground" Value="#6B4600"/></DataTrigger>
                </DataTemplate.Triggers></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn>
              <DataGridTextColumn Header="Program" Binding="{Binding Name}" ElementStyle="{StaticResource Cut}" Width="170"/>
              <DataGridTextColumn Header="Size" Binding="{Binding Size}" SortMemberPath="Bytes" Width="80"/>
              <DataGridTextColumn Header="What it means" Binding="{Binding Reason}" ElementStyle="{StaticResource Cut}" Width="2*"/>
              <DataGridTextColumn Header="Folder" Binding="{Binding Folder}" ElementStyle="{StaticResource Cut}" Width="*"/>
            </DataGrid.Columns>
          </DataGrid>
          <TextBlock x:Name="Empty" Text="Results appear here after a scan." Foreground="#566373" HorizontalAlignment="Center" VerticalAlignment="Center" IsHitTestVisible="False"/>
        </Grid>
      </Border>

      <Expander x:Name="LogBox" Grid.Row="4" Header="Details" Margin="0,12,0,0">
        <TextBox x:Name="Log" Height="150" Margin="0,8,0,0" Padding="8" IsReadOnly="True" FontFamily="Consolas" FontSize="12" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" Background="White" BorderBrush="#E0E6ED" AutomationProperties.Name="Details log"/>
      </Expander>
    </Grid>
  </Grid>
</Window>
'@

$window = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $xaml))
$ui = @{}
foreach ($n in 'Admin', 'Where', 'Browse', 'Scan', 'Backup', 'Remove', 'Clean', 'Restore', 'Stop', 'Banner', 'Status', 'Detail', 'Bar', 'Results', 'LogBox', 'Log', 'Open', 'Empty', 'N1', 'N2', 'N3', 'N4') { $ui[$n] = $window.FindName($n) }

# ---------------------------------------------------------------- worker: runs the engine in the background

$sync = [hashtable]::Synchronized(@{
        Queue = [Collections.Queue]::Synchronized((New-Object Collections.Queue)); Progress = ''; Percent = -1
        Findings = $null; Question = $null; Answer = $null; Cancel = $false; Done = $false; Job = $null; Result = $null; Scan = $null; Backup = ''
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
            'Remove' { $old = $sync.Scan; $sync.Scan = $null; Invoke-Clean $job.Roots $old -RemoveOnly }
            'Backup' { $BackupTo = $job.Target; Invoke-Backup $job.Roots $sync.Scan }
            'Restore' { $RestoreTo = $job.Target; Invoke-ZipRestore $job.Zip }
        }
    } catch { $message = $_.Exception.Message; $script:Failed = $true; Say "ERROR: $message" }
    try { Export-VirusHashes; Save-Report $job.Mode } catch { Say "The report could not be saved: $($_.Exception.Message)" }
    if ($script:LastBackup) { $sync.Backup = $script:LastBackup.Path }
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
    $c = @{ good = @('#E6F4EA', '#1B6B35'); bad = @('#FDE9E7', '#A32318'); warn = @('#FFF5DC', '#7A5200'); info = @('#FFFFFF', '#17212E') }[$Level]
    $ui.Banner.Background = $brush.ConvertFromString($c[0]); $ui.Status.Foreground = $brush.ConvertFromString($c[1])
}

function Clear-Results([string]$Text) {
    $ui.Results.ItemsSource = $null; $ui.Empty.Text = $Text; $ui.Empty.Visibility = 'Visible'
    foreach ($n in 'N1', 'N2', 'N3', 'N4') { $ui[$n].Text = '-' }
}

# Marks steps in the side panel: a tick for finished ones, a highlight for the next one.
function Set-Steps([string[]]$Done, [string]$Next, [switch]$Reset) {
    foreach ($n in 'Scan', 'Backup', 'Remove', 'Restore') {
        if ($Done -contains $n) { $ui[$n].Tag = 'done' }
        elseif ($Reset -or $ui[$n].Tag -eq 'next') { $ui[$n].Tag = '' }
        if ($Next -eq $n) { $ui[$n].Tag = 'next' }
    }
}

function Show-Findings($Scan) {
    $ui.N1.Text = [string]((Get-Count $Scan 'Infected', 'VirusFile', 'Likely', 'LikelyVirusFile') + @($Scan.Startup).Count)
    $ui.N2.Text = [string](Get-Count $Scan 'Orphan'); $ui.N3.Text = [string](Get-Count $Scan 'Review'); $ui.N4.Text = [string](Get-Count $Scan 'Leftover')
    $rows = @(foreach ($f in $Scan.Files) {
            $l = $labels[$f.Kind]; $bytes = if ($f.Size) { $f.Size } else { $f.OriginalSize }
            [pscustomobject]@{ Label = $l[0]; Level = $l[1]; Order = $l[2]; Name = [IO.Path]::GetFileName($f.File); Folder = [IO.Path]::GetDirectoryName($f.File); Bytes = $bytes; Size = (Format-Bytes $bytes); Reason = $f.Reason; Full = "$($f.File)`n$($f.Reason)" }
        })
    $rows += @(foreach ($s in $Scan.Startup) {
            [pscustomobject]@{ Label = $labels.Startup[0]; Level = 'bad'; Order = 2; Name = $s.Name; Folder = $s.Location; Bytes = 0; Size = ''; Reason = "Starts the virus: $($s.Data)"; Full = $s.Location }
        })
    $ui.Results.ItemsSource = @($rows | Sort-Object Order, Folder, Name)
    $ui.Empty.Text = 'Nothing found.'; $ui.Empty.Visibility = if ($rows.Count) { 'Collapsed' } else { 'Visible' }
}

function Get-Count($Scan, [string[]]$Kinds) { @($Scan.Files | Where-Object { $Kinds -contains $_.Kind }).Count }

function Show-Result($R) {
    $s = $sync.Findings
    if ($R.Error -match 'Stopped by you' -or ($R.Log -match 'Stopped by you')) { Set-Status 'Stopped. No programs were changed after you pressed Stop.' 'warn'; return }
    if ($R.Error) { Set-Status "Something went wrong: $($R.Error)" 'bad'; $ui.LogBox.IsExpanded = $true; return }
    if ($R.Log -match 'RESTORE ON HOLD') { Set-Status 'The virus is still active, so nothing was restored. Restart the PC, then scan and remove again.' 'bad'; $ui.LogBox.IsExpanded = $true; return }
    switch ($R.Mode) {
        'Remove' {
            $line = @($R.Log -match '^Removed: \d+')[-1]
            if ($line) { Clear-Results 'Infected files are in quarantine. Restore your programs with step 4.' }
            if (-not $line) { Set-Status 'Nothing was removed.' 'warn' }
            elseif ($R.Failed) { Set-Status "Finished with problems. $line" 'bad'; $ui.LogBox.IsExpanded = $true }
            else { Set-Status "$line. The virus did not come back. Next: step 4, Restore from backup." 'good'; Set-Steps 'Backup', 'Remove' 'Restore' }
        }
        'Scan' {
            $bad = (Get-Count $s 'Infected', 'VirusFile') + @($s.Startup).Count; $likely = Get-Count $s 'Likely', 'LikelyVirusFile'
            $hidden = Get-Count $s 'Orphan'; $left = Get-Count $s 'Leftover'
            if (-not $R.Failed) { Set-Steps 'Scan' $(if ($bad + $likely + $hidden) { 'Backup' }) -Reset }
            if ($R.Failed) { Set-Status 'Some places could not be scanned. See the details below.' 'bad'; $ui.LogBox.IsExpanded = $true }
            elseif ($bad) { Set-Status "Virus found: $bad infected items$(if ($likely) { ", and $likely that look infected" }). Go on with step 2, or choose Do all 4 steps." 'bad' }
            elseif ($likely) { Set-Status "$likely programs look infected. Check the list, then go on with step 2." 'warn' }
            elseif ($hidden) { Set-Status "No active virus found, but $hidden programs are still hidden. Steps 2 and 4 bring them back." 'warn' }
            elseif ($left) { Set-Status "No virus found. $left hidden copies are left over and only use space." 'good' }
            else { Set-Status 'No virus found in the places that were scanned.' 'good' }
        }
        'Backup' {
            if ($R.Log -match 'Backup made and checked') {
                $infected = (Get-Count $s 'Infected', 'VirusFile', 'Likely', 'LikelyVirusFile') + @($s.Startup).Count
                if ($infected) { $tip = ' Next: step 3, Remove infected.'; Set-Steps 'Backup' 'Remove' }
                elseif (Get-Count $s 'Orphan') { $tip = ' Next: step 4, Restore from backup.'; Set-Steps 'Backup' 'Restore' }
                else { $tip = ''; Set-Steps 'Backup' '' }
                Set-Status "Backup made and checked.$tip$(if ($R.Remaining) { ' Some items need your attention; see the details.' })" 'good'
            }
            elseif ($R.Log -match 'nothing to back up') { Set-Status 'No hidden originals were found, so there is nothing to back up.' 'info' }
            else { Set-Status 'No backup was made.' 'warn' }
            if ($R.Remaining) { $ui.LogBox.IsExpanded = $true }
        }
        default {
            $line = @($R.Log -match '^Restored: \d+')[-1]
            if ($R.Failed) { Set-Status "Finished with problems. $line" 'bad'; $ui.LogBox.IsExpanded = $true }
            elseif ($R.Remaining -and -not $line) { Set-Status 'Nothing was cleaned, because you answered No.' 'warn' }
            elseif ($R.Remaining) { Set-Status "Finished. $line   Items you did not choose are still there." 'warn' }
            elseif ($line) {
                Set-Status "Finished. $line" 'good'
                if ($R.Mode -eq 'Clean') { Set-Steps 'Scan', 'Backup', 'Remove', 'Restore' '' } else { Set-Steps 'Restore' 'Scan' }
            }
            else { Set-Status 'Finished. Nothing had to be restored.' 'good' }
        }
    }
}

function Set-Busy([bool]$On) {
    $script:Busy = $On
    foreach ($n in 'Scan', 'Backup', 'Remove', 'Clean', 'Restore', 'Browse', 'Where', 'Admin') { $ui[$n].IsEnabled = -not $On }
    $ui.Stop.IsEnabled = $On; $ui.Stop.Visibility = if ($On) { 'Visible' } else { 'Collapsed' }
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
    # The next steps may use the scan already on screen if it is recent and for the same place.
    $key = $roots -join '|'
    if ('Clean', 'Remove', 'Backup' -notcontains $Mode -or $key -ne $script:ScanKey -or ((Get-Date) - $script:ScanTime).TotalMinutes -gt 10) { $sync.Scan = $null }
    $sync.Job = @{ Mode = $Mode; Roots = $roots; Target = $Target; Zip = $Zip }
    $sync.Cancel = $false; $sync.Done = $false; $sync.Result = $null
    if (-not $sync.Scan) { $sync.Findings = $null; Clear-Results 'Working...' }
    $ui.Log.Clear(); Set-Busy $true
    Set-Status @{ Scan = 'Scanning. Nothing is changed.'; Clean = 'Doing all steps. You will be asked before anything is changed.'; Remove = 'Removing infected files. You will be asked first.'; Backup = 'Making a backup. Your programs are not changed.'; Restore = 'Restoring from the backup.' }[$Mode] 'info'
    if ($Mode -eq 'Scan') { $script:ScanKey = $key } elseif ($Mode -ne 'Backup') { $script:ScanKey = '' }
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
            Set-Busy $false; if ($sync.Result.Mode -eq 'Scan') { $script:ScanTime = Get-Date }
            Show-Result $sync.Result
        }
    })

$ui.Scan.Add_Click({ Start-Work 'Scan' })
$ui.Clean.Add_Click({ Start-Work 'Clean' })
$ui.Remove.Add_Click({ Start-Work 'Remove' })
$ui.Backup.Add_Click({
        $dir = Join-Path $DataDir 'Backups'; [void][IO.Directory]::CreateDirectory($dir)
        $to = Select-Folder 'Where should the backup zip be saved? Another drive is safest.' $dir
        if ($to) { Start-Work 'Backup' $to }
    })
$ui.Restore.Add_Click({
        $d = New-Object Microsoft.Win32.OpenFileDialog
        $d.Title = 'Choose a backup zip'; $d.Filter = 'Backup zip (*.zip)|*.zip'
        $dir = Join-Path $DataDir 'Backups'; if (Test-Path -LiteralPath $dir) { $d.InitialDirectory = $dir }
        if ($sync.Backup -and (Test-Path -LiteralPath $sync.Backup)) { $d.InitialDirectory = Split-Path $sync.Backup; $d.FileName = Split-Path $sync.Backup -Leaf }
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
