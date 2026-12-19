{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit SdFormReload;

{ D7 Studio - Run | Apply Form Changes for the main window: what a program's forms changed since it was built given to
  the program as it runs, its state kept.
  - An Android program on the device: the properties that changed compiled into a part of their own (the compile with
    TSdBuildJob.FormReload: SdDroidBuild.DroidFormReload), put into the program's files with adb and loaded by it (the
    runtime's Forms).
  - A Win32 program the IDE built with room for Edit and Continue, which links D7StudioFormReload: the forms' texts as
    the designer and the editor hold them compared with the forms the program runs with (its own form resources, then
    what was applied), each changed form's delta form (SdFormDelta.DfmDeltaText) written into <program>.formchanges and
    the program's window of that unit told to read it; it answers with WM_COPYDATA (Answered).
  What only a new build brings - a component added or removed, a property back at its default, on Android a picture -
  is said, nothing applied. The main form (SdMain's TAppBuilder) owns one. }

interface

uses
  Windows, Classes, Forms, SdProject, SdBuildRun;

type
  TSdFormReload = class
  private
    FMain: TForm;                  // the main form (TAppBuilder: this unit's interface cannot name it)
    FChanges: TSdFormChanges;      // while Apply's compile runs: what it finds (nil otherwise)
    FProject: TSdProject;          // its project
    { the Win32 modules whose forms run (TRunModule: a program, package or library of the group, its forms as they
      run), the windows of D7StudioFormReload whose answers are awaited (Objects: their modules), what they said }
    FModules: TList;
    FAwaited: TStringList;
    FAppliedForms: Integer;
    FRefusal: string;
    function Title: PChar;
    procedure ApplyAndroid;
    procedure ApplyWin32;
    { the module of FileName as it runs (its form resources, then what was applied since); nil and Error: unread }
    function RunningModule(const FileName: string; out Error: string): TObject;
  public
    constructor Create(Main: TForm);
    destructor Destroy; override;
    { Run | Apply Form Changes can be given: the active project an Android program or a Win32 program, package or
      library, no compile runs }
    function CanApply: Boolean;
    { Run | Apply Form Changes }
    procedure Apply;
    { Apply's step after its compile, in the Compiling dialog (TSdBuildJob.AfterBuild): the changes sent to the
      running program, which applies them }
    function SendChanges: Boolean;
    { a Win32 module's answer (WM_COPYDATA FormReloadAnswerId) from its window of D7StudioFormReload, From }
    procedure Answered(From: HWND; const Text: string);
    { while Apply's compile runs: what it finds (TSdBuildJob.FormReload); nil otherwise }
    property Pending: TSdFormChanges read FChanges;
  end;

implementation

uses
  SysUtils, PsAPI, SdMain, SdHash, SdFileNames, SdDroidBuild, SdDroidDevices, SdDfmText, SdFormDelta;

constructor TSdFormReload.Create(Main: TForm);
begin
  inherited Create;
  FMain := Main;
  FModules := TList.Create;
  FAwaited := TStringList.Create;
end;

destructor TSdFormReload.Destroy;
var
  I: Integer;
begin
  for I := 0 to FModules.Count - 1 do TObject(FModules[I]).Free;
  FModules.Free;
  FAwaited.Free;
  inherited Destroy;
end;

function TSdFormReload.Title: PChar;
begin
  Result := 'Apply Form Changes';
end;

function IsWin32(P: TSdProject): Boolean;
begin
  Result := (P <> nil) and (P.Platform = spWin32);
end;

function TSdFormReload.CanApply: Boolean;
var
  P: TSdProject;
begin
  P := TAppBuilder(FMain).CurrentProject;
  Result := ((IsAndroid(P) and not P.IsLibrary) or IsWin32(P)) and
    not TAppBuilder(FMain).ProjectCompiler.Running;
end;

procedure TSdFormReload.Apply;
begin
  if not CanApply then Exit;
  if IsAndroid(TAppBuilder(FMain).CurrentProject) then ApplyAndroid else ApplyWin32;
end;

procedure TSdFormReload.ApplyAndroid;
var
  App: TAppBuilder;
  P: TSdProject;
  Adb, Error: string;
  Debugged: Boolean;

  { Run of the program again, offered with Text; under the debugger only said }
  procedure OfferRun(const Text: string);
  begin
    if Debugged then
      MessageBox(App.Handle, PChar(Text + #13#10#13#10'Reset the program and run it again to see them.'), Title,
        MB_OK or MB_ICONINFORMATION)
    else if MessageBox(App.Handle, PChar(Text + #13#10#13#10'Run it now?'), Title, MB_YESNO or MB_ICONQUESTION) = IDYES
    then
      App.RunOnDevice(False);
  end;

begin
  App := TAppBuilder(FMain);
  P := App.CurrentProject;
  if not App.DeviceAdb(Adb, Error) then
  begin
    MessageBox(App.Handle, PChar(Error + '.'), Title, MB_OK or MB_ICONERROR);
    Exit;
  end;
  Debugged := App.DebugControl.Active and (App.DebugProject = P);
  if not FileExistsU(DroidRunningFormsFile(P.ExeName)) or
    not AdbProgramRunning(Adb, GetEnvironmentVariable('ANDROID_SERIAL'), AndroidPackage(P)) then
  begin
    Debugged := False;
    OfferRun(Format('%s does not run on the device, or was not started by Run.', [ExtractFileName(P.ExeName)]));
    Exit;
  end;
  FChanges := TSdFormChanges.Create;
  FProject := P;
  try
    if not App.CompileProject(P, False, False, False) then Exit;
    if FChanges.Why <> '' then
      OfferRun(Format('The form changes need the program built and run again: %s.', [FChanges.Why]))
    else if FChanges.Forms = 0 then
      App.ShowStatus('No form changes to apply.')
    else
      App.ShowStatus(Format('Form changes applied: %s.', [CountText(FChanges.Forms, 'form')]));
  finally
    FreeAndNil(FChanges);
    FProject := nil;
  end;
end;

function TSdFormReload.SendChanges: Boolean;
var
  Commands, Titles: TStringList;
begin
  Result := True;
  if (FChanges = nil) or (FChanges.Why <> '') or (FChanges.Forms = 0) then Exit;
  Commands := TStringList.Create;
  Titles := TStringList.Create;
  try
    AdbReloadCommands(AdbExe, DroidReloadDexFile(FProject.ExeName), AndroidPackage(FProject), Commands, Titles);
    Result := TAppBuilder(FMain).RunDeviceSteps(FProject, Commands, Titles);
    if Result then DroidFormsApplied(FProject.ExeName);
  finally
    Titles.Free;
    Commands.Free;
  end;
end;

{ ---------------------------------------------------------------- Win32 }

type
  { a Win32 module of the group as it runs: its file and the stamp its forms were read at, its form classes and the
    texts it runs them with, what was sent to it and not yet answered }
  TRunModule = class
  public
    FileName: string;
    Stamp: Integer;
    Classes, Texts: TStringList;
    SentClasses, SentTexts: TStringList;
    constructor Create;
    destructor Destroy; override;
    { the texts sent are what it runs from now on }
    procedure Adopt;
  end;

constructor TRunModule.Create;
begin
  inherited Create;
  Classes := TStringList.Create;
  Texts := TStringList.Create;
  SentClasses := TStringList.Create;
  SentTexts := TStringList.Create;
end;

destructor TRunModule.Destroy;
begin
  SentTexts.Free;
  SentClasses.Free;
  Texts.Free;
  Classes.Free;
  inherited Destroy;
end;

procedure TRunModule.Adopt;
var
  I, K: Integer;
begin
  for I := 0 to SentClasses.Count - 1 do
  begin
    K := Classes.IndexOf(SentClasses[I]);
    if K >= 0 then Texts[K] := SentTexts[I];
  end;
  SentClasses.Clear;
  SentTexts.Clear;
end;

{ the windows of D7StudioFormReload of a module FileName, in every process that loaded it }
procedure ModuleWindows(const FileName: string; Into: TList);
const
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;
var
  H: HWND;
  Pid: DWORD;
  P: THandle;
  Buf: array[0..MAX_PATH * 4] of Char;
  N: DWORD;
begin
  H := 0;
  repeat
    H := FindWindowEx(HWND(HWND_MESSAGE), H, FormReloadWindowClass, nil);
    if H = 0 then Break;
    Pid := 0;
    GetWindowThreadProcessId(H, @Pid);
    P := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION or PROCESS_VM_READ, False, Pid);
    if P = 0 then Continue;
    try
      { the module that made the window: its instance handle, its file in that process }
      N := GetModuleFileNameEx(P, HMODULE(GetWindowLong(H, GWL_HINSTANCE)), Buf, SizeOf(Buf));
      if (N > 0) and SameText(ExpandPathU(Copy(Buf, 1, N)), ExpandPathU(FileName)) then Into.Add(Pointer(H));
    finally
      CloseHandle(P);
    end;
  until False;
end;

function TSdFormReload.RunningModule(const FileName: string; out Error: string): TObject;
var
  I: Integer;
  M: TRunModule;
  H: HMODULE;
begin
  Result := nil;
  Error := '';
  M := nil;
  for I := 0 to FModules.Count - 1 do
    if SameText(TRunModule(FModules[I]).FileName, FileName) then M := FModules[I];
  if (M <> nil) and (M.Stamp = FileAgeU(FileName)) then
  begin
    Result := M;
    Exit;
  end;
  if M = nil then
  begin
    M := TRunModule.Create;
    M.FileName := FileName;
    FModules.Add(M);
  end;
  M.Classes.Clear;
  M.Texts.Clear;
  M.Stamp := FileAgeU(FileName);
  H := LoadLibraryEx(PChar(FileName), 0, LOAD_LIBRARY_AS_DATAFILE);
  if H = 0 then
  begin
    M.Stamp := 0;
    Error := Format('%s cannot be read: %s', [ExtractFileName(FileName), SysErrorMessage(GetLastError)]);
    Exit;
  end;
  try
    ModuleFormTexts(H, M.Classes, M.Texts);
  finally
    FreeLibrary(H);
  end;
  Result := M;
end;

procedure TSdFormReload.ApplyWin32;
var
  App: TAppBuilder;
  P, Q: TSdProject;
  Projects, Wins, SendWins, SendMods: TList;
  Changes: TList;
  NewClasses, NewTexts, Data: TStringList;
  I, J, K: Integer;
  Dfm, DfmFile, Name, Cls, Why, Err: string;
  M: TRunModule;
  Debugged: Boolean;

  procedure Refuse(const Text: string);
  begin
    if Debugged then
      MessageBox(App.Handle, PChar(Text + #13#10#13#10'Reset the program and run it again to see them.'), Title,
        MB_OK or MB_ICONINFORMATION)
    else
      MessageBox(App.Handle, PChar(Text + #13#10#13#10'Close the program and run it again to see them.'), Title,
        MB_OK or MB_ICONINFORMATION);
  end;

  procedure FreeChanges;
  var
    N: Integer;
  begin
    for N := 0 to Changes.Count - 1 do TFormChange(Changes[N]).Free;
    Changes.Clear;
  end;

begin
  App := TAppBuilder(FMain);
  P := App.CurrentProject;
  Debugged := App.DebugControl.Active;
  if FAwaited.Count > 0 then
  begin
    App.ShowStatus('The program has not taken the form changes sent before yet.');
    Exit;
  end;
  Projects := TList.Create;
  Wins := TList.Create;
  SendWins := TList.Create;
  SendMods := TList.Create;
  Changes := TList.Create;
  NewClasses := TStringList.Create;
  NewTexts := TStringList.Create;
  Data := TStringList.Create;
  try
    { the group's Win32 modules with forms that run with room for Edit and Continue: the active project's first }
    Projects.Add(P);
    if App.OpenGroup <> nil then
      for I := 0 to App.OpenGroup.Count - 1 do
      begin
        Q := App.OpenGroup.Project(I);
        if (Q <> nil) and (Q <> P) and IsWin32(Q) and Q.EncRoom then Projects.Add(Q);
      end;
    for I := 0 to Projects.Count - 1 do
    begin
      Q := Projects[I];
      Wins.Clear;
      ModuleWindows(Q.ExeName, Wins);
      if Wins.Count = 0 then Continue;
      M := TRunModule(RunningModule(Q.ExeName, Err));
      if M = nil then
      begin
        MessageBox(App.Handle, PChar(Err + '.'), Title, MB_OK or MB_ICONERROR);
        Exit;
      end;
      { its forms as the designer and the editor hold them }
      NewClasses.Clear;
      NewTexts.Clear;
      for J := 0 to Q.UnitCount - 1 do
        if Q.Units[J].HasForm and App.FormTextOf(Q.Units[J].FileName, Dfm, DfmFile) and (Dfm <> '') and
          DfmObjectHeader(Dfm, Name, Cls) then
        begin
          try
            Dfm := NormalFormText(Dfm);
          except
            on X: Exception do
            begin
              MessageBox(App.Handle, PChar(Format('The form of %s cannot be read: %s', [ExtractFileName(DfmFile),
                X.Message])), Title, MB_OK or MB_ICONERROR);
              Exit;
            end;
          end;
          K := M.Classes.IndexOf(Cls);
          if K < 0 then
          begin
            Refuse(Format('The form changes need %s built again: %s is not in the one that runs.',
              [ExtractFileName(Q.ExeName), Cls]));
            Exit;
          end;
          if Trim(M.Texts[K]) = Trim(Dfm) then Continue;
          NewClasses.Add(Cls);
          NewTexts.Add(Dfm);
        end;
      if NewClasses.Count = 0 then Continue;
      if not FormChangesFor(M.Classes, M.Texts, NewClasses, NewTexts, Changes, Why) then
      begin
        Refuse(Format('The form changes need %s built again: %s.', [ExtractFileName(Q.ExeName), Why]));
        Exit;
      end;
      Data.AddObject(FormChangesData(Changes), M);
      FreeChanges;
      M.SentClasses.Assign(NewClasses);
      M.SentTexts.Assign(NewTexts);
      for J := 0 to Wins.Count - 1 do
      begin
        SendWins.Add(Wins[J]);
        SendMods.Add(M);
      end;
    end;
    if Data.Count = 0 then
    begin
      J := 0;
      for I := 0 to Projects.Count - 1 do
      begin
        Wins.Clear;
        ModuleWindows(TSdProject(Projects[I]).ExeName, Wins);
        Inc(J, Wins.Count);
      end;
      if J = 0 then
        MessageBox(App.Handle, PChar(Format('%s does not run, or was built without room for Edit and Continue ' +
          '(Project | Options | Linker): its forms cannot change while it runs.', [ExtractFileName(P.ExeName)])),
          Title, MB_OK or MB_ICONINFORMATION)
      else
        App.ShowStatus('No form changes to apply.');
      Exit;
    end;
    { every module's file written before any is told: nothing changes when one cannot be written }
    try
      for I := 0 to Data.Count - 1 do
        WriteFileU(ChangeFileExt(TRunModule(Data.Objects[I]).FileName, '.formchanges'), Data[I]);
    except
      on X: Exception do
      begin
        MessageBox(App.Handle, PChar(X.Message), Title, MB_OK or MB_ICONERROR);
        Exit;
      end;
    end;
    { the answers decide what each module runs }
    FAppliedForms := 0;
    FRefusal := '';
    for I := 0 to SendWins.Count - 1 do
      if PostMessage(HWND(SendWins[I]), RegisterWindowMessage(FormReloadMessage), WPARAM(App.Handle), 0) then
        FAwaited.AddObject(IntToStr(Integer(SendWins[I])), SendMods[I]);
    if Debugged and App.DebugControl.Paused then
      App.ShowStatus('Form changes sent: the program takes them when it goes on.');
  finally
    FreeChanges;
    Data.Free;
    NewTexts.Free;
    NewClasses.Free;
    Changes.Free;
    SendMods.Free;
    SendWins.Free;
    Wins.Free;
    Projects.Free;
  end;
end;

procedure TSdFormReload.Answered(From: HWND; const Text: string);
var
  I: Integer;
  M: TRunModule;
begin
  I := FAwaited.IndexOf(IntToStr(Integer(From)));
  if I < 0 then Exit;
  M := TRunModule(FAwaited.Objects[I]);
  FAwaited.Delete(I);
  if Copy(Text, 1, 2) = '0 ' then Inc(FAppliedForms, StrToIntDef(Copy(Text, 3, MaxInt), 0))
  else if FRefusal = '' then FRefusal := Copy(Text, 3, MaxInt);
  { the module's last window answered: what was sent is what it runs, unless one refused }
  for I := 0 to FAwaited.Count - 1 do
    if FAwaited.Objects[I] = M then Exit;
  if FRefusal = '' then M.Adopt
  else
  begin
    M.SentClasses.Clear;
    M.SentTexts.Clear;
  end;
  if FAwaited.Count > 0 then Exit;
  if FRefusal <> '' then
    TAppBuilder(FMain).ShowStatus('Form changes not applied: ' + FRefusal)
  else
    TAppBuilder(FMain).ShowStatus(Format('Form changes applied: %s.', [CountText(FAppliedForms, 'form')]));
end;

end.