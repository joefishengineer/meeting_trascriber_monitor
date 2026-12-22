<#
.SYNOPSIS
  Re:Build Automated Meeting Transcriber - management app. Rev 1.3 (2026-12-16).
  Point of contact: the repository owner.
  Rules, Activity, Settings, monitor on/off, light/dark mode.

.DESCRIPTION
  A Windows (WPF) window over the engine. Edits config\config.json for you, so nobody has to edit
  code or JSON. Every save is checked with the same rules the engine uses (for example: all folders
  must be inside the Re:Build OneDrive) before it is written.

  "Turn on" registers a Windows scheduled task under your own account (no admin rights) that runs
  the monitor hidden every time you sign in, and starts it right away. "Turn off" removes it.

.PARAMETER SelfTest
  Builds the window without showing it, round-trips the settings to a temporary file, switches
  themes, and prints the result. Changes nothing.
#>
param(
    [string]$ConfigPath = '',
    [switch]$SelfTest,
    [switch]$TaskSelfTest   # testing only: register, start, stop and remove the sign-in task for -ConfigPath
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
foreach ($m in 'Common', 'Convert', 'Route', 'ReVA') { . (Join-Path $PSScriptRoot "modules\$m.ps1") }

$script:DefaultConfigPath = Join-Path $PSScriptRoot 'config\config.json'
if (-not $ConfigPath) { $ConfigPath = $script:DefaultConfigPath }
$script:ConfigPath = [IO.Path]::GetFullPath($ConfigPath)
$script:EnginePath = Join-Path $PSScriptRoot 'Start-MeetingProcessor.ps1'
$script:Root = $env:OneDriveCommercial
$script:PrefsPath = Join-Path $env:APPDATA 'ReBuild\MeetingProcessor\app-settings.json'
$script:Loading = $false
$script:Dirty = $false
$script:EditIndex = -1
$script:ActivityStamp = $null
$script:Theme = 'Dark'

$script:ModelLabels = [ordered]@{
    'us-gov.anthropic.claude-sonnet-5-5' = 'Sonnet 5.5 (recommended)'
    'us-gov.anthropic.claude-opus-5-5'   = 'Opus 5.5 (slower, more thorough)'
    'us-gov.anthropic.claude-sonnet-5'   = 'Sonnet 5'
    'us-gov.anthropic.claude-opus-4-8'   = 'Opus 4.8'
    'no-full-context-search'             = 'Claude 5 - no knowledge search'
}
$script:DefaultModelText = '(use the default model)'

# Re:Build brand v2.1 palette only. Gold (#A17D24) stays the accent in both themes.
$script:Themes = @{
    Dark  = @{ BgBrush = '#1E2024'; SurfaceBrush = '#333230'; TextBrush = '#F1F2F1'; MutedBrush = '#C8CBCD'; LineBrush = '#333230'
               InputBg = '#333230'; InputBorder = '#8A8C8D'; AltRowBrush = '#333230'; HeaderBg = '#0B0B0B'; GridHeaderBg = '#0B0B0B'
               PrimaryBg = '#F1F2F1'; PrimaryFg = '#1E2024'; SecondaryBg = '#333230'; SecondaryFg = '#F1F2F1'; SecondaryBorder = '#8A8C8D' }
    Light = @{ BgBrush = '#FFFFFF'; SurfaceBrush = '#F1F2F1'; TextBrush = '#1E2024'; MutedBrush = '#333230'; LineBrush = '#C8CBCD'
               InputBg = '#FFFFFF'; InputBorder = '#C8CBCD'; AltRowBrush = '#F1F2F1'; HeaderBg = '#1E2024'; GridHeaderBg = '#333230'
               PrimaryBg = '#333230'; PrimaryFg = '#FFFFFF'; SecondaryBg = '#FFFFFF'; SecondaryFg = '#1E2024'; SecondaryBorder = '#8A8C8D' }
}

# one monitor (and one sign-in task) per settings file
$sha = [Security.Cryptography.SHA1]::Create()
$script:ConfigHash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($script:ConfigPath.ToLowerInvariant()))) -replace '-', '').Substring(0, 12)
$script:TaskName = 'ReBuild Meeting Processor'
if ($script:ConfigPath -ne [IO.Path]::GetFullPath($script:DefaultConfigPath)) { $script:TaskName += " ($script:ConfigHash)" }

