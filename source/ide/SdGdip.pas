{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit SdGdip;

{ The part of GDI+ (gdiplus.dll) the IDE uses: bitmaps read from and written to streams (PNG, SdResImage),
  a line of smoothed text on a bitmap's pixels and smoothed arrow heads on a DC. The DLL is loaded and started on first use
  (GdipReady), never from the unit's initialization, and shut down at the end. }

interface

uses
  Windows, ActiveX, Graphics;

type
  TGpBitmapData = record
    Width, Height: UINT;
    Stride: Integer;
    PixelFormat: Integer;
    Scan0: Pointer;
    Reserved: UINT;
  end;
  TGpRect = record
    X, Y, Width, Height: Integer;
  end;
  TGpPointF = record
    X, Y: Single;
  end;
  TGpPoints = array of TGpPointF;

const
  PixelFormat32bppARGB = $26200A;
  ImageLockModeRead = 1;

var
  { valid once GdipReady has answered True }
  GdipCreateBitmapFromStream: function(Stream: IStream; out Bitmap: Pointer): Integer; stdcall;
  GdipCreateBitmapFromScan0: function(Width, Height, Stride, Format: Integer; Scan0: Pointer;
    out Bitmap: Pointer): Integer; stdcall;
  GdipGetImageWidth: function(Image: Pointer; var Width: UINT): Integer; stdcall;
  GdipGetImageHeight: function(Image: Pointer; var Height: UINT): Integer; stdcall;
  GdipBitmapLockBits: function(Bitmap: Pointer; Rect: Pointer; Flags: UINT; Format: Integer;
    var Data: TGpBitmapData): Integer; stdcall;
  GdipBitmapUnlockBits: function(Bitmap: Pointer; var Data: TGpBitmapData): Integer; stdcall;
  GdipSaveImageToStream: function(Image: Pointer; Stream: IStream; Clsid: PGUID; Params: Pointer): Integer; stdcall;
  GdipDisposeImage: function(Image: Pointer): Integer; stdcall;

{ GDI+ is there and started }
function GdipReady: Boolean;
{ S in Color in R of a 32-bit top-down bitmap's pixels Bits, Width x Height, opaque (alpha 255):
  left-aligned, centred in R's height, cut with an ellipsis, in the font FontDC has selected, smoothed
  in grid-fitted grey levels. On the pixels themselves: drawn through a DC, GDI+ blends the smoothing
  against black. False: GDI+ is missing }
function GdipDrawText(Bits: Pointer; Width, Height: Integer; FontDC: HDC; const S: WideString; Color: TColor;
  const R: TRect): Boolean;
{ smoothed arrow heads on DC, three of Pts each - a corner, the tip, the other corner - in its coordinates (its
  origin, no scaling; a whole number is a pixel's middle, as GDI's lines run), in lines Width px wide: a triangle
  filled with Fill, or open (Fill clNone), the two sides that meet at the tip alone. Nothing is drawn without GDI+ }
procedure GdipDrawHeads(DC: HDC; const Pts: TGpPoints; Fill, Line: TColor; Width: Integer = 1);

implementation

uses
  SdResImage;

type
  TGdiplusStartupInput = record
    GdiplusVersion: Cardinal;
    DebugEventCallback: Pointer;
    SuppressBackgroundThread: BOOL;
    SuppressExternalCodecs: BOOL;
  end;
  TGpRectF = record
    X, Y, Width, Height: Single;
  end;

const
  TextRenderingHintAntiAliasGridFit = 3;
  StringFormatFlagsNoWrap = $1000;
  StringAlignmentCenter = 1;
  StringTrimmingEllipsisCharacter = 3;
  SmoothingModeAntiAlias = 4;
  UnitPixel = 2;

var
  GpLib: HMODULE;
  GpTried: Boolean;
  GpToken: ULONG;
  GdiplusStartup: function(out Token: ULONG; Input: Pointer; Output: Pointer): Integer; stdcall;
  GdiplusShutdown: procedure(Token: ULONG); stdcall;
  GdipGetImageGraphicsContext: function(Image: Pointer; out Graphics: Pointer): Integer; stdcall;
  GdipDeleteGraphics: function(Graphics: Pointer): Integer; stdcall;
  GdipSetTextRenderingHint: function(Graphics: Pointer; Mode: Integer): Integer; stdcall;
  GdipCreateFontFromDC: function(DC: HDC; out Font: Pointer): Integer; stdcall;
  GdipDeleteFont: function(Font: Pointer): Integer; stdcall;
  GdipCreateSolidFill: function(Color: Cardinal; out Brush: Pointer): Integer; stdcall;
  GdipDeleteBrush: function(Brush: Pointer): Integer; stdcall;
  GdipStringFormatGetGenericTypographic: function(out Format: Pointer): Integer; stdcall;
  GdipCloneStringFormat: function(Format: Pointer; out Clone: Pointer): Integer; stdcall;
  GdipSetStringFormatFlags: function(Format: Pointer; Flags: Integer): Integer; stdcall;
  GdipSetStringFormatLineAlign: function(Format: Pointer; Align: Integer): Integer; stdcall;
  GdipSetStringFormatTrimming: function(Format: Pointer; Trimming: Integer): Integer; stdcall;
  GdipDeleteStringFormat: function(Format: Pointer): Integer; stdcall;
  GdipDrawString: function(Graphics: Pointer; S: PWideChar; Length: Integer; Font: Pointer;
    const Layout: TGpRectF; Format: Pointer; Brush: Pointer): Integer; stdcall;
  GdipCreateFromHDC: function(DC: HDC; out Graphics: Pointer): Integer; stdcall;
  GdipSetSmoothingMode: function(Graphics: Pointer; Mode: Integer): Integer; stdcall;
  GdipCreatePen1: function(Color: Cardinal; Width: Single; AUnit: Integer; out Pen: Pointer): Integer; stdcall;
  GdipDeletePen: function(Pen: Pointer): Integer; stdcall;
  GdipFillPolygon: function(Graphics, Brush: Pointer; const Points: TGpPointF; Count, FillMode: Integer): Integer; stdcall;
  GdipDrawPolygon: function(Graphics, Pen: Pointer; const Points: TGpPointF; Count: Integer): Integer; stdcall;
  GdipDrawLines: function(Graphics, Pen: Pointer; const Points: TGpPointF; Count: Integer): Integer; stdcall;

function GdipReady: Boolean;
var
  Input: TGdiplusStartupInput;

  function Get(const Name: string): Pointer;
  begin
    Result := GetProcAddress(GpLib, PChar(Name));
    if Result = nil then GpLib := 0;
  end;

begin
  if not GpTried then
  begin
    GpTried := True;
    GpLib := LoadLibrary('gdiplus.dll');
    if GpLib <> 0 then
    begin
      @GdiplusStartup := Get('GdiplusStartup');
      @GdiplusShutdown := Get('GdiplusShutdown');
      @GdipCreateBitmapFromStream := Get('GdipCreateBitmapFromStream');
      @GdipCreateBitmapFromScan0 := Get('GdipCreateBitmapFromScan0');
      @GdipGetImageWidth := Get('GdipGetImageWidth');
      @GdipGetImageHeight := Get('GdipGetImageHeight');
      @GdipBitmapLockBits := Get('GdipBitmapLockBits');
      @GdipBitmapUnlockBits := Get('GdipBitmapUnlockBits');
      @GdipSaveImageToStream := Get('GdipSaveImageToStream');
      @GdipDisposeImage := Get('GdipDisposeImage');
      @GdipGetImageGraphicsContext := Get('GdipGetImageGraphicsContext');
      @GdipDeleteGraphics := Get('GdipDeleteGraphics');
      @GdipSetTextRenderingHint := Get('GdipSetTextRenderingHint');
      @GdipCreateFontFromDC := Get('GdipCreateFontFromDC');
      @GdipDeleteFont := Get('GdipDeleteFont');
      @GdipCreateSolidFill := Get('GdipCreateSolidFill');
      @GdipDeleteBrush := Get('GdipDeleteBrush');
      @GdipStringFormatGetGenericTypographic := Get('GdipStringFormatGetGenericTypographic');
      @GdipCloneStringFormat := Get('GdipCloneStringFormat');
      @GdipSetStringFormatFlags := Get('GdipSetStringFormatFlags');
      @GdipSetStringFormatLineAlign := Get('GdipSetStringFormatLineAlign');
      @GdipSetStringFormatTrimming := Get('GdipSetStringFormatTrimming');
      @GdipDeleteStringFormat := Get('GdipDeleteStringFormat');
      @GdipDrawString := Get('GdipDrawString');
      @GdipCreateFromHDC := Get('GdipCreateFromHDC');
      @GdipSetSmoothingMode := Get('GdipSetSmoothingMode');
      @GdipCreatePen1 := Get('GdipCreatePen1');
      @GdipDeletePen := Get('GdipDeletePen');
      @GdipFillPolygon := Get('GdipFillPolygon');
      @GdipDrawPolygon := Get('GdipDrawPolygon');
      @GdipDrawLines := Get('GdipDrawLines');
    end;
    if GpLib <> 0 then
    begin
      FillChar(Input, SizeOf(Input), 0);
      Input.GdiplusVersion := 1;
      if GdiplusStartup(GpToken, @Input, nil) <> 0 then GpLib := 0;
    end;
  end;
  Result := GpLib <> 0;
end;

function GdipDrawText(Bits: Pointer; Width, Height: Integer; FontDC: HDC; const S: WideString; Color: TColor;
  const R: TRect): Boolean;
var
  Bmp, G, F, Fmt, Generic, Brush: Pointer;
  Layout: TGpRectF;
begin
  Result := False;
  if not GdipReady or
    (GdipCreateBitmapFromScan0(Width, Height, Width * 4, PixelFormat32bppARGB, Bits, Bmp) <> 0) then Exit;
  try
    if GdipGetImageGraphicsContext(Bmp, G) <> 0 then Exit;
    try
      if GdipCreateFontFromDC(FontDC, F) <> 0 then Exit;
      try
        if GdipCreateSolidFill($FF000000 or RGBOf(Color), Brush) <> 0 then Exit;
        try
          { the generic typographic format: no padding round the text, as GDI lays it out }
          if (GdipStringFormatGetGenericTypographic(Generic) <> 0) or (GdipCloneStringFormat(Generic, Fmt) <> 0) then Exit;
          try
            GdipSetStringFormatFlags(Fmt, StringFormatFlagsNoWrap);
            GdipSetStringFormatLineAlign(Fmt, StringAlignmentCenter);
            GdipSetStringFormatTrimming(Fmt, StringTrimmingEllipsisCharacter);
            GdipSetTextRenderingHint(G, TextRenderingHintAntiAliasGridFit);
            Layout.X := R.Left;
            Layout.Y := R.Top;
            Layout.Width := R.Right - R.Left;
            Layout.Height := R.Bottom - R.Top;
            Result := GdipDrawString(G, PWideChar(S), Length(S), F, Layout, Fmt, Brush) = 0;
          finally
            GdipDeleteStringFormat(Fmt);
          end;
        finally
          GdipDeleteBrush(Brush);
        end;
      finally
        GdipDeleteFont(F);
      end;
    finally
      GdipDeleteGraphics(G);
    end;
  finally
    GdipDisposeImage(Bmp);
  end;
end;

procedure GdipDrawHeads(DC: HDC; const Pts: TGpPoints; Fill, Line: TColor; Width: Integer);
var
  G, Brush, Pen: Pointer;
  Org: TPoint;
  Dev: TGpPoints;
  I, Saved: Integer;
begin
  if (Length(Pts) < 3) or not GdipReady then Exit;
  { the points in the DC's pixels and its origin at 0 while GDI+ draws: nothing left of the origin's to apply }
  Org.X := 0;
  Org.Y := 0;
  LPtoDP(DC, Org, 1);
  SetLength(Dev, Length(Pts));
  for I := 0 to High(Pts) do
  begin
    Dev[I].X := Pts[I].X + Org.X;
    Dev[I].Y := Pts[I].Y + Org.Y;
  end;
  Saved := SaveDC(DC);
  try
    SetWindowOrgEx(DC, 0, 0, nil);
    SetViewportOrgEx(DC, 0, 0, nil);
    if GdipCreateFromHDC(DC, G) <> 0 then Exit;
    Brush := nil;
    Pen := nil;
    try
      GdipSetSmoothingMode(G, SmoothingModeAntiAlias);
      if GdipCreatePen1($FF000000 or RGBOf(Line), Width, UnitPixel, Pen) <> 0 then Exit;
      if (Fill <> clNone) and (GdipCreateSolidFill($FF000000 or RGBOf(Fill), Brush) <> 0) then Exit;
      for I := 0 to Length(Dev) div 3 - 1 do
        if Brush = nil then GdipDrawLines(G, Pen, Dev[3 * I], 3)
        else
        begin
          GdipFillPolygon(G, Brush, Dev[3 * I], 3, 0);
          GdipDrawPolygon(G, Pen, Dev[3 * I], 3);
        end;
    finally
      if Pen <> nil then GdipDeletePen(Pen);
      if Brush <> nil then GdipDeleteBrush(Brush);
      GdipDeleteGraphics(G);
    end;
  finally
    RestoreDC(DC, Saved);
  end;
end;

initialization

finalization
  if (GpLib <> 0) and (GpToken <> 0) then GdiplusShutdown(GpToken);

end.
