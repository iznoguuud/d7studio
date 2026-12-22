{**********************************************************}
{                                                          }
{     Delphi 7 Visual Component Library - Modernization    }
{     An image list of the images of a collection          }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit VirtualImageList;

{ TVirtualImageList: an image list made of the images of an image collection
  (ImageCollection's TImageCollection). It is a TCustomImageList: tool bars, menus,
  list and tree views and action lists take it as their Images. The unit, its
  classes, their properties and the form data have the names of RAD Studio's: a
  form with it opens in both.

    ImageCollection  where the images come from.
    Images           the images of the list, in the order of their indexes, each
                     an image of the collection by its CollectionName (by its
                     CollectionIndex without a name). One the collection does not
                     have is blank: the others keep their indexes.
    AutoFill         the list holds all the images of the collection, in their
                     order, and follows its changes; as disabled images with
                     AutoFillMode afmDisabled.
    Width, Height    the images' size at 96 DPI in the form file; in a running
                     program, as those of any image list, their size at the DPI
                     shown.
    Scaled           the list follows the DPI of its form.
    PreserveItems    the Images stay when the ImageCollection is taken away.
    ImageNameAvailable  for RAD Studio: whether its controls store the names of
                     their images (ImageName), a property Delphi 7's controls do
                     not have. False here, and always written, so that a form
                     saved by RAD Studio still opens in Delphi 7.

  An image that is Disabled is drawn with DisabledOpacity (255: opaque) and, with
  DisabledGrayscale, in shades of grey. Where image lists have no alpha (a program
  without the manifest for visual styles) it is blended with the button face.

  The list proper is made from the Images (Rebuild): at its size at 96 DPI, and
  for the scales above 100 % through the image list's resolutions
  (ImgList.AddImageListResolution), which the form's DPI then chooses from. What
  the methods of the image list itself (Add of a bitmap ...) change lasts until
  the next Rebuild. }

interface

uses Windows, SysUtils, Classes, Graphics, Controls, ImgList, BaseImageCollection;

type
  TVirtualImageList = class;

  { an image of the list }
  TVirtualImageListItem = class(TCollectionItem)
  private
    FCollectionIndex: Integer;
    FCollectionName: string;
    FDescription: string;
    FDisabled: Boolean;
    FName: string;
    procedure SetCollectionIndex(Value: Integer);
    procedure SetCollectionName(const Value: string);
    procedure SetDisabled(Value: Boolean);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
  published
    property CollectionIndex: Integer read FCollectionIndex write SetCollectionIndex default -1;
    property CollectionName: string read FCollectionName write SetCollectionName;
    property Disabled: Boolean read FDisabled write SetDisabled default False;
    property Name: string read FName write FName;
    property Description: string read FDescription write FDescription;
  end;

  TVirtualImageListItems = class(TOwnedCollection)
  private
    FList: TVirtualImageList;
    function GetImage(Index: Integer): TVirtualImageListItem;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AList: TVirtualImageList);
    function Add: TVirtualImageListItem;
    property Items[Index: Integer]: TVirtualImageListItem read GetImage; default;
  end;

  TImageListAutoFillMode = (afmNormal, afmDisabled);

  TVirtualImageList = class(TDpiImageList)
  private
    FImages: TVirtualImageListItems;
    FImageCollection: TCustomImageCollection;
    FLink: TImageCollectionLink;
    { the images' size at 96 DPI }
    FSize: TPoint;
    FAutoFill: Boolean;
    FAutoFillMode: TImageListAutoFillMode;
    FDisabledGrayscale: Boolean;
    FDisabledOpacity: Byte;
    FDisabledSuffix: string;
    FImageNameAvailable: Boolean;
    FPreserveItems: Boolean;
    FScaled: Boolean;
    FBuilding: Boolean;
    procedure CollectionChanged(Sender: TObject);
    procedure CollectionRenamed(Index: Integer; const OldName, NewName: string);
    function IsDisabledSuffixStored: Boolean;
    function GetShownSize(Index: Integer): Integer;
    procedure SetShownSize(Index, Value: Integer);
    procedure SetAutoFill(Value: Boolean);
    procedure SetAutoFillMode(Value: TImageListAutoFillMode);
    procedure SetDisabledGrayscale(Value: Boolean);
    procedure SetDisabledOpacity(Value: Byte);
    procedure SetDisabledSuffix(const Value: string);
    procedure SetImageCollection(Value: TCustomImageCollection);
    procedure SetImages(Value: TVirtualImageListItems);
    procedure SetScaled(Value: Boolean);
    procedure SkipBitmap(Stream: TStream);
    procedure AddItem(const Name, FromName: string; FromIndex: Integer);
    procedure MatchCollection;
    function MakeDesignImages: THandle;
    procedure AddResolutions;
    function OwnerDpi: Integer;
  protected
    { The form file holds the Images; the image list's own Bitmap, the same
      images again, is not written. }
    procedure DefineProperties(Filer: TFiler); override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    function ScalesForDpi: Boolean; override;
    { Held while the list is made: its users are told once. }
    procedure Change; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { From a TVirtualImageList its collection, Images and settings. }
    procedure Assign(Source: TPersistent); override;
    { Makes the list from the Images. Every change of them does it. }
    procedure Rebuild;
    { Every image at W x H, side by side: a 32-bit bitmap with premultiplied
      alpha; the caller frees it. }
    function CreateStrip(W, H: Integer): TBitmap;
    { An image of the collection added to the Images, by its name or its index
      there; Name '': its name there. }
    procedure Add(const Name, CollectionName: string); overload;
    procedure Add(const Name: string; CollectionIndex: Integer); overload;
    procedure Delete(Index: Integer); overload;
    procedure Delete(const Name: string); overload;
    procedure Clear;
    { The index of the image named Name (case ignored), -1 without one. }
    function GetIndexByName(const Name: string): Integer;
    function GetNameByIndex(Index: Integer): string;
  published
    property AutoFill: Boolean read FAutoFill write SetAutoFill default False;
    property AutoFillMode: TImageListAutoFillMode read FAutoFillMode write SetAutoFillMode default afmNormal;
    property DisabledGrayscale: Boolean read FDisabledGrayscale write SetDisabledGrayscale default False;
    property DisabledOpacity: Byte read FDisabledOpacity write SetDisabledOpacity default 125;
    property DisabledSuffix: string read FDisabledSuffix write SetDisabledSuffix stored IsDisabledSuffixStored;
    property Images: TVirtualImageListItems read FImages write SetImages;
    property ImageCollection: TCustomImageCollection read FImageCollection write SetImageCollection;
    property ImageNameAvailable: Boolean read FImageNameAvailable write FImageNameAvailable default True;
    property PreserveItems: Boolean read FPreserveItems write FPreserveItems default False;
    property Scaled: Boolean read FScaled write SetScaled default True;
    property Width: Integer index 0 read GetShownSize write SetShownSize default 16;
    property Height: Integer index 1 read GetShownSize write SetShownSize default 16;
  end;

implementation

uses CommCtrl, Forms, Math, ShellScaling;

const
  { the scales a monitor may have, above 100 % }
  Scales: array[0..6] of Integer = (125, 150, 175, 200, 225, 250, 300);
  MaxListSize = 256;
  StandardSuffix = '_Disabled';

{ The images of a list and its collection: Entry's image found by its name, else by its number (ResolveEntry); all the
  images of the collection, in its order (FillEntries); premultiplied pixels as a disabled image shows them, on Face
  where the list has no alpha (ShadeDisabled). }

procedure ResolveEntry(Entry: TVirtualImageListItem; Pictures: TCustomImageCollection; const Suffix: string);
begin
  { the name decides; the number does only until the picture it stands for has given its name }
  if Entry.FCollectionName <> '' then
    Entry.FCollectionIndex := Pictures.GetIndexByName(Entry.FCollectionName)
  else
    Entry.FCollectionName := Pictures.GetNameByIndex(Entry.FCollectionIndex);

  if (Entry.FName = '') and (Entry.FCollectionName <> '') then
  begin
    Entry.FName := Entry.FCollectionName;
    if Entry.FDisabled then
      Entry.FName := Entry.FName + Suffix;
  end;

  if (Entry.FDescription = '') and (Entry.FCollectionIndex >= 0) and (Entry.FCollectionIndex < Pictures.Count) then
    Entry.FDescription := Pictures.GetDescriptionByIndex(Entry.FCollectionIndex);
end;

procedure FillEntries(Entries: TVirtualImageListItems; Pictures: TCustomImageCollection; AsDisabled: Boolean; const Suffix: string);

  function StandsFor(Entry: TVirtualImageListItem; Picture: Integer): Boolean;
  begin
    Result := (Entry.FCollectionIndex = Picture) and (Entry.FDisabled = AsDisabled) and
      (Entry.FCollectionName = Pictures.GetNameByIndex(Picture));
  end;

  { without its old names the entry is resolved by its number, which also tells two pictures of one name apart }
  procedure Assign(Entry: TVirtualImageListItem; Picture: Integer);
  begin
    Entry.FCollectionIndex := Picture;
    Entry.FCollectionName := '';
    Entry.FName := '';
    Entry.FDescription := '';
    Entry.FDisabled := AsDisabled;
    ResolveEntry(Entry, Pictures, Suffix);
  end;

var
  I, PictureCount: Integer;
begin
  PictureCount := Pictures.Count;
  Entries.BeginUpdate;
  try
    while Entries.Count > PictureCount do
      Entries.Delete(Entries.Count - 1);
    for I := 0 to Entries.Count - 1 do
      if not StandsFor(Entries[I], I) then
        Assign(Entries[I], I);
    { an added entry is always assigned: its zeroed fields could pass for picture 0 }
    for I := Entries.Count to PictureCount - 1 do
      Assign(Entries.Add, I);
  finally
    Entries.EndUpdate;
  end;
end;

{ Brightness of a colour: the video weights 0.299, 0.587 and 0.114 in 256ths. They add up to 256, so the result is
  never above the largest channel. }
function Luminance(R, G, B: Integer): Integer;
begin
  Result := (77 * R + 150 * G + 29 * B + 128) shr 8;
end;

{ Value * Opacity / 255, rounded }
function Fade(Value, Opacity: Integer): Integer;
begin
  Result := (Value * Opacity + 127) div 255;
end;

{ Opacity parts of a premultiplied channel, the rest a channel of the opaque face colour, premultiplied by Alpha here.
  One division for both steps rounds only once; the sum is at most Alpha * 255 * 255, so the result is at most Alpha. }
function MixWithFace(Value, FaceValue, Alpha, Opacity: Integer): Integer;
begin
  Result := (Value * Opacity * 255 + FaceValue * Alpha * (255 - Opacity) + 255 * 255 div 2) div (255 * 255);
end;

procedure ShadeDisabled(Pixels: PBGRAArray; Count: Integer; Gray: Boolean; Opacity: Byte; HasAlpha: Boolean;
  Face: TColorRef);
var
  I, R, G, B, A: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    { a channel above its alpha is no premultiplied colour: it is cut, so that the results stay within alpha }
    A := Pixels[I].A;
    R := Min(Pixels[I].R, A);
    G := Min(Pixels[I].G, A);
    B := Min(Pixels[I].B, A);

    if Gray then
    begin
      R := Luminance(R, G, B);
      G := R;
      B := R;
    end;

    if HasAlpha then
    begin
      R := Fade(R, Opacity);
      G := Fade(G, Opacity);
      B := Fade(B, Opacity);
      A := Fade(A, Opacity);
    end
    else
    begin
      R := MixWithFace(R, GetRValue(Face), A, Opacity);
      G := MixWithFace(G, GetGValue(Face), A, Opacity);
      B := MixWithFace(B, GetBValue(Face), A, Opacity);
    end;

    Pixels[I].R := R;
    Pixels[I].G := G;
    Pixels[I].B := B;
    Pixels[I].A := A;
  end;
end;

{ TVirtualImageListItem }

constructor TVirtualImageListItem.Create(Collection: TCollection);
begin
  FCollectionIndex := -1;
  inherited Create(Collection);
end;

procedure TVirtualImageListItem.Assign(Source: TPersistent);
begin
  if Source is TVirtualImageListItem then
  begin
    FCollectionIndex := TVirtualImageListItem(Source).CollectionIndex;
    FCollectionName := TVirtualImageListItem(Source).CollectionName;
    FDescription := TVirtualImageListItem(Source).Description;
    FDisabled := TVirtualImageListItem(Source).Disabled;
    FName := TVirtualImageListItem(Source).Name;
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

function TVirtualImageListItem.GetDisplayName: string;
begin
  Result := FName;
  if Result = '' then Result := FCollectionName;
  if Result = '' then Result := inherited GetDisplayName;
end;

procedure TVirtualImageListItem.SetCollectionIndex(Value: Integer);
begin
  if Value = FCollectionIndex then Exit;
  FCollectionIndex := Value;
  { another image chosen by its index: not the one of the old name. A form file
    gives the name after the index. }
  FCollectionName := '';
  Changed(False);
end;

procedure TVirtualImageListItem.SetCollectionName(const Value: string);
begin
  if Value = FCollectionName then Exit;
  FCollectionName := Value;
  Changed(False);
end;

procedure TVirtualImageListItem.SetDisabled(Value: Boolean);
begin
  if Value = FDisabled then Exit;
  FDisabled := Value;
  Changed(False);
end;

{ TVirtualImageListItems }

constructor TVirtualImageListItems.Create(AList: TVirtualImageList);
begin
  inherited Create(AList, TVirtualImageListItem);
  FList := AList;
end;

function TVirtualImageListItems.GetImage(Index: Integer): TVirtualImageListItem;
begin
  Result := TVirtualImageListItem(inherited Items[Index]);
end;

function TVirtualImageListItems.Add: TVirtualImageListItem;
begin
  Result := TVirtualImageListItem(inherited Add);
end;

procedure TVirtualImageListItems.Update(Item: TCollectionItem);
begin
  FList.Rebuild;
end;

{ TVirtualImageList }

constructor TVirtualImageList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSize := Point(16, 16);
  FDisabledOpacity := 125;
  FDisabledSuffix := StandardSuffix;
  FScaled := True;
  FImages := TVirtualImageListItems.Create(Self);
  FLink := TImageCollectionLink.Create;
  FLink.OnChange := CollectionChanged;
  FLink.OnRenamed := CollectionRenamed;
end;

destructor TVirtualImageList.Destroy;
begin
  { no Rebuild for the images that go }
  FBuilding := True;
  if FImageCollection <> nil then FImageCollection.RemoveLink(FLink);
  FImageCollection := nil;
  FreeAndNil(FImages);
  FreeAndNil(FLink);
  FBuilding := False;
  inherited Destroy;
end;

type
  TFilerProc = procedure(Filer: TFiler) of object;
  { TComponent's protected DefineProperties, reachable from this unit }
  TComponentAccess = class(TComponent);

procedure TVirtualImageList.DefineProperties(Filer: TFiler);
var
  M: TMethod;
begin
  { TComponent's properties (the place on the form in the designer), not
    TCustomImageList's Bitmap }
  M.Code := @TComponentAccess.DefineProperties;
  M.Data := Self;
  TFilerProc(M)(Filer);
  Filer.DefineBinaryProperty('Bitmap', SkipBitmap, nil, False);
end;

procedure TVirtualImageList.SkipBitmap(Stream: TStream);
begin
  { the reader has taken the data from the form: nothing of it is kept }
end;

procedure TVirtualImageList.Loaded;
begin
  inherited Loaded;
  Rebuild;
end;

procedure TVirtualImageList.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FImageCollection) then ImageCollection := nil;
end;

function TVirtualImageList.ScalesForDpi: Boolean;
begin
  Result := FScaled;
end;

procedure TVirtualImageList.Change;
begin
  if not FBuilding then inherited Change;
end;

procedure TVirtualImageList.CollectionChanged(Sender: TObject);
begin
  Rebuild;
end;

{ The images of the list follow a new name of theirs in the collection. }
procedure TVirtualImageList.CollectionRenamed(Index: Integer; const OldName, NewName: string);
var
  I: Integer;
begin
  for I := 0 to FImages.Count - 1 do
    with FImages[I] do
      if (FCollectionIndex = Index) and AnsiSameText(FCollectionName, OldName) then
      begin
        if AnsiSameText(FName, OldName) then FName := NewName;
        FCollectionName := NewName;
      end;
end;

procedure TVirtualImageList.SetImageCollection(Value: TCustomImageCollection);
begin
  if Value = FImageCollection then
    Exit;

  if FImageCollection <> nil then
  begin
    FImageCollection.RemoveLink(FLink);
    FImageCollection.RemoveFreeNotification(Self);
  end;
  FImageCollection := Value;
  if Value <> nil then
  begin
    Value.AddLink(FLink);
    Value.FreeNotification(Self);
  end;

  { Loading makes the list at its end; a list on its way out needs none }
  if ComponentState * [csLoading, csDestroying] <> [] then
    Exit;

  { Emptying the entries makes the list again, so no second Rebuild here;
    with no entries nothing would, hence the check of the count }
  if (Value = nil) and not FPreserveItems and (FImages.Count > 0) then
    FImages.Clear
  else
    Rebuild;
end;

procedure TVirtualImageList.SetImages(Value: TVirtualImageListItems);
begin
  FImages.Assign(Value);
end;

procedure TVirtualImageList.SetAutoFill(Value: Boolean);
begin
  if Value = FAutoFill then Exit;
  FAutoFill := Value;
  if Value then Rebuild;
end;

procedure TVirtualImageList.SetAutoFillMode(Value: TImageListAutoFillMode);
begin
  if Value = FAutoFillMode then Exit;
  FAutoFillMode := Value;
  if FAutoFill then Rebuild;
end;

procedure TVirtualImageList.SetDisabledGrayscale(Value: Boolean);
begin
  if Value = FDisabledGrayscale then Exit;
  FDisabledGrayscale := Value;
  Rebuild;
end;

procedure TVirtualImageList.SetDisabledOpacity(Value: Byte);
begin
  if Value = FDisabledOpacity then Exit;
  FDisabledOpacity := Value;
  Rebuild;
end;

function TVirtualImageList.IsDisabledSuffixStored: Boolean;
begin
  Result := FDisabledSuffix <> StandardSuffix;
end;

procedure TVirtualImageList.SetDisabledSuffix(const Value: string);
begin
  FDisabledSuffix := Value;
end;

procedure TVirtualImageList.SetScaled(Value: Boolean);
begin
  if Value = FScaled then Exit;
  FScaled := Value;
  Rebuild;
end;

{ Width (Index 0) and Height (1): as the images are shown, but the size at 96
  DPI, the one the form file holds, while the form is written. }
function TVirtualImageList.GetShownSize(Index: Integer): Integer;
begin
  if csWriting in ComponentState then
  begin
    if Index = 0 then Result := FSize.X else Result := FSize.Y;
  end
  else if Index = 0 then
    Result := inherited Width
  else
    Result := inherited Height;
end;

procedure TVirtualImageList.SetShownSize(Index, Value: Integer);
begin
  { a size given to a scaled list is one at its DPI }
  if not (csLoading in ComponentState) then
    if Index = 0 then
      Value := MulDiv(Value, FSize.X, inherited Width)
    else
      Value := MulDiv(Value, FSize.Y, inherited Height);
  if Value < 1 then Value := 1;
  if Value > MaxListSize then Value := MaxListSize;
  if Index = 0 then
  begin
    if Value = FSize.X then Exit;
    FSize.X := Value;
  end
  else
  begin
    if Value = FSize.Y then Exit;
    FSize.Y := Value;
  end;
  Rebuild;
end;

procedure TVirtualImageList.Assign(Source: TPersistent);
begin
  if Source = Self then Exit;
  if not (Source is TVirtualImageList) then
  begin
    inherited Assign(Source);
    Exit;
  end;
  FBuilding := True;
  try
    with TVirtualImageList(Source) do
    begin
      Self.FSize := FSize;
      Self.FAutoFill := FAutoFill;
      Self.FAutoFillMode := FAutoFillMode;
      Self.FDisabledGrayscale := FDisabledGrayscale;
      Self.FDisabledOpacity := FDisabledOpacity;
      Self.FDisabledSuffix := FDisabledSuffix;
      Self.FImageNameAvailable := FImageNameAvailable;
      Self.FPreserveItems := FPreserveItems;
      Self.FScaled := FScaled;
      Self.ImageCollection := ImageCollection;
      Self.Images := Images;
      Self.DrawingStyle := DrawingStyle;
      Self.BlendColor := BlendColor;
      Self.BkColor := BkColor;
    end;
  finally
    FBuilding := False;
  end;
  Rebuild;
end;

procedure TVirtualImageList.Add(const Name, CollectionName: string);
begin
  AddItem(Name, CollectionName, -1);
end;

procedure TVirtualImageList.Add(const Name: string; CollectionIndex: Integer);
begin
  AddItem(Name, '', CollectionIndex);
end;

procedure TVirtualImageList.AddItem(const Name, FromName: string; FromIndex: Integer);
var
  Item: TVirtualImageListItem;
begin
  FImages.BeginUpdate;
  try
    Item := FImages.Add;
    Item.FName := Name;
    Item.FCollectionName := FromName;
    Item.FCollectionIndex := FromIndex;
  finally
    FImages.EndUpdate;
  end;
end;
procedure TVirtualImageList.Delete(Index: Integer);
begin
  if (Index >= 0) and (Index < FImages.Count) then FImages.Delete(Index);
end;

procedure TVirtualImageList.Delete(const Name: string);
begin
  Delete(GetIndexByName(Name));
end;

procedure TVirtualImageList.Clear;
begin
  FImages.Clear;
end;

function TVirtualImageList.GetIndexByName(const Name: string): Integer;
begin
  for Result := 0 to FImages.Count - 1 do
    if AnsiSameText(FImages[Result].Name, Name) then Exit;
  Result := -1;
end;

function TVirtualImageList.GetNameByIndex(Index: Integer): string;
begin
  if (Index >= 0) and (Index < FImages.Count) then Result := FImages[Index].Name else Result := '';
end;

{ The Images as the collection is now: with AutoFill all of its images, else
  each image found there. }
procedure TVirtualImageList.MatchCollection;
var
  I: Integer;
begin
  if FImageCollection = nil then Exit;
  if FAutoFill then
    FillEntries(FImages, FImageCollection, FAutoFillMode = afmDisabled, FDisabledSuffix)
  else
    for I := 0 to FImages.Count - 1 do ResolveEntry(FImages[I], FImageCollection, FDisabledSuffix);
end;
function TVirtualImageList.CreateStrip(W, H: Integer): TBitmap;
var
  I, Y, N: Integer;
  Image, Fitted: TBitmap;
  Row: PBGRAArray;
begin
  N := FImages.Count;
  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.Width := W * N;
    Result.Height := H;
    for Y := 0 to H - 1 do FillChar(Result.ScanLine[Y]^, W * N * SizeOf(TBGRA), 0);
    { a strip without a visible pixel: its black is transparent }
    Result.TransparentColor := clBlack;
    Result.Transparent := True;
    if FImageCollection = nil then Exit;
    for I := 0 to N - 1 do
    begin
      Image := FImageCollection.GetBitmap(FImages[I].CollectionIndex, W, H);
      if Image = nil then Continue;
      try
        { a collection of the program's own may give any bitmap }
        if (Image.PixelFormat <> pf32bit) or (Image.Width <> W) or (Image.Height <> H) then
        begin
          Fitted := ResampleBitmap(Image, W, H);
          Image.Free;
          Image := Fitted;
        end;
        for Y := 0 to H - 1 do
        begin
          Row := PBGRAArray(@PBGRAArray(Result.ScanLine[Y])[I * W]);
          System.Move(Image.ScanLine[Y]^, Row^, W * SizeOf(TBGRA));
          if FImages[I].Disabled then
            ShadeDisabled(Row, W, FDisabledGrayscale, FDisabledOpacity, ImageListsHaveAlpha, ColorToRGB(clBtnFace));
        end;
      finally
        Image.Free;
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ The images at their size at 96 DPI as a new system image list. They go
  through a list of their own: a list being designed takes no resolution. }
function TVirtualImageList.MakeDesignImages: THandle;
var
  List: TCustomImageList;
  Blank: HImageList;
  Strip: TBitmap;
  Scaling: Boolean;
begin
  List := TCustomImageList.CreateSize(FSize.X, FSize.Y);
  try
    Blank := ImageList_Create(FSize.X, FSize.Y, ILC_COLOR32 or ILC_MASK, FImages.Count, 4);
    ImageList_SetImageCount(Blank, FImages.Count);
    List.Handle := Blank;
    Strip := CreateStrip(FSize.X, FSize.Y);
    { the images' alpha is needed with the scaling switched off too }
    Scaling := ImageListDpiScaling;
    ImageListDpiScaling := True;
    try
      AddImageListResolution(List, Strip);
    finally
      ImageListDpiScaling := Scaling;
      Strip.Free;
    end;
    Result := ImageList_Duplicate(List.Handle);
  finally
    List.Free;
  end;
end;

{ The images made for the scales a monitor may have, up to the first one that
  holds the collection's largest: above it the list enlarges that. }
procedure TVirtualImageList.AddResolutions;
var
  I, W, H: Integer;
  Largest: TPoint;
  Strip: TBitmap;
begin
  if FImageCollection = nil then Exit;
  Largest := FImageCollection.MaxImageSize;
  W := FSize.X;
  H := FSize.Y;
  for I := Low(Scales) to High(Scales) do
  begin
    if (W >= Largest.X) and (H >= Largest.Y) then Break;
    W := MulDiv(FSize.X, Scales[I], 100);
    H := MulDiv(FSize.Y, Scales[I], 100);
    Strip := CreateStrip(W, H);
    try
      AddImageListResolution(Self, Strip);
    finally
      Strip.Free;
    end;
  end;
end;

{ The DPI the list is shown at: its form's or frame's, the system's in a data
  module, 96 without an owner - as the modernized Forms scales image lists. }
function TVirtualImageList.OwnerDpi: Integer;
begin
  if Owner is TControl then
    Result := GetControlDpi(TControl(Owner))
  else if Owner is TDataModule then
    Result := Screen.PixelsPerInch
  else
    Result := USER_DEFAULT_SCREEN_DPI;
end;

procedure TVirtualImageList.Rebuild;
var
  Bk: TColor;
begin
  if FBuilding or (ComponentState * [csLoading, csDestroying] <> []) then Exit;
  { a collection still being read tells of its images when it is }
  if (FImageCollection <> nil) and (csLoading in FImageCollection.ComponentState) then Exit;
  FBuilding := True;
  try
    MatchCollection;
    Bk := BkColor;
    { without images: the size set gives the list back from the DPI's scaling }
    Handle := 0;
    inherited Width := FSize.X;
    inherited Height := FSize.Y;
    if FImages.Count > 0 then
    begin
      Handle := MakeDesignImages;
      if FScaled and not (csDesigning in ComponentState) then AddResolutions;
    end;
    if Bk <> clNone then BkColor := Bk;
    ScaleImageListForDpi(Self, OwnerDpi, USER_DEFAULT_SCREEN_DPI);
  finally
    FBuilding := False;
  end;
  Change;
end;

end.
