{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit D7StudioFormReload;

{ Run | Apply Form Changes in a Win32 VCL program, package or library. D7 Studio links this unit and SdDiag into a
  module with forms it builds with room for Edit and Continue - into a package under names of its own
  (D7StudioFormReload_<package>, SdDiag_<package>): a unit is in one module of a process with packages only -; the
  module's own sources do not name them.

  The unit makes a message-only window of the class D7StudioFormReload, its module's (the window's instance handle
  tells D7 Studio which module made it). A package the program is bound with initializes only the units the program
  uses: the program's unit starts the others' through their export D7StudioFormReloadStart. D7 Studio writes the
  changes into
  <module>.formchanges beside the module and posts the registered message D7Studio.ApplyFormChanges to the window, its
  own window in WParam; the program takes it on its main thread when it pumps messages (a program stopped in the
  debugger when it goes on), reads the file and answers with WM_COPYDATA (FormReloadAnswerId): '0 <n>' with the number
  of forms changed, or '1 <why>' when nothing was.

  The file holds an entry per form or frame class:
  - the class's new form text, binary: the module's form resource of the class answers it from then on, so that a form
    or frame made later reads it - the resource routines of the module that holds Classes (FindResource, LoadResource,
    SizeofResource) are answered first by one unit of the process for each such module (SdDiag.RedirectImport): the
    first that needs it, which the others give their resources;
  - a delta form - the root and every component on the way to a changed one 'inherited', with only the changed
    properties - read into every running form and data module of the class this module made, by the VCL's reader
    (TStream.ReadComponent): lists and collections replaced, pictures and events read, references fixed up, Loaded
    called. Its root is named as the running instance first, and the instance's name is no clash while it reads
    (Classes.IsUniqueGlobalComponentNameProc), so that ReadRootComponent renames nothing;
  - what is checked before anything is read: the methods the delta's events name (published by the class) and the
    components it names (paths, 'Frame1.Label1' inside a frame);
  - what is in design pixels: the bounds and ordinals the VCL scales, scaled as it scales them - the load's step (the
    text's TextHeight against the form font's at the screen's DPI, TCustomForm.ReadState) and the monitor's since
    (Controls.GetControlDpi), a control's bounds as edges (TControl.ChangeScale). }

interface

const
  { the class of the unit's message-only window, the message D7 Studio posts it, the WM_COPYDATA id of the answer }
  FormReloadWindowClass = 'D7StudioFormReload';
  FormReloadMessage = 'D7Studio.ApplyFormChanges';
  FormReloadAnswerId = $D7FC0001;
  { the file's signature and version }
  FormChangesSignature = 'D7FC';
  FormChangesVersion = 1;

implementation

uses
  Windows, Messages, SysUtils, Classes, TypInfo, Graphics, Controls, Forms, SdDiag;

type
  TComponentAccess = class(TComponent);
  TFormAccess = class(TCustomForm);

  { an entry of the file }
  TEntry = class
  public
    FormClass: string;
    Ppi, TextHeight, FontHeight: Integer;
    Methods, Components, Scaled: TStringList;
    Delta, Full: string;
    constructor Create;
    destructor Destroy; override;
  end;

constructor TEntry.Create;
begin
  inherited Create;
  Methods := TStringList.Create;
  Components := TStringList.Create;
  Scaled := TStringList.Create;
end;

destructor TEntry.Destroy;
begin
  Scaled.Free;
  Components.Free;
  Methods.Free;
  inherited Destroy;
end;

{ ---------------------------------------------------------------- the form resources answered here }

type
  PReplaced = ^TReplaced;
  TReplaced = record
    Module: HMODULE;
    Name: string;
    Data: string;
  end;

var
  Replaced: TList;                 // PReplaced; nil until a resource is replaced
  OrgFind: function(hModule: HMODULE; lpName, lpType: PChar): HRSRC; stdcall;
  OrgLoad: function(hModule: HMODULE; hResInfo: HRSRC): HGLOBAL; stdcall;
  OrgSize: function(hModule: HMODULE; hResInfo: HRSRC): DWORD; stdcall;

function ReplacedOf(R: HRSRC): PReplaced;
var
  I: Integer;
begin
  if Replaced <> nil then
  for I := 0 to Replaced.Count - 1 do
    if HRSRC(Replaced[I]) = R then
    begin
      Result := Replaced[I];
      Exit;
    end;
  Result := nil;
end;

function FindRes(hModule: HMODULE; lpName, lpType: PChar): HRSRC; stdcall;
var
  I: Integer;
begin
  if (Replaced <> nil) and (lpType = RT_RCDATA) and (Cardinal(lpName) > $FFFF) then
    for I := 0 to Replaced.Count - 1 do
      if (PReplaced(Replaced[I]).Module = hModule) and SameText(PReplaced(Replaced[I]).Name, lpName) then
      begin
        Result := HRSRC(Replaced[I]);
        Exit;
      end;
  Result := OrgFind(hModule, lpName, lpType);
end;

function LoadRes(hModule: HMODULE; hResInfo: HRSRC): HGLOBAL; stdcall;
var
  R: PReplaced;
begin
  R := ReplacedOf(hResInfo);
  if R <> nil then Result := HGLOBAL(Pointer(R.Data))
  else Result := OrgLoad(hModule, hResInfo);
end;

function SizeRes(hModule: HMODULE; hResInfo: HRSRC): DWORD; stdcall;
var
  R: PReplaced;
begin
  R := ReplacedOf(hResInfo);
  if R <> nil then Result := Length(R.Data)
  else Result := OrgSize(hModule, hResInfo);
end;

var
  { the module whose resource routines this unit answers (0: none - another unit of the process may, or none yet) }
  Hooked: HMODULE;
  { the unit's window; its messages: D7 Studio's, and those the units of the process's modules send each other }
  Wnd: HWND;
  ApplyMsg, HooksMsg, ReplaceMsg: UINT;

type
  { a form resource another module's unit gives the one that answers the resource routines (ReplaceMsg's LParam) }
  PReplaceRequest = ^TReplaceRequest;
  TReplaceRequest = record
    Module: HMODULE;
    Name, Data: PChar;
    Size: Integer;
  end;

procedure AddReplaced(Module: HMODULE; const Name, Data: string);
var
  I: Integer;
  R: PReplaced;
begin
  R := nil;
  for I := 0 to Replaced.Count - 1 do
    if (PReplaced(Replaced[I]).Module = Module) and SameText(PReplaced(Replaced[I]).Name, Name) then
      R := Replaced[I];
  if R = nil then
  begin
    New(R);
    R.Module := Module;
    R.Name := UpperCase(Name);
    Replaced.Add(R);
  end;
  R.Data := Data;
end;

{ M's calls of the resource routines answered by this unit from now on }
procedure Hook(M: HMODULE);
var
  K: HMODULE;
begin
  K := GetModuleHandle(kernel32);
  @OrgFind := GetProcAddress(K, 'FindResourceA');
  @OrgLoad := GetProcAddress(K, 'LoadResource');
  @OrgSize := GetProcAddress(K, 'SizeofResource');
  RedirectImport(M, @OrgFind, @FindRes);
  RedirectImport(M, @OrgLoad, @LoadRes);
  RedirectImport(M, @OrgSize, @SizeRes);
  Hooked := M;
end;

procedure Unhook;
begin
  if Hooked = 0 then Exit;
  RedirectImport(Hooked, @FindRes, @OrgFind);
  RedirectImport(Hooked, @LoadRes, @OrgLoad);
  RedirectImport(Hooked, @SizeRes, @OrgSize);
  Hooked := 0;
end;

{ the window of another module's unit of this process that answers M's resource routines; 0 none }
function HookOwner(M: HMODULE): HWND;
var
  Pid: DWORD;
begin
  Result := 0;
  repeat
    Result := FindWindowEx(HWND(HWND_MESSAGE), Result, FormReloadWindowClass, nil);
    if Result = 0 then Exit;
    GetWindowThreadProcessId(Result, @Pid);
  until (Result <> Wnd) and (Pid = GetCurrentProcessId) and (SendMessage(Result, HooksMsg, WPARAM(M), 0) = 1);
end;

{ this module's form resource of FormClass answered by Data from now on: by this unit, or by the unit of the process
  that answers the resource routines of the module that holds Classes (rtl70.bpl, else the module itself) - one unit
  for each such module, so that the units of a program and of its packages do not redirect one another }
procedure ReplaceFormResource(const FormClass, Data: string);
var
  M: HMODULE;
  W: HWND;
  Req: TReplaceRequest;
begin
  if Replaced = nil then Replaced := TList.Create;
  M := FindClassHInstance(TComponent);
  if Hooked <> M then
  begin
    W := HookOwner(M);
    if W <> 0 then
    begin
      Req.Module := HInstance;
      Req.Name := PChar(FormClass);
      Req.Data := PChar(Data);
      Req.Size := Length(Data);
      SendMessage(W, ReplaceMsg, 0, LPARAM(@Req));
      Exit;
    end;
    Hook(M);
  end;
  AddReplaced(HInstance, FormClass, Data);
end;

procedure FreeReplaced;
var
  I: Integer;
begin
  Unhook;
  if Replaced = nil then Exit;
  for I := 0 to Replaced.Count - 1 do Dispose(PReplaced(Replaced[I]));
  FreeAndNil(Replaced);
end;
{ ---------------------------------------------------------------- the delta read into a running form }

var
  ApplyingName: string;
  OldUniqueProc: TIsUniqueGlobalComponentName;

function UniqueWhileApplying(const Name: string): Boolean;
begin
  if SameText(Name, ApplyingName) then Result := True
  else if Assigned(OldUniqueProc) then Result := OldUniqueProc(Name)
  else Result := FindGlobalComponent(Name) = nil;
end;

{ the component at Path under Root ('Frame1.Label1': inside an inline frame); nil none }
function FindPath(Root: TComponent; Path: string): TComponent;
var
  P: Integer;
begin
  Result := Root;
  while (Result <> nil) and (Path <> '') do
  begin
    P := Pos('.', Path);
    if P = 0 then P := Length(Path) + 1;
    Result := Result.FindComponent(Copy(Path, 1, P - 1));
    Delete(Path, 1, P);
  end;
end;

{ the steps from E's design pixels to Form's now: M / D the load's (TCustomForm.ReadState: text heights), M2 / D2 the
  monitor's since; 1 / 1 a form that is not scaled }
procedure FormScale(Form: TCustomForm; E: TEntry; out M, D, M2, D2: Integer);
var
  C: TCanvas;
  DC: HDC;
begin
  M := 1;
  D := 1;
  M2 := 1;
  D2 := 1;
  if not TFormAccess(Form).Scaled or (E.Ppi <= 0) or (E.TextHeight <= 0) then Exit;
  C := TCanvas.Create;
  DC := GetDC(0);
  try
    C.Handle := DC;
    C.Font.Assign(TFormAccess(Form).Font);
    C.Font.PixelsPerInch := Screen.PixelsPerInch;
    if E.FontHeight <> 0 then C.Font.Height := MulDiv(E.FontHeight, Screen.PixelsPerInch, E.Ppi);
    M := C.TextHeight('0');
    C.Handle := 0;
  finally
    ReleaseDC(0, DC);
    C.Free;
  end;
  D := E.TextHeight;
  M2 := GetControlDpi(Form);
  D2 := Screen.PixelsPerInch;
end;

{ an edge and a size (Left and Width) as TControl.ChangeScale scales them: the far edge scaled, the size the
  difference }
procedure ScaleSpan(var P, S: Integer; M, D: Integer);
var
  X: Integer;
begin
  X := MulDiv(P, M, D);
  S := MulDiv(P + S, M, D) - X;
  P := X;
end;

{ the property at Path, read in design pixels, scaled as the VCL scales it: 'Button1:Bounds' a control's four bounds,
  'Label1:Font.Height' an ordinal, ':ClientWidth' the form's own }
procedure ScaleOne(Form: TCustomForm; E: TEntry; const Path: string; M, D, M2, D2: Integer);
var
  P, X, Y, W, H: Integer;
  Obj: TObject;
  Name, Prop: string;
begin
  P := Pos(':', Path);
  if P = 0 then Exit;
  Name := Copy(Path, 1, P - 1);
  Prop := Copy(Path, P + 1, MaxInt);
  Obj := FindPath(Form, Name);
  if SameText(Prop, 'Bounds') then
  begin
    if not (Obj is TControl) then Exit;
    with TControl(Obj) do
    begin
      X := Left;
      Y := Top;
      W := Width;
      H := Height;
    end;
    ScaleSpan(X, W, M, D);
    ScaleSpan(Y, H, M, D);
    ScaleSpan(X, W, M2, D2);
    ScaleSpan(Y, H, M2, D2);
    TControl(Obj).SetBounds(X, Y, W, H);
    Exit;
  end;
  while (Obj <> nil) and (Pos('.', Prop) > 0) do
  begin
    P := Pos('.', Prop);
    Obj := GetObjectProp(Obj, Copy(Prop, 1, P - 1));
    Delete(Prop, 1, P);
  end;
  if (Obj = nil) or (GetPropInfo(Obj, Prop) = nil) then Exit;
  { the form's own: its font at the load by the DPI's ratio, its window's size only by the monitor's }
  if Name = '' then
    if SameText(Path, ':Font.Height') and (E.Ppi > 0) then
    begin
      M := Screen.PixelsPerInch;
      D := E.Ppi;
    end
    else if SameText(Path, ':Width') or SameText(Path, ':Height') then
    begin
      M := 1;
      D := 1;
    end;
  SetOrdProp(Obj, Prop, MulDiv(MulDiv(GetOrdProp(Obj, Prop), M, D), M2, D2));
end;

{ the delta with its root named Name }
function Renamed(const Delta, Name: string): TMemoryStream;
var
  R: TReader;
  W: TWriter;
  S: TStringStream;
  Flags: TFilerFlags;
  I: Integer;
  Cls: string;
  Rest: Longint;
begin
  S := TStringStream.Create(Delta);
  try
    R := TReader.Create(S, 4096);
    try
      R.ReadSignature;
      R.ReadPrefix(Flags, I);
      Cls := R.ReadStr;
      R.ReadStr;
      Rest := R.Position;
    finally
      R.Free;
    end;
    Result := TMemoryStream.Create;
    W := TWriter.Create(Result, 4096);
    try
      W.WriteSignature;
      W.WriteStr(Cls);
      W.WriteStr(Name);
    finally
      W.Free;
    end;
    Result.WriteBuffer(Delta[Rest + 1], Length(Delta) - Rest);
    Result.Position := 0;
  finally
    S.Free;
  end;
end;

{ why Root cannot take E ('' it can) }
function Refusal(Root: TComponent; E: TEntry): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to E.Methods.Count - 1 do
    if Root.MethodAddress(E.Methods[I]) = nil then
    begin
      Result := Format('%s has no method %s: apply the code changes first', [Root.ClassName, E.Methods[I]]);
      Exit;
    end;
  for I := 0 to E.Components.Count - 1 do
    if FindPath(Root, E.Components[I]) = nil then
    begin
      Result := Format('%s has no %s', [Root.Name, E.Components[I]]);
      Exit;
    end;
end;

procedure ApplyTo(Root: TComponent; E: TEntry);
var
  S: TMemoryStream;
  I, M, D, M2, D2: Integer;
begin
  S := Renamed(E.Delta, Root.Name);
  ApplyingName := Root.Name;
  OldUniqueProc := IsUniqueGlobalComponentNameProc;
  IsUniqueGlobalComponentNameProc := UniqueWhileApplying;
  try
    try
      S.ReadComponent(Root);
    except
      { ReadRootComponent leaves a given root loading when it fails }
      if csLoading in Root.ComponentState then TComponentAccess(Root).Loaded;
      raise;
    end;
  finally
    IsUniqueGlobalComponentNameProc := OldUniqueProc;
    ApplyingName := '';
    S.Free;
  end;
  if Root is TCustomForm then
  begin
    FormScale(TCustomForm(Root), E, M, D, M2, D2);
    if (M <> D) or (M2 <> D2) then
      for I := 0 to E.Scaled.Count - 1 do ScaleOne(TCustomForm(Root), E, E.Scaled[I], M, D, M2, D2);
  end;
end;

{ ---------------------------------------------------------------- the file }

function ReadInt(S: TStream): Integer;
begin
  S.ReadBuffer(Result, SizeOf(Result));
end;

function ReadString(S: TStream): string;
var
  N: Integer;
begin
  N := ReadInt(S);
  if (N < 0) or (N > S.Size - S.Position) then raise EReadError.Create('The form changes file is damaged.');
  SetLength(Result, N);
  if N > 0 then S.ReadBuffer(Result[1], N);
end;

procedure ReadList(S: TStream; L: TStrings);
var
  I: Integer;
begin
  for I := 1 to ReadInt(S) do L.Add(ReadString(S));
end;

procedure ReadEntries(const FileName: string; Entries: TList);
var
  S: TMemoryStream;
  Sig: array[0..3] of Char;
  I: Integer;
  E: TEntry;
begin
  S := TMemoryStream.Create;
  try
    S.LoadFromFile(FileName);
    S.ReadBuffer(Sig, SizeOf(Sig));
    if (Sig <> FormChangesSignature) or (ReadInt(S) <> FormChangesVersion) then
      raise EReadError.Create('The form changes file is of another version of D7 Studio.');
    for I := 1 to ReadInt(S) do
    begin
      E := TEntry.Create;
      Entries.Add(E);
      E.FormClass := ReadString(S);
      E.Ppi := ReadInt(S);
      E.TextHeight := ReadInt(S);
      E.FontHeight := ReadInt(S);
      ReadList(S, E.Methods);
      ReadList(S, E.Components);
      ReadList(S, E.Scaled);
      E.Delta := ReadString(S);
      E.Full := ReadString(S);
    end;
  finally
    S.Free;
  end;
end;

{ the running forms and data modules of FormClass this module made }
procedure Instances(const FormClass: string; Into: TList);
var
  I: Integer;
  C: TComponent;
begin
  for I := 0 to Screen.FormCount - 1 + Screen.DataModuleCount do
  begin
    if I < Screen.FormCount then C := Screen.Forms[I] else C := Screen.DataModules[I - Screen.FormCount];
    if SameText(C.ClassName, FormClass) and (FindClassHInstance(C.ClassType) = HInstance) then Into.Add(C);
  end;
end;

{ the changes of the module's file given to its running forms: '0 <forms changed>' or '1 <why not>' }
function ApplyChanges: string;
var
  Entries, Roots: TList;
  I, J, Count: Integer;
  E: TEntry;
  Why: string;
begin
  Entries := TList.Create;
  Roots := TList.Create;
  try
    try
      ReadEntries(ChangeFileExt(GetModuleName(HInstance), '.formchanges'), Entries);
      { all checked first: nothing is read into one form when another cannot take its change }
      for I := 0 to Entries.Count - 1 do
      begin
        E := Entries[I];
        if E.Delta = '' then Continue;
        Roots.Clear;
        Instances(E.FormClass, Roots);
        for J := 0 to Roots.Count - 1 do
        begin
          Why := Refusal(TComponent(Roots[J]), E);
          if Why <> '' then
          begin
            Result := '1 ' + Why;
            Exit;
          end;
        end;
      end;
      Count := 0;
      for I := 0 to Entries.Count - 1 do
      begin
        E := Entries[I];
        if E.Full <> '' then ReplaceFormResource(E.FormClass, E.Full);
        if E.Delta = '' then Continue;
        Roots.Clear;
        Instances(E.FormClass, Roots);
        for J := 0 to Roots.Count - 1 do
        begin
          ApplyTo(TComponent(Roots[J]), E);
          Inc(Count);
        end;
      end;
      Result := '0 ' + IntToStr(Count);
    except
      on X: Exception do Result := '1 ' + X.Message;
    end;
  finally
    for I := 0 to Entries.Count - 1 do TEntry(Entries[I]).Free;
    Roots.Free;
    Entries.Free;
  end;
end;

{ ---------------------------------------------------------------- the window }

procedure Answer(To_: HWND; const Text: string);
var
  Data: TCopyDataStruct;
  R: DWORD;
begin
  if not IsWindow(To_) then Exit;
  Data.dwData := FormReloadAnswerId;
  Data.cbData := Length(Text) + 1;
  Data.lpData := PChar(Text);
  SendMessageTimeout(To_, WM_COPYDATA, Wnd, LPARAM(@Data), SMTO_ABORTIFHUNG, 5000, R);
end;

function WindowProc(Window: HWND; Msg: UINT; WParam: WPARAM; LParam: LPARAM): LRESULT; stdcall;
var
  S: string;
begin
  Result := 0;
  if Msg = 0 then
    Result := DefWindowProc(Window, Msg, WParam, LParam)
  else if Msg = ApplyMsg then
    Answer(HWND(WParam), ApplyChanges)
  else if Msg = HooksMsg then
    Result := Ord((Hooked <> 0) and (Hooked = HMODULE(WParam)))
  else if Msg = ReplaceMsg then
  begin
    if Replaced = nil then Replaced := TList.Create;
    with PReplaceRequest(LParam)^ do
    begin
      SetString(S, Data, Size);
      AddReplaced(Module, Name, S);
    end;
  end
  else
    Result := DefWindowProc(Window, Msg, WParam, LParam);
end;

{ the unit's window made, once: by its initialization, or - in a package the program binds that no unit of the program
  uses, whose units the program does not initialize - by the program's unit, through this routine's export }
procedure Start;
var
  C: TWndClass;
begin
  if Wnd <> 0 then Exit;
  ApplyMsg := RegisterWindowMessage(FormReloadMessage);
  HooksMsg := RegisterWindowMessage('D7Studio.FormReload.Hooks');
  ReplaceMsg := RegisterWindowMessage('D7Studio.FormReload.Replace');
  FillChar(C, SizeOf(C), 0);
  C.lpfnWndProc := @WindowProc;
  C.hInstance := HInstance;
  C.lpszClassName := FormReloadWindowClass;
  Windows.RegisterClass(C);
  Wnd := CreateWindowEx(0, FormReloadWindowClass, nil, 0, 0, 0, 0, 0, HWND(HWND_MESSAGE), 0, HInstance, nil);
end;

exports
  Start name 'D7StudioFormReloadStart';

{ the unit of another Delphi module of the process started (its export; none in a module without it) }
function StartModule(Module: Longint; Data: Pointer): Boolean;
var
  P: procedure;
begin
  if HMODULE(Module) <> HInstance then
  begin
    @P := GetProcAddress(HMODULE(Module), 'D7StudioFormReloadStart');
    if Assigned(P) then P;
  end;
  Result := True;
end;

initialization
  Start;
  { the packages the program was bound with: their units of this kind are not initialized unless the program uses them }
  EnumModules(StartModule, nil);

finalization
  if Wnd <> 0 then DestroyWindow(Wnd);
  Windows.UnregisterClass(FormReloadWindowClass, HInstance);
  FreeReplaced;

end.