# ============================================================== window layout (XAML)
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Automated Meeting Transcriber" Width="1060" Height="730" MinWidth="880" MinHeight="590"
        FontFamily="Arial" FontSize="13" WindowStartupLocation="CenterScreen"
        Background="{DynamicResource BgBrush}" Foreground="{DynamicResource TextBrush}">
  <Window.Resources>
    <!-- theme brushes (replaced at runtime by Set-AppTheme) -->
    <SolidColorBrush x:Key="BgBrush" Color="#1E2024"/>
    <SolidColorBrush x:Key="SurfaceBrush" Color="#333230"/>
    <SolidColorBrush x:Key="TextBrush" Color="#F1F2F1"/>
    <SolidColorBrush x:Key="MutedBrush" Color="#C8CBCD"/>
    <SolidColorBrush x:Key="LineBrush" Color="#333230"/>
    <SolidColorBrush x:Key="InputBg" Color="#333230"/>
    <SolidColorBrush x:Key="InputBorder" Color="#8A8C8D"/>
    <SolidColorBrush x:Key="AltRowBrush" Color="#333230"/>
    <SolidColorBrush x:Key="HeaderBg" Color="#0B0B0B"/>
    <SolidColorBrush x:Key="GridHeaderBg" Color="#0B0B0B"/>
    <SolidColorBrush x:Key="PrimaryBg" Color="#F1F2F1"/>
    <SolidColorBrush x:Key="PrimaryFg" Color="#1E2024"/>
    <SolidColorBrush x:Key="SecondaryBg" Color="#333230"/>
    <SolidColorBrush x:Key="SecondaryFg" Color="#F1F2F1"/>
    <SolidColorBrush x:Key="SecondaryBorder" Color="#8A8C8D"/>
    <SolidColorBrush x:Key="GoldBrush" Color="#A17D24"/>
    <!-- selection colours for grids and lists -->
    <SolidColorBrush x:Key="{x:Static SystemColors.HighlightBrushKey}" Color="#A17D24"/>
    <SolidColorBrush x:Key="{x:Static SystemColors.HighlightTextBrushKey}" Color="#FFFFFF"/>
    <SolidColorBrush x:Key="{x:Static SystemColors.InactiveSelectionHighlightBrushKey}" Color="#8A8C8D"/>
    <SolidColorBrush x:Key="{x:Static SystemColors.InactiveSelectionHighlightTextBrushKey}" Color="#FFFFFF"/>

    <Style TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource PrimaryFg}"/>
      <Setter Property="Background" Value="{DynamicResource PrimaryBg}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource PrimaryBg}"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Padding" Value="12,5"/>
      <Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="1" CornerRadius="3" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#A17D24"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#A17D24"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Secondary" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="{DynamicResource SecondaryBg}"/>
      <Setter Property="Foreground" Value="{DynamicResource SecondaryFg}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource SecondaryBorder}"/>
      <Setter Property="FontWeight" Value="Normal"/>
    </Style>
    <Style x:Key="OnHeader" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#F1F2F1"/>
      <Setter Property="BorderBrush" Value="#8A8C8D"/>
      <Setter Property="FontWeight" Value="Normal"/>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Padding" Value="4,4"/>
      <Setter Property="Background" Value="{DynamicResource InputBg}"/>
      <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource InputBorder}"/>
      <Setter Property="CaretBrush" Value="{DynamicResource TextBrush}"/>
      <Setter Property="SelectionBrush" Value="#A17D24"/>
    </Style>
    <Style TargetType="CheckBox"><Setter Property="Foreground" Value="{DynamicResource TextBrush}"/></Style>
    <Style TargetType="ListBox">
      <Setter Property="Background" Value="{DynamicResource InputBg}"/>
      <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource InputBorder}"/>
    </Style>
    <Style TargetType="ListBoxItem">
      <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border x:Name="Bd" Background="Transparent" Padding="8,5">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="{DynamicResource SurfaceBrush}"/></Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#A17D24"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
      <Setter Property="Height" Value="28"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton Focusable="False" ClickMode="Press" Cursor="Hand"
                            IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="tb" Background="{DynamicResource InputBg}" BorderBrush="{DynamicResource InputBorder}" BorderThickness="1" CornerRadius="3">
                      <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,10,0" Data="M 0 0 L 4 4 L 8 0 Z" Fill="{DynamicResource TextBrush}"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="tb" Property="BorderBrush" Value="#A17D24"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter IsHitTestVisible="False" Margin="8,0,28,0" VerticalAlignment="Center"
                                Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"/>
              <Popup IsOpen="{TemplateBinding IsDropDownOpen}" Placement="Bottom" AllowsTransparency="True" Focusable="False">
                <Border Background="{DynamicResource InputBg}" BorderBrush="{DynamicResource InputBorder}" BorderThickness="1"
                        MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}" MaxHeight="300">
                  <ScrollViewer VerticalScrollBarVisibility="Auto"><ItemsPresenter/></ScrollViewer>
                </Border>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="Bd" Background="Transparent" Padding="8,5"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#A17D24"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="TabControl">
      <Setter Property="Background" Value="{DynamicResource BgBrush}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource LineBrush}"/>
    </Style>
    <Style TargetType="TabItem">
      <Setter Property="Foreground" Value="{DynamicResource MutedBrush}"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TabItem">
            <Border x:Name="Bd" Padding="18,8" BorderThickness="0,0,0,3" BorderBrush="Transparent" Background="Transparent" Cursor="Hand">
              <ContentPresenter ContentSource="Header"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="#A17D24"/>
                <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="DataGrid">
      <Setter Property="Background" Value="{DynamicResource BgBrush}"/>
      <Setter Property="RowBackground" Value="{DynamicResource BgBrush}"/>
      <Setter Property="AlternatingRowBackground" Value="{DynamicResource AltRowBrush}"/>
      <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource InputBorder}"/>
      <Setter Property="HorizontalGridLinesBrush" Value="{DynamicResource LineBrush}"/>
    </Style>
    <Style TargetType="DataGridColumnHeader">
      <Setter Property="Background" Value="{DynamicResource GridHeaderBg}"/>
      <Setter Property="Foreground" Value="#FFFFFF"/>
      <Setter Property="Padding" Value="8,6"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="BorderBrush" Value="#8A8C8D"/>
      <Setter Property="BorderThickness" Value="0,0,1,0"/>
    </Style>
    <Style TargetType="DataGridCell">
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Padding" Value="6,0"/>
    </Style>
    <Style x:Key="Label" TargetType="TextBlock">
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
      <Setter Property="Margin" Value="0,12,0,3"/>
    </Style>
    <Style x:Key="Section" TargetType="TextBlock">
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="#A17D24"/>
      <Setter Property="Margin" Value="0,0,0,6"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="Hint" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{DynamicResource MutedBrush}"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
  </Window.Resources>

  <DockPanel>
    <!-- header band -->
    <Border DockPanel.Dock="Top" Background="{DynamicResource HeaderBg}" BorderBrush="#A17D24" BorderThickness="0,0,0,3" Padding="18,12">
      <DockPanel>
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
          <Ellipse Name="StatusDot" Width="10" Height="10" Fill="#8A8C8D" Margin="0,0,8,0"/>
          <TextBlock Name="StatusText" Foreground="#F1F2F1" VerticalAlignment="Center" Margin="0,0,14,0" Text="Monitor: checking..."/>
          <Button Name="BtnMonitor" Content="Turn on" Margin="0,0,10,0"/>
          <Button Name="BtnTheme" Content="Light mode" Style="{StaticResource OnHeader}" Margin="0"/>
        </StackPanel>
        <StackPanel>
          <TextBlock Text="RE:BUILD MANUFACTURING" Foreground="#A17D24" FontSize="11" FontWeight="Bold"/>
          <StackPanel Orientation="Horizontal">
            <TextBlock Text="Automated Meeting Transcriber" Foreground="#FFFFFF" FontSize="20" FontWeight="Bold"/>
            <TextBlock Name="VersionText" Foreground="#C8CBCD" FontSize="12" VerticalAlignment="Bottom" Margin="10,0,0,3"/>
          </StackPanel>
        </StackPanel>
      </DockPanel>
    </Border>

    <!-- footer / save bar -->
    <Border DockPanel.Dock="Bottom" Background="{DynamicResource SurfaceBrush}" Padding="18,8">
      <DockPanel>
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
          <Button Name="BtnRevert" Content="Discard changes" Style="{StaticResource Secondary}"/>
          <Button Name="BtnSave" Content="Save changes" Margin="0"/>
        </StackPanel>
        <TextBlock Name="Footer" Foreground="{DynamicResource TextBrush}" VerticalAlignment="Center" FontSize="12" TextWrapping="Wrap"/>
      </DockPanel>
    </Border>

    <TabControl Name="Tabs" Margin="12,10,12,8" BorderThickness="0,1,0,0" Padding="0">

      <!-- ===================== RULES ===================== -->
      <TabItem Header="Rules">
        <Grid Margin="14">
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="310"/>
            <ColumnDefinition Width="18"/>
            <ColumnDefinition Width="*"/>
          </Grid.ColumnDefinitions>
          <DockPanel Grid.Column="0">
            <TextBlock DockPanel.Dock="Top" Style="{StaticResource Section}" Text="MEETING RULES"/>
            <TextBlock DockPanel.Dock="Top" Style="{StaticResource Hint}" Margin="0,0,0,8"
                       Text="Checked top to bottom against the meeting title. The first match wins. Meetings that match nothing use the default folders in Settings."/>
            <StackPanel DockPanel.Dock="Bottom" Margin="0,8,0,0">
              <WrapPanel>
                <Button Name="BtnAddRule" Content="Add rule" Margin="0,0,8,6"/>
                <Button Name="BtnDelRule" Content="Delete" Style="{StaticResource Secondary}" Margin="0,0,8,6"/>
                <Button Name="BtnUp" Content="Move up" Style="{StaticResource Secondary}" Margin="0,0,8,6"/>
                <Button Name="BtnDown" Content="Move down" Style="{StaticResource Secondary}" Margin="0,0,0,6"/>
              </WrapPanel>
              <TextBlock Style="{StaticResource Label}" Margin="0,12,0,3" Text="Test a meeting title"/>
              <TextBox Name="TestTitle"/>
              <TextBlock Name="TestResult" Style="{StaticResource Hint}" Margin="0,4,0,0"/>
            </StackPanel>
            <ListBox Name="RuleList"/>
          </DockPanel>

          <ScrollViewer Grid.Column="2" VerticalScrollBarVisibility="Auto">
            <StackPanel Name="RuleEditor" Margin="0,0,8,0">
              <TextBlock Style="{StaticResource Section}" Text="RULE DETAILS"/>
              <TextBlock Style="{StaticResource Label}" Margin="0,4,0,3" Text="Rule name"/>
              <TextBox Name="RName"/>
              <TextBlock Style="{StaticResource Label}" Text="Title keywords (separate with commas; whole words, not case-sensitive)"/>
              <TextBox Name="RMatch"/>
              <TextBlock Style="{StaticResource Hint}" Margin="0,3,0,0" Text="Example: Standup, Stand-up, Huddle. 'Standup' also matches 'Standups'."/>
              <TextBlock Style="{StaticResource Label}" Text="Save transcripts to"/>
              <DockPanel>
                <Button Name="RTBrowse" DockPanel.Dock="Right" Content="Browse..." Style="{StaticResource Secondary}" Margin="8,0,0,0"/>
                <TextBox Name="RTFolder"/>
              </DockPanel>
              <TextBlock Style="{StaticResource Label}" Text="Save summaries to"/>
              <DockPanel>
                <Button Name="RSBrowse" DockPanel.Dock="Right" Content="Browse..." Style="{StaticResource Secondary}" Margin="8,0,0,0"/>
                <TextBox Name="RSFolder"/>
              </DockPanel>
              <WrapPanel Margin="0,4,0,0">
                <StackPanel Margin="0,0,24,0">
                  <TextBlock Style="{StaticResource Label}" Text="Meeting type"/>
                  <ComboBox Name="RType" Width="200"/>
                </StackPanel>
                <StackPanel>
                  <TextBlock Style="{StaticResource Label}" Text="ReVA model"/>
                  <ComboBox Name="RModel" Width="280"/>
                </StackPanel>
              </WrapPanel>
              <CheckBox Name="RAi" Margin="0,16,0,0" Content="AI allowed: send to ReVA for a summary"/>
              <TextBlock Style="{StaticResource Hint}" Margin="20,3,0,0"
                         Text="Turn this off for projects that do not allow AI. Only the transcript is saved, and any mention of CUI/ITAR sends it to the Restricted folder."/>
              <TextBlock Style="{StaticResource Label}" Text="Custom sections or extra instructions for ReVA (optional)"/>
              <TextBox Name="RInstr" Height="96" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto"/>
              <TextBlock Style="{StaticResource Hint}" Margin="0,3,0,0"
                         Text="Added to the standard summary sections. Example: Add a custom section titled 'By Person' with one item per person: Yesterday, Today, Blockers."/>
            </StackPanel>
          </ScrollViewer>
        </Grid>
      </TabItem>

      <!-- ===================== ACTIVITY ===================== -->
      <TabItem Header="Activity">
        <DockPanel Margin="14">
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,10">
            <CheckBox Name="ProblemsOnly" DockPanel.Dock="Right" Content="Show problems only" VerticalAlignment="Center"/>
            <WrapPanel>
              <Button Name="BtnRefresh" Content="Refresh"/>
              <Button Name="BtnOpenSummary" Content="Open summary" Style="{StaticResource Secondary}"/>
              <Button Name="BtnOpenTranscript" Content="Open transcript" Style="{StaticResource Secondary}"/>
              <Button Name="BtnOpenFolder" Content="Show in folder" Style="{StaticResource Secondary}"/>
              <Button Name="BtnOpenLog" Content="Open log file" Style="{StaticResource Secondary}"/>
            </WrapPanel>
          </DockPanel>
          <TextBlock DockPanel.Dock="Bottom" Style="{StaticResource Hint}" Margin="0,8,0,0"
                     Text="Double-click a row to open its summary. The log records file names, folders and outcomes only, never meeting content."/>
          <DataGrid Name="ActivityGrid" AutoGenerateColumns="False" IsReadOnly="True" SelectionMode="Single" SelectionUnit="FullRow"
                    HeadersVisibility="Column" GridLinesVisibility="Horizontal" CanUserAddRows="False" RowHeight="28">
            <DataGrid.Columns>
              <DataGridTextColumn Header="Time" Binding="{Binding Timestamp}" Width="140"/>
              <DataGridTextColumn Header="Meeting" Binding="{Binding Meeting}" Width="2*"/>
              <DataGridTextColumn Header="Outcome" Binding="{Binding Outcome}" Width="90"/>
              <DataGridTextColumn Header="Rule" Binding="{Binding Rule}" Width="*"/>
              <DataGridTextColumn Header="CUI/ITAR" Binding="{Binding Flag}" Width="100"/>
              <DataGridTextColumn Header="Details" Binding="{Binding Details}" Width="2*"/>
            </DataGrid.Columns>
          </DataGrid>
        </DockPanel>
      </TabItem>

      <!-- ===================== SETTINGS ===================== -->
      <TabItem Header="Settings">
        <ScrollViewer VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="14" MaxWidth="780" HorizontalAlignment="Left">
            <TextBlock Name="RootHint" Style="{StaticResource Hint}" Margin="0,0,0,14"/>

            <TextBlock Style="{StaticResource Section}" Text="WATCHED FOLDERS (drop meeting files here)"/>
            <ListBox Name="WatchList" Height="72"/>
            <WrapPanel Margin="0,6,0,0">
              <Button Name="BtnAddWatch" Content="Add folder..."/>
              <Button Name="BtnDelWatch" Content="Remove" Style="{StaticResource Secondary}"/>
            </WrapPanel>

            <TextBlock Style="{StaticResource Section}" Margin="0,22,0,0" Text="WHEN NO RULE MATCHES"/>
            <TextBlock Style="{StaticResource Label}" Margin="0,6,0,3" Text="Save transcripts to"/>
            <DockPanel>
              <Button Name="DTBrowse" DockPanel.Dock="Right" Content="Browse..." Style="{StaticResource Secondary}" Margin="8,0,0,0"/>
              <TextBox Name="DTFolder"/>
            </DockPanel>
            <TextBlock Style="{StaticResource Label}" Text="Save summaries to"/>
            <DockPanel>
              <Button Name="DSBrowse" DockPanel.Dock="Right" Content="Browse..." Style="{StaticResource Secondary}" Margin="8,0,0,0"/>
              <TextBox Name="DSFolder"/>
            </DockPanel>
            <WrapPanel Margin="0,4,0,0">
              <StackPanel Margin="0,0,24,0">
                <TextBlock Style="{StaticResource Label}" Text="Meeting type"/>
                <ComboBox Name="DType" Width="200"/>
              </StackPanel>
              <CheckBox Name="DAi" VerticalAlignment="Bottom" Margin="0,0,0,6" Content="AI allowed: send to ReVA for a summary"/>
            </WrapPanel>
            <TextBlock Style="{StaticResource Label}" Text="Custom sections or extra instructions (optional)"/>
            <TextBox Name="DInstr" Height="60" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto"/>

            <TextBlock Style="{StaticResource Section}" Margin="0,22,0,0" Text="SPECIAL FOLDERS"/>
            <TextBlock Style="{StaticResource Label}" Margin="0,6,0,3" Text="Restricted folder (meetings flagged for CUI/ITAR)"/>
            <DockPanel>
              <Button Name="RBrowse" DockPanel.Dock="Right" Content="Browse..." Style="{StaticResource Secondary}" Margin="8,0,0,0"/>
              <TextBox Name="RestrictedFolder"/>
            </DockPanel>
            <TextBlock Style="{StaticResource Label}" Text="Failed folder (optional)"/>
            <DockPanel>
              <Button Name="FBrowse" DockPanel.Dock="Right" Content="Browse..." Style="{StaticResource Secondary}" Margin="8,0,0,0"/>
              <TextBox Name="FailedFolder"/>
            </DockPanel>
            <TextBlock Style="{StaticResource Hint}" Margin="0,3,0,0" Text="Leave blank to keep files that could not be processed where you dropped them."/>

            <TextBlock Style="{StaticResource Section}" Margin="0,22,0,0" Text="REVA"/>
            <TextBlock Style="{StaticResource Label}" Margin="0,6,0,3" Text="Default model"/>
            <ComboBox Name="SModel" Width="280" HorizontalAlignment="Left"/>
            <TextBlock Style="{StaticResource Label}" Text="API key"/>
            <WrapPanel>
              <TextBlock Name="KeyStatus" VerticalAlignment="Center" Margin="0,0,14,0"/>
              <Button Name="BtnSetKey" Content="Set key..." Style="{StaticResource Secondary}"/>
              <Button Name="BtnTestReva" Content="Test connection" Style="{StaticResource Secondary}"/>
            </WrapPanel>
            <TextBlock Style="{StaticResource Hint}" Margin="0,3,0,0" Text="The test only lists available models and sends one 'reply OK' message. No meeting content is sent."/>

            <TextBlock Style="{StaticResource Section}" Margin="0,22,0,0" Text="OTHER"/>
            <CheckBox Name="SNotify" Margin="0,4,0,0" Content="Show Windows notifications when a meeting is processed or needs attention"/>
          </StackPanel>
        </ScrollViewer>
      </TabItem>
    </TabControl>
  </DockPanel>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$win = [Windows.Markup.XamlReader]::Load($reader)
