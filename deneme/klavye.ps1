param($Kilit, $El)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public class O {
 [StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; }
 [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Rr, B; }
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
 [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R r);
 [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint f, int x, int y, uint d, IntPtr e);
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
 [DllImport("user32.dll", EntryPoint="SystemParametersInfoW")] public static extern bool Oku(uint a, uint b, ref uint c, uint d);
 [DllImport("user32.dll", EntryPoint="SystemParametersInfoW")] public static extern bool Yaz(uint a, uint b, IntPtr c, uint d);
 public static string On() { var h = GetForegroundWindow(); uint p; GetWindowThreadProcessId(h, out p); var s = new StringBuilder(200); GetClassName(h, s, 200); return p + " " + s; }
}
'@
mkdir ekran -Force | Out-Null
function Cek($ad) {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $r = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  [System.Drawing.Graphics]::FromImage($r).CopyFromScreen(0, 0, 0, 0, $r.Size); $r.Save("$PWD/ekran/$ad.png")
}
function Bas($w, $dx, $dy) {
  $r = New-Object O+R; $n = New-Object O+P
  [O]::GetClientRect($w.MainWindowHandle, [ref]$r) | Out-Null; [O]::ClientToScreen($w.MainWindowHandle, [ref]$n) | Out-Null
  [O]::SetCursorPos($n.X + [int]($r.Rr / 2) + $dx, $n.Y + [int]($r.B / 2) + $dy) | Out-Null; Start-Sleep -Milliseconds 250
  [O]::mouse_event(2, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 90; [O]::mouse_event(4, 0, 0, 0, [IntPtr]::Zero)
}
$t = [uint32]0; [O]::Oku(0x2000, 0, [ref]$t, 0) | Out-Null; Write-Host "Kilit suresi (makine): $t"
if ($Kilit -eq 'acik') { [O]::Yaz(0x2001, 0, [IntPtr]200000, 2) | Out-Null }
$t = [uint32]0; [O]::Oku(0x2000, 0, [ref]$t, 0) | Out-Null; Write-Host "Kilit suresi (deneme): $t"
$exe = "$env:USERPROFILE\Desktop\Compass Pro by Raina Kara.exe"
Copy-Item (Get-ChildItem indir -Filter *.exe).FullName $exe
$yer = "$env:LOCALAPPDATA\Programs\Compass Pro"
$i = Start-Process $exe -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/ASAMA=kur',"`"/DIR=$yer`"",'/TASKS=ag','/CURRENTUSER' -PassThru -Wait
Write-Host "kurulum $($i.ExitCode)"
$k = "$env:APPDATA\com.compasspro\Compass Pro"; mkdir $k -Force | Out-Null; Copy-Item deneme/kayit/* $k -Recurse -Force
@{ yer = $yer; herkes = $false; ag = $true; acilis = $false } | ConvertTo-Json -Compress | Set-Content "$k\kurulum.json" -NoNewline
# Bos masaustu, kurulum dosyasi secili, Enter ile acilir (Raina Hanim'in videosundaki gibi).
$sh = New-Object -ComObject Shell.Application; $sh.MinimizeAll(); Start-Sleep 2
$md = $sh.Windows().FindWindowSW(0, '', 8, [ref]0, 1)
$oge = $md.Document.Folder.Items() | Where-Object Path -eq $exe
Write-Host "masaustu ogesi: $($oge.Path)"
$md.Document.SelectItem($oge, 1 + 4 + 8 + 16); $sh.ToggleDesktop | Out-Null; Start-Sleep 1
Write-Host "onde (baslangic): $([O]::On())"
# Masaustune tikla, sec, Enter.
[O]::SetCursorPos(900, 300) | Out-Null; [O]::mouse_event(2,0,0,0,[IntPtr]::Zero); [O]::mouse_event(4,0,0,0,[IntPtr]::Zero); Start-Sleep 1
$md.Document.SelectItem($oge, 1 + 4 + 8 + 16); Start-Sleep 1; Write-Host "onde (masaustu): $([O]::On())"; Cek 0
[System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
Start-Sleep 25; Cek 1; Write-Host "onde (sihirbaz): $([O]::On())"
$w = Get-Process CompassPro -ErrorAction SilentlyContinue
if (-not $w) { Write-Error 'Sihirbaz Enter ile acilmadi'; exit 1 }
Bas $w 417 257; Start-Sleep 3; Cek 2; Bas $w 417 257; Start-Sleep 8
foreach ($n in 1..50) {
  Start-Sleep 2; $w.Refresh()
  if ($w.HasExited -or @(Get-Process CompassPro -ErrorAction SilentlyContinue).Count -gt 1) { break }
  if ($n % 2) { Bas $w 415 232 } else { Cek "ara$n"; Bas $w 360 257
    if ($El -eq 'cift') { Start-Sleep -Milliseconds 150; [O]::mouse_event(2, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 80; [O]::mouse_event(4, 0, 0, 0, [IntPtr]::Zero) }
    if ($El -eq 'tus') { Start-Sleep -Milliseconds 500; [System.Windows.Forms.SendKeys]::SendWait('1') }
    # Kisi dugmeye basinca fareyi oynatir.
    foreach ($z in 1..25) { [O]::mouse_event(1, 3, 2, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 40 } }
}
foreach ($z in 1..24) { Start-Sleep -Milliseconds 500; $x = [O]::On(); if ($x -ne $onceki) { Write-Host "onde +$($z * 0.5)sn: $x"; $onceki = $x } }
Cek 3
$yeni = @(Get-Process CompassPro -ErrorAction SilentlyContinue | Where-Object MainWindowTitle -eq 'Compass Pro by Raina Kara')
Write-Host "program: $($yeni.Id)"
[System.Windows.Forms.SendKeys]::SendWait('sifre123{ENTER}'); Start-Sleep 12; Cek 4
$iki = @(Get-Process | Where-Object { $_.Path -eq $exe })
Write-Host "sonunda onde: $([O]::On()); sifre oncesi: $onceki; acik kurulum dosyasi: $($iki.Count)"
if ($yeni.Count -ne 1) { Write-Host 'SONUC: program acilmadi'; exit 1 }
if (-not $onceki.StartsWith("$($yeni[0].Id) ")) { Write-Host 'SONUC: KLAVYE PROGRAMDA DEGIL'; exit 1 }
Write-Host 'SONUC: klavye programda'
