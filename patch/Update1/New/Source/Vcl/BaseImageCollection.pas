{**********************************************************}
{                                                          }
{     Delphi 7 Visual Component Library - Modernization    }
{     The base of the image collections                    }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit BaseImageCollection;

{ TCustomImageCollection: named images that image lists (VirtualImageList's
  TVirtualImageList) and drawing code ask for at the size they need. The unit
  and its class have the names of RAD Studio's, so a form and its source open in
  both; ImageCollection's TImageCollection is the one that holds pictures.

  A collection of another kind overrides GetCount, GetNameByIndex and GetBitmap,
  MaxImageSize when its images have a largest size, and calls Change after a
  change of its images. }

interface

uses Windows, SysUtils, Classes, Graphics, ImgList;

type
  { an image of the collection got another name }
  TImageRenamedEvent = procedure(Index: Integer; const OldName, NewName: string) of object;

  { what tells a user of a collection of its changes }
  TImageCollectionLink = class(TChangeLink)
  private
    FOnRenamed: TImageRenamedEvent;
  public
    property OnRenamed: TImageRenamedEvent read FOnRenamed write FOnRenamed;
  end;

  TCustomImageCollection = class(TComponent)
  private
    FLinks: TList;
    FOnChange: TNotifyEvent;
  protected
    function GetCount: Integer; virtual;
    procedure Renamed(Index: Integer; const OldName, NewName: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The users told of a change: Link is the caller's. }
    procedure AddLink(Link: TImageCollectionLink);
    procedure RemoveLink(Link: TImageCollectionLink);
    { Tells the users and OnChange that the images changed. }
    procedure Change;
    function IsIndexAvailable(Index: Integer): Boolean; virtual;
    { '' for an index without an image }
    function GetNameByIndex(Index: Integer): string; virtual;
    function GetDescriptionByIndex(Index: Integer): string; virtual;
    { The index of the image named Name (case ignored), -1 without one. }
    function GetIndexByName(const Name: string): Integer; virtual;
    { Image Index at Width x Height: a 32-bit bitmap with premultiplied alpha,
      which the caller frees; nil without one. }
    function GetBitmap(Index: Integer; Width, Height: Integer): TBitmap; overload; virtual;
    { Image Index drawn into Rect with its alpha. The image keeps its shape. }
    procedure Draw(Canvas: TCanvas; Rect: TRect; Index: Integer;
      Proportional: Boolean = False); overload; virtual;
    { The width and the height above which the images are only enlarged. }
    function MaxImageSize: TPoint; virtual;
    property Count: Integer read GetCount;
  published
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

implementation

constructor TCustomImageCollection.Create(AOwner: TComponent);
begin
  FLinks := TList.Create;
  inherited Create(AOwner);
end;

destructor TCustomImageCollection.Destroy;
begin
  { the users are told by the free notification and take their links back }
  inherited Destroy;
  FLinks.Free;
end;

procedure TCustomImageCollection.AddLink(Link: TImageCollectionLink);
begin
  if FLinks.IndexOf(Link) < 0 then FLinks.Add(Link);
end;

procedure TCustomImageCollection.RemoveLink(Link: TImageCollectionLink);
begin
  FLinks.Remove(Link);
end;

procedure TCustomImageCollection.Change;
var
  I: Integer;
begin
  if ComponentState * [csLoading, csDestroying] <> [] then Exit;
  for I := FLinks.Count - 1 downto 0 do TImageCollectionLink(FLinks[I]).Change;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TCustomImageCollection.Renamed(Index: Integer; const OldName, NewName: string);
var
  I: Integer;
begin
  for I := FLinks.Count - 1 downto 0 do
    with TImageCollectionLink(FLinks[I]) do
      if Assigned(OnRenamed) then OnRenamed(Index, OldName, NewName);
end;

function TCustomImageCollection.GetCount: Integer;
begin
  Result := 0;
end;

function TCustomImageCollection.IsIndexAvailable(Index: Integer): Boolean;
begin
  Result := (Index >= 0) and (Index < Count);
end;

function TCustomImageCollection.GetNameByIndex(Index: Integer): string;
begin
  Result := '';
end;

function TCustomImageCollection.GetDescriptionByIndex(Index: Integer): string;
begin
  Result := '';
end;

function TCustomImageCollection.GetIndexByName(const Name: string): Integer;
begin
  for Result := 0 to Count - 1 do
    if AnsiSameText(GetNameByIndex(Result), Name) then Exit;
  Result := -1;
end;

function TCustomImageCollection.GetBitmap(Index: Integer; Width, Height: Integer): TBitmap;
begin
  Result := nil;
end;

procedure TCustomImageCollection.Draw(Canvas: TCanvas; Rect: TRect; Index: Integer; Proportional: Boolean);
var
  Bmp: TBitmap;
  Blend: TBlendFunction;
begin
  if (Rect.Right <= Rect.Left) or (Rect.Bottom <= Rect.Top) then Exit;
  Bmp := GetBitmap(Index, Rect.Right - Rect.Left, Rect.Bottom - Rect.Top);
  if Bmp = nil then Exit;
  try
    Blend.BlendOp := AC_SRC_OVER;
    Blend.BlendFlags := 0;
    Blend.SourceConstantAlpha := 255;
    Blend.AlphaFormat := AC_SRC_ALPHA;
    Windows.AlphaBlend(Canvas.Handle, Rect.Left, Rect.Top, Bmp.Width, Bmp.Height,
      Bmp.Canvas.Handle, 0, 0, Bmp.Width, Bmp.Height, Blend);
  finally
    Bmp.Free;
  end;
end;

function TCustomImageCollection.MaxImageSize: TPoint;
begin
  Result := Point(MaxInt, MaxInt);
end;

end.