$ui = @{}
foreach ($n in $xaml.SelectNodes('//*[@Name]')) { $ui[$n.Name] = $win.FindName($n.Name) }

# ============================================================== helpers
function Show-Msg([string]$Text, [string]$Icon = 'Information', [string]$Buttons = 'OK') {
    return [System.Windows.MessageBox]::Show($win, $Text, 'Automated Meeting Transcriber', $Buttons, $Icon)
}

function Invoke-Safe([scriptblock]$Action) {
    try { & $Action }
    catch { [void](Show-Msg ("Something went wrong:`n`n" + $_.Exception.Message) 'Error') }
}

function New-AppBrush([string]$Hex) {
    $b = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString($Hex))
    $b.Freeze()
    return $b
}

function Compress-AppPath([string]$Path) {
    if (-not $Path) { return '' }
    if ($script:Root -and ($Path.TrimEnd('\') + '\').StartsWith($script:Root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
        return '%OneDriveCommercial%' + $Path.Substring($script:Root.TrimEnd('\').Length)
    }
    return $Path
}

function Select-AppFolder([string]$Start) {
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.Description = 'Choose a folder inside your Re:Build OneDrive'
    $d.ShowNewFolderButton = $true
    if ($Start -and (Test-Path -LiteralPath $Start)) { $d.SelectedPath = $Start }
    elseif ($script:Root) { $d.SelectedPath = $script:Root }
    if ($d.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
    $p = $d.SelectedPath
    if ($script:Root -and -not (Test-MPUnderRoot $p $script:Root)) {
        [void](Show-Msg "That folder is outside your Re:Build OneDrive, so it can't be used:`n`n$p`n`nChoose a folder inside:`n$script:Root" 'Warning')
        return $null
    }
    return $p
}

function Set-Dirty {
    if ($script:Loading) { return }
    $script:Dirty = $true
    Update-Footer
}

function Update-Footer {
    if ($script:Dirty) {
        $ui.Footer.Text = 'You have unsaved changes.'
        $ui.Footer.FontWeight = 'Bold'
    } else {
        $ui.Footer.Text = "Rev $script:MPVersion ($script:MPReleaseDate)  |  Questions or problems: $script:MPContact  |  Settings file: $script:ConfigPath"
        $ui.Footer.FontWeight = 'Normal'
    }
    $ui.BtnSave.IsEnabled = $script:Dirty
    $ui.BtnRevert.IsEnabled = $script:Dirty
}

# ============================================================== theme (dark default, remembered per user)
function Get-AppPrefs {
    try { if (Test-Path -LiteralPath $script:PrefsPath) { return (Get-Content -LiteralPath $script:PrefsPath -Raw | ConvertFrom-Json) } } catch { }
    return $null
}

function Save-AppPrefs {
    try {
        $dir = Split-Path -Parent $script:PrefsPath
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        @{ theme = $script:Theme } | ConvertTo-Json | Set-Content -LiteralPath $script:PrefsPath -Encoding UTF8
    } catch { }
}

function Set-AppTheme([string]$Name) {
    if (-not $script:Themes.ContainsKey($Name)) { $Name = 'Dark' }
    $script:Theme = $Name
    $t = $script:Themes[$Name]
    # store the raw .NET brush (a PowerShell-wrapped object is rejected by WPF)
    foreach ($k in $t.Keys) { $win.Resources[$k] = (New-AppBrush $t[$k]).PSObject.BaseObject }
    if ($Name -eq 'Dark') { $ui.BtnTheme.Content = 'Light mode' } else { $ui.BtnTheme.Content = 'Dark mode' }
    Update-KeyStatus
}

function Set-ModelCombo($Combo, [string]$ModelId, [bool]$AllowDefault) {
    $Combo.Items.Clear()
    if ($AllowDefault) { [void]$Combo.Items.Add($script:DefaultModelText) }
    foreach ($k in $script:ModelLabels.Keys) { [void]$Combo.Items.Add($script:ModelLabels[$k]) }
    if ($AllowDefault -and -not $ModelId) { $Combo.SelectedIndex = 0; return }
    $label = $script:ModelLabels[$ModelId]
    if (-not $label) { $label = $script:ModelLabels['us-gov.anthropic.claude-sonnet-5-5'] }
    $Combo.SelectedItem = $label
}

function Get-ModelFromCombo($Combo) {
    $t = [string]$Combo.SelectedItem
    foreach ($k in $script:ModelLabels.Keys) { if ($script:ModelLabels[$k] -eq $t) { return $k } }
    return ''
}

function Set-TypeCombo($Combo, [string]$Type) {
    $Combo.Items.Clear()
    [void]$Combo.Items.Add('General meeting')
    [void]$Combo.Items.Add('Interview / discovery')
    if ($Type -eq 'Interview') { $Combo.SelectedIndex = 1 } else { $Combo.SelectedIndex = 0 }
}

function Get-TypeFromCombo($Combo) { if ($Combo.SelectedIndex -eq 1) { return 'Interview' } else { return 'General' } }

# ============================================================== settings file <-> memory
function Read-AppConfig {
    $raw = $null
    $script:FirstRun = -not (Test-Path -LiteralPath $script:ConfigPath)
    if (-not $script:FirstRun) { $raw = Get-Content -LiteralPath $script:ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json }
    $m = Join-Path $script:Root 'Meetings'
    $c = @{}
    $c.watchFolders = New-Object System.Collections.ArrayList
    foreach ($w in @(Get-MPProp $raw 'watchFolders' @($m))) { $x = Expand-MPPath ([string]$w); if ($x) { [void]$c.watchFolders.Add($x) } }
    $c.defaultTranscriptFolder = Expand-MPPath ([string](Get-MPProp $raw 'defaultTranscriptFolder' "$m\_Unsorted\Transcripts"))
    $c.defaultSummaryFolder    = Expand-MPPath ([string](Get-MPProp $raw 'defaultSummaryFolder' "$m\_Unsorted\Summaries"))
    $c.defaultAiAllowed        = [bool](Get-MPProp $raw 'defaultAiAllowed' $true)
    $c.defaultMeetingType      = Get-MPMeetingType (Get-MPProp $raw 'defaultMeetingType' 'General'); if (-not $c.defaultMeetingType) { $c.defaultMeetingType = 'General' }
    $c.defaultInstructions     = [string](Get-MPProp $raw 'defaultInstructions' '')
    $c.restrictedFolder        = Expand-MPPath ([string](Get-MPProp $raw 'restrictedFolder' "$m\_Restricted"))
    $c.failedFolder            = Expand-MPPath ([string](Get-MPProp $raw 'failedFolder' ''))
    $c.notifications           = [bool](Get-MPProp $raw 'notifications' $true)
    $c.pollSeconds             = [int](Get-MPProp $raw 'pollSeconds' 15)
    $c.minEntries              = [int](Get-MPProp $raw 'minEntries' 3)
    $c.minChars                = [int](Get-MPProp $raw 'minChars' 200)
    $c.dataFolder              = [string](Get-MPProp $raw 'dataFolder' '')
    $rv = Get-MPProp $raw 'reva' $null
    $c.reva = [ordered]@{
        baseUrl           = [string](Get-MPProp $rv 'baseUrl' 'https://reva.app.rebuildmanufacturing.us')
        model             = [string](Get-MPProp $rv 'model' 'us-gov.anthropic.claude-sonnet-5-5')
        mode              = [string](Get-MPProp $rv 'mode' 'Live')
        timeoutSec        = [int](Get-MPProp $rv 'timeoutSec' 300)
        retries           = [int](Get-MPProp $rv 'retries' 3)
        retryDelaySec     = [int](Get-MPProp $rv 'retryDelaySec' 20)
        queueRetryMinutes = [int](Get-MPProp $rv 'queueRetryMinutes' 15)
    }
    $c.rules = New-Object System.Collections.ArrayList
    foreach ($r in @(Get-MPProp $raw 'rules' @())) {
        $mt = Get-MPMeetingType (Get-MPProp $r 'meetingType' 'General'); if (-not $mt) { $mt = 'General' }
        [void]$c.rules.Add(@{
            name             = [string](Get-MPProp $r 'name' 'Unnamed rule')
            match            = @(@(Get-MPProp $r 'match' @()) | ForEach-Object { [string]$_ })
            transcriptFolder = Expand-MPPath ([string](Get-MPProp $r 'transcriptFolder' ''))
            summaryFolder    = Expand-MPPath ([string](Get-MPProp $r 'summaryFolder' ''))
            aiAllowed        = [bool](Get-MPProp $r 'aiAllowed' $true)
            meetingType      = $mt
            instructions     = [string](Get-MPProp $r 'instructions' '')
            model            = [string](Get-MPProp $r 'model' '')
        })
    }
    $script:Cfg = $c
}

function ConvertTo-AppJson {
    $c = $script:Cfg
    $rules = @()
    foreach ($r in $c.rules) {
        $o = [ordered]@{
            name = $r.name; match = @($r.match)
            transcriptFolder = (Compress-AppPath $r.transcriptFolder); summaryFolder = (Compress-AppPath $r.summaryFolder)
            aiAllowed = [bool]$r.aiAllowed; meetingType = $r.meetingType; instructions = $r.instructions
        }
        if ($r.model) { $o.model = $r.model }
        $rules += $o
    }
    $out = [ordered]@{
        _readme                 = 'Managed by the Automated Meeting Transcriber app (MeetingProcessor-App.ps1). Use the app to make changes.'
        allowedRoot             = '%OneDriveCommercial%'
        watchFolders            = @($c.watchFolders | ForEach-Object { Compress-AppPath $_ })
        defaultTranscriptFolder = (Compress-AppPath $c.defaultTranscriptFolder)
        defaultSummaryFolder    = (Compress-AppPath $c.defaultSummaryFolder)
        defaultAiAllowed        = [bool]$c.defaultAiAllowed
        defaultMeetingType      = $c.defaultMeetingType
        defaultInstructions     = $c.defaultInstructions
        restrictedFolder        = (Compress-AppPath $c.restrictedFolder)
        failedFolder            = (Compress-AppPath $c.failedFolder)
        rules                   = $rules
        reva                    = $c.reva
        pollSeconds             = $c.pollSeconds
        minEntries              = $c.minEntries
        minChars                = $c.minChars
        notifications           = [bool]$c.notifications
    }
    if ($c.dataFolder) { $out.dataFolder = $c.dataFolder }
    return ($out | ConvertTo-Json -Depth 6)
}

# Check with the engine's own rules, then write. Returns $true when saved.
function Save-AppConfig {
    Save-RuleEditor
    Save-SettingsFields
    $tmp = $script:ConfigPath + '.check.json'
    $dir = Split-Path -Parent $script:ConfigPath
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Write-MPUtf8 $tmp (ConvertTo-AppJson)
    try { [void](Get-MPConfig $tmp) }
    catch {
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        [void](Show-Msg ("Not saved yet. Please fix:`n`n" + ($_.Exception.Message -replace '^Settings problems:\s*', '')) 'Warning')
        return $false
    }
    Move-Item -LiteralPath $tmp -Destination $script:ConfigPath -Force
    $script:Dirty = $false
    $script:FirstRun = $false
    Update-Footer
    $st = Get-MonitorState
    if ($st.Running) {
        if ($st.Auto) {
            $a = Show-Msg "Saved. The monitor reads settings when it starts.`n`nRestart it now so the changes take effect?" 'Question' 'YesNo'
            if ($a -eq 'Yes') { Restart-AutoMonitor }
        } else {
            [void](Show-Msg "Saved. The monitor is running in a PowerShell window, so it is still using the old settings. Close that window and click Turn on here to use the new ones.")
        }
    }
    return $true
}

# ============================================================== rules tab
function Show-RuleList([int]$Select = -1) {
    $script:Loading = $true
    try {
        $ui.RuleList.Items.Clear()
        $i = 1
        foreach ($r in $script:Cfg.rules) {
            $label = '{0}. {1}' -f $i, $r.name
            if (-not $r.aiAllowed) { $label += '   (no AI)' }
            if ($r.meetingType -eq 'Interview') { $label += '   (interview)' }
            [void]$ui.RuleList.Items.Add($label)
            $i++
        }
        if ($Select -ge $script:Cfg.rules.Count) { $Select = $script:Cfg.rules.Count - 1 }
        $ui.RuleList.SelectedIndex = $Select
    } finally { $script:Loading = $false }
}

function Show-RuleEditor([int]$Index) {
    $script:Loading = $true
    try {
        $has = ($Index -ge 0 -and $Index -lt $script:Cfg.rules.Count)
        $ui.RuleEditor.IsEnabled = $has
        $ui.BtnDelRule.IsEnabled = $has
        $ui.BtnUp.IsEnabled = ($has -and $Index -gt 0)
        $ui.BtnDown.IsEnabled = ($has -and $Index -lt $script:Cfg.rules.Count - 1)
        if (-not $has) {
            foreach ($t in 'RName', 'RMatch', 'RTFolder', 'RSFolder', 'RInstr') { $ui[$t].Text = '' }
            $ui.RAi.IsChecked = $false
            Set-TypeCombo $ui.RType 'General'
            Set-ModelCombo $ui.RModel '' $true
            return
        }
        $r = $script:Cfg.rules[$Index]
        $ui.RName.Text = $r.name
        $ui.RMatch.Text = (@($r.match) -join ', ')
        $ui.RTFolder.Text = $r.transcriptFolder
        $ui.RSFolder.Text = $r.summaryFolder
        $ui.RAi.IsChecked = [bool]$r.aiAllowed
        $ui.RInstr.Text = $r.instructions
        Set-TypeCombo $ui.RType $r.meetingType
        Set-ModelCombo $ui.RModel $r.model $true
    } finally { $script:Loading = $false }
}

function Save-RuleEditor {
    $i = $script:EditIndex
    if ($i -lt 0 -or $i -ge $script:Cfg.rules.Count) { return }
    $r = $script:Cfg.rules[$i]
    $name = $ui.RName.Text.Trim(); if (-not $name) { $name = 'Unnamed rule' }
    $r.name = $name
    $r.match = @($ui.RMatch.Text -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $r.transcriptFolder = $ui.RTFolder.Text.Trim()
    $r.summaryFolder = $ui.RSFolder.Text.Trim()
    $r.aiAllowed = [bool]$ui.RAi.IsChecked
    $r.instructions = $ui.RInstr.Text.Trim()
    $r.meetingType = Get-TypeFromCombo $ui.RType
    $r.model = Get-ModelFromCombo $ui.RModel
}

function Select-Rule([int]$Index) {
    $script:EditIndex = $Index
    Show-RuleList $Index
    Show-RuleEditor $Index
}

function Update-TestResult {
    $t = $ui.TestTitle.Text
    if (-not $t.Trim()) { $ui.TestResult.Text = ''; return }
    Save-RuleEditor
    $hit = $null
    foreach ($r in $script:Cfg.rules) {
        foreach ($k in @($r.match)) { if (Test-MPKeywordMatch $t $k) { $hit = $r; break } }
        if ($hit) { break }
    }
    if ($hit) {
        $ai = 'summary by ReVA'; if (-not $hit.aiAllowed) { $ai = 'transcript only (no AI)' }
        $ui.TestResult.Text = "Matches rule '$($hit.name)': $ai.`nTranscript: $($hit.transcriptFolder)`nSummary: $($hit.summaryFolder)"
    } else {
        $ui.TestResult.Text = "No rule matches, so it goes to the default folders (Settings tab).`nTranscript: $($ui.DTFolder.Text)"
    }
}

# ============================================================== settings tab
function Show-SettingsFields {
    $script:Loading = $true
    try {
        $c = $script:Cfg
        $ui.WatchList.Items.Clear()
        foreach ($w in $c.watchFolders) { [void]$ui.WatchList.Items.Add($w) }
        $ui.DTFolder.Text = $c.defaultTranscriptFolder
        $ui.DSFolder.Text = $c.defaultSummaryFolder
        $ui.DAi.IsChecked = [bool]$c.defaultAiAllowed
        $ui.DInstr.Text = $c.defaultInstructions
        Set-TypeCombo $ui.DType $c.defaultMeetingType
        $ui.RestrictedFolder.Text = $c.restrictedFolder
        $ui.FailedFolder.Text = $c.failedFolder
        Set-ModelCombo $ui.SModel $c.reva.model $false
        $ui.SNotify.IsChecked = [bool]$c.notifications
        $ui.RootHint.Text = "Every folder must be inside your Re:Build OneDrive ($script:Root). Folders anywhere else, including a personal OneDrive, are refused so export-controlled content stays in the government cloud."
        Update-KeyStatus
    } finally { $script:Loading = $false }
}

function Save-SettingsFields {
    $c = $script:Cfg
    $c.watchFolders.Clear()
    foreach ($w in $ui.WatchList.Items) { [void]$c.watchFolders.Add([string]$w) }
    $c.defaultTranscriptFolder = $ui.DTFolder.Text.Trim()
    $c.defaultSummaryFolder = $ui.DSFolder.Text.Trim()
    $c.defaultAiAllowed = [bool]$ui.DAi.IsChecked
    $c.defaultInstructions = $ui.DInstr.Text.Trim()
    $c.defaultMeetingType = Get-TypeFromCombo $ui.DType
    $c.restrictedFolder = $ui.RestrictedFolder.Text.Trim()
    $c.failedFolder = $ui.FailedFolder.Text.Trim()
    $m = Get-ModelFromCombo $ui.SModel; if ($m) { $c.reva.model = $m }
    $c.notifications = [bool]$ui.SNotify.IsChecked
}

function Update-KeyStatus {
    if (Test-Path -LiteralPath $script:MPKeyPath) {
        $ui.KeyStatus.Text = 'Saved (encrypted for your Windows account)'
        $ui.KeyStatus.Foreground = $win.Resources['TextBrush']
    } else {
        $ui.KeyStatus.Text = 'Not saved yet'
        $ui.KeyStatus.Foreground = New-AppBrush '#BF4242'
    }
}

function Show-KeyDialog {
    [xml]$kx = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="ReVA API key" Width="440" SizeToContent="Height" ResizeMode="NoResize"
        WindowStartupLocation="CenterOwner" FontFamily="Arial" FontSize="13">
  <StackPanel Margin="18">
    <TextBlock Name="Msg" TextWrapping="Wrap"
               Text="Paste your ReVA API key. (In ReVA: Settings, Account, API keys, Show, Create API Key, then copy it. You can come back and copy it again any time.) It is saved encrypted so only your Windows account on this PC can read it."/>
    <PasswordBox Name="Pw" Margin="0,12,0,14" Padding="4,4"/>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
      <Button Name="Ok" Content="Save key" IsDefault="True" Padding="14,5" Margin="0,0,8,0" Background="#A17D24" Foreground="#FFFFFF" BorderBrush="#A17D24"/>
      <Button Name="Cancel" Content="Cancel" IsCancel="True" Padding="14,5"/>
    </StackPanel>
  </StackPanel>
</Window>
'@
    $dlg = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $kx))
    $dlg.Owner = $win
    $dlg.Background = $win.Resources['BgBrush']
    $dlg.FindName('Msg').Foreground = $win.Resources['TextBrush']
    $pw = $dlg.FindName('Pw')
    $dlg.FindName('Ok').Add_Click({
        if ($pw.SecurePassword.Length -lt 10) { [void][System.Windows.MessageBox]::Show($dlg, 'That does not look like a full key.', 'Automated Meeting Transcriber'); return }
        $dir = Split-Path -Parent $script:MPKeyPath
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        $pw.SecurePassword | ConvertFrom-SecureString | Set-Content -LiteralPath $script:MPKeyPath -Encoding ASCII
        $dlg.DialogResult = $true
    })
    $dlg.Add_ContentRendered({ $pw.Focus() })
    if ($dlg.ShowDialog()) {
        Update-KeyStatus
        [void](Show-Msg 'Key saved. Tip: clear your clipboard, then use Test connection.')
    }
}

function Test-ReVAFromApp {
    if ($script:Dirty -or $script:FirstRun) {
        $a = Show-Msg 'Save your settings first?' 'Question' 'YesNo'
        if ($a -ne 'Yes' -or -not (Save-AppConfig)) { return }
    }
    $win.Cursor = 'Wait'
    try {
        $c = Get-MPConfig $script:ConfigPath
        $models = Invoke-MPReVARequest $c 'Get' '/api/models' $null
        $ids = @($models.data | ForEach-Object { $_.id })
        $wanted = @($c.ReVA.Model) + @($c.Rules | ForEach-Object { $_.Model }) | Select-Object -Unique
        $lines = foreach ($w in $wanted) {
            $label = $script:ModelLabels[$w]; if (-not $label) { $label = $w }
            if ($ids -contains $w) { "  OK   $label" } else { "  MISSING   $label (not available to your key)" }
        }
        $body = @{ model = $c.ReVA.Model; stream = $false; messages = @(@{ role = 'user'; content = 'Reply with the single word OK.' }) }
        $r = Invoke-MPReVARequest $c 'Post' '/api/chat/completions' $body
        $reply = ([string]$r.choices[0].message.content).Trim()
        [void](Show-Msg ("Connected to ReVA. Your key can use $($ids.Count) models.`n`n" + ($lines -join "`n") + "`n`nTest reply: $reply"))
    } catch {
        $code = Get-MPHttpStatus $_
        $msg = $_.Exception.Message -replace '^NOKEY:\s*', ''
        if ($code -eq 401 -or $code -eq 403) { $msg = 'ReVA rejected the key. Use Set key... to save a valid one.' }
        [void](Show-Msg "Could not connect to ReVA.`n`n$msg" 'Warning')
    } finally { $win.Cursor = $null }
}

# ============================================================== activity tab
function Update-Activity([switch]$Force) {
    $path = Join-Path $script:MPLogFolder 'activity-log.csv'
    $stamp = $null
    if (Test-Path -LiteralPath $path) { $stamp = (Get-Item -LiteralPath $path).LastWriteTimeUtc }
    if (-not $Force -and $stamp -eq $script:ActivityStamp) { return }
    $script:ActivityStamp = $stamp
    $dt = New-Object System.Data.DataTable
    foreach ($col in 'Timestamp', 'Meeting', 'Outcome', 'Rule', 'Flag', 'Details', 'TranscriptPath', 'SummaryPath', 'SourceFile') { [void]$dt.Columns.Add($col) }
    if ($stamp) {
        $rows = @(Import-Csv -LiteralPath $path)
        [array]::Reverse($rows)
        foreach ($r in $rows) {
            if ($ui.ProblemsOnly.IsChecked -and @('Processed', 'Duplicate') -contains $r.Outcome) { continue }
            $flag = ''
            if ($r.Flagged -eq 'Yes') { $flag = 'Flagged' }
            elseif ($r.PSObject.Properties['Mentions'] -and $r.Mentions) { $flag = 'Mentioned' }
            $meeting = $r.MeetingTitle; if (-not $meeting) { $meeting = $r.SourceFile }
            $details = $r.Reason
            if (-not $details -and $r.Outcome -eq 'Processed' -and $r.TranscriptPath) {
                $folder = Split-Path -Parent $r.TranscriptPath
                $details = 'Saved to ' + (Split-Path -Leaf (Split-Path -Parent $folder)) + '\' + (Split-Path -Leaf $folder)
                if ($r.Flagged -eq 'Yes') { $details = 'Saved to the Restricted folder' }
            }
            [void]$dt.Rows.Add($r.Timestamp, $meeting, $r.Outcome, $r.Rule, $flag, $details, $r.TranscriptPath, $r.SummaryPath, $r.SourceFile)
        }
    }
    $ui.ActivityGrid.ItemsSource = $dt.DefaultView
}

function Open-ActivityItem([string]$Which) {
    $row = $ui.ActivityGrid.SelectedItem
    if (-not $row) { [void](Show-Msg 'Select a row first.'); return }
    $sum = [string]$row.Row['SummaryPath']; $tr = [string]$row.Row['TranscriptPath']
    switch ($Which) {
        'summary'    { $p = $sum; if (-not $p) { $p = $tr } }
        'transcript' { $p = $tr }
        'folder'     { $p = $sum; if (-not $p) { $p = $tr } }
    }
    if (-not $p) { [void](Show-Msg 'This entry has no saved files (it was stopped, queued or a duplicate).'); return }
    if (-not (Test-Path -LiteralPath $p)) { [void](Show-Msg "That file is no longer there (moved or deleted):`n`n$p" 'Warning'); return }
    if ($Which -eq 'folder') { Start-Process explorer.exe -ArgumentList "/select,`"$p`"" } else { Start-Process -FilePath $p }
}

# ============================================================== monitor: on/off + start at sign-in
# "On" = a scheduled task under your own account (no admin) that starts the monitor hidden at
# every sign-in, started immediately as well. "Off" = stop it and remove the task.
function Test-MonitorRunning {
    $m = $null
    if ([Threading.Mutex]::TryOpenExisting("Local\ReBuildMeetingProcessor_$script:ConfigHash", [ref]$m)) { $m.Dispose(); return $true }
    return $false
}

function Get-MonitorTask { return (Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue) }

function Get-MonitorState {
    $task = Get-MonitorTask
    return @{ Running = (Test-MonitorRunning); Auto = [bool]$task }
}

function Update-Status {
    $st = Get-MonitorState
    if ($st.Auto -and $st.Running) {
        $ui.StatusDot.Fill = New-AppBrush '#A17D24'
        $ui.StatusText.Text = 'Monitor: on (starts at sign-in)'
        $ui.BtnMonitor.Content = 'Turn off'
    } elseif ($st.Auto) {
        $ui.StatusDot.Fill = New-AppBrush '#BF4242'
        $ui.StatusText.Text = 'Monitor: set to start at sign-in, but not running'
        $ui.BtnMonitor.Content = 'Start now'
    } elseif ($st.Running) {
        $ui.StatusDot.Fill = New-AppBrush '#A17D24'
        $ui.StatusText.Text = 'Monitor: running in a PowerShell window'
        $ui.BtnMonitor.Content = 'Turn on'
    } else {
        $ui.StatusDot.Fill = New-AppBrush '#8A8C8D'
        $ui.StatusText.Text = 'Monitor: off'
        $ui.BtnMonitor.Content = 'Turn on'
    }
    return $st
}

function Wait-MonitorState([bool]$Running, [int]$Seconds = 6) {
    for ($i = 0; $i -lt ($Seconds * 4); $i++) {
        if ((Test-MonitorRunning) -eq $Running) { return $true }
        Start-Sleep -Milliseconds 250
    }
    return ((Test-MonitorRunning) -eq $Running)
}

function Register-MonitorTask {
    $user = "$env:USERDOMAIN\$env:USERNAME"
    $arg = "-NoProfile -WindowStyle Hidden -File `"$script:EnginePath`""
    if ($script:ConfigPath -ne [IO.Path]::GetFullPath($script:DefaultConfigPath)) { $arg += " -ConfigPath `"$script:ConfigPath`"" }
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg -WorkingDirectory $PSScriptRoot
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
                -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $script:TaskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal `
        -Description 'Re:Build Automated Meeting Transcriber: watches your meeting folders and files transcripts and ReVA summaries. Managed from the Automated Meeting Transcriber app.' -Force | Out-Null
}

function Show-EngineLogTail {
    $tail = ''
    $log = Join-Path $script:MPLogFolder 'engine.log'
    if (Test-Path -LiteralPath $log) { $tail = (Get-Content -LiteralPath $log -Tail 4) -join "`n" }
    return $tail
}

function Enable-AutoMonitor {
    if ($script:Dirty -or -not (Test-Path -LiteralPath $script:ConfigPath)) {
        $a = Show-Msg 'Save your settings first?' 'Question' 'YesNo'
        if ($a -ne 'Yes' -or -not (Save-AppConfig)) { return }
    }
    if (-not (Test-Path -LiteralPath $script:MPKeyPath)) {
        $a = Show-Msg "No ReVA key is saved yet, so summaries can't be made (files will wait in the queue).`n`nTurn on anyway?" 'Question' 'YesNo'
        if ($a -ne 'Yes') { return }
    }
    if (Test-MonitorRunning) {
        [void](Show-Msg "The monitor is already running in a PowerShell window.`n`nClose that window (or press Ctrl+C in it), then click Turn on again. The app will then run it in the background and start it automatically each time you sign in." 'Information')
        return
    }
    $win.Cursor = 'Wait'
    try {
        Register-MonitorTask
        Start-ScheduledTask -TaskName $script:TaskName
        $ok = Wait-MonitorState $true 8
    } finally { $win.Cursor = $null }
    [void](Update-Status)
    if ($ok) {
        [void](Show-Msg "The monitor is on.`n`nIt runs in the background and will start automatically every time you sign in, including after a restart. You can close this app.")
    } else {
        [void](Show-Msg ("Automatic start is set up, but the monitor didn't start. Last log lines:`n`n" + (Show-EngineLogTail)) 'Warning')
    }
}

function Disable-AutoMonitor {
    $a = Show-Msg "Turn the monitor off?`n`nMeetings you drop in will not be processed, and it will not start when you sign in, until you turn it on again." 'Question' 'YesNo'
    if ($a -ne 'Yes') { return }
    $win.Cursor = 'Wait'
    try {
        Stop-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $script:TaskName -Confirm:$false -ErrorAction SilentlyContinue
        if (-not (Wait-MonitorState $false 5)) {
            Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
                Where-Object { $_.CommandLine -like '*Start-MeetingProcessor.ps1*' -and $_.CommandLine -like '*-WindowStyle Hidden*' -and $_.CommandLine -notlike '*-Once*' } |
                ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
            [void](Wait-MonitorState $false 3)
        }
    } finally { $win.Cursor = $null }
    [void](Update-Status)
}

function Restart-AutoMonitor {
    $win.Cursor = 'Wait'
    try {
        Stop-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue
        [void](Wait-MonitorState $false 6)
        Start-ScheduledTask -TaskName $script:TaskName
        $ok = Wait-MonitorState $true 8
    } finally { $win.Cursor = $null }
    [void](Update-Status)
    if (-not $ok) { [void](Show-Msg ("The monitor didn't restart. Last log lines:`n`n" + (Show-EngineLogTail)) 'Warning') }
}

function Invoke-MonitorButton {
    $st = Get-MonitorState
    if ($st.Auto -and $st.Running) { Disable-AutoMonitor; return }
    if ($st.Auto) {
        Start-ScheduledTask -TaskName $script:TaskName
        if (-not (Wait-MonitorState $true 8)) { [void](Show-Msg ("The monitor didn't start. Last log lines:`n`n" + (Show-EngineLogTail)) 'Warning') }
        [void](Update-Status)
        return
    }
    Enable-AutoMonitor
}

# ============================================================== wire up events
foreach ($n in 'RName', 'RMatch', 'RTFolder', 'RSFolder', 'RInstr', 'DTFolder', 'DSFolder', 'DInstr', 'RestrictedFolder', 'FailedFolder') {
    $ui[$n].Add_TextChanged({ Set-Dirty })
}
foreach ($n in 'RType', 'RModel', 'DType', 'SModel') { $ui[$n].Add_SelectionChanged({ Set-Dirty }) }
foreach ($n in 'RAi', 'DAi', 'SNotify') { $ui[$n].Add_Checked({ Set-Dirty }); $ui[$n].Add_Unchecked({ Set-Dirty }) }
$ui.RName.Add_LostFocus({ Invoke-Safe { Save-RuleEditor; Show-RuleList $script:EditIndex } })
$ui.RAi.Add_Click({ Invoke-Safe { Save-RuleEditor; Show-RuleList $script:EditIndex } })
$ui.RType.Add_DropDownClosed({ Invoke-Safe { Save-RuleEditor; Show-RuleList $script:EditIndex } })

$ui.RuleList.Add_SelectionChanged({
    if ($script:Loading) { return }
    Invoke-Safe { Save-RuleEditor; Select-Rule $ui.RuleList.SelectedIndex }
})
$ui.BtnAddRule.Add_Click({ Invoke-Safe {
    Save-RuleEditor
    [void]$script:Cfg.rules.Add(@{
        name = 'New rule'; match = @(); transcriptFolder = $ui.DTFolder.Text; summaryFolder = $ui.DSFolder.Text
        aiAllowed = $true; meetingType = 'General'; instructions = ''; model = ''
    })
    Select-Rule ($script:Cfg.rules.Count - 1)
    Set-Dirty
    $ui.RName.Focus(); $ui.RName.SelectAll()
} })
$ui.BtnDelRule.Add_Click({ Invoke-Safe {
    $i = $script:EditIndex
    if ($i -lt 0) { return }
    $a = Show-Msg "Delete the rule '$($script:Cfg.rules[$i].name)'?`n`nMeetings it matched will go to the default folders. Files already saved are not touched." 'Question' 'YesNo'
    if ($a -ne 'Yes') { return }
    $script:Cfg.rules.RemoveAt($i)
    $script:EditIndex = -1
    Select-Rule ([math]::Min($i, $script:Cfg.rules.Count - 1))
    Set-Dirty
} })
$ui.BtnUp.Add_Click({ Invoke-Safe {
    Save-RuleEditor; $i = $script:EditIndex; if ($i -le 0) { return }
    $r = $script:Cfg.rules[$i]; $script:Cfg.rules.RemoveAt($i); $script:Cfg.rules.Insert($i - 1, $r)
    Select-Rule ($i - 1); Set-Dirty
} })
$ui.BtnDown.Add_Click({ Invoke-Safe {
    Save-RuleEditor; $i = $script:EditIndex; if ($i -lt 0 -or $i -ge $script:Cfg.rules.Count - 1) { return }
    $r = $script:Cfg.rules[$i]; $script:Cfg.rules.RemoveAt($i); $script:Cfg.rules.Insert($i + 1, $r)
    Select-Rule ($i + 1); Set-Dirty
} })
$ui.RTBrowse.Add_Click({ Invoke-Safe { $p = Select-AppFolder $ui.RTFolder.Text; if ($p) { $ui.RTFolder.Text = $p } } })
$ui.RSBrowse.Add_Click({ Invoke-Safe { $p = Select-AppFolder $ui.RSFolder.Text; if ($p) { $ui.RSFolder.Text = $p } } })
$ui.TestTitle.Add_TextChanged({ Invoke-Safe { Update-TestResult } })

$ui.BtnAddWatch.Add_Click({ Invoke-Safe {
    $p = Select-AppFolder ''
    if ($p -and -not ($ui.WatchList.Items -contains $p)) { [void]$ui.WatchList.Items.Add($p); Set-Dirty }
} })
$ui.BtnDelWatch.Add_Click({ Invoke-Safe {
    if ($ui.WatchList.SelectedIndex -ge 0) { $ui.WatchList.Items.RemoveAt($ui.WatchList.SelectedIndex); Set-Dirty }
} })
$ui.DTBrowse.Add_Click({ Invoke-Safe { $p = Select-AppFolder $ui.DTFolder.Text; if ($p) { $ui.DTFolder.Text = $p } } })
$ui.DSBrowse.Add_Click({ Invoke-Safe { $p = Select-AppFolder $ui.DSFolder.Text; if ($p) { $ui.DSFolder.Text = $p } } })
$ui.RBrowse.Add_Click({ Invoke-Safe { $p = Select-AppFolder $ui.RestrictedFolder.Text; if ($p) { $ui.RestrictedFolder.Text = $p } } })
$ui.FBrowse.Add_Click({ Invoke-Safe { $p = Select-AppFolder $ui.FailedFolder.Text; if ($p) { $ui.FailedFolder.Text = $p } } })
$ui.BtnSetKey.Add_Click({ Invoke-Safe { Show-KeyDialog } })
$ui.BtnTestReva.Add_Click({ Invoke-Safe { Test-ReVAFromApp } })

$ui.BtnRefresh.Add_Click({ Invoke-Safe { Update-Activity -Force } })
$ui.ProblemsOnly.Add_Click({ Invoke-Safe { Update-Activity -Force } })
$ui.BtnOpenSummary.Add_Click({ Invoke-Safe { Open-ActivityItem 'summary' } })
$ui.BtnOpenTranscript.Add_Click({ Invoke-Safe { Open-ActivityItem 'transcript' } })
$ui.BtnOpenFolder.Add_Click({ Invoke-Safe { Open-ActivityItem 'folder' } })
$ui.BtnOpenLog.Add_Click({ Invoke-Safe {
    $p = Join-Path $script:MPLogFolder 'activity-log.csv'
    if (Test-Path -LiteralPath $p) { Start-Process -FilePath $p } else { [void](Show-Msg 'No activity yet.') }
} })
$ui.ActivityGrid.Add_MouseDoubleClick({ Invoke-Safe { if ($ui.ActivityGrid.SelectedItem) { Open-ActivityItem 'summary' } } })

$ui.BtnSave.Add_Click({ Invoke-Safe { [void](Save-AppConfig) } })
$ui.BtnRevert.Add_Click({ Invoke-Safe {
    $a = Show-Msg 'Discard your unsaved changes?' 'Question' 'YesNo'
    if ($a -ne 'Yes') { return }
    Read-AppConfig; Show-SettingsFields; $script:EditIndex = -1; Select-Rule ([math]::Min(0, $script:Cfg.rules.Count - 1))
    $script:Dirty = $false; Update-Footer
} })
$ui.BtnMonitor.Add_Click({ Invoke-Safe { Invoke-MonitorButton } })
$ui.BtnTheme.Add_Click({ Invoke-Safe {
    if ($script:Theme -eq 'Dark') { Set-AppTheme 'Light' } else { Set-AppTheme 'Dark' }
    Save-AppPrefs
} })

$win.Add_Closing({
    param($sender, $e)
    if (-not $script:Dirty) { return }
    $a = [System.Windows.MessageBox]::Show($win, "Save your changes before closing?", 'Automated Meeting Transcriber', 'YesNoCancel', 'Question')
    if ($a -eq 'Cancel') { $e.Cancel = $true; return }
    if ($a -eq 'Yes') { try { if (-not (Save-AppConfig)) { $e.Cancel = $true } } catch { $e.Cancel = $true } }
})

$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(5)
$timer.Add_Tick({ try { [void](Update-Status); Update-Activity } catch { } })

# ============================================================== start
$ui.VersionText.Text = "rev $script:MPVersion"
$win.Title = "Automated Meeting Transcriber (rev $script:MPVersion)"
$prefs = Get-AppPrefs
$startTheme = 'Dark'
if ($prefs -and $prefs.PSObject.Properties['theme'] -and $prefs.theme) { $startTheme = [string]$prefs.theme }
Set-AppTheme $startTheme
Read-AppConfig
Show-SettingsFields
Select-Rule ([math]::Min(0, $script:Cfg.rules.Count - 1))
Update-Activity -Force
[void](Update-Status)
$script:Dirty = $script:FirstRun
Update-Footer

if ($SelfTest) {
    $orig = $script:ConfigPath
    $tmpCfg = Join-Path $env:TEMP ('mp-selftest-{0}.json' -f [guid]::NewGuid().ToString('N'))
    $ok = $false
    try {
        $script:ConfigPath = $tmpCfg
        Write-MPUtf8 $tmpCfg (ConvertTo-AppJson)
        $c = Get-MPConfig $tmpCfg
        Set-AppTheme 'Light'; $light = $win.Resources['BgBrush'].Color.ToString()
        Set-AppTheme 'Dark';  $dark = $win.Resources['BgBrush'].Color.ToString()
        Set-AppTheme $startTheme
        $ok = $true
        "Window built: $([bool]$win)  Controls found: $(@($ui.Values | Where-Object { $_ }).Count)/$($ui.Count)"
        "Rules loaded: $($script:Cfg.rules.Count) -> engine sees $(@($c.Rules).Count): $((@($c.Rules) | ForEach-Object { $_.Name }) -join ' | ')"
        "Watch folders: $(@($c.WatchFolders) -join '; ')"
        "Theme start: $startTheme  Light bg: $light  Dark bg: $dark"
        "Sign-in task name: $script:TaskName  Monitor state: $(([pscustomobject](Get-MonitorState)) | ConvertTo-Json -Compress)"
        "Activity rows: $(@($ui.ActivityGrid.ItemsSource).Count)"
    } finally {
        Remove-Item -LiteralPath $tmpCfg -Force -ErrorAction SilentlyContinue
        $script:ConfigPath = $orig
    }
    "SELFTEST " + $(if ($ok) { 'PASSED' } else { 'FAILED' })
    return
}

if ($TaskSelfTest) {
    if ($script:ConfigPath -eq [IO.Path]::GetFullPath($script:DefaultConfigPath)) { 'Refusing: use -ConfigPath with a test settings file.'; return }
    "Task: $script:TaskName"
    Register-MonitorTask
    $t = Get-MonitorTask
    "Registered: $([bool]$t)  User: $($t.Principal.UserId)  RunLevel: $($t.Principal.RunLevel)  Trigger: $($t.Triggers[0].CimClass.CimClassName)  TimeLimit: $($t.Settings.ExecutionTimeLimit)"
    Start-ScheduledTask -TaskName $script:TaskName
    "Monitor running after start: $(Wait-MonitorState $true 10)"
    Stop-ScheduledTask -TaskName $script:TaskName
    "Monitor stopped after stop: $(Wait-MonitorState $false 8)"
    Unregister-ScheduledTask -TaskName $script:TaskName -Confirm:$false
    "Task removed: $(-not (Get-MonitorTask))"
    return
}

# First run (no settings yet): welcome, ReVA key, then one question to save and turn on.
function Start-FirstRun {
    [void](Show-Msg "Welcome to the Automated Meeting Transcriber.`n`nTwo quick steps:`n  1. Paste your ReVA API key`n  2. Turn it on`n`nYour folders are already filled in. Let's start with the key.`n(In ReVA: your name > Settings > Account > API keys > Show > Create API Key, then copy it.)")
    if (-not (Test-Path -LiteralPath $script:MPKeyPath)) { Show-KeyDialog }
    if (-not (Test-Path -LiteralPath $script:MPKeyPath)) {
        [void](Show-Msg "No key saved yet. You can add it any time on the Settings tab (Set key...), then click Turn on (top right)." 'Information')
        return
    }
    $folder = ''
    if ($ui.WatchList.Items.Count -gt 0) { $folder = [string]$ui.WatchList.Items[0] }
    $a = Show-Msg "Ready to turn on?`n`nDrop your Teams transcripts (.docx or .vtt) into:`n$folder`n`nUntil you add meeting rules, every meeting is filed in a folder called _Unsorted. You can change the folders and add rules later on the Settings and Rules tabs.`n`nSave and turn on now?" 'Question' 'YesNo'
    if ($a -eq 'Yes') {
        if (Save-AppConfig) { Enable-AutoMonitor }
    }
}

if ($script:FirstRun) {
    $ui.Tabs.SelectedIndex = 2
    $win.Add_ContentRendered({ Invoke-Safe { Start-FirstRun } })
}
$timer.Start()
[void]$win.ShowDialog()
$timer.Stop()
