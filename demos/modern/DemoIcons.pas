{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit DemoIcons;

{ The demo's icons: Windows' stock icons (ShellAPI.SHGetStockIconInfo), which Windows draws for each
  size - SHDefExtractIcon gives one at any size, made from the nearest one Windows has.

  They go into an image collection (ImageCollection.TImageCollection), and the form's image lists
  (VirtualImageList.TVirtualImageList) are made from it:
  - AddIcons(Icons, [16, 20, 24, 32]) gives each icon at four sizes. At 100, 125, 150 and 200 % its
    lists show the size drawn for that scale; at any other they shrink the next larger size.
  - AddIcons(SmallIcons, [16]) gives only the 16 x 16 ones, so above 100 % they are enlarged, which
    blurs them.
  The Display page shows both side by side: compare them at 125 % or 150 %.

  Pictures of your own need no code at all: double-click a TImageCollection in the form designer and
  add the files. }

interface

uses
  Windows, ShellAPI, Classes, Graphics, ImageCollection;

const
  { the icons, in the order of the collection }
  icoRefresh = 0;
  icoFloat = 1;
  icoClear = 2;
  icoDisplay = 3;       // the five areas of the sidebar follow, in its order
  icoUnicode = 4;
  icoDialogs = 5;
  icoLook = 6;
  icoSystem = 7;

{ Gives Collection the icons, each drawn at every one of Sizes (in pixels). }
procedure AddIcons(Collection: TImageCollection; const Sizes: array of Integer);

implementation

type
  TStockIcon = record
    Name: string;       // its name in the collection
    Id: Integer;        // Windows' number of it
  end;

const
  { in the order above }
  StockIcons: array[icoRefresh..icoSystem] of TStockIcon = (
    (Name: 'refresh'; Id: SIID_FIND), (Name: 'float'; Id: SIID_APPLICATION),
    (Name: 'clear'; Id: SIID_DELETE), (Name: 'display'; Id: SIID_DESKTOPPC),
    (Name: 'unicode'; Id: SIID_DOCASSOC), (Name: 'dialogs'; Id: SIID_INFO),
    (Name: 'look'; Id: SIID_IMAGEFILES), (Name: 'system'; Id: SIID_SOFTWARE));

{ Stock icon Id at Size x Size pixels: a 32-bit bitmap, transparent around the icon. }
function MakeIcon(Id, Size: Integer): TBitmap;
var
  Info: TSHStockIconInfo;
  Icon: HICON;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.Width := Size;
  Result.Height := Size;
  Result.Canvas.Brush.Color := clBlack;    // every byte 0: transparent
  Result.Canvas.FillRect(Rect(0, 0, Size, Size));
  { where Windows keeps the stock icon, then the icon from there at this size }
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  Icon := 0;
  if Succeeded(SHGetStockIconInfo(Id, SHGSI_ICONLOCATION, Info)) and
    Succeeded(SHDefExtractIconW(Info.szPath, Info.iIcon, 0, @Icon, nil, Size)) and (Icon <> 0) then
  begin
    DrawIconEx(Result.Canvas.Handle, 0, 0, Icon, Size, Size, 0, 0, DI_NORMAL);
    DestroyIcon(Icon);
  end;
end;

procedure AddIcons(Collection: TImageCollection; const Sizes: array of Integer);
var
  I, J: Integer;
  Icon: TBitmap;
begin
  { the image lists are made once, at EndUpdate }
  Collection.Images.BeginUpdate;
  try
    for I := Low(StockIcons) to High(StockIcons) do
      for J := Low(Sizes) to High(Sizes) do
      begin
        Icon := MakeIcon(StockIcons[I].Id, Sizes[J]);
        try
          { the image of that name, added when it is new, gets one more size }
          Collection.Images.Need(StockIcons[I].Name).PutGraphic(Icon);
        finally
          Icon.Free;
        end;
      end;
  finally
    Collection.Images.EndUpdate;
  end;
end;

end.
