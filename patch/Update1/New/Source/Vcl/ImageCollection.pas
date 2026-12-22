{**********************************************************}
{                                                          }
{     Delphi 7 Visual Component Library - Modernization    }
{     A collection of pictures at several sizes            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit ImageCollection;

{ TImageCollection: named images, each drawn at as many sizes as wanted, kept in
  the form file as their picture files. VirtualImageList's TVirtualImageList
  makes an image list of them for tool bars, menus, lists and trees; Draw and
  GetBitmap give them to any other code.

  The unit, its classes, their properties and the form data have the names of
  RAD Studio's: a form with a TImageCollection opens in both.

    Images           the images: a Name, a Description and the SourceImages, the
                     same image drawn at several sizes.
    InterpolationMode  RAD Studio's choice of resampling, kept for it. Here an
                     image is always resampled by area averaging.
    OnGetBitmap      makes the bitmap of a size in the collection's place.
    OnDraw           draws in the place of Draw.

  At a size an image is made from its source of that size, else from the next
  larger one, else from its largest; one of another shape is fitted and centred.
  Many changes at once go between Images.BeginUpdate and Images.EndUpdate. }

interface

uses Windows, SysUtils, Classes, Graphics, ImgList, BaseImageCollection;

type
  TImageCollection = class;
  TImageCollectionItem = class;

  { A picture of any format the Windows Imaging Component reads. A PNG file is
    kept as it is, another one saved as a PNG file. }
  TWICImage = class(TPngImage)
  public
    procedure LoadFromStream(Stream: TStream); override;
  end;

  { an image drawn at one size }
  TImageCollectionSourceItem = class(TCollectionItem)
  private
    FImage: TWICImage;
    procedure ImageChanged(Sender: TObject);
    procedure SetImage(Value: TWICImage);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
  published
    property Image: TWICImage read FImage write SetImage;
  end;

  TImageCollectionItemSources = class(TOwnedCollection)
  private
    FItem: TImageCollectionItem;
    function GetSource(Index: Integer): TImageCollectionSourceItem;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AItem: TImageCollectionItem);
    function Add: TImageCollectionSourceItem;
    property Items[Index: Integer]: TImageCollectionSourceItem read GetSource; default;
  end;

  { an image of the collection }
  TImageCollectionItem = class(TCollectionItem)
  private
    FName: string;
    FDescription: string;
    FSourceImages: TImageCollectionItemSources;
    FData: Pointer;
    procedure SetName(const Value: string);
    procedure SetSourceImages(Value: TImageCollectionItemSources);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    { Graphic taken as a source, in place of one of its size. A bitmap without
      alpha is transparent where it has the colour of its bottom-left pixel. }
    procedure PutGraphic(Graphic: TGraphic);
    { The source W x H, nil without one. }
    function FindSource(W, H: Integer): TImageCollectionSourceItem;
    { The source the image is made from at W x H, nil for an image without
      sources. }
    function SourceFor(W, H: Integer): TImageCollectionSourceItem;
    { The image at W x H into Dest: W * H premultiplied BGRA pixels. }
    procedure GetPixels(W, H: Integer; Dest: PBGRAArray);
    { the program's own }
    property Data: Pointer read FData write FData;
  published
    property Name: string read FName write SetName;
    property Description: string read FDescription write FDescription;
    property SourceImages: TImageCollectionItemSources read FSourceImages write SetSourceImages;
  end;

  TImageCollectionItems = class(TOwnedCollection)
  private
    FCollection: TImageCollection;
    function GetImage(Index: Integer): TImageCollectionItem;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(ACollection: TImageCollection);
    function Add: TImageCollectionItem;
    { The image named Name (case ignored), added when there is none. }
    function Need(const Name: string): TImageCollectionItem;
    { Adds picture files: the files of one image at several sizes - save.png,
      save_24.png, save-32x32.png, save@2x.png - become the sources of one image,
      named save; an image the collection has by that name gets them. Returns the
      number of images added. }
    function AddFiles(Files: TStrings): Integer;
    property Items[Index: Integer]: TImageCollectionItem read GetImage; default;
  end;

  TImageCollectionInterpolationMode = (icIMModeHighQualityCubic, icIMFant, icIMLinear, icIMCubic,
    icIMModeNearestNeighbor);

  TImageCollectionOnGetBitmapEvent = procedure(ASourceImage: TWICImage; AWidth, AHeight: Integer;
    out ABitmap: TBitmap) of object;

  TImageCollectionOnDrawEvent = procedure(ASourceImage: TWICImage; ACanvas: TCanvas; ARect: TRect;
    AProportional: Boolean) of object;

  TImageCollection = class(TCustomImageCollection)
  private
    FImages: TImageCollectionItems;
    FInterpolationMode: TImageCollectionInterpolationMode;
    FOnGetBitmap: TImageCollectionOnGetBitmapEvent;
    FOnDraw: TImageCollectionOnDrawEvent;
    procedure SetImages(Value: TImageCollectionItems);
    procedure ImportImages(Source: TCustomImageList);
  protected
    function GetCount: Integer; override;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { From a TImageCollection its Images; from an image list its images, each as
      an image with one source. }
    procedure Assign(Source: TPersistent); override;
    function GetNameByIndex(Index: Integer): string; override;
    function GetDescriptionByIndex(Index: Integer): string; override;
    function MaxImageSize: TPoint; override;
    { The picture image Index is made from at Width x Height, nil without one. }
    function GetSourceImage(Index: Integer; Width, Height: Integer): TWICImage;
    function GetBitmap(Index: Integer; Width, Height: Integer): TBitmap; overload; override;
    function GetBitmap(const Name: string; Width, Height: Integer): TBitmap; overload;
    procedure Draw(Canvas: TCanvas; Rect: TRect; Index: Integer; Proportional: Boolean = False); overload; override;
    procedure Draw(Canvas: TCanvas; Rect: TRect; const Name: string; Proportional: Boolean = False); overload;
    { A picture file, or one in a stream or a resource (RCDATA), as a source of
      the image Name, which is added when there is none; Suffixes: a resource
      for each, ResName and the suffix. }
    procedure Add(const Name, FileName: string); overload;
    procedure Add(const Name: string; Stream: TStream); overload;
    procedure Add(const Name: string; Instance: THandle; const ResName: string); overload;
    procedure Add(const Name: string; Instance: THandle; const ResName: string;
      const Suffixes: array of string); overload;
    procedure Delete(Index: Integer); overload;
    procedure Delete(const Name: string); overload;
  published
    property Images: TImageCollectionItems read FImages write SetImages;
    property InterpolationMode: TImageCollectionInterpolationMode read FInterpolationMode write FInterpolationMode
      default icIMModeHighQualityCubic;
    property OnDraw: TImageCollectionOnDrawEvent read FOnDraw write FOnDraw;
    property OnGetBitmap: TImageCollectionOnGetBitmapEvent read FOnGetBitmap write FOnGetBitmap;
  end;

{ The name of an image drawn W x H by its file: FileName without its path, its
  extension and an ending that gives the size - _24, -24, 24, _24x24, @2x. }
function ImageNameOfFile(const FileName: string; W, H: Integer): string;

implementation

uses ShellScaling;

function ImageNameOfFile(const FileName: string; W, H: Integer): string;
var
  S: string;

  { Ending cut off S, unless S is nothing else }
  function Cut(const Ending: string): Boolean;
  var
    N: Integer;
  begin
    N := Length(S) - Length(Ending);
    Result := (N > 0) and SameText(Copy(S, N + 1, MaxInt), Ending);
    if Result then SetLength(S, N);
  end;

var
  Whole: string;
  I: Integer;
begin
  Whole := ChangeFileExt(ExtractFileName(FileName), '');
  S := Whole;
  Result := S;
  for I := 2 to 4 do
    if Cut(Format('@%dx', [I])) then
    begin
      Result := S;
      Exit;
    end;
  if Cut(Format('%dx%d', [W, H])) or Cut(IntToStr(W)) or Cut(IntToStr(H)) then
  begin
    while (S <> '') and (S[Length(S)] in ['_', '-', ' ', '.', '@']) and
      (ByteType(S, Length(S)) = mbSingleByte) do
      SetLength(S, Length(S) - 1);
    if S <> '' then Result := S;
  end;
end;

{ TWICImage }

procedure TWICImage.LoadFromStream(Stream: TStream);
var
  Png: TPngImage;
begin
  { through a TPngImage, whose LoadFromStream this one is not }
  Png := TPngImage.Create;
  try
    LoadPictureStream(Png, Stream);
    Assign(Png);
  finally
    Png.Free;
  end;
end;

{ TImageCollectionSourceItem }

constructor TImageCollectionSourceItem.Create(Collection: TCollection);
begin
  FImage := TWICImage.Create;
  FImage.OnChange := ImageChanged;
  inherited Create(Collection);
end;

destructor TImageCollectionSourceItem.Destroy;
begin
  FImage.OnChange := nil;
  inherited Destroy;
  FImage.Free;
end;

procedure TImageCollectionSourceItem.Assign(Source: TPersistent);
begin
  if Source is TImageCollectionSourceItem then
    Image := TImageCollectionSourceItem(Source).Image
  else
    inherited Assign(Source);
end;

procedure TImageCollectionSourceItem.ImageChanged(Sender: TObject);
begin
  Changed(False);
end;

procedure TImageCollectionSourceItem.SetImage(Value: TWICImage);
begin
  FImage.Assign(Value);
end;

function TImageCollectionSourceItem.GetDisplayName: string;
begin
  if FImage.Empty then
    Result := inherited GetDisplayName
  else
    Result := Format('%d x %d', [FImage.Width, FImage.Height]);
end;

{ TImageCollectionItemSources }

constructor TImageCollectionItemSources.Create(AItem: TImageCollectionItem);
begin
  inherited Create(AItem, TImageCollectionSourceItem);
  FItem := AItem;
end;

function TImageCollectionItemSources.Add: TImageCollectionSourceItem;
begin
  Result := TImageCollectionSourceItem(inherited Add);
end;

function TImageCollectionItemSources.GetSource(Index: Integer): TImageCollectionSourceItem;
begin
  Result := TImageCollectionSourceItem(inherited Items[Index]);
end;

procedure TImageCollectionItemSources.Update(Item: TCollectionItem);
begin
  FItem.Changed(False);
end;

{ TImageCollectionItem }

constructor TImageCollectionItem.Create(Collection: TCollection);
begin
  FSourceImages := TImageCollectionItemSources.Create(Self);
  inherited Create(Collection);
end;

destructor TImageCollectionItem.Destroy;
begin
  { out of the collection first: the sources' end is no change of it }
  inherited Destroy;
  FSourceImages.Free;
end;

procedure TImageCollectionItem.Assign(Source: TPersistent);
begin
  if Source is TImageCollectionItem then
  begin
    Name := TImageCollectionItem(Source).Name;
    Description := TImageCollectionItem(Source).Description;
    Data := TImageCollectionItem(Source).Data;
    SourceImages := TImageCollectionItem(Source).SourceImages;
  end
  else
    inherited Assign(Source);
end;

function TImageCollectionItem.GetDisplayName: string;
begin
  Result := FName;
  if Result = '' then Result := inherited GetDisplayName;
end;

procedure TImageCollectionItem.SetName(const Value: string);
var
  Old: string;
begin
  if Value = FName then Exit;
  Old := FName;
  FName := Value;
  if (Old <> '') and (Value <> '') and (Collection is TImageCollectionItems) then
    TImageCollectionItems(Collection).FCollection.Renamed(Index, Old, Value);
  Changed(False);
end;

procedure TImageCollectionItem.SetSourceImages(Value: TImageCollectionItemSources);
begin
  FSourceImages.Assign(Value);
end;

procedure TImageCollectionItem.PutGraphic(Graphic: TGraphic);
var
  Picture: TWICImage;
  Bmp: TBitmap;
  S: TImageCollectionSourceItem;
begin
  if (Graphic = nil) or Graphic.Empty then Exit;
  Picture := TWICImage.Create;
  try
    if Graphic is TBitmap then
    begin
      Bmp := TBitmap.Create;
      try
        Bmp.Assign(Graphic);
        { the alpha of a 32-bit bitmap goes before the key colour }
        if not Bmp.Transparent then
        begin
          Bmp.TransparentMode := tmAuto;
          Bmp.Transparent := True;
        end;
        Picture.Assign(Bmp);
      finally
        Bmp.Free;
      end;
    end
    else
      Picture.Assign(Graphic);
    FSourceImages.BeginUpdate;
    try
      S := FindSource(Picture.Width, Picture.Height);
      if S = nil then S := FSourceImages.Add;
      S.Image := Picture;
    finally
      FSourceImages.EndUpdate;
    end;
  finally
    Picture.Free;
  end;
end;

function TImageCollectionItem.FindSource(W, H: Integer): TImageCollectionSourceItem;
var
  I: Integer;
begin
  for I := 0 to FSourceImages.Count - 1 do
  begin
    Result := FSourceImages[I];
    if not Result.Image.Empty and (Result.Image.Width = W) and (Result.Image.Height = H) then Exit;
  end;
  Result := nil;
end;

function TImageCollectionItem.SourceFor(W, H: Integer): TImageCollectionSourceItem;
var
  I: Integer;
  S: TImageCollectionSourceItem;
  Covers, Covered: Boolean;
begin
  Result := nil;
  Covered := False;
  for I := 0 to FSourceImages.Count - 1 do
  begin
    S := FSourceImages[I];
    if S.Image.Empty then Continue;
    { a source covers W x H when fitting it does not enlarge it }
    Covers := (S.Image.Width >= W) or (S.Image.Height >= H);
    if (Result = nil) or (Covers and not Covered) or
      ((Covers = Covered) and ((S.Image.Width * S.Image.Height < Result.Image.Width * Result.Image.Height) = Covers)) then
    begin
      Result := S;
      Covered := Covers;
    end;
  end;
end;

procedure TImageCollectionItem.GetPixels(W, H: Integer; Dest: PBGRAArray);
var
  S: TImageCollectionSourceItem;
  Bmp: TBitmap;
  Src, Fit: PBGRAArray;
  SW, SH, FW, FH, Y: Integer;
begin
  FillChar(Dest^, W * H * SizeOf(TBGRA), 0);
  S := SourceFor(W, H);
  if S = nil then Exit;
  SW := S.Image.Width;
  SH := S.Image.Height;
  { as large as W x H holds in the source's shape }
  FW := W;
  FH := MulDiv(SH, W, SW);
  if FH > H then
  begin
    FH := H;
    FW := MulDiv(SW, H, SH);
  end;
  if FW < 1 then FW := 1;
  if FH < 1 then FH := 1;
  Fit := nil;
  GetMem(Src, SW * SH * SizeOf(TBGRA));
  try
    Bmp := TBitmap.Create;
    try
      Bmp.Assign(S.Image);
      for Y := 0 to SH - 1 do
        Move(Bmp.ScanLine[Y]^, Src[Y * SW], SW * SizeOf(TBGRA));
    finally
      Bmp.Free;
    end;
    PremultiplyPixels(Src, SW * SH);
    if (FW = W) and (FH = H) then
      ResampleBGRA(Src, SW, SH, Dest, W, H)
    else
    begin
      GetMem(Fit, FW * FH * SizeOf(TBGRA));
      ResampleBGRA(Src, SW, SH, Fit, FW, FH);
      for Y := 0 to FH - 1 do
        Move(Fit[Y * FW], Dest[(Y + (H - FH) div 2) * W + (W - FW) div 2], FW * SizeOf(TBGRA));
    end;
  finally
    FreeMem(Fit);
    FreeMem(Src);
  end;
end;

{ TImageCollectionItems }

constructor TImageCollectionItems.Create(ACollection: TImageCollection);
begin
  inherited Create(ACollection, TImageCollectionItem);
  FCollection := ACollection;
end;

function TImageCollectionItems.GetImage(Index: Integer): TImageCollectionItem;
begin
  Result := TImageCollectionItem(inherited Items[Index]);
end;

procedure TImageCollectionItems.Update(Item: TCollectionItem);
begin
  FCollection.Change;
end;

function TImageCollectionItems.Add: TImageCollectionItem;
begin
  Result := TImageCollectionItem(inherited Add);
end;

function TImageCollectionItems.Need(const Name: string): TImageCollectionItem;
var
  I: Integer;
begin
  I := FCollection.GetIndexByName(Name);
  if I >= 0 then
    Result := Items[I]
  else
  begin
    Result := Add;
    Result.Name := Name;
  end;
end;

function TImageCollectionItems.AddFiles(Files: TStrings): Integer;
var
  I: Integer;
  Picture: TPicture;
begin
  Result := Count;
  Picture := TPicture.Create;
  BeginUpdate;
  try
    for I := 0 to Files.Count - 1 do
    begin
      Picture.LoadFromFile(Files[I]);
      if (Picture.Graphic = nil) or Picture.Graphic.Empty then Continue;
      Need(ImageNameOfFile(Files[I], Picture.Width, Picture.Height)).PutGraphic(Picture.Graphic);
    end;
    Result := Count - Result;
  finally
    EndUpdate;
    Picture.Free;
  end;
end;

{ TImageCollection }

constructor TImageCollection.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FImages := TImageCollectionItems.Create(Self);
end;

destructor TImageCollection.Destroy;
begin
  FreeAndNil(FImages);
  inherited Destroy;
end;

procedure TImageCollection.Loaded;
begin
  inherited Loaded;
  Change;
end;

function TImageCollection.GetCount: Integer;
begin
  if FImages = nil then Result := 0 else Result := FImages.Count;
end;

procedure TImageCollection.SetImages(Value: TImageCollectionItems);
begin
  FImages.Assign(Value);
end;

procedure TImageCollection.Assign(Source: TPersistent);
begin
  if Source = Self then Exit;
  if Source = nil then
    FImages.Clear
  else if Source is TImageCollection then
  begin
    InterpolationMode := TImageCollection(Source).InterpolationMode;
    Images := TImageCollection(Source).Images;
  end
  else if Source is TCustomImageList then
    ImportImages(TCustomImageList(Source))
  else
    inherited Assign(Source);
end;

{ The images of an image list, at the size it shows them, named with its name and
  their index. }
procedure TImageCollection.ImportImages(Source: TCustomImageList);
var
  I: Integer;
  Dib: HBITMAP;
  Bmp: TBitmap;
  DC: HDC;
  Old: HGDIOBJ;
  Prefix: string;
begin
  Prefix := Source.Name;
  if Prefix = '' then Prefix := 'Image';
  DC := CreateCompatibleDC(0);
  Bmp := TBitmap.Create;
  FImages.BeginUpdate;
  try
    FImages.Clear;
    Bmp.PixelFormat := pf32bit;
    Bmp.Width := Source.Width;
    Bmp.Height := Source.Height;
    { an image without a visible pixel: its black is transparent }
    Bmp.TransparentColor := clBlack;
    Bmp.Transparent := True;
    for I := 0 to Source.Count - 1 do
    begin
      Dib := CreateImageListBitmap(Source, I);
      Old := SelectObject(DC, Dib);
      BitBlt(Bmp.Canvas.Handle, 0, 0, Bmp.Width, Bmp.Height, DC, 0, 0, SRCCOPY);
      SelectObject(DC, Old);
      DeleteObject(Dib);
      FImages.Need(Format('%s_%d', [Prefix, I])).PutGraphic(Bmp);
    end;
  finally
    FImages.EndUpdate;
    Bmp.Free;
    DeleteDC(DC);
  end;
end;

function TImageCollection.GetNameByIndex(Index: Integer): string;
begin
  if IsIndexAvailable(Index) then Result := FImages[Index].Name else Result := '';
end;

function TImageCollection.GetDescriptionByIndex(Index: Integer): string;
begin
  if IsIndexAvailable(Index) then Result := FImages[Index].Description else Result := '';
end;

function TImageCollection.MaxImageSize: TPoint;
var
  I, J: Integer;
begin
  { an event may draw at any size }
  if Assigned(FOnGetBitmap) then
  begin
    Result := inherited MaxImageSize;
    Exit;
  end;
  Result := Point(0, 0);
  for I := 0 to Count - 1 do
    for J := 0 to FImages[I].SourceImages.Count - 1 do
      with FImages[I].SourceImages[J].Image do
      begin
        if Width > Result.X then Result.X := Width;
        if Height > Result.Y then Result.Y := Height;
      end;
end;

function TImageCollection.GetSourceImage(Index: Integer; Width, Height: Integer): TWICImage;
var
  S: TImageCollectionSourceItem;
begin
  Result := nil;
  if not IsIndexAvailable(Index) then Exit;
  S := FImages[Index].SourceFor(Width, Height);
  if S <> nil then Result := S.Image;
end;

function TImageCollection.GetBitmap(Index: Integer; Width, Height: Integer): TBitmap;
var
  Source: TWICImage;
  Cell: PBGRAArray;
  Y: Integer;
begin
  Result := nil;
  if (Width < 1) or (Height < 1) then Exit;
  Source := GetSourceImage(Index, Width, Height);
  if Source = nil then Exit;
  if Assigned(FOnGetBitmap) then
  begin
    FOnGetBitmap(Source, Width, Height, Result);
    if Result <> nil then Exit;
  end;
  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.Width := Width;
    Result.Height := Height;
    GetMem(Cell, Width * Height * SizeOf(TBGRA));
    try
      FImages[Index].GetPixels(Width, Height, Cell);
      for Y := 0 to Height - 1 do
        Move(Cell[Y * Width], Result.ScanLine[Y]^, Width * SizeOf(TBGRA));
    finally
      FreeMem(Cell);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TImageCollection.GetBitmap(const Name: string; Width, Height: Integer): TBitmap;
begin
  Result := GetBitmap(GetIndexByName(Name), Width, Height);
end;

procedure TImageCollection.Draw(Canvas: TCanvas; Rect: TRect; Index: Integer; Proportional: Boolean);
var
  Source: TWICImage;
begin
  if Assigned(FOnDraw) then
  begin
    Source := GetSourceImage(Index, Rect.Right - Rect.Left, Rect.Bottom - Rect.Top);
    if Source <> nil then FOnDraw(Source, Canvas, Rect, Proportional);
  end
  else
    inherited Draw(Canvas, Rect, Index, Proportional);
end;

procedure TImageCollection.Draw(Canvas: TCanvas; Rect: TRect; const Name: string; Proportional: Boolean);
begin
  Draw(Canvas, Rect, GetIndexByName(Name), Proportional);
end;

procedure TImageCollection.Add(const Name, FileName: string);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    Add(Name, Stream);
  finally
    Stream.Free;
  end;
end;

procedure TImageCollection.Add(const Name: string; Stream: TStream);
var
  Picture: TWICImage;
begin
  Picture := TWICImage.Create;
  try
    Picture.LoadFromStream(Stream);
    FImages.BeginUpdate;
    try
      FImages.Need(Name).PutGraphic(Picture);
    finally
      FImages.EndUpdate;
    end;
  finally
    Picture.Free;
  end;
end;

procedure TImageCollection.Add(const Name: string; Instance: THandle; const ResName: string);
begin
  Add(Name, Instance, ResName, ['']);
end;

procedure TImageCollection.Add(const Name: string; Instance: THandle; const ResName: string;
  const Suffixes: array of string);
var
  I: Integer;
  Stream: TResourceStream;
begin
  FImages.BeginUpdate;
  try
    for I := Low(Suffixes) to High(Suffixes) do
    begin
      Stream := TResourceStream.Create(Instance, ResName + Suffixes[I], RT_RCDATA);
      try
        Add(Name, Stream);
      finally
        Stream.Free;
      end;
    end;
  finally
    FImages.EndUpdate;
  end;
end;

procedure TImageCollection.Delete(Index: Integer);
begin
  if IsIndexAvailable(Index) then FImages.Delete(Index);
end;

procedure TImageCollection.Delete(const Name: string);
begin
  Delete(GetIndexByName(Name));
end;

end.
