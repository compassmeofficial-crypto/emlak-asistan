; Compass Pro kurulum dosyası (Inno Setup 6).
; Çift tıklanınca programı geçici klasöre açar ve kurulum sihirbazı olarak çalıştırır (lib/masaustu/kurulum).
; Sihirbaz "Kur"a basılınca aynı dosyayı /ASAMA=kur ile sessizce çağırır; dosyaları asıl o adım kurar.
#ifndef Surum
  #define Surum "0.0.0"
#endif
#ifndef SurumNo
  #define SurumNo "0"
#endif

[Setup]
AppId={{7C1B6E0A-4C5D-4B1E-9A53-C0117A55BB10}
AppName=Compass Pro
AppVersion={#SurumNo}
AppVerName=Compass Pro {#SurumNo}
AppPublisher=Raina Kara
AppPublisherURL=https://compasspro.com.tr/
VersionInfoVersion={#Surum}
VersionInfoProductName=Compass Pro
VersionInfoDescription=Compass Pro Kurulumu
DefaultDirName={autopf}\Compass Pro
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
DisableWelcomePage=yes
; Dil, Windows'un dilinden seçilir; sihirbazın karşılama ekranında değiştirilir.
ShowLanguageDialog=no
DisableFinishedPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=commandline
UsePreviousAppDir=no
UsePreviousTasks=no
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=force
RestartApplications=no
Compression=lzma2/max
SolidCompression=yes
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\CompassPro.exe
UninstallDisplayName=Compass Pro
OutputDir=..\..
OutputBaseFilename=CompassPro-Kurulum

[Languages]
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
tr.Hazirlaniyor=Compass Pro hazırlanıyor, lütfen bekleyin…
en.Hazirlaniyor=Preparing Compass Pro, please wait…
tr.Acilamadi=Kurulum açılamadı. Bilgisayarda yer olduğundan emin olup yeniden deneyin.
en.Acilamadi=Setup could not start. Make sure there is free disk space and try again.

[Tasks]
Name: "simge"; Description: "Masaüstü simgesi"
Name: "ag"; Description: "Telefon ve ofis bağlantısı"
Name: "acilis"; Description: "Bilgisayar açılınca başlat"

[InstallDelete]
; Eski sürümden kalan, yenisinde olmayan dosyalar birikmesin. Kullanıcı verisi burada değil, AppData'dadır.
Type: filesandordirs; Name: "{app}\data\flutter_assets"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Compass Pro"; Filename: "{app}\CompassPro.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\Compass Pro"; Filename: "{app}\CompassPro.exe"; WorkingDir: "{app}"; Tasks: simge
Name: "{autostartup}\Compass Pro"; Filename: "{app}\CompassPro.exe"; WorkingDir: "{app}"; Tasks: acilis

[Run]
; Güvenlik duvarı: yalnızca özel (ev, ofis) ve etki alanı ağlarında, yalnızca bu program için.
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Compass Pro"""; Flags: runhidden; Check: IsAdminInstallMode
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Compass Pro"" dir=in action=allow program=""{app}\CompassPro.exe"" enable=yes profile=private,domain"; Flags: runhidden; Tasks: ag; Check: IsAdminInstallMode

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Compass Pro"""; Flags: runhidden; RunOnceId: "GuvenlikDuvari"; Check: IsAdminInstallMode

[Code]
var
  IlerlemeYolu: String;
  SonYuzde: Integer;

function InitializeSetup(): Boolean;
var
  Bekle: TSetupForm;
  Yazi: TNewStaticText;
  Kok: String;
  Kod: Integer;
begin
  SonYuzde := -1;
  IlerlemeYolu := ExpandConstant('{param:ILERLEME|}');
  if ExpandConstant('{param:ASAMA|}') = 'kur' then begin
    Result := True;
    exit;
  end;
  Result := False;
  Bekle := CreateCustomForm(ScaleX(420), ScaleY(90), False, True);
  try
    Bekle.Caption := 'Compass Pro';
    Bekle.Color := $361C0B;
    Yazi := TNewStaticText.Create(Bekle);
    Yazi.Parent := Bekle;
    Yazi.Caption := CustomMessage('Hazirlaniyor');
    Yazi.Font.Color := $8AD8F6;
    Yazi.Font.Size := 11;
    Yazi.Left := ScaleX(28);
    Yazi.Top := ScaleY(34);
    Bekle.Position := poScreenCenter;
    Bekle.Show;
    Bekle.Refresh;
    try
      ExtractTemporaryFiles('{app}\*');
    except
      Bekle.Hide;
      Log(GetExceptionMessage);
      MsgBox(CustomMessage('Acilamadi'), mbError, MB_OK);
      exit;
    end;
    Bekle.Hide;
  finally
    Bekle.Free;
  end;
  Kok := ExpandConstant('{tmp}') + '\{app}';
  if not Exec(Kok + '\CompassPro.exe', '"--kurulum=' + ExpandConstant('{srcexe}') + '"', Kok, SW_SHOWNORMAL, ewWaitUntilTerminated, Kod) then
    MsgBox(CustomMessage('Acilamadi') + #13#10 + SysErrorMessage(Kod), mbError, MB_OK);
end;

procedure CurInstallProgressChanged(CurProgress, MaxProgress: Integer);
var
  Y: Integer;
begin
  if (IlerlemeYolu = '') or (MaxProgress <= 0) then exit;
  Y := CurProgress * 97 / MaxProgress;
  if Y <> SonYuzde then begin
    SonYuzde := Y;
    SaveStringToFile(IlerlemeYolu, IntToStr(Y), False);
  end;
end;
