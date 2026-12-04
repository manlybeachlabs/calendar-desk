# Facts about a Calendar Desk .msi and an .exe, one key=value per line (used by package-check.sh and the build process):
#   msi_template  the package's platform (Template summary property: "x64;1033" or "Arm64;1033")
#   exe_machine   the PE machine type of the program: x64 (0x8664), arm64 (0xAA64), x86 (0x014C)
#   exe_version   the program's file version
param([string]$Msi, [string]$Exe)
$ErrorActionPreference = 'Stop'
if ($Msi) {
  $i = New-Object -ComObject WindowsInstaller.Installer
  $s = $i.GetType().InvokeMember('SummaryInformation', 'GetProperty', $null, $i, @($Msi, 0))
  'msi_template=' + $s.GetType().InvokeMember('Property', 'GetProperty', $null, $s, @(7))
  $db = $i.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $i, @($Msi, 0))
  $v = $db.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $db, @("SELECT Value FROM Property WHERE Property='ProductVersion'"))
  $v.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $v, $null)
  $r = $v.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $v, $null)
  'msi_version=' + $r.GetType().InvokeMember('StringData', 'GetProperty', $null, $r, 1)
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($v); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($db)
}
if ($Exe) {
  $b = [IO.File]::ReadAllBytes($Exe); $o = [BitConverter]::ToInt32($b, 0x3c); $m = [BitConverter]::ToUInt16($b, $o + 4)
  $name = switch ($m) { 0x8664 { 'x64' } 0xAA64 { 'arm64' } 0x014C { 'x86' } default { 'unknown' } }
  'exe_machine=' + $name + (' (0x{0:X4})' -f $m)
  'exe_version=' + (Get-Item $Exe).VersionInfo.FileVersion
}
