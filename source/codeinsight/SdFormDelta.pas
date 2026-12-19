{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit SdFormDelta;

{ D7 Studio - what a form's text changed for a form that runs (Run | Apply Form Changes): the text its program was
  built with and the text now, compared object by object. TFormDelta finds the running object of each component and
  why a running form cannot take the change - a component added, removed, renamed, of another class or parent, a
  property back at its default, and on Android a picture or an event's other method. The writers give the changed
  properties to the program on top of it: Android's Pascal (SdDroidForms.DfmReloadText), Win32's delta form
  (DfmDeltaText), which the program reads into its running forms with the VCL's reader (D7StudioFormReload). }

interface

uses
  Windows, Classes, SdDfmText;

type
  TFormPlatform = (fpAndroid, fpWin32);
  { a property a platform's running form never takes - its designer's, its own (Root: the form's) }
  TDeltaSkipFunc = function(const Path: string; Root: Boolean): Boolean;

  { the old and the new text of a form compared: Why and Err '' when the running form can take the change }
  TFormDelta = class
  private
    FOld, FNew: TDfmText;
    FOldMap: TStringList;            // the old text's named objects by their paths (ObjectMap), sorted
    FPlatform: TFormPlatform;
    FSkip: TDeltaSkipFunc;
    FFormClass, FWhy, FErr: string;
    function Problem(Old, New: TDfmObject; const Target: string): string;
    procedure Compare;
  public
    constructor Create(const OldDfm, NewDfm: string; APlatform: TFormPlatform; Skip: TDeltaSkipFunc);
    destructor Destroy; override;
    { the running object of the new text's path Target; nil: none (a frame's component the form did not change) }
    function OldObject(const Target: string): TDfmObject;
    property OldText: TDfmText read FOld;
    property NewText: TDfmText read FNew;
    property OldMap: TStringList read FOldMap;
    property FormClass: string read FFormClass;      // the new text's root class
    property Why: string read FWhy;                  // what only a new build can change
    property Err: string read FErr;                  // a text that cannot be read
  end;

  { what a running Win32 form or data module is given (DfmDeltaText): a delta form - its root and, under it, every
    component on the way to a changed one 'inherited', each with only its changed properties - and what the program
    checks before it reads it, and scales after }
  TFormChange = class
  public
    FormClass: string;
    { the new text's design: PixelsPerInch, TextHeight, the root's Font.Height (0: not in the text) }
    Ppi, TextHeight, FontHeight: Integer;
    Text: string;                    // the delta form's text ('' none: a frame's instances change with their forms)
    FullText: string;                // the class's new text, which forms made later read ('' unchanged)
    Methods: TStringList;            // the methods its events are given: the running class must publish them
    Components: TStringList;         // the paths of its 'inherited' components ('Frame1.Label1' inside a frame)
    { what is in design pixels: 'Path:Bounds' (a control's four bounds, all in the text), 'Path:Prop' an ordinal,
      ':Prop' the form's own }
    Scaled: TStringList;
    constructor Create;
    destructor Destroy; override;
  end;

{ the named objects under Obj by the path a running form reaches them by (Base: the inline frame they are in, '' the
  form's own), each with its parent's path, class and kind in Shape ('path=parent:class:kind') }
procedure ObjectMap(Obj: TDfmObject; const Base, Parent: string; Map, Shape: TStrings);
{ New's property P is not as the running object Old has it (nil: it had none of the text's) }
function PropChanged(P: TDfmProp; Old: TDfmObject): Boolean;

{ a running Win32 form's change from OldDfm (the program's build) to NewDfm; nil when nothing changed, or with Why
  (what only a new build can change) or Err (a text that cannot be read). Frames: the frames whose own texts changed -
  their class names, each with its TFormDelta of the frame's texts as the object (nil: none): an instance on the form
  gets the frame's changes, then all the form gives it again }
function DfmDeltaText(const OldDfm, NewDfm: string; Frames: TStrings; out Why, Err: string): TFormChange;
{ a Win32 form's own and its components' properties that a running form never takes }
function Win32Skipped(const Path: string; Root: Boolean): Boolean;

{ what a running Win32 program's forms are given: RunClasses / RunTexts its form classes and the texts it runs them
  with, NewClasses / NewTexts those whose texts changed (a class of RunClasses each) - a TFormChange into Changes for
  each form whose text or whose frames changed, and for each frame changed its new text alone (its instances change
  with their forms); False and Why when only a new build can change them }
function FormChangesFor(RunClasses, RunTexts, NewClasses, NewTexts: TStrings; Changes: TList; out Why: string): Boolean;
{ a form's text as the program's binary form gives it back (SdDfmConvert): the running and the new texts written alike }
function NormalFormText(const Text: string): string;
{ the forms of a module (loaded, or as data) its form resources hold: their resources' names (the classes, in capitals)
  into Classes, their texts into Texts }
procedure ModuleFormTexts(Module: HMODULE; Classes, Texts: TStrings);

const
  { what a Win32 program's runtime unit D7StudioFormReload answers to, as it declares them: the class of its
    message-only window, the message the IDE posts it (the IDE's window in WParam), the WM_COPYDATA id of its answer,
    the file's signature and version }
  FormReloadWindowClass = 'D7StudioFormReload';
  FormReloadMessage = 'D7Studio.ApplyFormChanges';
  FormReloadAnswerId = $D7FC0001;
  FormChangesSignature = 'D7FC';
  FormChangesVersion = 1;

{ the file <module>.formchanges a Win32 program's D7StudioFormReload reads: Changes (TFormChange), each its delta and
  its new text as binary forms }
function FormChangesData(Changes: TList): string;

implementation

uses
  SysUtils, SdDfmConvert;

procedure ObjectMap(Obj: TDfmObject; const Base, Parent: string; Map, Shape: TStrings);
var
  I: Integer;
  C: TDfmObject;
  Target: string;
begin
  for I := 0 to Obj.Children.Count - 1 do
  begin
    C := Obj.Children[I];
    if C.Name = '' then Continue;
    if Base = '' then Target := C.Name else Target := Base + '.' + C.Name;
    Map.AddObject(Target, C);
    Shape.Add(Target + '=' + Parent + ':' + C.ClassName + ':' + IntToStr(Ord(C.Kind)));
    if C.Kind = dokInline then ObjectMap(C, Target, Target, Map, Shape)
    else ObjectMap(C, Base, Target, Map, Shape);
  end;
end;

function PropChanged(P: TDfmProp; Old: TDfmObject): Boolean;
var
  Q: TDfmProp;
begin
  Q := nil;
  if Old <> nil then Q := Old.FindProp(P.Path);
  Result := (Q = nil) or (Trim(Q.Raw) <> Trim(P.Raw));
end;

{ ---------------------------------------------------------------- TFormDelta }

constructor TFormDelta.Create(const OldDfm, NewDfm: string; APlatform: TFormPlatform; Skip: TDeltaSkipFunc);
begin
  inherited Create;
  FPlatform := APlatform;
  FSkip := Skip;
  FOld := TDfmText.Create(OldDfm);
  FNew := TDfmText.Create(NewDfm);
  FOldMap := TStringList.Create;
  FOldMap.CaseSensitive := False;
  Compare;
end;

destructor TFormDelta.Destroy;
begin
  FOldMap.Free;
  FNew.Free;
  FOld.Free;
  inherited Destroy;
end;

function TFormDelta.OldObject(const Target: string): TDfmObject;
var
  K: Integer;
begin
  Result := nil;
  if FOldMap.Find(Target, K) then Result := TDfmObject(FOldMap.Objects[K]);
end;

{ why New's properties cannot be given to the running object that Old made (nil: it had none of the text's, a frame's
  component the form did not change before): a property back at its default; on Android a picture, an event's other
  method (a Win32 program reads a picture, and its class has the method or the program refuses it) }
function TFormDelta.Problem(Old, New: TDfmObject; const Target: string): string;
var
  I: Integer;
  P: TDfmProp;
begin
  Result := '';
  if Old <> nil then
    for I := 0 to Old.Props.Count - 1 do
    begin
      P := Old.Props[I];
      if (P.Item < 0) and (New.FindProp(P.Path) = nil) and not FSkip(P.Path, Old.Parent = nil) then
      begin
        Result := Format('%s.%s is set back to its default', [Target, P.Path]);
        Exit;
      end;
    end;
  if FPlatform <> fpAndroid then Exit;
  for I := 0 to New.Props.Count - 1 do
  begin
    P := New.Props[I];
    if (P.Item >= 0) or not PropChanged(P, Old) then Continue;
    if (P.Kind = dvkBinary) and not SameText(P.Path, 'Items.Data') then
      Result := Format('%s.%s has another picture', [Target, P.Path])
    else if (P.Kind = dvkName) and SameText(Copy(P.Path, 1, 2), 'On') then
      Result := Format('%s.%s calls another method', [Target, P.Path]);
    if Result <> '' then Exit;
  end;
end;

procedure TFormDelta.Compare;
var
  NewMap, OldShape, NewShape: TStringList;
  I: Integer;
  Name: string;
  C: TDfmObject;
begin
  if not FNew.Valid or (FNew.Root = nil) then
  begin
    FErr := Format('The form''s text cannot be read (line %d)', [FNew.ErrorLine]);
    Exit;
  end;
  FFormClass := FNew.Root.ClassName;
  if not FOld.Valid or (FOld.Root = nil) or not SameText(FOld.Root.ClassName, FFormClass) then
  begin
    FWhy := Format('the form %s is another form now', [FNew.Root.Name]);
    Exit;
  end;
  NewMap := TStringList.Create;
  OldShape := TStringList.Create;
  NewShape := TStringList.Create;
  try
    NewMap.CaseSensitive := False;
    ObjectMap(FOld.Root, '', FNew.Root.Name, FOldMap, OldShape);
    ObjectMap(FNew.Root, '', FNew.Root.Name, NewMap, NewShape);
    FOldMap.Sorted := True;
    NewMap.Sorted := True;
    { the same components where they were: a frame's own may appear in the text or not (only what the form changes) }
    for I := 0 to NewShape.Count - 1 do
    begin
      Name := NewShape.Names[I];
      C := TDfmObject(NewMap.Objects[NewMap.IndexOf(Name)]);
      if OldShape.IndexOfName(Name) < 0 then
      begin
        if not C.InFrame then FWhy := Format('%s was added', [Name]);
      end
      else if not SameText(OldShape.Values[Name], NewShape.Values[Name]) then
        FWhy := Format('%s is now a %s or in another place', [Name, C.ClassName]);
      if FWhy <> '' then Exit;
    end;
    for I := 0 to OldShape.Count - 1 do
      if NewShape.IndexOfName(OldShape.Names[I]) < 0 then
      begin
        Name := OldShape.Names[I];
        if OldObject(Name).InFrame then FWhy := Format('the form no longer changes %s', [Name])
        else FWhy := Format('%s was removed', [Name]);
        Exit;
      end;
    FWhy := Problem(FOld.Root, FNew.Root, FNew.Root.Name);
    for I := 0 to NewMap.Count - 1 do
      if FWhy = '' then FWhy := Problem(OldObject(NewMap[I]), TDfmObject(NewMap.Objects[I]), NewMap[I]);
  finally
    NewShape.Free;
    OldShape.Free;
    NewMap.Free;
  end;
end;

{ ---------------------------------------------------------------- TFormChange }

constructor TFormChange.Create;
begin
  inherited Create;
  Methods := TStringList.Create;
  Methods.Sorted := True;
  Methods.Duplicates := dupIgnore;
  Components := TStringList.Create;
  Scaled := TStringList.Create;
end;

destructor TFormChange.Destroy;
begin
  Scaled.Free;
  Components.Free;
  Methods.Free;
  inherited Destroy;
end;

{ ---------------------------------------------------------------- the Win32 writer }

const
  { the designer's and the reader's, never a running form's: the first five the form's only (where it is, how it is
    shown - its program decides -, its design's scale) }
  Win32Skips: array[0..6] of string = ('Left', 'Top', 'Visible', 'PixelsPerInch', 'TextHeight', 'OldCreateOrder',
    'DesignSize');
  { the bounds, scaled together as TControl.ChangeScale scales them }
  BoundNames: array[0..3] of string = ('Left', 'Top', 'Width', 'Height');
  { ordinals in design pixels that the VCL scales - TControl.ChangeScale, TCustomForm.ReadState and the modernized
    VCL's class hooks (RegisterDpiScaleHook) -, a font's height wherever it is }
  ScaledNames: array[0..15] of string = ('ClientWidth', 'ClientHeight', 'Constraints.MinWidth', 'Constraints.MaxWidth',
    'Constraints.MinHeight', 'Constraints.MaxHeight', 'HorzScrollBar.Range', 'VertScrollBar.Range', 'ItemHeight',
    'TabWidth', 'TabHeight', 'ThumbLength', 'Indent', 'MinSize', 'DefaultColWidth', 'DefaultRowHeight');

function Win32Skipped(const Path: string; Root: Boolean): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to High(Win32Skips) do
    if SameText(Path, Win32Skips[I]) and (Root or (I > 5)) then Exit;
  Result := False;
end;

{ a frame's own text's properties of its root that its instance on a form does not take: the form places it }
function FrameRootSkipped(const Path: string; Root: Boolean): Boolean;
begin
  Result := Win32Skipped(Path, Root) or (Root and (SameText(Path, 'Width') or SameText(Path, 'Height') or
    SameText(Path, 'TabOrder') or SameText(Path, 'Align') or SameText(Path, 'Anchors')));
end;

function InNames(const Path: string; const Names: array of string): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to High(Names) do
    if SameText(Path, Names[I]) then Exit;
  Result := False;
end;

function IsScaled(const Path: string): Boolean;
begin
  Result := InNames(Path, ScaledNames) or SameText(Path, 'Font.Height') or
    SameText(Copy(Path, Length(Path) - 11, 12), '.Font.Height');
end;

type
  { a delta form being written }
  TDeltaWriter = class
  public
    Change: TFormChange;
    Frames: TStrings;
    Lines: string;
    procedure Line(Indent: Integer; const S: string);
    procedure Prop(Indent: Integer; P: TDfmProp);
    { Obj's properties that Old lacks or has otherwise (Whole: every one), Target its path ('' the form): Lines with
      them, what they need into Change; Skip: what it never takes }
    function Props(Obj, Old: TDfmObject; const Target: string; Indent: Integer; Whole: Boolean;
      Skip: TDeltaSkipFunc): string;
    { the objects under Obj with what changed for them, as 'inherited' (Base: the inline frame they are in) }
    function Children(Obj: TDfmObject; Delta: TFormDelta; const Base: string; Indent: Integer; Whole: Boolean): string;
    { a frame's own change Frame given to its instance Target }
    function FrameChange(Frame: TFormDelta; const Target: string; Indent: Integer): string;
  end;

procedure TDeltaWriter.Line(Indent: Integer; const S: string);
begin
  Lines := Lines + StringOfChar(' ', Indent) + S + #13#10;
end;

procedure TDeltaWriter.Prop(Indent: Integer; P: TDfmProp);
begin
  Line(Indent, P.Path + ' = ' + TrimRight(P.Raw));
end;

function TDeltaWriter.Props(Obj, Old: TDfmObject; const Target: string; Indent: Integer; Whole: Boolean;
  Skip: TDeltaSkipFunc): string;
var
  I: Integer;
  P: TDfmProp;
  Root, Bounds: Boolean;
  Save: string;
begin
  Save := Lines;
  Lines := '';
  Root := Obj.Parent = nil;
  { a control's bounds go together: the program scales them as one rectangle; a component's Left and Top without a
    size are where the designer shows its icon }
  Bounds := False;
  if not Root and (Obj.FindProp('Width') <> nil) and (Obj.FindProp('Height') <> nil) then
    for I := 0 to High(BoundNames) do
      if (Obj.FindProp(BoundNames[I]) <> nil) and (Whole or PropChanged(Obj.FindProp(BoundNames[I]), Old)) then
        Bounds := True;
  for I := 0 to Obj.Props.Count - 1 do
  begin
    P := Obj.Props[I];
    if (P.Item >= 0) or Skip(P.Path, Root) then Continue;
    if not Root and InNames(P.Path, BoundNames) then
    begin
      if Bounds then Prop(Indent, P);
      Continue;
    end;
    if not Whole and not PropChanged(P, Old) then Continue;
    Prop(Indent, P);
    if (P.Kind = dvkName) and SameText(Copy(P.Path, 1, 2), 'On') then Change.Methods.Add(Trim(P.Raw))
    else if IsScaled(P.Path) then Change.Scaled.Add(Target + ':' + P.Path);
  end;
  if Bounds then Change.Scaled.Add(Target + ':Bounds');
  Result := Lines;
  Lines := Save;
end;

function TDeltaWriter.FrameChange(Frame: TFormDelta; const Target: string; Indent: Integer): string;
var
  Save: string;
begin
  Save := Lines;
  Lines := '';
  Result := Props(Frame.NewText.Root, Frame.OldText.Root, Target, Indent, False, FrameRootSkipped) +
    Children(Frame.NewText.Root, Frame, Target, Indent, False);
  Lines := Save;
end;

function TDeltaWriter.Children(Obj: TDfmObject; Delta: TFormDelta; const Base: string; Indent: Integer;
  Whole: Boolean): string;
var
  I, K: Integer;
  C: TDfmObject;
  Target, Own, Body, Head: string;
  All: Boolean;
begin
  Result := '';
  for I := 0 to Obj.Children.Count - 1 do
  begin
    C := Obj.Children[I];
    if C.Name = '' then Continue;
    if Base = '' then Target := C.Name else Target := Base + '.' + C.Name;
    Head := StringOfChar(' ', Indent) + 'inherited ' + C.Name + ': ' + C.ClassName + #13#10;
    { an instance of a frame whose own text changed: the frame's change, then all the form gives it again }
    All := Whole;
    K := -1;
    if (C.Kind = dokInline) and (Frames <> nil) then K := Frames.IndexOf(C.ClassName);
    if (K >= 0) and (Frames.Objects[K] <> nil) then
    begin
      Body := FrameChange(TFormDelta(Frames.Objects[K]), Target, Indent + 2);
      if Body <> '' then
      begin
        Result := Result + Head + Body + StringOfChar(' ', Indent) + 'end'#13#10;
        if Change.Components.IndexOf(Target) < 0 then Change.Components.Add(Target);
      end;
      All := True;
    end;
    if All then Own := Props(C, nil, Target, Indent + 2, True, Win32Skipped)
    else Own := Props(C, Delta.OldObject(Target), Target, Indent + 2, False, Win32Skipped);
    if C.Kind = dokInline then Body := Own + Children(C, Delta, Target, Indent + 2, All)
    else Body := Own + Children(C, Delta, Base, Indent + 2, All);
    if Body = '' then Continue;
    Result := Result + Head + Body + StringOfChar(' ', Indent) + 'end'#13#10;
    if Change.Components.IndexOf(Target) < 0 then Change.Components.Add(Target);
  end;
end;

function IntProp(Obj: TDfmObject; const Path: string): Integer;
var
  P: TDfmProp;
begin
  Result := 0;
  P := Obj.FindProp(Path);
  if P <> nil then Result := StrToIntDef(Trim(P.Raw), 0);
end;

function DfmDeltaText(const OldDfm, NewDfm: string; Frames: TStrings; out Why, Err: string): TFormChange;
var
  D: TFormDelta;
  W: TDeltaWriter;
  Body: string;
  I: Integer;
begin
  Result := nil;
  D := TFormDelta.Create(OldDfm, NewDfm, fpWin32, Win32Skipped);
  W := TDeltaWriter.Create;
  try
    Why := D.Why;
    Err := D.Err;
    if Frames <> nil then
      for I := 0 to Frames.Count - 1 do
        if (Why = '') and (Frames.Objects[I] <> nil) then
          Why := TFormDelta(Frames.Objects[I]).Why;
    if (Why <> '') or (Err <> '') then Exit;
    W.Change := TFormChange.Create;
    W.Frames := Frames;
    try
      Body := W.Props(D.NewText.Root, D.OldText.Root, '', 2, False, Win32Skipped) +
        W.Children(D.NewText.Root, D, '', 2, False);
      if Body = '' then
      begin
        FreeAndNil(W.Change);
        Exit;
      end;
      with W.Change do
      begin
        FormClass := D.FormClass;
        Ppi := IntProp(D.NewText.Root, 'PixelsPerInch');
        TextHeight := IntProp(D.NewText.Root, 'TextHeight');
        FontHeight := IntProp(D.NewText.Root, 'Font.Height');
        Text := 'object ' + D.NewText.Root.Name + ': ' + D.FormClass + #13#10 + Body + 'end'#13#10;
      end;
      Result := W.Change;
      W.Change := nil;
    finally
      W.Change.Free;
    end;
  finally
    W.Free;
    D.Free;
  end;
end;

function FormChangesFor(RunClasses, RunTexts, NewClasses, NewTexts: TStrings; Changes: TList; out Why: string): Boolean;
var
  Frames: TStringList;
  I, J, K: Integer;
  D: TDfmText;
  O: TDfmObject;
  Dfm, Err: string;
  C: TFormChange;
begin
  Result := False;
  Why := '';
  Frames := TStringList.Create;
  try
    { the changed classes that a form places as a frame - a form changed or not -, each with its own texts compared }
    for I := 0 to RunClasses.Count - 1 do
    begin
      K := NewClasses.IndexOf(RunClasses[I]);
      if K >= 0 then D := TDfmText.Create(NewTexts[K]) else D := TDfmText.Create(RunTexts[I]);
      try
        for J := 0 to D.Objects.Count - 1 do
        begin
          O := D.Objects[J];
          if (O.Kind <> dokInline) or (Frames.IndexOf(O.ClassName) >= 0) then Continue;
          K := NewClasses.IndexOf(O.ClassName);
          if K >= 0 then
            Frames.AddObject(NewClasses[K], TFormDelta.Create(RunTexts[RunClasses.IndexOf(NewClasses[K])],
              NewTexts[K], fpWin32, Win32Skipped));
        end;
      finally
        D.Free;
      end;
    end;
    for I := 0 to RunClasses.Count - 1 do
    begin
      K := NewClasses.IndexOf(RunClasses[I]);
      if K >= 0 then Dfm := NewTexts[K] else Dfm := RunTexts[I];
      if Frames.IndexOf(RunClasses[I]) >= 0 then
      begin
        C := TFormChange.Create;
        C.FormClass := RunClasses[I];
        C.FullText := Dfm;
        Changes.Add(C);
        Continue;
      end;
      C := DfmDeltaText(RunTexts[I], Dfm, Frames, Why, Err);
      if Err <> '' then Why := Err;
      if Why <> '' then Exit;
      if C = nil then Continue;
      if K >= 0 then C.FullText := Dfm;
      Changes.Add(C);
    end;
    Result := True;
  finally
    for I := 0 to Frames.Count - 1 do Frames.Objects[I].Free;
    Frames.Free;
  end;
end;
function NormalFormText(const Text: string): string;
var
  S: TStringStream;
begin
  S := TStringStream.Create(DfmTextToStream(Text));
  try
    Result := FormText(S);
  finally
    S.Free;
  end;
end;

function AddResName(Module: HMODULE; ResType, Name: PChar; Param: Longint): BOOL; stdcall;
begin
  if Cardinal(Name) > $FFFF then TStringList(Param).Add(Name);
  Result := True;
end;

procedure ModuleFormTexts(Module: HMODULE; Classes, Texts: TStrings);
var
  Names: TStringList;
  I: Integer;
  R: HRSRC;
  Data: string;
  S: TStringStream;
begin
  Names := TStringList.Create;
  try
    EnumResourceNames(Module, RT_RCDATA, @AddResName, Longint(Names));
    for I := 0 to Names.Count - 1 do
    begin
      R := FindResource(Module, PChar(Names[I]), RT_RCDATA);
      if R = 0 then Continue;
      SetString(Data, PChar(LockResource(LoadResource(Module, R))), SizeofResource(Module, R));
      if Copy(Data, 1, 4) <> 'TPF0' then Continue;
      S := TStringStream.Create(Data);
      try
        try
          Texts.Add(FormText(S));
          Classes.Add(Names[I]);
        except
          { not a form's stream after all }
        end;
      finally
        S.Free;
      end;
    end;
  finally
    Names.Free;
  end;
end;
{ ---------------------------------------------------------------- the file }

function FormChangesData(Changes: TList): string;

  procedure Int(N: Integer);
  var
    S: string;
  begin
    SetLength(S, SizeOf(N));
    Move(N, S[1], SizeOf(N));
    Result := Result + S;
  end;

  procedure Str(const S: string);
  begin
    Int(Length(S));
    Result := Result + S;
  end;

  procedure List(L: TStrings);
  var
    I: Integer;
  begin
    Int(L.Count);
    for I := 0 to L.Count - 1 do Str(L[I]);
  end;

var
  I: Integer;
  C: TFormChange;
begin
  Result := FormChangesSignature;
  Int(FormChangesVersion);
  Int(Changes.Count);
  for I := 0 to Changes.Count - 1 do
  begin
    C := Changes[I];
    Str(C.FormClass);
    Int(C.Ppi);
    Int(C.TextHeight);
    Int(C.FontHeight);
    List(C.Methods);
    List(C.Components);
    List(C.Scaled);
    if C.Text <> '' then Str(DfmTextToStream(C.Text)) else Str('');
    if C.FullText <> '' then Str(DfmTextToStream(C.FullText)) else Str('');
  end;
end;

end.