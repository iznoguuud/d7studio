{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/iznoguuud/d7studio                }
{                                                          }
{**********************************************************}

unit SdDiagram;

{ D7 Studio - the Diagram tab of a Pascal page, beside Code and Design: boxes in layers, each below
  the boxes it links to, joined by lines that end in an arrow head at those. A box has a head (an
  icon, its name, the box that opens and closes it) and, while it is open, its members in
  compartments; a box of something outside (Foreign) is its name alone, in grey. A layer that is
  wider than the view goes on in a row below; every box starts closed. Boxes may be put in groups: in
  the layers each group is a frame of its own (a cluster laid out in layers inside), the lines between
  two groups one line with their count; around one box, the hub, each group is a band above or below it
  and the lines a tree through a trunk under the hub's middle; or the boxes stand as a matrix - a row and
  a column per box, a cell per link (TSdDiagramLayout). Zoom: the diagram is laid out again for the zoom
  (font, sizes and gaps scaled, lines 1 px) - the rows wrap at the window's width, so zoomed out a row
  holds more boxes, zoomed in fewer. Three pictures are built on it: the unit's classes, interfaces and
  records (ShowStructure: TCodeInsight.GetStructure's - a line to the ancestor and, dashed, to the
  interfaces a class implements, ending in a hollow triangle, UML's -, with the classes of the project's other
  units linked to them - by their fields' and properties' types too, a line with an open arrow head, and dashed those their code names), the units' uses (ShowUnits:
  SdUnitGraph's - a line to each unit a unit uses, dashed through the implementation's clause, in red
  through a circular reference, ending in an open arrow head; a unit's own in bands around it) and the
  same as a matrix (ShowMatrix). All build their boxes through BeginBoxes ... EndBoxes. A double click or
  Enter on a box or a member goes to its declaration (OnGoto). A small picture of the whole diagram in
  the view's corner (Minimap) shows the part in the window and scrolls it. Painted in one pass into a
  buffer, never erased. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, SdUI, SdCodeInsight, SdIcons, SdZoom, SdUnitGraph;

type
  { where a box or member is declared: FileName ('' the page's own file), Line, Col (1-based) }
  TSdDiagramGotoEvent = procedure(Sender: TObject; const FileName: string; Line, Col: Integer) of object;
  { the head of the lines at the boxes they link to: UML's hollow triangle (inheritance), an open
    arrow head (a dependency) }
  TSdDiagramArrow = (daTriangle, daArrow);
  { how the boxes are laid out: in layers below the boxes they link to (their groups as frames, each laid
    out in layers inside); in bands around one box, the hub - each group a band above or below it, the
    lines a tree through a trunk under the hub's middle; as a matrix - a row per box and a column per box,
    a cell where the row's box links to the column's }
  TSdDiagramLayout = (dlLayers, dlBands, dlMatrix);
  { the Diagram tab's pictures: the unit's classes, the units' uses as lines, the units' uses as a matrix }
  TSdDiagramMode = (dmClasses, dmUnits, dmMatrix);
  { the units' pictures' options: Delphi's units shown (in one box), the units in frames by their folder,
    the lines that other lines already imply hidden, the small picture in the corner (every picture); the classes'
    picture's: the classes of other units linked to the unit's (doForeign: Delphi's among them, in one box) }
  TSdDiagramOption = (doForeign, doFolders, doHideIndirect, doMinimap, doLinked);
  TSdDiagramOptions = set of TSdDiagramOption;

const
  DefaultDiagramOptions = [doForeign, doFolders, doMinimap];
  { their keys in the settings ([Layout]) }
  DiagramOptionKeys: array[TSdDiagramOption] of string = ('DiagramDelphiUnits', 'DiagramFolders',
    'DiagramHideIndirect', 'DiagramMinimap', 'DiagramLinkedClasses');

type

  TSdDiagramView = class(TSdScrollControl, ISdZoomView)
  private
    FBoxes: TList;            // TDiagramBox (owned), in the order they were added
    FOrder: TList;            // the boxes as laid out: by layer, then left to right (the keyboard's order)
    FGroups: TList;           // TDiagramGroup (owned), in the order they were added
    FGroupLinks: TList;       // TDiagramGroupLink (owned): dlLayers' lines between two groups (Arrange)
    FLayout: TSdDiagramLayout;
    FHub: TObject;            // dlBands: the box the bands are around; dlMatrix: the page's unit's (its row in bold)
    FHideIndirect: Boolean;   // a line whose ends other lines join as well is drawn only for the chosen box
    FCell, FNumW, FHeadW: Integer;   // dlMatrix: a cell's size, the numbers' width, the rows' heads' width
    FEmptyText: string;       // what an empty diagram says ('': nothing)
    FArrow: TSdDiagramArrow;
    FNear: Boolean;           // each box as near above those that link to it as it can be (LowerBases)
    FLanes: Boolean;          // lines up and along, round the boxes through lanes (else straight, behind them)
    FMinimap: Boolean;        // the small picture in the corner while the diagram is larger than the window
    FMiniR: TRect;            // ... where it was painted last (client; empty: not shown)
    FMiniScale: Double;       // ... its size to the diagram's
    FMiniDrag: Boolean;       // the left button pressed on it: the window follows the pointer
    FSelCol: TObject;         // dlMatrix: the column of the chosen cell (nil: the row's box alone)
    FSize: TPoint;            // the diagram's extent (at the zoom)
    FSel: TObject;            // the selected box (TDiagramBox), nil none
    FSelMember: Integer;      // ... its member, -1 the box itself
    FPrevSel: TObject;        // the box selected before a click chose another one (LinkPair)
    FKeepView: Boolean;       // BeginBoxes ... EndBoxes: what was shown stays
    FKeepOpen: TStringList;   // ... the open boxes' names
    FKeepBox, FKeepMember: string;   // ... the selection's
    FKeepCol: string;         // ... the matrix's column chosen
    FZoom: Integer;           // percent
    FWheelZoom: Integer;      // parts of wheel notches with the zoom key (UIWheelSteps)
    FCursors: TSdZoomCursors; // the pointer at the zoom
    FFitting: Boolean;        // ZoomFit tries zooms: the pointer is chosen once, at its end
    FFont, FBoldFont: TFont;  // Font at the zoom
    FIcon: Integer;           // the icons' size at the zoom
    FRowH, FHeadH: Integer;
    FLayoutWidth: Integer;    // the window width the boxes were laid out for
    FMaxLayer: Integer;       // the boxes' last layer (Measure)
    FTopSpace: Integer;       // the height of the controls aligned at the top (TopBarsHeight)
    FIconCache: array[TSdIcon] of HICON;   // PaintIcon at a zoom: IconList's icons made once (0: not yet)
    FIconCacheList: THandle;               // ... while IconList has this handle
    FPaintBuf: TBitmap;       // Paint draws on it (UIBufferDC), then copies the client to the screen
    FOnGoto: TSdDiagramGotoEvent;
    function S(V: Integer): Integer;
    function ExpandSize: Integer;
    procedure ClearBoxes;
    procedure NumberBoxes;
    procedure Layout;
    procedure Measure;
    procedure LowerBases(MaxLayer: Integer);
    procedure Arrange;
    procedure FreeIconCache;
    procedure LayoutKeeping(Box: TObject; const At: TPoint; OldZoom: Integer);
    function BoxNear(const P: TPoint): TObject;
    function Middle: TPoint;
    function Place(WrapRight, MaxLayer: Integer): Integer;
    function Route(Rows: Integer): Integer;
    procedure LinkGroups;
    procedure PlaceClusters(WrapRight: Integer);
    procedure PlaceBands(WrapRight: Integer);
    procedure PlaceMatrix;
    procedure HideIndirectLinks;
    procedure SpreadLinkEnds;
    function LinkAlways(Box: TObject; K: Integer): Boolean;
    procedure SetZoom(Value: Integer; const Anchor: TPoint);
    procedure StepZoom(Delta: Integer; const Anchor: TPoint);
    procedure SetOpen(Box: TObject; Value: Boolean);
    procedure ScrollBy(DX, DY: Integer);
    procedure HitTest(X, Y: Integer; out Box: TObject; out Member: Integer; out OnButton: Boolean;
      out Col: TObject);
    function MatrixHeadBottom: Integer;
    function MatrixHeadRight: Integer;
    function MatrixRowAt(Y: Integer): TObject;
    function MatrixColAt(X: Integer): TObject;
    function UseMember(Row, Col: TObject): Integer;
    procedure Select(Box: TObject; Member: Integer; Col: TObject = nil);
    procedure MakeVisible;
    procedure GotoSelected;
    procedure MoveSelection(Delta: Integer);
    procedure MoveColumn(Delta: Integer);
    function ButtonRect(Box: TObject): TRect;
    function LinkEnd(Base: TObject; Open: Boolean): Integer;
    function LinkX(Base: TObject; Open: Boolean): Integer;
    procedure PaintIcon(DC: HDC; Icon: TSdIcon; X, Y: Integer);
    procedure PaintBox(DC: HDC; Box: TObject);
    procedure PaintLinks(DC: HDC; Pass: Integer; const View: TRect);
    procedure PaintGroups(DC: HDC; const View: TRect; Heads: Boolean);
    procedure PaintGroupLinks(DC: HDC; const View: TRect);
    procedure PaintMatrix(DC: HDC; CW, CH: Integer);
    function MiniRect(CW, CH: Integer; out Scale: Double): TRect;
    procedure PaintMinimap(DC: HDC; CW, CH: Integer);
    procedure MiniScroll(X, Y: Integer);
    procedure MiniCancel(Sender: TObject);
    procedure SetMinimap(Value: Boolean);
    function TopBarsHeight: Integer;
    procedure PaintControlsGround(DC: HDC);
    procedure WMGetDlgCode(var Message: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMLButtonDblClk(var Message: TWMLButtonDblClk); message WM_LBUTTONDBLCLK;
    procedure WMSetFocus(var Message: TWMSetFocus); message WM_SETFOCUS;
    procedure WMKillFocus(var Message: TWMKillFocus); message WM_KILLFOCUS;
    procedure WMSetCursor(var Message: TWMSetCursor); message WM_SETCURSOR;
    procedure CMFontChanged(var Message: TMessage); message CM_FONTCHANGED;
    procedure PointerAgain;
  protected
    function ContentSize: TPoint; override;      // FSize
    function LineSize: Integer; override;        // a row
    procedure EraseGround(DC: HDC); override;
    procedure CreateParams(var Params: TCreateParams); override;
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The boxes made anew: BeginBoxes, then AddBox for each (its index the result), AddMember to its
      compartments (0, 1, 2 from the top; a box's members in the order of their compartments), AddLink
      from a box to each it links to (the line's arrow head at Base; Dashed, Marked - in red), and
      EndBoxes lays them out. KeepView: the same picture again - the open boxes, the selection (by
      their names), the zoom and the scroll positions stay; else it starts closed at 100 %, at the top.
      Lanes: the lines run up and along, a line to a base further up than the row above round the boxes
      through a lane at the left edge (few, long lines: a class hierarchy); else each goes straight from
      its box to its base, behind the boxes it passes (many: the units' uses). The chosen box's lines are
      drawn over the others, in the selection's colour. ALayout: TSdDiagramLayout; AddGroup makes a group
      (a frame, a band - Below: under the hub -, rows of the matrix) for AddBox's Group, SetHub the box
      the bands are around (the matrix: the row in bold). A Bundle box stands for several things, its
      members (Delphi's units); a Quiet link is drawn only while one of its boxes is chosen; an Open one has
      the open arrow head whatever Arrow says }
    procedure BeginBoxes(KeepView: Boolean; Arrow: TSdDiagramArrow; Lanes: Boolean; const EmptyText: string;
      ALayout: TSdDiagramLayout = dlLayers);
    function AddGroup(const ACaption: string; Below: Boolean = False): Integer;
    function AddBox(const AName, AKind: string; AIcon: TSdIcon; Foreign: Boolean; const AFileName: string;
      Line, Col: Integer; Marked: Boolean = False; Group: Integer = -1; Bundle: Boolean = False): Integer;
    procedure AddMember(Box: Integer; Compartment: Integer; const ACaption, APlain: string; AIcon: TSdIcon;
      const AFileName: string; Line, Col: Integer);
    procedure AddLink(Box, Base: Integer; Dashed: Boolean; Marked: Boolean = False; Quiet: Boolean = False;
      Open: Boolean = False);
    procedure SetHub(Box: Integer);
    procedure EndBoxes;
    { the unit's classes, interfaces and records (TCodeInsight.GetStructure; the caller keeps it). Links - the unit
      in a class model with its members' types (TCodeInsight.Browse's TypesOf; the caller keeps it): also the classes
      of the units with InProject linked to them - their ancestors, further up too, the interfaces they implement,
      their direct descendants, the types of their fields and properties, dashed those their code names -, and with WithDelphi the other units'
      classes such members and code name, in one box }
    procedure ShowStructure(Root: TCIStructNode; const AUnitName: string; KeepView: Boolean;
      Links: TCIBrowseUnit = nil; WithDelphi: Boolean = False);
    { the units' uses (SdUnitGraph): a project's file (Focus.IsProject) - every unit of the project
      and the units it uses, in layers (doFolders: in frames by folder; doHideIndirect: a line other
      lines imply drawn only for the chosen box); a unit - Focus, the units it uses and those that use
      it, in bands around it. doForeign: the units the graph does not follow (Delphi's) in one box of
      their names, else left out }
    procedure ShowUnits(Graph: TUnitGraph; Focus: TUnitNode; Options: TSdDiagramOptions; KeepView: Boolean);
    { the same uses as a matrix (a dependency structure matrix): every unit the project reaches, a row and
      a column each, a cell where the row's unit uses the column's - the used units first, so that the
      cells lie left of the diagonal but for circular references; Focus's row in bold and chosen first }
    procedure ShowMatrix(Graph: TUnitGraph; Focus: TUnitNode; Options: TSdDiagramOptions; KeepView: Boolean);
    { the two boxes a command about a link of the box clicked last asks for: that box and the member
      chosen in it (its plain text); a matrix's cell - its row and its column; else the box chosen before
      it and that box. False: none }
    function LinkPair(out FromName, ToName: string): Boolean;
    { the Diagram tab's tool bar (the main form's actions): every box open or closed; a step of
      the zoom, the view's middle staying where it is; Reset - 100 %, every box closed, the top }
    procedure ExpandAll(Value: Boolean);
    procedure ZoomIn;
    procedure ZoomOut;
    procedure ResetView;
    function CanExpand: Boolean;      // a closed box has members
    function CanCollapse: Boolean;    // a box is open
    function CanZoomIn: Boolean;
    function CanZoomOut: Boolean;
    { ISdZoomView: the zoom bar, View | Zoom; steps of 5 % (SdZoom), Fit the whole diagram in view }
    function ZoomPercent: Integer;
    function CanZoom(Delta: Integer): Boolean;
    procedure ZoomStep(Delta: Integer; AtPoint: Boolean; const At: TPoint);
    procedure ZoomTo(Percent: Integer);
    function CanZoomFit: Boolean;
    procedure ZoomFit;
    { test mode: count|selected|scroll x,y|size w x h|zoom|open boxes; Boxes: one line per box,
      name|kind|open|left,top,right,bottom (client)|its box's middle x,y|links (~ dashed, ! marked, > a member's type, ~> one the code names)|member@top,...; }
    function StateText: string;
    procedure BoxesText(List: TStrings);
    property Zoom: Integer read FZoom;
    property DiagramLayout: TSdDiagramLayout read FLayout;
    property Minimap: Boolean read FMinimap write SetMinimap;
    property PopupMenu;
    property OnGoto: TSdDiagramGotoEvent read FOnGoto write FOnGoto;
  end;

implementation

uses
  Math, CommCtrl, SdCodeExplorer, SdProject, SdHash, SdGdip;

const
  { the sizes at 100 % (S scales them) }
  Margin = 16;                // around the diagram
  ColGap = 24;                // between two boxes of a row
  RowGap = 60;                // between two rows: the lines run there
  BusTop = 8;                 // the first line above a row ...
  BusStep = 5;                // ... and the next ones (one per base the row's boxes have)
  BusCount = 5;
  BelowTop = 6;               // the first line below a row, under the arrow heads ...
  BelowCount = 3;             // ... and the next ones, BusStep apart
  LaneStep = 6;               // the lanes at the left edge, for lines that pass rows
  LaneGap = 6;                // between the last lane and the boxes
  MinBoxWidth = 120;
  MaxBoxWidth = 420;
  Pad = 6;                    // the text's distance from a box's edge
  IconGap = 4;                // between an icon and its text
  CompPad = 3;                // above and below the rows of a compartment
  ArrowLen = 8;               // the arrow head at a base's box
  ArrowHalf = 5;              // ... to either side
  BoxSize = 9;                // the box that opens and closes a box
  DashOn = 4;                 // the dashes of a dashed line (1 px at every zoom)
  DashOff = 3;
  FadePercent = 30;           // the other lines' colour while a box is chosen (straight lines: many of them)
  MinZoom = 5;                // SdZoom's steps of 5 %; a fitted zoom may lie between them
  MaxZoom = 400;
  { dlBands }
  TrunkGap = 24;              // between a row's two halves: the trunk runs in its middle
  BandRowGap = 14;            // under a row's line, to the next row
  BandGap = 10;               // more between two bands, and around the hub
  CaptionGap = 4;             // under a band's caption
  { dlLayers with groups }
  ClusterPad = 10;            // inside a group's frame
  ClusterGap = 40;            // between two groups' frames
  { the small picture in the corner, in multiples of the font's height (not zoomed) }
  MiniWidth = 16;
  MiniHeight = 11;
  MiniMargin = 10;            // from the client's edges (pixels)

type
  TDiagramControl = class(TControl);    // its protected Color

  { the line from a box to one of its bases (TSdDiagramView.Route; dlBands: Pts) }
  TRoute = record
    Bus: Integer;             // the y of its stretch above the box's row
    Long: Boolean;            // the base is not in the row just above: through a lane
    Lane: Integer;            // ... the lane's x
    Below: Integer;           // ... the y of its stretch below the base's row
    Pts: array of TPoint;     // dlBands: the line's corners, the last at the arrow head's tip (none: straight)
  end;

  TIntArray = array of Integer;

  { boxes that belong together: a frame in the layers, a band, rows of the matrix }
  TDiagramGroup = class
  public
    Caption: string;
    Below: Boolean;           // dlBands: under the hub
    Boxes: TList;             // its boxes in the order they were added
    Bases: TList;             // the groups its boxes link to (LinkGroups)
    Layer: Integer;           // by its links to other groups; -1 not known yet, -2 being found
    Seq: Integer;             // the order it was added in
    R: TRect;                 // its frame (dlLayers), its caption's line (dlBands, dlMatrix)
    constructor Create;
    destructor Destroy; override;
  end;

  { the lines from the boxes of one group to those of another, drawn as one (dlLayers with groups) }
  TDiagramGroupLink = class
  public
    From, Dest: TDiagramGroup;
    Count: Integer;           // the lines it stands for
    Dashed: Boolean;          // all of them dashed
    Marked: Boolean;          // one of them marked
    Hidden: Boolean;          // FHideIndirect: other group lines join its groups as well
    SP, TP: TPoint;           // its ends on the two frames (SpreadLinkEnds)
  end;

  TDiagramMember = class
  public
    Caption, Plain: string;
    Icon: TSdIcon;
    Comp: Integer;            // its compartment
    FileName: string;         // where it is declared ('': the page's file)
    Line, Col: Integer;
    Top: Integer;             // relative to its box
  end;

  TDiagramBox = class
  public
    Name: string;
    Kind: string;             // what it is, for the tests' text
    Icon: TSdIcon;
    Foreign: Boolean;         // of something outside: its name alone, in grey
    Marked: Boolean;          // its border in red
    FileName: string;         // where it is declared ('': the page's file)
    Line, Col: Integer;
    Open: Boolean;            // its members are shown
    BaseBoxes: TList;         // the boxes it links to, in the order of AddLink
    Dashed, LinkMarked: array of Boolean;   // ... each line's look
    Quiet: array of Boolean;  // ... drawn only while one of its boxes is chosen
    OpenHead: array of Boolean;   // ... ends in an open arrow head, not a triangle
    Derived: Boolean;         // a line ends at it in a triangle: the open heads beside that
    Outside: Boolean;         // a class of another unit: its name not in bold
    Hidden: array of Boolean; // ... other lines join its boxes as well (FHideIndirect): drawn the same way
    Routes: array of TRoute;  // ... the line to each of them
    Group: TDiagramGroup;     // nil none
    Bundle: Boolean;          // it stands for several things, its members
    Index: Integer;           // its place in FBoxes (HideIndirectLinks)
    Bus: Integer;             // dlBands: the y of the line of its row
    Num: Integer;             // dlMatrix: its row's and its column's number (1 the first)
    ColX: Integer;            // ... its column's left edge
    Row: Integer;             // the row it stands in
    Members: TList;           // TDiagramMember (owned)
    Seps: array of Integer;   // the lines above the compartments, relative to the box
    Layer: Integer;           // -1 not known yet, -2 being found (a cycle)
    Seq: Integer;             // the order of first appearance
    Want: Integer;            // the left edge it would like: centred under its bases
    R: TRect;                 // in the diagram's coordinates
    constructor Create;
    destructor Destroy; override;
    function HasButton: Boolean;
    function Shown: Boolean;  // its members are in view
    function Center: Integer;
  end;

constructor TDiagramBox.Create;
begin
  inherited Create;
  BaseBoxes := TList.Create;
  Members := TList.Create;
  Layer := -1;
end;

destructor TDiagramBox.Destroy;
var
  I: Integer;
begin
  for I := 0 to Members.Count - 1 do TObject(Members[I]).Free;
  Members.Free;
  BaseBoxes.Free;
  inherited;
end;

function TDiagramBox.HasButton: Boolean;
begin
  Result := not Foreign and (Members.Count > 0);
end;

function TDiagramBox.Shown: Boolean;
begin
  Result := Open and (Members.Count > 0);
end;

function TDiagramBox.Center: Integer;
begin
  Result := (R.Left + R.Right) div 2;
end;

function LayerOf(B: TDiagramBox): Integer;
var
  I: Integer;
begin
  if B.Layer = -2 then
  begin
    Result := 0;
    Exit;
  end;
  if B.Layer < 0 then
  begin
    B.Layer := -2;
    Result := 0;
    for I := 0 to B.BaseBoxes.Count - 1 do
      Result := Max(Result, LayerOf(TDiagramBox(B.BaseBoxes[I])) + 1);
    B.Layer := Result;
  end;
  Result := B.Layer;
end;

function CompareWant(A, B: Pointer): Integer;
begin
  Result := TDiagramBox(A).Want - TDiagramBox(B).Want;
  if Result = 0 then Result := TDiagramBox(A).Seq - TDiagramBox(B).Seq;
end;

{ by layer, then in the order they first appear (a group's boxes in its frame) }
function CompareLayer(A, B: Pointer): Integer;
begin
  Result := TDiagramBox(A).Layer - TDiagramBox(B).Layer;
  if Result = 0 then Result := TDiagramBox(A).Seq - TDiagramBox(B).Seq;
end;

{ by layer, then by name (a matrix's rows) }
function CompareLayerName(A, B: Pointer): Integer;
begin
  Result := TDiagramBox(A).Layer - TDiagramBox(B).Layer;
  if Result = 0 then Result := AnsiCompareText(TDiagramBox(A).Name, TDiagramBox(B).Name);
end;

constructor TDiagramGroup.Create;
begin
  inherited Create;
  Boxes := TList.Create;
  Bases := TList.Create;
  Layer := -1;
end;

destructor TDiagramGroup.Destroy;
begin
  Bases.Free;
  Boxes.Free;
  inherited;
end;

{ a group's layer by the groups its boxes link to (LayerOf's way, a cycle cut where it closes) }
function GroupLayerOf(G: TDiagramGroup): Integer;
var
  I: Integer;
begin
  if G.Layer = -2 then
  begin
    Result := 0;
    Exit;
  end;
  if G.Layer < 0 then
  begin
    G.Layer := -2;
    Result := 0;
    for I := 0 to G.Bases.Count - 1 do
      Result := Max(Result, GroupLayerOf(TDiagramGroup(G.Bases[I])) + 1);
    G.Layer := Result;
  end;
  Result := G.Layer;
end;

{ a group's title: its caption and how many boxes it holds }
function GroupTitle(G: TDiagramGroup): string;
begin
  Result := Format('%s (%d)', [G.Caption, G.Boxes.Count]);
end;

{ by place: by top, then by left (the keyboard's order of the frames and of a frame's boxes) }
function ComparePlace(const A, B: TRect): Integer;
begin
  Result := A.Top - B.Top;
  if Result = 0 then Result := A.Left - B.Left;
end;

function CompareGroupPlace(A, B: Pointer): Integer;
begin
  Result := ComparePlace(TDiagramGroup(A).R, TDiagramGroup(B).R);
end;

function CompareBoxPlace(A, B: Pointer): Integer;
begin
  Result := ComparePlace(TDiagramBox(A).R, TDiagramBox(B).R);
end;

function CompareGroupLayer(A, B: Pointer): Integer;
begin
  Result := TDiagramGroup(A).Layer - TDiagramGroup(B).Layer;
  if Result = 0 then Result := TDiagramGroup(A).Seq - TDiagramGroup(B).Seq;
end;

{ the links (From[E] to Dest[E], nodes 0 .. Nodes - 1) that the others imply, Hidden: taken one by one, a
  link is hidden when its From still reaches its Dest through the links not hidden - so what reaches what
  stays as it was (a transitive reduction; a link hidden before stays hidden and is no way) }
procedure HideImpliedLinks(Nodes: Integer; const From, Dest: TIntArray; var Hidden: array of Boolean);
var
  Adj: array of TIntArray;
  Seen, Stack: TIntArray;
  E, F, I, V, Top, Stamp: Integer;
  Found: Boolean;
begin
  SetLength(Adj, Nodes);
  for E := 0 to High(From) do
  begin
    SetLength(Adj[From[E]], Length(Adj[From[E]]) + 1);
    Adj[From[E]][High(Adj[From[E]])] := E;
  end;
  SetLength(Seen, Nodes);
  SetLength(Stack, Nodes + 1);
  Stamp := 0;
  for E := 0 to High(From) do
  begin
    if Hidden[E] then Continue;
    Hidden[E] := True;
    Inc(Stamp);
    Top := 0;
    Stack[0] := From[E];
    Seen[From[E]] := Stamp;
    Found := False;
    while (Top >= 0) and not Found do
    begin
      V := Stack[Top];
      Dec(Top);
      for I := 0 to High(Adj[V]) do
      begin
        F := Adj[V][I];
        if Hidden[F] then Continue;
        if Dest[F] = Dest[E] then
        begin
          Found := True;
          Break;
        end;
        if Seen[Dest[F]] <> Stamp then
        begin
          Seen[Dest[F]] := Stamp;
          Inc(Top);
          Stack[Top] := Dest[F];
        end;
      end;
    end;
    if not Found then Hidden[E] := False;
  end;
end;

{ a straight line from box A to box B between their sides that face each other: A's top to B's bottom, A's
  bottom to B's top a quarter of the boxes right of their middles for B below (apart from the lines up
  between them), side to side in a row }
procedure FacingEnds(const A, B: TRect; out S, T: TPoint);
begin
  S.X := (A.Left + A.Right) div 2;
  T.X := (B.Left + B.Right) div 2;
  if B.Bottom <= A.Top then
  begin
    S.Y := A.Top - 1;
    T.Y := B.Bottom;
  end
  else if B.Top >= A.Bottom then
  begin
    Inc(S.X, (A.Right - A.Left) div 4);
    Inc(T.X, (B.Right - B.Left) div 4);
    S.Y := A.Bottom;
    T.Y := B.Top - 1;
  end
  else
  begin
    S.Y := (A.Top + A.Bottom) div 2;
    T.Y := (B.Top + B.Bottom) div 2;
    if B.Left >= A.Right then
    begin
      S.X := A.Right;
      T.X := B.Left - 1;
    end
    else
    begin
      S.X := A.Left - 1;
      T.X := B.Right;
    end;
  end;
end;

type
  { the ends of straight lines on the sides of the boxes (or frames) they join, spread along each side in the
    order of where the lines' other ends lie - so that the lines at a side do not meet in one point }
  TLinkEnds = class
  private
    FOwner, FSide, FOther, FOrder: TIntArray;
    FRect: array of TRect;
    FCount: Integer;
    function Compare(I, J: Integer): Integer;
    procedure Swap(I, J: Integer);
  public
    Pt: array of TPoint;
    { an end at P on Owner's side of R (FacingEnds' point), the line's other end at Other; its index }
    function Add(Owner: Integer; const R: TRect; const P, Other: TPoint): Integer;
    { each side's ends spread evenly along it }
    procedure Spread;
  end;

function TLinkEnds.Add(Owner: Integer; const R: TRect; const P, Other: TPoint): Integer;
begin
  if FCount = Length(Pt) then
  begin
    SetLength(Pt, 2 * FCount + 16);
    SetLength(FOwner, Length(Pt));
    SetLength(FSide, Length(Pt));
    SetLength(FOther, Length(Pt));
    SetLength(FRect, Length(Pt));
  end;
  Result := FCount;
  Inc(FCount);
  Pt[Result] := P;
  FOwner[Result] := Owner;
  FRect[Result] := R;
  { 0 the top, 1 the bottom, 2 the left, 3 the right; along the top and bottom by x, along a side by y }
  if P.Y < R.Top then FSide[Result] := 0
  else if P.Y >= R.Bottom then FSide[Result] := 1
  else if P.X >= R.Right then FSide[Result] := 3
  else FSide[Result] := 2;
  if FSide[Result] < 2 then FOther[Result] := Other.X else FOther[Result] := Other.Y;
end;

function TLinkEnds.Compare(I, J: Integer): Integer;
begin
  I := FOrder[I];
  J := FOrder[J];
  Result := FOwner[I] - FOwner[J];
  if Result = 0 then Result := FSide[I] - FSide[J];
  if Result = 0 then Result := FOther[I] - FOther[J];
  if Result = 0 then Result := I - J;
end;

procedure TLinkEnds.Swap(I, J: Integer);
var
  T: Integer;
begin
  T := FOrder[I];
  FOrder[I] := FOrder[J];
  FOrder[J] := T;
end;

procedure TLinkEnds.Spread;
var
  I, J, K, N, E: Integer;
begin
  SetLength(FOrder, FCount);
  for I := 0 to FCount - 1 do FOrder[I] := I;
  QuickSort(0, FCount - 1, Compare, Swap);
  I := 0;
  while I < FCount do
  begin
    J := I;
    while (J + 1 < FCount) and (FOwner[FOrder[J + 1]] = FOwner[FOrder[I]]) and
      (FSide[FOrder[J + 1]] = FSide[FOrder[I]]) do Inc(J);
    N := J - I + 1;
    for K := I to J do
    begin
      E := FOrder[K];
      with FRect[E] do
        if FSide[E] < 2 then Pt[E].X := Left + (Right - Left) * (K - I + 1) div (N + 1)
        else Pt[E].Y := Top + (Bottom - Top) * (K - I + 1) div (N + 1);
    end;
    I := J + 1;
  end;
end;

{ an arrow head added to Heads (GdipDrawHeads' points), its tip at Tip along the line from From: its two
  other corners Len back towards From and Half out to either side, all of it Back pixels before Tip; none
  when the line has no length }
procedure AddHead(const From, Tip: TPoint; Len, Half, Back: Integer; var Heads: TGpPoints);
var
  DX, DY, D: Double;
  N: Integer;
begin
  DX := From.X - Tip.X;
  DY := From.Y - Tip.Y;
  D := Sqrt(DX * DX + DY * DY);
  if D < 1 then Exit;
  DX := DX / D;
  DY := DY / D;
  N := Length(Heads);
  SetLength(Heads, N + 3);
  Inc(Len, Back);
  Heads[N].X := Tip.X + DX * Len - DY * Half;
  Heads[N].Y := Tip.Y + DY * Len + DX * Half;
  Heads[N + 1].X := Tip.X + DX * Back;
  Heads[N + 1].Y := Tip.Y + DY * Back;
  Heads[N + 2].X := Tip.X + DX * Len + DY * Half;
  Heads[N + 2].Y := Tip.Y + DY * Len - DX * Half;
end;

{ a class member's compartment: 0 fields, 1 methods, 2 properties }
function Compartment(Kind: TCIKind): Integer;
begin
  case Kind of
    ckProcedure, ckFunction, ckConstructor, ckDestructor: Result := 1;
    ckProperty: Result := 2;
  else
    Result := 0;
  end;
end;

function KindName(Kind: TCIKind): string;
begin
  case Kind of
    ckClass: Result := 'class';
    ckInterface: Result := 'interface';
    ckRecord: Result := 'record';
  else
    Result := 'other';
  end;
end;

{ a line along x (Vertical: along y) from A to B (either order), dashed or not - the dashes where the
  coordinates put them, so that dashed lines over one another (a trunk, a row's line) meet dash on dash }
procedure EdgeLine(DC: HDC; Vertical: Boolean; Fixed, A, B: Integer; Color: TColor; Dashed: Boolean);
var
  P, E, Ph: Integer;
begin
  if A > B then
  begin
    P := A;
    A := B;
    B := P;
  end;
  Inc(B);
  P := A;
  while P < B do
  begin
    E := B;
    if Dashed then
    begin
      Ph := P mod (DashOn + DashOff);
      if Ph < 0 then Inc(Ph, DashOn + DashOff);
      if Ph >= DashOn then
      begin
        Inc(P, DashOn + DashOff - Ph);
        Continue;
      end;
      E := Min(P + DashOn - Ph, B);
    end;
    if Vertical then UIVLine(DC, Fixed, P, E, Color) else UIHLine(DC, P, E, Fixed, Color);
    P := E;
  end;
end;

{ a line through Pts, each stretch along x or y (else straight), dashed or not }
procedure PathLine(DC: HDC; const Pts: array of TPoint; Color: TColor; Dashed: Boolean);
var
  I: Integer;
begin
  for I := 1 to High(Pts) do
    if Pts[I].X = Pts[I - 1].X then EdgeLine(DC, True, Pts[I].X, Pts[I - 1].Y, Pts[I].Y, Color, Dashed)
    else if Pts[I].Y = Pts[I - 1].Y then EdgeLine(DC, False, Pts[I].Y, Pts[I - 1].X, Pts[I].X, Color, Dashed)
    else
    begin
      MoveToEx(DC, Pts[I - 1].X, Pts[I - 1].Y, nil);
      LineTo(DC, Pts[I].X, Pts[I].Y);
    end;
end;

{ the rectangle Pts lie in }
function PathBounds(const Pts: array of TPoint): TRect;
var
  I: Integer;
begin
  Result := Rect(MaxInt, MaxInt, -MaxInt, -MaxInt);
  for I := 0 to High(Pts) do
  begin
    Result.Left := Min(Result.Left, Pts[I].X);
    Result.Top := Min(Result.Top, Pts[I].Y);
    Result.Right := Max(Result.Right, Pts[I].X + 1);
    Result.Bottom := Max(Result.Bottom, Pts[I].Y + 1);
  end;
end;

{ ---------------------------------------------------------------- the units' boxes }

type
  { what ShowUnits and ShowMatrix share: the units shown, a box each, the units the graph does not follow
    in one box (a bundle of their names, Delphi's units), groups by folder, the links }
  TUnitsBuilder = class
  public
    View: TSdDiagramView;
    Focus: TUnitNode;
    Options: TSdDiagramOptions;
    Shown: TList;             // TUnitNode, a box each in this order
    Ends: TStringList;        // the units not followed that are used, sorted (Objects: their nodes)
    Names: TStringList;       // Shown's names, sorted (Objects: the box's index)
    EndsBox: Integer;         // the box of Ends (-1 none)
    constructor Create(AView: TSdDiagramView; AFocus: TUnitNode; AOptions: TSdDiagramOptions);
    destructor Destroy; override;
    procedure Take(Node: TUnitNode);
    function BoxOf(Node: TUnitNode): Integer;
    function FolderGroups(var Groups: TIntArray): Integer;
    procedure AddBoxes(const Groups: TIntArray; EndsGroup: Integer);
    procedure AddLinks(FocusOnly, QuietEnds: Boolean);
  end;

const
  EndsName = 'Delphi''s units';

constructor TUnitsBuilder.Create(AView: TSdDiagramView; AFocus: TUnitNode; AOptions: TSdDiagramOptions);
begin
  inherited Create;
  View := AView;
  Focus := AFocus;
  Options := AOptions;
  Shown := TList.Create;
  Ends := TStringList.Create;
  Ends.Sorted := True;
  Names := TStringList.Create;
  EndsBox := -1;
end;

destructor TUnitsBuilder.Destroy;
begin
  Names.Free;
  Ends.Free;
  Shown.Free;
  inherited;
end;

{ a unit followed (or a project) gets a box, another goes into the bundle when Delphi's units are shown }
procedure TUnitsBuilder.Take(Node: TUnitNode);
begin
  if Node = nil then Exit;
  if Node.Followed or Node.IsProject then
  begin
    if Shown.IndexOf(Node) < 0 then Shown.Add(Node);
  end
  else if (doForeign in Options) and (Ends.IndexOf(Node.Name) < 0) then
    Ends.AddObject(Node.Name, Node);
end;

{ Node's box: its own, the bundle's for a unit in it; -1 none }
function TUnitsBuilder.BoxOf(Node: TUnitNode): Integer;
var
  I: Integer;
begin
  Result := -1;
  if Node = nil then Exit;
  if Names.Find(Node.Name, I) and (Shown[Integer(Names.Objects[I])] = Node) then
    Result := Integer(Names.Objects[I])
  else if (EndsBox >= 0) and Ends.Find(Node.Name, I) and (Ends.Objects[I] = Node) then
    Result := EndsBox;
end;

{ a group per folder of Shown's units, by its path from the project's folder (the project's own by its
  name), when they lie in two or more; Groups gets each unit's, the result the bundle's (-1: no groups) }
function TUnitsBuilder.FolderGroups(var Groups: TIntArray): Integer;
var
  Folders: TStringList;
  Home, Dir, Caption: string;
  I, K: Integer;
  N: TUnitNode;
begin
  Result := -1;
  SetLength(Groups, 0);
  Home := '';
  for I := 0 to Shown.Count - 1 do
    if TUnitNode(Shown[I]).IsProject then
    begin
      Home := ExtractFilePath(TUnitNode(Shown[I]).FileName);
      Break;
    end;
  if (Home = '') and (Focus <> nil) then Home := ExtractFilePath(Focus.FileName);
  Folders := TStringList.Create;
  try
    Folders.Sorted := True;
    for I := 0 to Shown.Count - 1 do
    begin
      Dir := ExtractFilePath(TUnitNode(Shown[I]).FileName);
      if Folders.IndexOf(Dir) < 0 then Folders.Add(Dir);
    end;
    if Folders.Count < 2 then Exit;
    { the project's folder first, the others by their paths }
    K := Folders.IndexOf(Home);
    if K >= 0 then
      Folders.Objects[K] := TObject(View.AddGroup(ExtractFileName(ExcludeTrailingPathDelimiter(Home))));
    for I := 0 to Folders.Count - 1 do
      if I <> K then
      begin
        Caption := ExcludeTrailingPathDelimiter(Folders[I]);
        if Home <> '' then Caption := ExcludeTrailingPathDelimiter(ExtractRelativePath(Home, Folders[I]));
        if Caption = '' then Caption := Folders[I];
        Folders.Objects[I] := TObject(View.AddGroup(Caption));
      end;
    SetLength(Groups, Shown.Count);
    for I := 0 to Shown.Count - 1 do
    begin
      N := TUnitNode(Shown[I]);
      Groups[I] := Integer(Folders.Objects[Folders.IndexOf(ExtractFilePath(N.FileName))]);
    end;
    if Ends.Count > 0 then Result := View.AddGroup(EndsName);
  finally
    Folders.Free;
  end;
end;

{ a box per unit of Shown - its icon, its clauses' units as two compartments (the interface's, the
  implementation's) - in group Groups[I] (none past its end), then the bundle of Ends in EndsGroup: on a
  unit, its members the places of Focus's clauses that name them, else the units' own files }
procedure TUnitsBuilder.AddBoxes(const Groups: TIntArray; EndsGroup: Integer);
var
  I, K, G, Box: Integer;
  N: TUnitNode;
  U: TUnitUse;
  Kind: string;
  Icon: TSdIcon;
begin
  Names.Clear;
  Names.Sorted := False;
  for I := 0 to Shown.Count - 1 do
  begin
    N := TUnitNode(Shown[I]);
    if N.IsProject then
    begin
      if IsPackageFile(N.FileName) then Kind := 'package' else Kind := 'program';
      Icon := iiProject;
    end
    else
    begin
      Kind := 'unit';
      Icon := iiUnit;
    end;
    if I < Length(Groups) then G := Groups[I] else G := -1;
    Box := View.AddBox(N.Name, Kind, Icon, False, N.FileName, 1, 1, N.Cyclic, G);
    Names.AddObject(N.Name, TObject(Box));
    if not N.Followed then Continue;
    for K := 0 to N.UsesList.Count - 1 do
    begin
      U := TUnitUse(N.UsesList[K]);
      View.AddMember(Box, Ord(U.Impl), U.Name, U.Name, iiUses, N.FileName, U.Line, U.Col);
    end;
  end;
  Names.Sorted := True;
  if Ends.Count = 0 then Exit;
  EndsBox := View.AddBox(EndsName, 'units', iiLibrary, False, '', 0, 0, False, EndsGroup, True);
  if (Focus <> nil) and not Focus.IsProject then
  begin
    for K := 0 to Focus.UsesList.Count - 1 do
    begin
      U := TUnitUse(Focus.UsesList[K]);
      if (U.Target <> nil) and (Ends.IndexOf(U.Target.Name) >= 0) then
        View.AddMember(EndsBox, Ord(U.Impl), U.Name, U.Name, iiUses, Focus.FileName, U.Line, U.Col);
    end;
  end
  else
    for I := 0 to Ends.Count - 1 do
    begin
      N := TUnitNode(Ends.Objects[I]);
      if N.FileName <> '' then K := 1 else K := 0;
      View.AddMember(EndsBox, 0, N.Name, N.Name, iiUses, N.FileName, K, K);
    end;
end;

{ a link for each use between two boxes (FocusOnly: Focus's uses and the uses of Focus), one from a unit to
  the bundle for all of its uses of the units in it - dashed when all are the implementation's, Quiet
  (QuietEnds) }
procedure TUnitsBuilder.AddLinks(FocusOnly, QuietEnds: Boolean);
var
  I, K, Box, Base: Integer;
  N: TUnitNode;
  U: TUnitUse;
  EndsUsed, EndsDashed: Boolean;
begin
  for I := 0 to Shown.Count - 1 do
  begin
    N := TUnitNode(Shown[I]);
    if not N.Followed and not N.IsProject then Continue;
    Box := BoxOf(N);
    EndsUsed := False;
    EndsDashed := True;
    for K := 0 to N.UsesList.Count - 1 do
    begin
      U := TUnitUse(N.UsesList[K]);
      if U.Target = nil then Continue;
      if FocusOnly and (N <> Focus) and (U.Target <> Focus) then Continue;
      Base := BoxOf(U.Target);
      if Base < 0 then Continue;
      if Base = EndsBox then
      begin
        EndsUsed := True;
        if not U.Impl then EndsDashed := False;
      end
      else
        View.AddLink(Box, Base, U.Impl, U.Cyclic);
    end;
    if EndsUsed then View.AddLink(Box, EndsBox, EndsDashed, False, QuietEnds);
  end;
end;

{ ---------------------------------------------------------------- TSdDiagramView }

constructor TSdDiagramView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle - [csAcceptsControls, csSetCaption] + [csOpaque];
  TabStop := True;
  InitIcons;
  FBoxes := TList.Create;
  FOrder := TList.Create;
  FGroups := TList.Create;
  FGroupLinks := TList.Create;
  FKeepOpen := TStringList.Create;
  FFont := TFont.Create;
  FBoldFont := TFont.Create;
  FZoom := 100;
  FSelMember := -1;
  FMinimap := True;
  FCursors := TSdZoomCursors.Create;
  { a drag on the small picture ends when the mouse is taken away or on Esc }
  UIOnPressCancel(Self, MiniCancel);
end;

destructor TSdDiagramView.Destroy;
begin
  ClearBoxes;
  FreeIconCache;
  FreeAndNil(FPaintBuf);
  FreeAndNil(FOrder);
  FreeAndNil(FBoxes);
  FreeAndNil(FGroupLinks);
  FreeAndNil(FGroups);
  FreeAndNil(FKeepOpen);
  FreeAndNil(FBoldFont);
  FreeAndNil(FFont);
  FreeAndNil(FCursors);
  inherited;
end;

{ a resize lays the boxes out again and repaints all of it (Resize): no CS_HREDRAW/CS_VREDRAW,
  nothing erased. No border: the page's frame is around it and its bar (SdPageBar); the controls
  on it are not painted over }
procedure TSdDiagramView.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.Style := Params.Style or WS_CLIPCHILDREN;
end;

{ the controls aligned at the top lie over the diagram: the boxes start below them, and scroll
  under them }
function TSdDiagramView.TopBarsHeight: Integer;
var
  I: Integer;
  C: TControl;
begin
  Result := 0;
  for I := 0 to ControlCount - 1 do
  begin
    C := Controls[I];
    if C.Visible and (C.Align = alTop) then Result := Max(Result, C.Top + C.Height);
  end;
end;

procedure TSdDiagramView.AlignControls(AControl: TControl; var Rect: TRect);
begin
  inherited AlignControls(AControl, Rect);
  if TopBarsHeight = FTopSpace then Exit;
  FTopSpace := TopBarsHeight;
  if FBoxes.Count > 0 then Layout;
  UpdateScrollBars;
  Invalidate;
end;

{ a flat tool bar on the diagram takes its ground from its parent (DrawThemeParentBackground:
  WM_ERASEBKGND, then WM_PRINTCLIENT into the bar's DC): the controls' own colour under them }
procedure TSdDiagramView.PaintControlsGround(DC: HDC);
var
  I: Integer;
  C: TControl;
begin
  for I := 0 to ControlCount - 1 do
  begin
    C := Controls[I];
    if C.Visible then UIFill(DC, C.BoundsRect, TDiagramControl(C).Color);
  end;
end;

{ a size at the zoom }
function TSdDiagramView.S(V: Integer): Integer;
begin
  Result := Max(1, MulDiv(V, FZoom, 100));
end;

function TSdDiagramView.ExpandSize: Integer;
begin
  Result := Max(7, S(BoxSize)) or 1;      // a plus to see also when zoomed out
end;

procedure TSdDiagramView.ClearBoxes;
var
  I: Integer;
begin
  if FBoxes = nil then Exit;
  for I := 0 to FBoxes.Count - 1 do TObject(FBoxes[I]).Free;
  FBoxes.Clear;
  FOrder.Clear;
  for I := 0 to FGroups.Count - 1 do TObject(FGroups[I]).Free;
  FGroups.Clear;
  for I := 0 to FGroupLinks.Count - 1 do TObject(FGroupLinks[I]).Free;
  FGroupLinks.Clear;
  FHub := nil;
  FSel := nil;
  FSelCol := nil;
  FPrevSel := nil;
  FSelMember := -1;
end;

{ --- the boxes made --- }

procedure TSdDiagramView.BeginBoxes(KeepView: Boolean; Arrow: TSdDiagramArrow; Lanes: Boolean; const EmptyText: string;
  ALayout: TSdDiagramLayout);
var
  I: Integer;
  B: TDiagramBox;
begin
  FKeepView := KeepView;
  FKeepOpen.Clear;
  FKeepBox := '';
  FKeepMember := '';
  FKeepCol := '';
  if KeepView then
  begin
    for I := 0 to FBoxes.Count - 1 do
      if TDiagramBox(FBoxes[I]).Open then FKeepOpen.Add(TDiagramBox(FBoxes[I]).Name);
    if FSel <> nil then
    begin
      B := TDiagramBox(FSel);
      FKeepBox := B.Name;
      if FSelMember >= 0 then FKeepMember := TDiagramMember(B.Members[FSelMember]).Caption;
      if FSelCol <> nil then FKeepCol := TDiagramBox(FSelCol).Name;
    end;
  end
  else
  begin
    FZoom := 100;
    PointerAgain;
  end;
  ClearBoxes;
  FArrow := Arrow;
  FLanes := Lanes;
  FLayout := ALayout;
  FHideIndirect := False;
  FNear := False;
  FEmptyText := EmptyText;
end;

function TSdDiagramView.AddGroup(const ACaption: string; Below: Boolean): Integer;
var
  G: TDiagramGroup;
begin
  G := TDiagramGroup.Create;
  Result := FGroups.Add(G);
  G.Caption := ACaption;
  G.Below := Below;
  G.Seq := Result;
end;

function TSdDiagramView.AddBox(const AName, AKind: string; AIcon: TSdIcon; Foreign: Boolean; const AFileName: string;
  Line, Col: Integer; Marked: Boolean; Group: Integer; Bundle: Boolean): Integer;
var
  B: TDiagramBox;
begin
  B := TDiagramBox.Create;
  Result := FBoxes.Add(B);
  B.Name := AName;
  B.Kind := AKind;
  B.Icon := AIcon;
  B.Foreign := Foreign;
  B.Marked := Marked;
  B.Bundle := Bundle;
  B.FileName := AFileName;
  B.Line := Line;
  B.Col := Col;
  B.Open := FKeepOpen.IndexOf(AName) >= 0;
  if (Group >= 0) and (Group < FGroups.Count) then
  begin
    B.Group := TDiagramGroup(FGroups[Group]);
    B.Group.Boxes.Add(B);
  end;
end;

procedure TSdDiagramView.SetHub(Box: Integer);
begin
  if (Box >= 0) and (Box < FBoxes.Count) then FHub := FBoxes[Box] else FHub := nil;
end;

procedure TSdDiagramView.AddMember(Box: Integer; Compartment: Integer; const ACaption, APlain: string; AIcon: TSdIcon;
  const AFileName: string; Line, Col: Integer);
var
  M: TDiagramMember;
begin
  M := TDiagramMember.Create;
  TDiagramBox(FBoxes[Box]).Members.Add(M);
  M.Caption := ACaption;
  M.Plain := APlain;
  M.Icon := AIcon;
  M.Comp := Compartment;
  M.FileName := AFileName;
  M.Line := Line;
  M.Col := Col;
end;

procedure TSdDiagramView.AddLink(Box, Base: Integer; Dashed, Marked, Quiet, Open: Boolean);
var
  B: TDiagramBox;
  N: Integer;
begin
  if Box = Base then Exit;
  B := TDiagramBox(FBoxes[Box]);
  B.BaseBoxes.Add(FBoxes[Base]);
  N := B.BaseBoxes.Count;
  SetLength(B.Dashed, N);
  SetLength(B.LinkMarked, N);
  SetLength(B.Quiet, N);
  SetLength(B.Hidden, N);
  SetLength(B.OpenHead, N);
  B.OpenHead[N - 1] := Open or (FArrow = daArrow);
  if not B.OpenHead[N - 1] then TDiagramBox(FBoxes[Base]).Derived := True;
  B.Dashed[N - 1] := Dashed;
  B.LinkMarked[N - 1] := Marked;
  B.Quiet[N - 1] := Quiet;
  B.Hidden[N - 1] := False;
end;

{ the links other links imply hidden (HideImpliedLinks), the quiet ones no way through }
procedure TSdDiagramView.HideIndirectLinks;
var
  From, Dest: TIntArray;
  Hidden: array of Boolean;
  I, K, N: Integer;
  B: TDiagramBox;
begin
  N := 0;
  for I := 0 to FBoxes.Count - 1 do
  begin
    B := TDiagramBox(FBoxes[I]);
    B.Index := I;
    Inc(N, B.BaseBoxes.Count);
  end;
  SetLength(From, N);
  SetLength(Dest, N);
  SetLength(Hidden, N);
  N := 0;
  for I := 0 to FBoxes.Count - 1 do
  begin
    B := TDiagramBox(FBoxes[I]);
    for K := 0 to B.BaseBoxes.Count - 1 do
    begin
      From[N] := I;
      Dest[N] := TDiagramBox(B.BaseBoxes[K]).Index;
      Hidden[N] := B.Quiet[K];
      Inc(N);
    end;
  end;
  HideImpliedLinks(FBoxes.Count, From, Dest, Hidden);
  N := 0;
  for I := 0 to FBoxes.Count - 1 do
  begin
    B := TDiagramBox(FBoxes[I]);
    for K := 0 to B.BaseBoxes.Count - 1 do
    begin
      B.Hidden[K] := Hidden[N] and not B.Quiet[K];
      Inc(N);
    end;
  end;
end;

{ the order in which the boxes first appear: each box after the boxes of something outside it links
  to, those of the others where they were added (CompareWant's ties) }
procedure TSdDiagramView.NumberBoxes;
var
  I, K, Seq: Integer;
  B, Base: TDiagramBox;
begin
  for I := 0 to FBoxes.Count - 1 do TDiagramBox(FBoxes[I]).Seq := -1;
  Seq := 0;
  for I := 0 to FBoxes.Count - 1 do
  begin
    B := TDiagramBox(FBoxes[I]);
    if B.Foreign then Continue;
    for K := 0 to B.BaseBoxes.Count - 1 do
    begin
      Base := TDiagramBox(B.BaseBoxes[K]);
      if Base.Foreign and (Base.Seq < 0) then
      begin
        Base.Seq := Seq;
        Inc(Seq);
      end;
    end;
    B.Seq := Seq;
    Inc(Seq);
  end;
  for I := 0 to FBoxes.Count - 1 do
    if TDiagramBox(FBoxes[I]).Seq < 0 then
    begin
      TDiagramBox(FBoxes[I]).Seq := Seq;
      Inc(Seq);
    end;
end;

procedure TSdDiagramView.EndBoxes;
var
  I, J: Integer;
  B: TDiagramBox;
begin
  NumberBoxes;
  if FHideIndirect then HideIndirectLinks;
  Layout;
  if not FKeepView then FOrigin := Point(0, 0);
  if FKeepBox <> '' then
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      if B.Name <> FKeepBox then Continue;
      FSel := B;
      if FKeepCol <> '' then
        for J := 0 to FOrder.Count - 1 do
          if TDiagramBox(FOrder[J]).Name = FKeepCol then FSelCol := FOrder[J];
      if B.Shown then
        for J := 0 to B.Members.Count - 1 do
          if TDiagramMember(B.Members[J]).Caption = FKeepMember then
          begin
            FSelMember := J;
            Break;
          end;
      Break;
    end;
  FKeepOpen.Clear;
  UpdateScrollBars;
  Invalidate;
end;

{ ---------------------------------------------------------------- the classes' boxes }

type
  { what ShowStructure adds to the unit's own boxes with Links (the unit in a class model, TCodeInsight.Browse with
    TypesOf): the classes of the project's other units linked to them, a box each, and the types of Delphi's units
    in one box (a bundle of their names) }
  TClassesBuilder = class
  public
    View: TSdDiagramView;
    Links: TCIBrowseUnit;     // nil: the unit's classes alone
    Syms: TList;              // each box's class (TCIBrowseSym; nil: not in the model, or a box of a name)
    constructor Create(AView: TSdDiagramView; ALinks: TCIBrowseUnit);
    destructor Destroy; override;
    procedure Note(Box: Integer; Sym: TCIBrowseSym);
    function SymAt(const Name: string; Line: Integer): TCIBrowseSym;
    function BoxNamed(const Name: string): Integer;
    function BoxFor(Sym: TCIBrowseSym): Integer;
    procedure Link(Box, Base: Integer; Dashed, Holds: Boolean);
    procedure LinkSubtypes(Sym: TCIBrowseSym);
    procedure LinkTypes(Count: Integer; WithDelphi: Boolean);
    procedure LinkAncestors(First: Integer);
  end;

const
  EndClassesName = 'Delphi''s classes';

constructor TClassesBuilder.Create(AView: TSdDiagramView; ALinks: TCIBrowseUnit);
begin
  inherited Create;
  View := AView;
  Links := ALinks;
  Syms := TList.Create;
end;

destructor TClassesBuilder.Destroy;
begin
  Syms.Free;
  inherited;
end;

procedure TClassesBuilder.Note(Box: Integer; Sym: TCIBrowseSym);
begin
  while Syms.Count <= Box do Syms.Add(nil);
  Syms[Box] := Sym;
end;

{ the unit's class, interface or record declared at Line }
function TClassesBuilder.SymAt(const Name: string; Line: Integer): TCIBrowseSym;
var
  I: Integer;
begin
  if Links <> nil then
    for I := 0 to Links.Syms.Count - 1 do
    begin
      Result := TCIBrowseSym(Links.Syms[I]);
      if (Result.Line = Line) and SameText(Result.Name, Name) then Exit;
    end;
  Result := nil;
end;

function TClassesBuilder.BoxNamed(const Name: string): Integer;
begin
  for Result := 0 to View.FBoxes.Count - 1 do
    if SameText(TDiagramBox(View.FBoxes[Result]).Name, Name) then Exit;
  Result := -1;
end;

{ the box of Sym: the one it has, else - a class of the project's other units - one made with its members, its name
  not in bold; -1: Delphi's }
function TClassesBuilder.BoxFor(Sym: TCIBrowseSym): Integer;
var
  C, K: Integer;
  M: TCIBrowseSym;
begin
  Result := Syms.IndexOf(Sym);
  if (Result >= 0) or not Sym.UnitInfo.InProject then Exit;
  Result := View.AddBox(Sym.Name, KindName(Sym.Kind), KindIcon(Sym.Kind), False, Sym.UnitInfo.FileName, Sym.Line, Sym.Col);
  TDiagramBox(View.FBoxes[Result]).Outside := True;
  Note(Result, Sym);
  for C := 0 to 2 do
    for K := 0 to Sym.Members.Count - 1 do
    begin
      M := TCIBrowseSym(Sym.Members[K]);
      if Compartment(M.Kind) = C then
        View.AddMember(Result, C, M.Caption, M.Name, KindIcon(M.Kind), Sym.UnitInfo.FileName, M.Line, M.Col);
    end;
end;

{ one line between two boxes that way, the first asked for }
procedure TClassesBuilder.Link(Box, Base: Integer; Dashed, Holds: Boolean);
begin
  if TDiagramBox(View.FBoxes[Box]).BaseBoxes.IndexOf(View.FBoxes[Base]) < 0 then
    View.AddLink(Box, Base, Dashed, False, False, Holds);
end;

{ the project's classes that derive from Sym, a class of the unit, or - dashed - implement it }
procedure TClassesBuilder.LinkSubtypes(Sym: TCIBrowseSym);
var
  I, Box: Integer;
begin
  for I := 0 to Sym.Descendants.Count - 1 do
  begin
    Box := BoxFor(TCIBrowseSym(Sym.Descendants[I]));
    if Box >= 0 then Link(Box, Syms.IndexOf(Sym), False, False);
  end;
  for I := 0 to Sym.Implementers.Count - 1 do
  begin
    Box := BoxFor(TCIBrowseSym(Sym.Implementers[I]));
    if Box >= 0 then Link(Box, Syms.IndexOf(Sym), True, False);
  end;
end;

{ the types of the fields and properties of the first Count boxes' classes, then those their code names (dashed): the
  project's a line each, Delphi's classes and interfaces (WithDelphi) in one box }
procedure TClassesBuilder.LinkTypes(Count: Integer; WithDelphi: Boolean);
var
  I, K, Base: Integer;
  S, T: TCIBrowseSym;
  Ends: TStringList;
  UsesEnds, HoldsEnds: array of Boolean;

  { a record of another unit only as a member's type: code reads many that say nothing of how the classes are linked }
  procedure Take(I: Integer; T: TCIBrowseSym; Holds: Boolean);
  begin
    if (T = nil) or (not Holds and (T.Kind = ckRecord) and (T.UnitInfo <> Links)) then Exit;
    Base := BoxFor(T);
    if Base >= 0 then
      Link(I, Base, not Holds, True)
    else if WithDelphi and (T.Kind in [ckClass, ckInterface]) then
    begin
      UsesEnds[I] := True;
      if Holds then HoldsEnds[I] := True;
      if Ends.IndexOf(T.Name) < 0 then Ends.AddObject(T.Name, T);
    end;
  end;

begin
  Ends := TStringList.Create;
  try
    Ends.Sorted := True;
    SetLength(UsesEnds, Count);
    SetLength(HoldsEnds, Count);
    for I := 0 to Count - 1 do
    begin
      S := TCIBrowseSym(Syms[I]);
      if S = nil then Continue;
      for K := 0 to S.Members.Count - 1 do Take(I, TCIBrowseSym(S.Members[K]).TypeSym, True);
      if S.CodeTypes <> nil then
        for K := 0 to S.CodeTypes.Count - 1 do Take(I, TCIBrowseSym(S.CodeTypes[K]), False);
    end;
    if Ends.Count = 0 then Exit;
    Base := View.AddBox(EndClassesName, 'classes', iiLibrary, False, '', 0, 0, False, -1, True);
    Note(Base, nil);
    for K := 0 to Ends.Count - 1 do
    begin
      T := TCIBrowseSym(Ends.Objects[K]);
      View.AddMember(Base, 0, T.Name, T.Name, KindIcon(T.Kind), T.UnitInfo.FileName, T.Line, T.Col);
    end;
    for I := 0 to Count - 1 do
      if UsesEnds[I] then Link(I, Base, not HoldsEnds[I], True);
  finally
    Ends.Free;
  end;
end;

{ the ancestors of the boxes from First on, as far as they are the project's - or have a box -, and the interfaces
  they name that have one }
procedure TClassesBuilder.LinkAncestors(First: Integer);
var
  K, Base: Integer;
  S: TCIBrowseSym;
begin
  while First < Syms.Count do
  begin
    S := TCIBrowseSym(Syms[First]);
    if S <> nil then
    begin
      if S.Ancestor <> nil then
      begin
        Base := BoxFor(S.Ancestor);
        if Base < 0 then Base := BoxNamed(S.Ancestor.Name);
        if Base >= 0 then Link(First, Base, False, False);
      end;
      for K := 0 to S.Interfaces.Count - 1 do
      begin
        Base := Syms.IndexOf(S.Interfaces[K]);
        if Base >= 0 then Link(First, Base, S.Kind = ckClass, False);
      end;
    end;
    Inc(First);
  end;
end;

{ the classes, interfaces and records of the structure's categories (Classes, Types ...), each with
  its members by compartment in the order of the source; a line to each base - its ancestor first,
  then its interfaces (a class's dashed) -, a base declared in another unit a box of its name, with Links
  the project's with its members; with Links then the classes linked to them (TClassesBuilder) }
procedure TSdDiagramView.ShowStructure(Root: TCIStructNode; const AUnitName: string; KeepView: Boolean;
  Links: TCIBrowseUnit; WithDelphi: Boolean);
var
  Nodes: TList;
  I, J, K, C, Box, Base: Integer;
  N: TCIStructNode;
  Bases: TStringList;
  Name: string;
  Bld: TClassesBuilder;
  Sym: TCIBrowseSym;

  { the class of the model Sym's heading names Name (its Index-th): nil when the model has none }
  function BaseSym(const AName: string; Index: Integer): TCIBrowseSym;
  var
    Q: Integer;
    Short: string;
  begin
    Result := nil;
    if Sym = nil then Exit;
    Short := Copy(AName, LastDelimiter('.', AName) + 1, MaxInt);
    if (Index = 0) and (Sym.Ancestor <> nil) and SameText(Sym.Ancestor.Name, Short) then
    begin
      Result := Sym.Ancestor;
      Exit;
    end;
    for Q := 0 to Sym.Interfaces.Count - 1 do
      if SameText(TCIBrowseSym(Sym.Interfaces[Q]).Name, Short) then Result := TCIBrowseSym(Sym.Interfaces[Q]);
  end;

begin
  BeginBoxes(KeepView, daTriangle, True, '');
  if AUnitName <> '' then FEmptyText := 'There are no classes, interfaces or records in ' + AUnitName + '.';
  Nodes := TList.Create;
  Bases := TStringList.Create;
  Bld := TClassesBuilder.Create(Self, Links);
  try
    if Root <> nil then
      for I := 0 to Root.Count - 1 do
        for J := 0 to Root[I].Count - 1 do
          if Root[I][J].Kind in [ckClass, ckInterface, ckRecord] then Nodes.Add(Root[I][J]);
    for I := 0 to Nodes.Count - 1 do
    begin
      N := TCIStructNode(Nodes[I]);
      if N.Plain <> '' then Name := N.Plain else Name := N.Caption;
      Box := AddBox(Name, KindName(N.Kind), KindIcon(N.Kind), False, '', N.Line, N.Col);
      Bld.Note(Box, Bld.SymAt(Name, N.Line));
      for C := 0 to 2 do
        for K := 0 to N.Count - 1 do
          if Compartment(N[K].Kind) = C then
          begin
            if N[K].Plain <> '' then Name := N[K].Plain else Name := N[K].Caption;
            AddMember(Box, C, N[K].Caption, Name, KindIcon(N[K].Kind), '', N[K].Line, N[K].Col);
          end;
    end;
    for I := 0 to Nodes.Count - 1 do
    begin
      N := TCIStructNode(Nodes[I]);
      Sym := TCIBrowseSym(Bld.Syms[I]);
      Bases.CommaText := N.Ancestors;
      for K := 0 to Bases.Count - 1 do
      begin
        Name := Bases[K];
        { Unit1.TFoo within Unit1 is TFoo }
        J := LastDelimiter('.', Name);
        if (J > 0) and SameText(Copy(Name, 1, J - 1), AUnitName) then Name := Copy(Name, J + 1, MaxInt);
        Base := -1;
        if BaseSym(Name, K) <> nil then Base := Bld.BoxFor(BaseSym(Name, K));
        if Base < 0 then Base := Bld.BoxNamed(Name);
        if Base < 0 then
        begin
          Base := AddBox(Name, KindName(ckUnknown), iiUnit, True, '', 0, 0);
          Bld.Note(Base, nil);
        end;
        AddLink(I, Base, (K > 0) and (N.Kind = ckClass));
      end;
    end;
    if Links <> nil then
    begin
      FNear := True;
      for I := 0 to Nodes.Count - 1 do
        if Bld.Syms[I] <> nil then Bld.LinkSubtypes(TCIBrowseSym(Bld.Syms[I]));
      Bld.LinkTypes(Nodes.Count, WithDelphi);
      Bld.LinkAncestors(Nodes.Count);
    end;
  finally
    Bld.Free;
    Bases.Free;
    Nodes.Free;
  end;
  EndBoxes;
end;
{ the units shown: a project's - every unit it reaches, a line for each use between them, in layers (in frames
  by folder: doFolders), the lines to Delphi's units drawn for the box chosen -, else Focus and its neighbours in
  bands around it: above, the units it uses (Delphi's, its interface's, its implementation's), below, those that
  use it, a line for each of Focus's uses and for each use of Focus, Focus chosen when nothing else is; a box
  each, its uses as two compartments (the interface's, the implementation's) }
procedure TSdDiagramView.ShowUnits(Graph: TUnitGraph; Focus: TUnitNode; Options: TSdDiagramOptions; KeepView: Boolean);
const
  BandNames: array[0..3] of string = (EndsName, 'Interface uses', 'Implementation uses', 'Used by');
var
  Bld: TUnitsBuilder;
  Roots, Reached: TList;
  Groups: TIntArray;
  Counts: array[0..3] of Integer;
  Band: array[0..3] of Integer;
  I, K, EndsGroup: Integer;
  Bands: Boolean;

  { the band of Shown[I]: 1 Focus's interface uses, 2 its implementation's, 3 the units using it; -1 Focus }
  function BandOf(Node: TUnitNode): Integer;
  var
    Q: Integer;
  begin
    Result := 3;
    if Node = Focus then
    begin
      Result := -1;
      Exit;
    end;
    for Q := 0 to Focus.UsesList.Count - 1 do
      if TUnitUse(Focus.UsesList[Q]).Target = Node then
      begin
        Result := 1 + Ord(TUnitUse(Focus.UsesList[Q]).Impl);
        Exit;
      end;
  end;

begin
  Bands := (Focus <> nil) and not Focus.IsProject;
  if Bands then BeginBoxes(KeepView, daArrow, False, '', dlBands) else BeginBoxes(KeepView, daArrow, False, '');
  if (Focus <> nil) and Focus.IsProject then FEmptyText := Format('%s has no units.', [Focus.Name])
  else if Focus <> nil then FEmptyText := Format('%s uses no unit, and no unit of the project uses it.', [Focus.Name]);
  Bld := TUnitsBuilder.Create(Self, Focus, Options);
  Roots := TList.Create;
  Reached := TList.Create;
  try
    if (Graph <> nil) and (Focus <> nil) then
    begin
      { what Focus reaches, its uses found }
      Roots.Add(Focus);
      Graph.Reach(Roots, nil, nil, Reached);
      if Focus.IsProject then
        for I := 0 to Reached.Count - 1 do Bld.Take(TUnitNode(Reached[I]))
      else
      begin
        Bld.Take(Focus);
        for K := 0 to Focus.UsesList.Count - 1 do Bld.Take(TUnitUse(Focus.UsesList[K]).Target);
        for I := 0 to Graph.Count - 1 do
          for K := 0 to Graph[I].UsesList.Count - 1 do
            if TUnitUse(Graph[I].UsesList[K]).Target = Focus then Bld.Take(Graph[I]);
      end;
      { alone, a unit shows nothing to say }
      if (Bld.Shown.Count = 1) and (Bld.Ends.Count = 0) then Bld.Shown.Clear;
    end;
    EndsGroup := -1;
    if Bands and (Bld.Shown.Count > 0) then
    begin
      { the bands that have units, in their order, with their counts }
      FillChar(Counts, SizeOf(Counts), 0);
      Counts[0] := Bld.Ends.Count;
      SetLength(Groups, Bld.Shown.Count);
      for I := 0 to Bld.Shown.Count - 1 do
      begin
        Groups[I] := BandOf(TUnitNode(Bld.Shown[I]));
        if Groups[I] >= 0 then Inc(Counts[Groups[I]]);
      end;
      for K := 0 to 3 do
        if Counts[K] > 0 then Band[K] := AddGroup(BandNames[K], K = 3)
        else Band[K] := -1;
      for I := 0 to High(Groups) do
        if Groups[I] >= 0 then Groups[I] := Band[Groups[I]];
      EndsGroup := Band[0];
    end
    else if doFolders in Options then
      EndsGroup := Bld.FolderGroups(Groups);
    Bld.AddBoxes(Groups, EndsGroup);
    if Bands then
    begin
      SetHub(Bld.BoxOf(Focus));
      if (FKeepBox = '') and (Bld.Shown.Count > 0) then FKeepBox := Focus.Name;
    end;
    Bld.AddLinks(Bands, not Bands);
  finally
    Reached.Free;
    Roots.Free;
    Bld.Free;
  end;
  FHideIndirect := (doHideIndirect in Options) and not Bands;
  EndBoxes;
  MakeVisible;
end;

{ every unit the graph's projects and Focus reach, followed (a project's file too), and Delphi's in one row
  (doForeign); in groups by folder (doFolders); Focus's row in bold and chosen when nothing else is }
procedure TSdDiagramView.ShowMatrix(Graph: TUnitGraph; Focus: TUnitNode; Options: TSdDiagramOptions; KeepView: Boolean);
var
  Bld: TUnitsBuilder;
  Roots, Reached: TList;
  Groups: TIntArray;
  I, EndsGroup: Integer;
begin
  BeginBoxes(KeepView, daArrow, False, 'The project has no units.', dlMatrix);
  Bld := TUnitsBuilder.Create(Self, Focus, Options);
  Roots := TList.Create;
  Reached := TList.Create;
  try
    if Graph <> nil then
    begin
      for I := 0 to Graph.Count - 1 do
        if Graph[I].IsProject then Roots.Add(Graph[I]);
      if (Focus <> nil) and (Roots.IndexOf(Focus) < 0) then Roots.Add(Focus);
      Graph.Reach(Roots, nil, nil, Reached);
      for I := 0 to Reached.Count - 1 do Bld.Take(TUnitNode(Reached[I]));
    end;
    EndsGroup := -1;
    if doFolders in Options then EndsGroup := Bld.FolderGroups(Groups);
    Bld.AddBoxes(Groups, EndsGroup);
    SetHub(Bld.BoxOf(Focus));
    if (FKeepBox = '') and (Focus <> nil) and (Bld.BoxOf(Focus) >= 0) then FKeepBox := Focus.Name;
    Bld.AddLinks(False, False);
  finally
    Reached.Free;
    Roots.Free;
    Bld.Free;
  end;
  EndBoxes;
  MakeVisible;
end;

function TSdDiagramView.LinkPair(out FromName, ToName: string): Boolean;
var
  B: TDiagramBox;
begin
  Result := False;
  FromName := '';
  ToName := '';
  if FSel = nil then Exit;
  B := TDiagramBox(FSel);
  if FSelCol <> nil then
  begin
    { a matrix's cell: its row's unit and its column's - Delphi's units' row or column asks for none }
    if B.Bundle or TDiagramBox(FSelCol).Bundle or (FSelCol = FSel) then Exit;
    FromName := B.Name;
    ToName := TDiagramBox(FSelCol).Name;
  end
  else if FSelMember >= 0 then
  begin
    { a member of the bundle of Delphi's units: the unit of the box chosen before uses it }
    if B.Bundle then
    begin
      if (FPrevSel = nil) or (FBoxes.IndexOf(FPrevSel) < 0) or TDiagramBox(FPrevSel).Bundle then Exit;
      FromName := TDiagramBox(FPrevSel).Name;
    end
    else
      FromName := B.Name;
    ToName := TDiagramMember(B.Members[FSelMember]).Plain;
  end
  else if (FPrevSel <> nil) and (FPrevSel <> FSel) and (FBoxes.IndexOf(FPrevSel) >= 0) and not B.Bundle and
    not TDiagramBox(FPrevSel).Bundle then
  begin
    FromName := TDiagramBox(FPrevSel).Name;
    ToName := B.Name;
  end;
  Result := (FromName <> '') and (ToName <> '');
end;
{ the boxes' sizes at the zoom and their layers (Measure), then their places and the lines between
  them for the window's width (Arrange) }
procedure TSdDiagramView.Layout;
begin
  Measure;
  Arrange;
end;

{ each box down to the layer above the first of those that link to it, from the last layer up: a class many layers
  above the only one that has it as a field would need a long line (a link back in a circle counts for nothing) }
procedure TSdDiagramView.LowerBases(MaxLayer: Integer);
var
  I, K, L: Integer;
  B, Base: TDiagramBox;
  Low: array of Integer;
begin
  SetLength(Low, FBoxes.Count);
  for I := 0 to FBoxes.Count - 1 do
  begin
    TDiagramBox(FBoxes[I]).Index := I;
    Low[I] := MaxInt;
  end;
  for L := MaxLayer downto 0 do
    for I := 0 to FBoxes.Count - 1 do
    begin
      B := TDiagramBox(FBoxes[I]);
      if B.Layer <> L then Continue;
      { those that link to it lie in later layers and are placed: it goes down, never back into this loop's layers }
      if Low[I] < MaxInt then B.Layer := Max(L, Low[I] - 1);
      for K := 0 to B.BaseBoxes.Count - 1 do
      begin
        Base := TDiagramBox(B.BaseBoxes[K]);
        if Base.Layer < L then Low[Base.Index] := Min(Low[Base.Index], B.Layer);
      end;
    end;
end;

{ the boxes' sizes at the zoom and their layers (a box below all of its bases); a new width of the
  window leaves them as they are (Resize: Arrange alone) }
procedure TSdDiagramView.Measure;
var
  DC: HDC;
  OldFont: HFONT;
  TM: TTextMetric;
  I, J, L, MaxLayer, W, H: Integer;
  B: TDiagramBox;
  M: TDiagramMember;
  Layer: TList;
begin
  FFont.Assign(Font);
  FFont.Height := MulDiv(Font.Height, FZoom, 100);
  FBoldFont.Assign(FFont);
  FBoldFont.Style := [fsBold];
  FIcon := S(16);
  DC := CreateCompatibleDC(0);
  try
    OldFont := SelectObject(DC, FFont.Handle);
    GetTextMetrics(DC, TM);
    FRowH := Max(FIcon, TM.tmHeight) + S(4);
    FHeadH := Max(FIcon, TM.tmHeight) + S(8);
    { the sizes }
    for I := 0 to FBoxes.Count - 1 do
    begin
      B := TDiagramBox(FBoxes[I]);
      SelectObject(DC, FBoldFont.Handle);
      W := S(Pad) + UITextWidth(DC, B.Name) + S(Pad);
      if not B.Foreign then Inc(W, FIcon + S(IconGap));
      if B.HasButton then Inc(W, S(IconGap) + ExpandSize);
      SelectObject(DC, FFont.Handle);
      H := FHeadH;
      SetLength(B.Seps, 0);
      if B.Shown then
      begin
        L := -1;
        for J := 0 to B.Members.Count - 1 do
        begin
          M := TDiagramMember(B.Members[J]);
          if M.Comp <> L then
          begin
            if L >= 0 then Inc(H, S(CompPad));
            L := M.Comp;
            SetLength(B.Seps, Length(B.Seps) + 1);   // three at most
            B.Seps[High(B.Seps)] := H;
            Inc(H, 1 + S(CompPad));
          end;
          M.Top := H;
          Inc(H, FRowH);
          W := Max(W, S(Pad) + FIcon + S(IconGap) + UITextWidth(DC, M.Caption) + S(Pad));
        end;
        Inc(H, S(CompPad));
      end
      else if not B.Foreign and (B.Members.Count = 0) then
      begin
        { a box without members: one empty compartment, as UML draws an empty class }
        SetLength(B.Seps, 1);
        B.Seps[0] := H;
        Inc(H, 1 + 2 * S(CompPad));
      end;
      W := Min(S(MaxBoxWidth), Max(S(MinBoxWidth), W));
      B.R := Rect(0, 0, W, H);
      B.Layer := -1;
    end;
    if FLayout = dlMatrix then
    begin
      { a row's head: its number, its icon and its name (in bold: the widest); the cells as wide as the
        columns' numbers and as high as a row }
      SelectObject(DC, FFont.Handle);
      FNumW := UITextWidth(DC, StringOfChar('8', Length(IntToStr(Max(9, FBoxes.Count)))));
      FCell := Max(FRowH, FNumW + S(6));
      W := 0;
      SelectObject(DC, FBoldFont.Handle);
      for I := 0 to FBoxes.Count - 1 do W := Max(W, UITextWidth(DC, TDiagramBox(FBoxes[I]).Name));
      FHeadW := S(Pad) + FNumW + S(IconGap) + FIcon + S(IconGap) + W + S(Pad);
      for I := 0 to FBoxes.Count - 1 do TDiagramBox(FBoxes[I]).R := Rect(0, 0, FHeadW, FCell);
    end;
    SelectObject(DC, OldFont);
  finally
    DeleteDC(DC);
  end;
  MaxLayer := 0;
  for I := 0 to FBoxes.Count - 1 do MaxLayer := Max(MaxLayer, LayerOf(TDiagramBox(FBoxes[I])));
  if FNear then LowerBases(MaxLayer);
  { a box with neither ancestors nor descendants here comes after the hierarchy, in rows of its
    own: the hierarchy stays together at the top }
  if MaxLayer > 0 then
  begin
    Layer := TList.Create;
    try
      for I := 0 to FBoxes.Count - 1 do
      begin
        B := TDiagramBox(FBoxes[I]);
        for J := 0 to B.BaseBoxes.Count - 1 do
          if Layer.IndexOf(B.BaseBoxes[J]) < 0 then Layer.Add(B.BaseBoxes[J]);
      end;
      for I := 0 to FBoxes.Count - 1 do
      begin
        B := TDiagramBox(FBoxes[I]);
        if (B.BaseBoxes.Count = 0) and (Layer.IndexOf(B) < 0) then B.Layer := MaxLayer + 1;
      end;
      Inc(MaxLayer);
    finally
      Layer.Free;
    end;
  end;
  FMaxLayer := MaxLayer;
end;

{ the measured boxes in their places (Place) and the lines between them (Route), for the window's
  width }
procedure TSdDiagramView.Arrange;
var
  WrapRight, Pass, Shift, I: Integer;
  B: TDiagramBox;
begin
  FOrder.Clear;
  for I := 0 to FBoxes.Count - 1 do
  begin
    B := TDiagramBox(FBoxes[I]);
    B.Index := I;
    SetLength(B.Routes, 0);
    SetLength(B.Routes, B.BaseBoxes.Count);
  end;
  if HandleAllocated then FLayoutWidth := Width else FLayoutWidth := 0;
  { the rows wrap at the window's width at every zoom: zoomed out a row holds more boxes }
  if FLayoutWidth > 0 then WrapRight := FLayoutWidth - GetSystemMetrics(SM_CXVSCROLL) - S(Margin)
  else WrapRight := 800;
  case FLayout of
    dlBands: PlaceBands(WrapRight);
    dlMatrix: PlaceMatrix;
  else
    if FGroups.Count > 0 then
      PlaceClusters(WrapRight)
    else
      { placed twice when lanes are needed: again in the width they leave }
      for Pass := 0 to 1 do
      begin
        Shift := Route(Place(WrapRight, FMaxLayer));
        { lanes that would leave less than half of the width: the rows keep it, the diagram grows wider }
        if (Shift = 0) or (Shift > WrapRight div 2) then Break;
        WrapRight := Max(S(Margin + MinBoxWidth), WrapRight - Shift);
      end;
    if not FLanes then SpreadLinkEnds;
  end;
end;

{ the box's line to its base K is drawn whether a box is chosen or not: not a quiet one, not one other lines
  imply (FHideIndirect), not one between two groups' frames (dlLayers: their groups' line stands for it) }
function TSdDiagramView.LinkAlways(Box: TObject; K: Integer): Boolean;
var
  B: TDiagramBox;
begin
  B := TDiagramBox(Box);
  Result := not B.Quiet[K] and not B.Hidden[K] and
    ((FLayout <> dlLayers) or (FGroups.Count = 0) or (B.Group = TDiagramBox(B.BaseBoxes[K]).Group));
end;

{ dlLayers' straight lines: their ends spread along the sides they meet (TLinkEnds) - the boxes' lines drawn
  for every box (not the quiet ones, those other lines imply, those between two groups: they go from side's
  middle to side's middle while their box is chosen) as two corners of their TRoute, the groups' lines in their
  SP and TP }
procedure TSdDiagramView.SpreadLinkEnds;
var
  Ends: TLinkEnds;
  Idx: TIntArray;
  I, K, N: Integer;
  B, Base: TDiagramBox;
  L: TDiagramGroupLink;
  SP, TP: TPoint;
begin
  Ends := TLinkEnds.Create;
  try
    N := 0;
    for I := 0 to FBoxes.Count - 1 do Inc(N, TDiagramBox(FBoxes[I]).BaseBoxes.Count);
    SetLength(Idx, 2 * (N + FGroupLinks.Count));
    N := 0;
    for I := 0 to FBoxes.Count - 1 do
    begin
      B := TDiagramBox(FBoxes[I]);
      for K := 0 to B.BaseBoxes.Count - 1 do
      begin
        if not LinkAlways(B, K) then Continue;
        Base := TDiagramBox(B.BaseBoxes[K]);
        FacingEnds(B.R, Base.R, SP, TP);
        Idx[N] := Ends.Add(I, B.R, SP, TP);
        Idx[N + 1] := Ends.Add(Base.Index, Base.R, TP, SP);
        Inc(N, 2);
      end;
    end;
    for I := 0 to FGroupLinks.Count - 1 do
    begin
      L := TDiagramGroupLink(FGroupLinks[I]);
      FacingEnds(L.From.R, L.Dest.R, SP, TP);
      L.SP := SP;
      L.TP := TP;
      if L.Hidden then Continue;
      Idx[N] := Ends.Add(FBoxes.Count + FGroups.IndexOf(L.From), L.From.R, SP, TP);
      Idx[N + 1] := Ends.Add(FBoxes.Count + FGroups.IndexOf(L.Dest), L.Dest.R, TP, SP);
      Inc(N, 2);
    end;
    Ends.Spread;
    N := 0;
    for I := 0 to FBoxes.Count - 1 do
    begin
      B := TDiagramBox(FBoxes[I]);
      for K := 0 to B.BaseBoxes.Count - 1 do
      begin
        if not LinkAlways(B, K) then Continue;
        SetLength(B.Routes[K].Pts, 2);
        B.Routes[K].Pts[0] := Ends.Pt[Idx[N]];
        B.Routes[K].Pts[1] := Ends.Pt[Idx[N + 1]];
        Inc(N, 2);
      end;
    end;
    for I := 0 to FGroupLinks.Count - 1 do
    begin
      L := TDiagramGroupLink(FGroupLinks[I]);
      if L.Hidden then Continue;
      L.SP := Ends.Pt[Idx[N]];
      L.TP := Ends.Pt[Idx[N + 1]];
      Inc(N, 2);
    end;
  finally
    Ends.Free;
  end;
end;

{ the groups' links to one another (Bases, a group's layer by them) and the lines between two groups that
  stand for the boxes' (FGroupLinks: their count, dashed when all are, marked when one is; FHideIndirect -
  those the others imply hidden, as the boxes' are) }
procedure TSdDiagramView.LinkGroups;
var
  I, K, J: Integer;
  B: TDiagramBox;
  G, H: TDiagramGroup;
  L: TDiagramGroupLink;
  From, Dest: TIntArray;
  Hidden: array of Boolean;
begin
  for I := 0 to FGroupLinks.Count - 1 do TObject(FGroupLinks[I]).Free;
  FGroupLinks.Clear;
  for I := 0 to FGroups.Count - 1 do
  begin
    G := TDiagramGroup(FGroups[I]);
    G.Bases.Clear;
    G.Layer := -1;
  end;
  for I := 0 to FBoxes.Count - 1 do
  begin
    B := TDiagramBox(FBoxes[I]);
    G := B.Group;
    if G = nil then Continue;
    for K := 0 to B.BaseBoxes.Count - 1 do
    begin
      H := TDiagramBox(B.BaseBoxes[K]).Group;
      if (H = nil) or (H = G) then Continue;
      if G.Bases.IndexOf(H) < 0 then G.Bases.Add(H);
      L := nil;
      for J := 0 to FGroupLinks.Count - 1 do
        if (TDiagramGroupLink(FGroupLinks[J]).From = G) and (TDiagramGroupLink(FGroupLinks[J]).Dest = H) then
        begin
          L := FGroupLinks[J];
          Break;
        end;
      if L = nil then
      begin
        L := TDiagramGroupLink.Create;
        FGroupLinks.Add(L);
        L.From := G;
        L.Dest := H;
        L.Dashed := True;
      end;
      Inc(L.Count);
      if not B.Dashed[K] then L.Dashed := False;
      if B.LinkMarked[K] then L.Marked := True;
    end;
  end;
  for I := 0 to FGroups.Count - 1 do GroupLayerOf(TDiagramGroup(FGroups[I]));
  if not FHideIndirect or (FGroupLinks.Count = 0) then Exit;
  SetLength(From, FGroupLinks.Count);
  SetLength(Dest, FGroupLinks.Count);
  SetLength(Hidden, FGroupLinks.Count);
  for J := 0 to FGroupLinks.Count - 1 do
  begin
    L := FGroupLinks[J];
    From[J] := FGroups.IndexOf(L.From);
    Dest[J] := FGroups.IndexOf(L.Dest);
    Hidden[J] := False;
  end;
  HideImpliedLinks(FGroups.Count, From, Dest, Hidden);
  for J := 0 to FGroupLinks.Count - 1 do TDiagramGroupLink(FGroupLinks[J]).Hidden := Hidden[J];
end;

{ dlLayers with groups: each group a frame - its caption on top, its boxes inside in the order of their layers,
  in rows about as wide as the frame is high -, the frames in the order of their layers by the groups' links (the groups used first)
  side by side, a row full at WrapRight going on below }
procedure TSdDiagramView.PlaceClusters(WrapRight: Integer);
var
  I, K, N, X, W, H, GW, RowTop, RowH, Sum, Widest, Pad2: Integer;
  G: TDiagramGroup;
  B: TDiagramBox;
  List, Boxes: TList;
  First: Boolean;
begin
  LinkGroups;
  Pad2 := S(ClusterPad);
  List := TList.Create;
  Boxes := TList.Create;
  try
    { inside each frame: the boxes by their layers (the units used first) in rows wrapping at the frame's width;
      their places relative to the frame's top left for now, the frame's size in G.R }
    for I := 0 to FGroups.Count - 1 do
    begin
      G := TDiagramGroup(FGroups[I]);
      N := G.Boxes.Count;
      Sum := 0;
      Widest := 0;
      for K := 0 to N - 1 do
      begin
        B := TDiagramBox(G.Boxes[K]);
        Inc(Sum, B.R.Right - B.R.Left + S(ColGap));
        Widest := Max(Widest, B.R.Right - B.R.Left);
      end;
      if N > 0 then GW := Round(Sum / N * Sqrt(N * 1.5)) else GW := 0;
      GW := Max(Widest, Min(GW, WrapRight - S(Margin) - 2 * Pad2));
      List.Clear;
      for K := 0 to N - 1 do List.Add(G.Boxes[K]);
      List.Sort(CompareLayer);
      X := Pad2;
      RowTop := FHeadH + Pad2;
      RowH := 0;
      W := 0;
      First := True;
      for K := 0 to List.Count - 1 do
      begin
        B := TDiagramBox(List[K]);
        if not First and (X + B.R.Right - B.R.Left > Pad2 + GW) then
        begin
          Inc(RowTop, RowH + S(RowGap) div 2);
          RowH := 0;
          X := Pad2;
        end;
        H := B.R.Bottom - B.R.Top;
        B.R := Rect(X, RowTop, X + B.R.Right - B.R.Left, RowTop + H);
        RowH := Max(RowH, H);
        W := Max(W, B.R.Right);
        Inc(X, B.R.Right - B.R.Left + S(ColGap));
        First := False;
      end;
      G.R := Rect(0, 0, Max(W + Pad2, S(MinBoxWidth)), RowTop + RowH + Pad2);
    end;
    { the frames by their layers (the groups used first), side by side in rows that wrap at WrapRight }
    List.Clear;
    for I := 0 to FGroups.Count - 1 do List.Add(FGroups[I]);
    List.Sort(CompareGroupLayer);
    FSize := Point(0, 0);
    X := S(Margin);
    RowTop := S(Margin) + FTopSpace;
    RowH := 0;
    for I := 0 to List.Count - 1 do
    begin
      G := TDiagramGroup(List[I]);
      W := G.R.Right - G.R.Left;
      H := G.R.Bottom - G.R.Top;
      if (X > S(Margin)) and (X + W > WrapRight) then
      begin
        Inc(RowTop, RowH + S(ClusterGap));
        RowH := 0;
        X := S(Margin);
      end;
      G.R := Rect(X, RowTop, X + W, RowTop + H);
      for K := 0 to G.Boxes.Count - 1 do OffsetRect(TDiagramBox(G.Boxes[K]).R, X, RowTop);
      RowH := Max(RowH, H);
      FSize.X := Max(FSize.X, G.R.Right + S(Margin));
      Inc(X, W + S(ClusterGap));
    end;
    FSize.Y := RowTop + RowH + S(Margin);
    { the keyboard's order: the frames from the top left, each one's boxes in their rows }
    List.Clear;
    for I := 0 to FGroups.Count - 1 do List.Add(FGroups[I]);
    List.Sort(CompareGroupPlace);
    for I := 0 to List.Count - 1 do
    begin
      Boxes.Assign(TDiagramGroup(List[I]).Boxes);
      Boxes.Sort(CompareBoxPlace);
      for K := 0 to Boxes.Count - 1 do FOrder.Add(Boxes[K]);
    end;
    { a box outside every group (none is made so): after them }
    for I := 0 to FBoxes.Count - 1 do
      if TDiagramBox(FBoxes[I]).Group = nil then
      begin
        B := TDiagramBox(FBoxes[I]);
        OffsetRect(B.R, S(Margin) - B.R.Left, FSize.Y - B.R.Top);
        FSize.Y := B.R.Bottom + S(Margin);
        FSize.X := Max(FSize.X, B.R.Right + S(Margin));
        FOrder.Add(B);
      end;
  finally
    Boxes.Free;
    List.Free;
  end;
end;

{ dlBands: the hub in the middle, the groups above it (not Below) as bands over it, the others under it, in
  the order they were added; a band its caption, then its boxes in rows - each row in two halves left and
  right of the trunk under the hub's middle, as wide as the window lets them be. The lines: from a box above
  down to a line under its row, along it to the trunk and down the trunk to the hub's top; from a box below up
  to a line above its row, along it and up the trunk to the hub's bottom; the arrow heads at the box used }
procedure TSdDiagramView.PlaceBands(WrapRight: Integer);
var
  RowFirst, RowSplit, RowEnd, RowLeftW, RowRightW: TIntArray;
  RowGroup: array of TDiagramGroup;
  Hub, B, Base: TDiagramBox;
  G: TDiagramGroup;
  I, K, J, R, NR, Gap, Trunk, Avail, Half, Limit, W, Best, LeftW, RightW, LeftExt, RightExt, HubW, Left0, CX, X,
    Y, RowTop, RowH: Integer;

  function BoxW(Index: Integer): Integer;
  begin
    with TDiagramBox(G.Boxes[Index]).R do Result := Right - Left;
  end;

  { the boxes S .. E - 1 of G side by side, Gap apart }
  function Span(S, E: Integer): Integer;
  var
    Q: Integer;
  begin
    Result := 0;
    for Q := S to E - 1 do
    begin
      if Q > S then Inc(Result, Gap);
      Inc(Result, BoxW(Q));
    end;
  end;

  procedure SetPts(Box: TDiagramBox; K: Integer; const P: array of TPoint);
  var
    Q: Integer;
  begin
    SetLength(Box.Routes[K].Pts, Length(P));
    for Q := 0 to High(P) do Box.Routes[K].Pts[Q] := P[Q];
  end;

  { a band's rows from the top, Y below the last }
  procedure PlaceRows(Below: Boolean);
  var
    Q, P: Integer;
  begin
    for Q := 0 to NR - 1 do
    begin
      if RowGroup[Q].Below <> Below then Continue;
      G := RowGroup[Q];
      if (Q = 0) or (RowGroup[Q - 1] <> G) then
      begin
        { the band's caption }
        G.R := Rect(S(Margin), Y, CX - Trunk div 2 - S(Pad), Y + FRowH);
        Inc(Y, FRowH + S(CaptionGap));
      end;
      if Below then RowTop := Y + 2 * S(BusTop) else RowTop := Y;
      RowH := 0;
      X := CX - Trunk div 2 - RowLeftW[Q];
      for P := RowFirst[Q] to RowEnd[Q] - 1 do
      begin
        if P = RowSplit[Q] then X := CX + Trunk - Trunk div 2;
        B := TDiagramBox(G.Boxes[P]);
        W := B.R.Right - B.R.Left;
        B.R := Rect(X, RowTop, X + W, RowTop + B.R.Bottom - B.R.Top);
        RowH := Max(RowH, B.R.Bottom - B.R.Top);
        Inc(X, W + Gap);
        FOrder.Add(B);
      end;
      for P := RowFirst[Q] to RowEnd[Q] - 1 do
      begin
        B := TDiagramBox(G.Boxes[P]);
        if Below then B.Bus := Y + S(BusTop)
        else B.Bus := RowTop + RowH + S(ArrowLen) + S(BusTop);
      end;
      if Below then Y := RowTop + RowH + S(BandRowGap)
      else Y := RowTop + RowH + S(ArrowLen) + S(BusTop) + S(BandRowGap);
      FSize.X := Max(FSize.X, X - Gap + S(Margin));
      if (Q = NR - 1) or (RowGroup[Q + 1] <> G) then Inc(Y, S(BandGap));
    end;
  end;

begin
  Hub := TDiagramBox(FHub);
  Gap := S(ColGap);
  Trunk := S(TrunkGap);
  Avail := Max(S(MinBoxWidth), WrapRight - S(Margin) - Trunk);
  { the rows: as many boxes as half the width holds left of the trunk, then right of it (a box wider than
    that alone in its half); the last row of a band split where its halves are nearest in width }
  Half := Max(S(MinBoxWidth), Avail div 2);
  NR := 0;
  for I := 0 to FGroups.Count - 1 do
  begin
    G := TDiagramGroup(FGroups[I]);
    K := 0;
    while K < G.Boxes.Count do
    begin
      J := K + 1;
      W := BoxW(K);
      while (J < G.Boxes.Count) and (W + Gap + BoxW(J) <= Half) do
      begin
        Inc(W, Gap + BoxW(J));
        Inc(J);
      end;
      Limit := W;
      R := J;
      W := 0;
      while (J < G.Boxes.Count) and (((W = 0) and (BoxW(J) <= Half)) or ((W > 0) and (W + Gap + BoxW(J) <= Half))) do
      begin
        if W > 0 then Inc(W, Gap);
        Inc(W, BoxW(J));
        Inc(J);
      end;
      Limit := Max(Limit, W);
      if NR >= Length(RowFirst) then
      begin
        SetLength(RowFirst, 2 * NR + 4);
        SetLength(RowSplit, 2 * NR + 4);
        SetLength(RowEnd, 2 * NR + 4);
        SetLength(RowLeftW, 2 * NR + 4);
        SetLength(RowRightW, 2 * NR + 4);
        SetLength(RowGroup, 2 * NR + 4);
      end;
      RowFirst[NR] := K;
      RowEnd[NR] := J;
      RowGroup[NR] := G;
      RowSplit[NR] := R;
      RowLeftW[NR] := Span(K, R);
      RowRightW[NR] := Span(R, J);
      if J = G.Boxes.Count then
      begin
        Best := Abs(RowLeftW[NR] - RowRightW[NR]);
        for R := K to J do
        begin
          LeftW := Span(K, R);
          RightW := Span(R, J);
          if (Abs(LeftW - RightW) < Best) and (LeftW <= Limit) and (RightW <= Limit) then
          begin
            Best := Abs(LeftW - RightW);
            RowSplit[NR] := R;
            RowLeftW[NR] := LeftW;
            RowRightW[NR] := RightW;
          end;
        end;
      end;
      Inc(NR);
      K := J;
    end;
  end;
  { the trunk's x: the widest halves left and right of it, the hub across it; the whole in the window's
    middle when it fits }
  if Hub <> nil then HubW := Hub.R.Right - Hub.R.Left else HubW := 0;
  LeftExt := HubW div 2;
  RightExt := HubW - HubW div 2;
  for I := 0 to NR - 1 do
  begin
    LeftExt := Max(LeftExt, RowLeftW[I] + Trunk div 2);
    RightExt := Max(RightExt, RowRightW[I] + Trunk - Trunk div 2);
  end;
  Left0 := S(Margin);
  if Left0 + LeftExt + RightExt < WrapRight then Left0 := S(Margin) + (WrapRight - S(Margin) - LeftExt - RightExt) div 2;
  CX := Left0 + LeftExt;
  FSize := Point(0, 0);
  Y := S(Margin) + FTopSpace;
  PlaceRows(False);
  if Hub <> nil then
  begin
    W := Hub.R.Right - Hub.R.Left;
    Hub.R := Rect(CX - W div 2, Y, CX - W div 2 + W, Y + Hub.R.Bottom - Hub.R.Top);
    FOrder.Add(Hub);
    FSize.X := Max(FSize.X, Hub.R.Right + S(Margin));
    Y := Hub.R.Bottom + S(BandGap) + S(BandRowGap);
  end;
  PlaceRows(True);
  FSize.Y := Y + S(Margin);
  for I := 0 to FGroups.Count - 1 do
  begin
    G := TDiagramGroup(FGroups[I]);
    FSize.X := Max(FSize.X, G.R.Left + S(MinBoxWidth));
  end;
  { a box in no band but the hub (none is made so): under the rest }
  for I := 0 to FBoxes.Count - 1 do
  begin
    B := TDiagramBox(FBoxes[I]);
    if (B.Group <> nil) or (B = Hub) then Continue;
    OffsetRect(B.R, S(Margin) - B.R.Left, FSize.Y - B.R.Top);
    FSize.Y := B.R.Bottom + S(Margin);
    FSize.X := Max(FSize.X, B.R.Right + S(Margin));
    FOrder.Add(B);
  end;
  { the lines between the hub and the bands' boxes as trees through the trunk; any other straight }
  if Hub = nil then Exit;
  for I := 0 to FBoxes.Count - 1 do
  begin
    B := TDiagramBox(FBoxes[I]);
    for K := 0 to B.BaseBoxes.Count - 1 do
    begin
      Base := TDiagramBox(B.BaseBoxes[K]);
      if (B = Hub) and (Base.Group <> nil) and not Base.Group.Below then
        SetPts(B, K, [Point(CX, Hub.R.Top - 1), Point(CX, Base.Bus), Point(Base.Center, Base.Bus),
          Point(Base.Center, Base.R.Bottom)])
      else if (Base = Hub) and (B.Group <> nil) and not B.Group.Below then
        SetPts(B, K, [Point(B.Center, B.R.Bottom), Point(B.Center, B.Bus), Point(CX, B.Bus),
          Point(CX, Hub.R.Top - 1)])
      else if (Base = Hub) and (B.Group <> nil) then
        SetPts(B, K, [Point(B.Center, B.R.Top - 1), Point(B.Center, B.Bus), Point(CX, B.Bus),
          Point(CX, Hub.R.Bottom)]);
    end;
  end;
end;

{ dlMatrix: a row per box under the columns' numbers - by group (their layers by their links, then the order
  they were added in; a caption line before each), inside one by layer, then by name -; a box's number is its
  row's and its column's }
procedure TSdDiagramView.PlaceMatrix;
var
  Groups, List: TList;
  I, K, Y, Num, X0: Integer;
  G: TDiagramGroup;
  B: TDiagramBox;
begin
  Groups := TList.Create;
  List := TList.Create;
  try
    if FGroups.Count > 0 then
    begin
      LinkGroups;
      for I := 0 to FGroups.Count - 1 do Groups.Add(FGroups[I]);
      Groups.Sort(CompareGroupLayer);
    end;
    { the boxes outside every group first (all of them without groups) }
    Groups.Insert(0, nil);
    Y := S(Margin) + FTopSpace + FCell;
    Num := 0;
    FSize := Point(0, 0);
    for I := 0 to Groups.Count - 1 do
    begin
      G := Groups[I];
      List.Clear;
      for K := 0 to FBoxes.Count - 1 do
        if TDiagramBox(FBoxes[K]).Group = G then List.Add(FBoxes[K]);
      if List.Count = 0 then Continue;
      List.Sort(CompareLayerName);
      if G <> nil then
      begin
        G.R := Rect(S(Margin), Y, S(Margin), Y + FRowH);
        Inc(Y, FRowH);
      end;
      for K := 0 to List.Count - 1 do
      begin
        B := TDiagramBox(List[K]);
        Inc(Num);
        B.Num := Num;
        B.R := Rect(S(Margin), Y, S(Margin) + FHeadW, Y + FCell);
        Inc(Y, FCell);
        FOrder.Add(B);
      end;
    end;
    X0 := S(Margin) + FHeadW;
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      B.ColX := X0 + (B.Num - 1) * FCell;
    end;
    FSize := Point(X0 + Num * FCell + S(Margin), Y + S(Margin));
    for I := 0 to FGroups.Count - 1 do TDiagramGroup(FGroups[I]).R.Right := X0 + Num * FCell;
  finally
    List.Free;
    Groups.Free;
  end;
end;

{ Layout, Box (when it is laid out) staying where it is in the window: its point under At (a
  client point) under At again, that point's offset in the box scaled from OldZoom, the zoom Box
  was laid out at, to FZoom }
procedure TSdDiagramView.LayoutKeeping(Box: TObject; const At: TPoint; OldZoom: Integer);
var
  B: TDiagramBox;
  Off: TPoint;
begin
  B := TDiagramBox(Box);
  if B <> nil then
    Off := Point(MulDiv(FOrigin.X + At.X - B.R.Left, FZoom, OldZoom),
      MulDiv(FOrigin.Y + At.Y - B.R.Top, FZoom, OldZoom));
  Layout;
  if B <> nil then FOrigin := Point(B.R.Left + Off.X - At.X, B.R.Top + Off.Y - At.Y);
  UpdateScrollBars;
  Invalidate;
end;

{ the box under P (diagram coordinates), else the nearest one; nil: no box laid out }
function TSdDiagramView.BoxNear(const P: TPoint): TObject;
var
  I, D, Best: Integer;
  R: TRect;
begin
  Result := nil;
  Best := MaxInt;
  for I := 0 to FOrder.Count - 1 do
  begin
    R := TDiagramBox(FOrder[I]).R;
    { how far P lies outside R (0: inside), each axis's distance added }
    D := Max(0, Max(R.Left - P.X, P.X - R.Right)) + Max(0, Max(R.Top - P.Y, P.Y - R.Bottom));
    if D < Best then
    begin
      Best := D;
      Result := FOrder[I];
      if D = 0 then Exit;
    end;
  end;
end;

{ the client's middle: the point a zoom without a pointer keeps }
function TSdDiagramView.Middle: TPoint;
begin
  Result := Point(ClientWidth div 2, ClientHeight div 2);
end;

{ the boxes in their places, layer after layer, each as near as it can be under the middle of its
  bases, a row full at WrapRight going on in a row below; the number of rows }
function TSdDiagramView.Place(WrapRight, MaxLayer: Integer): Integer;
var
  I, K, L, W, H, Y, X, RowTop, RowH: Integer;
  B: TDiagramBox;
  Layer: TList;
  First: Boolean;
begin
  FOrder.Clear;
  FSize := Point(0, 0);
  Y := S(Margin) + FTopSpace;
  Result := 0;
  Layer := TList.Create;
  try
    for L := 0 to MaxLayer do
    begin
      Layer.Clear;
      for I := 0 to FBoxes.Count - 1 do
      begin
        B := TDiagramBox(FBoxes[I]);
        if B.Layer <> L then Continue;
        B.Want := 0;
        if B.BaseBoxes.Count > 0 then
        begin
          for K := 0 to B.BaseBoxes.Count - 1 do Inc(B.Want, TDiagramBox(B.BaseBoxes[K]).Center);
          B.Want := B.Want div B.BaseBoxes.Count - (B.R.Right - B.R.Left) div 2;
        end;
        Layer.Add(B);
      end;
      if Layer.Count = 0 then Continue;
      Layer.Sort(CompareWant);
      X := S(Margin);
      RowTop := Y;
      RowH := 0;
      First := True;
      for I := 0 to Layer.Count - 1 do
      begin
        B := TDiagramBox(Layer[I]);
        W := B.R.Right - B.R.Left;
        H := B.R.Bottom - B.R.Top;
        X := Max(X, B.Want);
        if not First and (X + W > WrapRight) then
        begin
          RowTop := RowTop + RowH + S(RowGap);
          RowH := 0;
          Inc(Result);
          X := Max(S(Margin), B.Want);
          First := True;
        end;
        if First and (X + W > WrapRight) then X := Max(S(Margin), WrapRight - W);
        B.R := Rect(X, RowTop, X + W, RowTop + H);
        B.Row := Result;
        FOrder.Add(B);
        RowH := Max(RowH, H);
        FSize.X := Max(FSize.X, B.R.Right + S(Margin));
        Inc(X, W + S(ColGap));
        First := False;
      end;
      Y := RowTop + RowH + S(RowGap);
      Inc(Result);
    end;
    FSize.Y := Y - S(RowGap) + S(Margin);
  finally
    Layer.Free;
  end;
end;

{ The lines from each box to its bases. Up from the box's top to a line above its row (one height
  per base the row's boxes have), along it, up to the base's arrow head - when the base is in the
  row just above. A base further up is reached through a lane at the diagram's left edge, so that
  no line runs behind a box: along the line above the row to the base's lane, up the lane, along a
  line below the base's row (one height per base there) and up to the arrow head. Every line to a
  base shares its lane - they all end at its one arrow head -, and bases whose lanes' stretches do
  not meet share a lane; the boxes move right to make room for them (the result: by how much). }
function TSdDiagramView.Route(Rows: Integer): Integer;
var
  RowBottom: array of Integer;
  LaneEnd: array of Integer;
  SpanTop, SpanBottom, SpanBelow, SpanLane, Order: array of Integer;
  RowBases, LongBases: TList;
  I, J, K, N, Last, Lane, Lanes, Tmp, Q: Integer;
  B, Base: TDiagramBox;
begin
  Result := 0;
  Lanes := 0;
  SetLength(RowBottom, Rows + 1);
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    if (B.Row >= 0) and (B.Row <= Rows) then RowBottom[B.Row] := Max(RowBottom[B.Row], B.R.Bottom);
  end;
  RowBases := TList.Create;
  LongBases := TList.Create;
  try
    Last := -1;
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      if B.Row <> Last then RowBases.Clear;
      Last := B.Row;
      SetLength(B.Routes, B.BaseBoxes.Count);
      for J := 0 to B.BaseBoxes.Count - 1 do
      begin
        Base := TDiagramBox(B.BaseBoxes[J]);
        if RowBases.IndexOf(Base) < 0 then RowBases.Add(Base);
        B.Routes[J].Bus := B.R.Top - S(BusTop) - (RowBases.IndexOf(Base) mod BusCount) * S(BusStep);
        B.Routes[J].Long := FLanes and (Base.Row <> B.Row - 1);
        if not B.Routes[J].Long then Continue;
        { the line below the base's row: one height per base of that row reached so; the stretch of
          the base's lane: from there to the lowest line above a row it comes from }
        Q := LongBases.IndexOf(Base);
        if Q < 0 then
        begin
          Q := LongBases.Add(Base);
          N := 0;
          for K := 0 to Q - 1 do
            if TDiagramBox(LongBases[K]).Row = Base.Row then Inc(N);
          SetLength(SpanBelow, Q + 1);
          SetLength(SpanTop, Q + 1);
          SetLength(SpanBottom, Q + 1);
          SpanBelow[Q] := RowBottom[Max(0, Min(Rows, Base.Row))] + S(ArrowLen) + S(BelowTop) +
            (N mod BelowCount) * S(BusStep);
          SpanTop[Q] := SpanBelow[Q];
          SpanBottom[Q] := SpanBelow[Q];
        end;
        B.Routes[J].Below := SpanBelow[Q];
        SpanTop[Q] := Min(SpanTop[Q], B.Routes[J].Bus);
        SpanBottom[Q] := Max(SpanBottom[Q], B.Routes[J].Bus);
      end;
    end;
    { the lanes: the bases' stretches by their tops, each in the first lane that is free there }
    N := LongBases.Count;
    SetLength(Order, N);
    SetLength(SpanLane, N);
    for I := 0 to N - 1 do Order[I] := I;
    for I := 0 to N - 2 do
      for K := I + 1 to N - 1 do
        if SpanTop[Order[K]] < SpanTop[Order[I]] then
        begin
          Tmp := Order[I];
          Order[I] := Order[K];
          Order[K] := Tmp;
        end;
    for I := 0 to N - 1 do
    begin
      Q := Order[I];
      Lane := 0;
      while (Lane < Lanes) and (LaneEnd[Lane] + S(BusStep) > SpanTop[Q]) do Inc(Lane);
      if Lane = Lanes then
      begin
        Inc(Lanes);
        if Lanes > Length(LaneEnd) then SetLength(LaneEnd, 2 * Lanes);
      end;
      LaneEnd[Lane] := SpanBottom[Q];
      SpanLane[Q] := Lane;
    end;
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      for J := 0 to B.BaseBoxes.Count - 1 do
        if B.Routes[J].Long then
          B.Routes[J].Lane := S(Margin) + SpanLane[LongBases.IndexOf(B.BaseBoxes[J])] * S(LaneStep);
    end;
  finally
    LongBases.Free;
    RowBases.Free;
  end;
  if Lanes > 0 then
  begin
    Result := Lanes * S(LaneStep) + S(LaneGap);
    for I := 0 to FOrder.Count - 1 do OffsetRect(TDiagramBox(FOrder[I]).R, Result, 0);
    Inc(FSize.X, Result);
  end;
end;
{ --- open and closed boxes, the zoom --- }

procedure TSdDiagramView.SetOpen(Box: TObject; Value: Boolean);
var
  B: TDiagramBox;
begin
  B := TDiagramBox(Box);
  if (B = nil) or not B.HasButton or (B.Open = Value) or (FLayout = dlMatrix) then Exit;
  B.Open := Value;
  if (FSel = B) and not Value then FSelMember := -1;
  LayoutKeeping(B, Point(0, 0), FZoom);
end;

procedure TSdDiagramView.ExpandAll(Value: Boolean);
var
  I: Integer;
begin
  if FLayout = dlMatrix then Exit;
  for I := 0 to FBoxes.Count - 1 do
    with TDiagramBox(FBoxes[I]) do
      if HasButton then Open := Value;
  if not Value then FSelMember := -1;
  LayoutKeeping(FSel, Point(0, 0), FZoom);
end;

function TSdDiagramView.CanExpand: Boolean;
var
  I: Integer;
begin
  Result := FLayout <> dlMatrix;
  if not Result then Exit;
  for I := 0 to FBoxes.Count - 1 do
    with TDiagramBox(FBoxes[I]) do
      if HasButton and not Open then Exit;
  Result := False;
end;

function TSdDiagramView.CanCollapse: Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to FBoxes.Count - 1 do
    with TDiagramBox(FBoxes[I]) do
      if HasButton and Open then Exit;
  Result := False;
end;

{ the zoom, the boxes laid out again for it (the rows wrap at the window's width, so a box may
  go to another row); the box under Anchor (a client point) - else the nearest one - stays under
  it, the point of it at Anchor scaled with the box }
procedure TSdDiagramView.SetZoom(Value: Integer; const Anchor: TPoint);
var
  Keep: TObject;
  Old: Integer;
begin
  if Value < MinZoom then Value := MinZoom;
  if Value > MaxZoom then Value := MaxZoom;
  if Value = FZoom then Exit;
  Keep := BoxNear(Point(FOrigin.X + Anchor.X, FOrigin.Y + Anchor.Y));
  Old := FZoom;
  FZoom := Value;
  LayoutKeeping(Keep, Anchor, Old);
  if not FFitting then PointerAgain;
  ZoomChanged(Self);
end;

{ the pointer for the new zoom at once (SdZoom: Windows asks only when the mouse moves) }
procedure TSdDiagramView.PointerAgain;
begin
  if HandleAllocated then ChooseCursorAgain(Handle);
end;

{ the arrow at the zoom over all of the view (SdZoom's TSdZoomCursors); the scroll bars' and the
  controls' on it their own }
procedure TSdDiagramView.WMSetCursor(var Message: TWMSetCursor);
begin
  if (Message.CursorWnd = Handle) and (Message.HitTest = HTCLIENT) and (FZoom <> 100) then
  begin
    FCursors.Show(LoadCursor(0, IDC_ARROW), FZoom);
    Message.Result := 1;
  end
  else
    inherited;
end;

{ Delta steps of SdZoom's 5 % up (> 0) or down }
procedure TSdDiagramView.StepZoom(Delta: Integer; const Anchor: TPoint);
begin
  SetZoom(ZoomPercentStep(FZoom, Delta, MinZoom, MaxZoom), Anchor);
end;

procedure TSdDiagramView.ZoomIn;
begin
  StepZoom(1, Middle);
end;

procedure TSdDiagramView.ZoomOut;
begin
  StepZoom(-1, Middle);
end;

function TSdDiagramView.CanZoomIn: Boolean;
begin
  Result := CanZoom(1);
end;

function TSdDiagramView.CanZoomOut: Boolean;
begin
  Result := CanZoom(-1);
end;

function TSdDiagramView.ZoomPercent: Integer;
begin
  Result := FZoom;
end;

function TSdDiagramView.CanZoom(Delta: Integer): Boolean;
begin
  Result := CanStepZoom(FZoom, Delta, MinZoom, MaxZoom);
end;

procedure TSdDiagramView.ZoomStep(Delta: Integer; AtPoint: Boolean; const At: TPoint);
begin
  if AtPoint then StepZoom(Delta, ScreenToClient(At))
  else StepZoom(Delta, Middle);
end;

procedure TSdDiagramView.ZoomTo(Percent: Integer);
begin
  SetZoom(Percent, Middle);
end;

{ a diagram has a Fit (an empty one keeps its zoom) }
function TSdDiagramView.CanZoomFit: Boolean;
begin
  Result := True;
end;

{ the whole diagram in the window, the top left in view: the largest zoom at which it fits, found
  by halving the range - the rows wrap anew at each zoom, so its size does not scale with it. The
  window without scroll bars: a diagram that fits shows none }
procedure TSdDiagramView.ZoomFit;
var
  Lo, Hi, Mid, CW, CH: Integer;
begin
  if (FBoxes.Count = 0) or (FSize.X <= 0) or (FSize.Y <= 0) then Exit;
  CW := Width;
  CH := Height;                 // FSize.Y counts FTopSpace
  Lo := MinZoom;
  Hi := MaxZoom;
  FFitting := True;
  try
    while Lo < Hi do
    begin
      Mid := (Lo + Hi + 1) div 2;
      SetZoom(Mid, Point(0, 0));
      if (FSize.X <= CW) and (FSize.Y <= CH) then Lo := Mid else Hi := Mid - 1;
    end;
    SetZoom(Lo, Point(0, 0));
  finally
    FFitting := False;
  end;
  ScrollTo(0, 0);
  PointerAgain;
end;

procedure TSdDiagramView.ResetView;
var
  I: Integer;
begin
  FZoom := 100;
  for I := 0 to FBoxes.Count - 1 do TDiagramBox(FBoxes[I]).Open := False;
  FSel := nil;
  FSelMember := -1;
  FOrigin := Point(0, 0);
  Layout;
  UpdateScrollBars;
  Invalidate;
  PointerAgain;
  ZoomChanged(Self);
end;

{ --- scrolling --- }

{ the diagram, and under it room for the small picture: every box can be scrolled out from under it }
function TSdDiagramView.ContentSize: TPoint;
var
  R: TRect;
  Scale: Double;
begin
  Result := FSize;
  R := MiniRect(ClientWidth, ClientHeight, Scale);
  if not IsRectEmpty(R) then Inc(Result.Y, R.Bottom - R.Top + MiniMargin);
end;

function TSdDiagramView.LineSize: Integer;
begin
  Result := FRowH;
end;

procedure TSdDiagramView.ScrollBy(DX, DY: Integer);
begin
  ScrollTo(FOrigin.X + DX, FOrigin.Y + DY);
end;

{ the wheel scrolls (with Shift: sideways); with the zoom key it zooms at the pointer (SdZoom) }
function TSdDiagramView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  D: Integer;
begin
  Result := True;
  if ZoomByWheel(Self, FWheelZoom, WheelZooms(Shift), WheelDelta, MousePos) then Exit;
  D := -WheelDelta * 3 * FRowH div WHEEL_DELTA;
  if ssShift in Shift then ScrollBy(D, 0) else ScrollBy(0, D);
end;

procedure TSdDiagramView.Resize;
begin
  inherited;
  { another width wraps the rows elsewhere; the boxes' sizes stay (every change of them - the
    structure, the zoom, a box opened, the font - is a whole Layout) }
  if HandleAllocated and (Width <> FLayoutWidth) and (FBoxes.Count > 0) then Arrange;
  UpdateScrollBars;
  Invalidate;
end;

{ --- the selection, the mouse and the keyboard --- }

{ the box that opens and closes B, in the diagram's coordinates }
function TSdDiagramView.ButtonRect(Box: TObject): TRect;
var
  B: TDiagramBox;
  E: Integer;
begin
  B := TDiagramBox(Box);
  E := ExpandSize;
  Result.Left := B.R.Right - S(Pad) - E;
  Result.Top := B.R.Top + (FHeadH - E) div 2;
  Result.Right := Result.Left + E;
  Result.Bottom := Result.Top + E;
end;

{ dlMatrix: where the columns' numbers end (client y) and the rows' heads (client x) - both stay in the window
  as it scrolls }
function TSdDiagramView.MatrixHeadBottom: Integer;
begin
  Result := FTopSpace + S(Margin) + FCell;
end;

function TSdDiagramView.MatrixHeadRight: Integer;
begin
  Result := S(Margin) + FHeadW;
end;

{ dlMatrix: the box whose row lies at Y, whose column at X (diagram coordinates); nil none }
function TSdDiagramView.MatrixRowAt(Y: Integer): TObject;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FOrder.Count - 1 do
    with TDiagramBox(FOrder[I]) do
      if (Y >= R.Top) and (Y < R.Bottom) then
      begin
        Result := FOrder[I];
        Exit;
      end;
end;

function TSdDiagramView.MatrixColAt(X: Integer): TObject;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FOrder.Count - 1 do
    with TDiagramBox(FOrder[I]) do
      if (X >= ColX) and (X < ColX + FCell) then
      begin
        Result := FOrder[I];
        Exit;
      end;
end;

{ the member of Row that names Col's unit (the bundle: one of its units); -1 none }
function TSdDiagramView.UseMember(Row, Col: TObject): Integer;
var
  B, C: TDiagramBox;
  I, J: Integer;
begin
  Result := -1;
  B := TDiagramBox(Row);
  C := TDiagramBox(Col);
  if (B = nil) or (C = nil) then Exit;
  for I := 0 to B.Members.Count - 1 do
    if C.Bundle then
    begin
      for J := 0 to C.Members.Count - 1 do
        if SameText(TDiagramMember(B.Members[I]).Plain, TDiagramMember(C.Members[J]).Plain) then
        begin
          Result := I;
          Exit;
        end;
    end
    else if SameText(TDiagramMember(B.Members[I]).Plain, C.Name) then
    begin
      Result := I;
      Exit;
    end;
end;

{ what lies at the client point X, Y: a box, its member, its open/close box; dlMatrix - a row's head (Box), a
  column's number (Box: its unit), a cell (Box its row, Col its column) }
procedure TSdDiagramView.HitTest(X, Y: Integer; out Box: TObject; out Member: Integer; out OnButton: Boolean;
  out Col: TObject);
var
  I, J: Integer;
  B: TDiagramBox;
  P: TPoint;
  R: TRect;
begin
  Box := nil;
  Col := nil;
  Member := -1;
  OnButton := False;
  P := Point(X + FOrigin.X, Y + FOrigin.Y);
  if FLayout = dlMatrix then
  begin
    if Y < MatrixHeadBottom then
    begin
      if X >= MatrixHeadRight then Box := MatrixColAt(P.X);
    end
    else if X < MatrixHeadRight then
      Box := MatrixRowAt(P.Y)
    else
    begin
      Box := MatrixRowAt(P.Y);
      if Box <> nil then Col := MatrixColAt(P.X);
    end;
    Exit;
  end;
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    if not PtInRect(B.R, P) then Continue;
    Box := B;
    if B.HasButton then
    begin
      { the box and a few pixels around it }
      R := ButtonRect(B);
      InflateRect(R, S(3), S(3));
      OnButton := PtInRect(R, P);
    end;
    if B.Shown then
      for J := 0 to B.Members.Count - 1 do
        with TDiagramMember(B.Members[J]) do
          if (P.Y >= B.R.Top + Top) and (P.Y < B.R.Top + Top + FRowH) then Member := J;
    Exit;
  end;
end;

procedure TSdDiagramView.Select(Box: TObject; Member: Integer; Col: TObject);
begin
  if Box = nil then Col := nil;
  if (Box = FSel) and (Member = FSelMember) and (Col = FSelCol) then Exit;
  FSel := Box;
  FSelMember := Member;
  FSelCol := Col;
  Invalidate;
end;

{ the selected box, or the row of the selected member, scrolled into view; dlMatrix - its row (and the cell
  chosen) beside the heads }
procedure TSdDiagramView.MakeVisible;
var
  B: TDiagramBox;
  R: TRect;
  X, Y, Left, Top: Integer;
begin
  if FSel = nil then Exit;
  B := TDiagramBox(FSel);
  R := B.R;
  Left := 0;
  Top := FTopSpace;
  if FLayout = dlMatrix then
  begin
    Left := MatrixHeadRight;
    Top := MatrixHeadBottom;
    if FSelCol <> nil then
    begin
      R.Left := TDiagramBox(FSelCol).ColX;
      R.Right := R.Left + FCell;
    end
    else
      R.Right := R.Left;          // the row alone: no sideways scroll
  end;
  if FSelMember >= 0 then
  begin
    R.Top := B.R.Top + TDiagramMember(B.Members[FSelMember]).Top;
    R.Bottom := R.Top + FRowH;
  end;
  X := FOrigin.X;
  Y := FOrigin.Y;
  if (FLayout <> dlMatrix) or (FSelCol <> nil) then
  begin
    if R.Right - X > ClientWidth then X := R.Right - ClientWidth + S(Margin);
    if R.Left - X < Left then X := R.Left - Left - S(Margin);
  end;
  if R.Bottom - Y > ClientHeight then Y := R.Bottom - ClientHeight + S(Margin);
  if R.Top - Y < Top then Y := R.Top - Top - S(Margin);
  if FLayout = dlMatrix then
  begin
    { the heads stay where they are: only the cells scroll under them }
    if (FSelCol <> nil) and (R.Left - X < Left) then X := R.Left - Left;
    if R.Top - Y < Top then Y := R.Top - Top;
  end;
  ScrollTo(X, Y);
end;

{ the chosen box's or member's declaration; a matrix's cell - the place of its row's clause that names its
  column's unit; nothing for a member without a place (Line 0) }
procedure TSdDiagramView.GotoSelected;
var
  B: TDiagramBox;
  M: Integer;
begin
  if (FSel = nil) or not Assigned(FOnGoto) then Exit;
  B := TDiagramBox(FSel);
  if B.Foreign then Exit;                       // outside: nowhere to go
  M := FSelMember;
  if FSelCol <> nil then
  begin
    M := UseMember(FSel, FSelCol);
    if M < 0 then Exit;
  end;
  if M >= 0 then
  begin
    with TDiagramMember(B.Members[M]) do
      if Line > 0 then FOnGoto(Self, FileName, Line, Col);
  end
  else if B.Line > 0 then
    FOnGoto(Self, B.FileName, B.Line, B.Col);
end;

{ Up / Down: the boxes in their order, an open box's members after it (dlMatrix: the rows, the cell's
  column kept) }
procedure TSdDiagramView.MoveSelection(Delta: Integer);
var
  Box, Member: Integer;
begin
  if FOrder.Count = 0 then Exit;
  Box := FOrder.IndexOf(FSel);
  Member := FSelMember;
  if Box < 0 then
  begin
    Box := 0;
    Member := -1;
  end
  else if Delta > 0 then
  begin
    if TDiagramBox(FOrder[Box]).Shown and (Member + 1 < TDiagramBox(FOrder[Box]).Members.Count) then Inc(Member)
    else if Box + 1 < FOrder.Count then
    begin
      Inc(Box);
      Member := -1;
    end;
  end
  else if Member >= 0 then Dec(Member)
  else if Box > 0 then
  begin
    Dec(Box);
    if TDiagramBox(FOrder[Box]).Shown then Member := TDiagramBox(FOrder[Box]).Members.Count - 1
    else Member := -1;
  end;
  Select(FOrder[Box], Member, FSelCol);
  MakeVisible;
end;

{ dlMatrix: Left / Right - the cell of the next column of the row chosen (from the row's own column) }
procedure TSdDiagramView.MoveColumn(Delta: Integer);
var
  C: Integer;
begin
  if (FSel = nil) or (FOrder.Count = 0) then Exit;
  if FSelCol <> nil then C := FOrder.IndexOf(FSelCol) else C := FOrder.IndexOf(FSel);
  C := Max(0, Min(FOrder.Count - 1, C + Delta));
  Select(FSel, -1, FOrder[C]);
  MakeVisible;
end;

{ a click chooses a box, a member or a matrix's cell; on the box in a head it opens or closes that box; on
  the small picture it scrolls the window there and drags it }
procedure TSdDiagramView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Box, Col: TObject;
  Member: Integer;
  OnButton: Boolean;
begin
  if CanFocus then SetFocus;
  if (Button = mbLeft) and PtInRect(FMiniR, Point(X, Y)) then
  begin
    FMiniDrag := True;
    MouseCapture := True;
    MiniScroll(X, Y);
    inherited;
    Exit;
  end;
  HitTest(X, Y, Box, Member, OnButton, Col);
  if (Box <> FSel) and (FSel <> nil) then FPrevSel := FSel;
  Select(Box, Member, Col);
  if OnButton and (Button = mbLeft) then SetOpen(Box, not TDiagramBox(Box).Open);
  inherited;
end;

procedure TSdDiagramView.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  if FMiniDrag then MiniScroll(X, Y);
  inherited;
end;

procedure TSdDiagramView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FMiniDrag and (Button = mbLeft) then MiniCancel(Self);
  inherited;
end;

{ the drag on the small picture ends (UIOnPressCancel: the mouse taken away, Esc) }
procedure TSdDiagramView.MiniCancel(Sender: TObject);
begin
  if not FMiniDrag then Exit;
  FMiniDrag := False;
  MouseCapture := False;
end;

{ the window's middle to the diagram's point under the client point X, Y of the small picture }
procedure TSdDiagramView.MiniScroll(X, Y: Integer);
begin
  if (FMiniScale <= 0) or IsRectEmpty(FMiniR) then Exit;
  ScrollTo(Round((X - FMiniR.Left) / FMiniScale) - ClientWidth div 2,
    Round((Y - FMiniR.Top) / FMiniScale) - ClientHeight div 2);
end;

procedure TSdDiagramView.SetMinimap(Value: Boolean);
begin
  if Value = FMinimap then Exit;
  FMinimap := Value;
  UpdateScrollBars;
  Invalidate;
end;

{ a double click comes without a position through DblClick: taken from the message. The second
  click on a box's open/close box is a click (inherited: MouseDown), not a way to the code }
procedure TSdDiagramView.WMLButtonDblClk(var Message: TWMLButtonDblClk);
var
  Box, Col: TObject;
  Member: Integer;
  OnButton: Boolean;
begin
  if PtInRect(FMiniR, Point(Message.XPos, Message.YPos)) then
  begin
    inherited;
    Exit;
  end;
  HitTest(Message.XPos, Message.YPos, Box, Member, OnButton, Col);
  inherited;
  if (Box <> nil) and not OnButton then
  begin
    Select(Box, Member, Col);
    GotoSelected;
  end;
end;

{ Up / Down choose, Enter goes to the declaration, Right / + open the chosen box, Left / - close
  it (without a choice they scroll sideways; dlMatrix - they choose the next cell of the row), the page keys
  and Home / End scroll }
procedure TSdDiagramView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_UP: MoveSelection(-1);
    VK_DOWN: MoveSelection(1);
    VK_RETURN: GotoSelected;
    VK_RIGHT, VK_ADD:
      if (FLayout = dlMatrix) and (FSel <> nil) then MoveColumn(1)
      else if FSel <> nil then SetOpen(FSel, True) else if Key = VK_RIGHT then ScrollBy(FRowH, 0);
    VK_LEFT, VK_SUBTRACT:
      if (FLayout = dlMatrix) and (FSel <> nil) then MoveColumn(-1)
      else if FSel <> nil then
      begin
        FSelMember := -1;
        SetOpen(FSel, False);
        Invalidate;
      end
      else if Key = VK_LEFT then ScrollBy(-FRowH, 0);
    VK_PRIOR: ScrollBy(0, -Max(FRowH, ClientHeight - FTopSpace - FRowH));
    VK_NEXT: ScrollBy(0, Max(FRowH, ClientHeight - FTopSpace - FRowH));
    VK_HOME: ScrollTo(0, 0);
    VK_END: ScrollTo(FOrigin.X, FSize.Y);
  else
    inherited;
    Exit;
  end;
  Key := 0;
end;

procedure TSdDiagramView.WMGetDlgCode(var Message: TWMGetDlgCode);
begin
  Message.Result := DLGC_WANTARROWS;
end;

procedure TSdDiagramView.WMSetFocus(var Message: TWMSetFocus);
begin
  inherited;
  Invalidate;
end;

procedure TSdDiagramView.WMKillFocus(var Message: TWMKillFocus);
begin
  inherited;
  Invalidate;
end;

procedure TSdDiagramView.CMFontChanged(var Message: TMessage);
begin
  inherited;
  if FBoxes.Count > 0 then
  begin
    Layout;
    UpdateScrollBars;
  end;
  Invalidate;
end;

{ --- painting --- }

procedure TSdDiagramView.EraseGround(DC: HDC);
begin
  PaintControlsGround(DC);
end;

{ an icon of the list at the zoom's size: at another size than the list's through an icon made of
  the list's image once (again when the list has another handle) }
procedure TSdDiagramView.PaintIcon(DC: HDC; Icon: TSdIcon; X, Y: Integer);
begin
  if FIcon = 16 then
    ImageList_Draw(IconList.Handle, IconIndex(Icon), DC, X, Y, ILD_TRANSPARENT)
  else
  begin
    if FIconCacheList <> IconList.Handle then
    begin
      FreeIconCache;
      FIconCacheList := IconList.Handle;
    end;
    if FIconCache[Icon] = 0 then
      FIconCache[Icon] := ImageList_GetIcon(IconList.Handle, IconIndex(Icon), ILD_TRANSPARENT);
    if FIconCache[Icon] <> 0 then DrawIconEx(DC, X, Y, FIconCache[Icon], FIcon, FIcon, 0, 0, DI_NORMAL);
  end;
end;

procedure TSdDiagramView.FreeIconCache;
var
  I: TSdIcon;
begin
  for I := Low(TSdIcon) to High(TSdIcon) do
    if FIconCache[I] <> 0 then
    begin
      DestroyIcon(FIconCache[I]);
      FIconCache[I] := 0;
    end;
end;

procedure TSdDiagramView.PaintBox(DC: HDC; Box: TObject);
var
  B: TDiagramBox;
  M: TDiagramMember;
  R, T, E: TRect;
  I: Integer;
  Back, Fore, Text: TColor;
  Sel, Focus: Boolean;
begin
  B := TDiagramBox(Box);
  Sel := Box = FSel;
  Focus := Focused;
  R := B.R;
  UIFill(DC, R, clWindow);
  { the head: the icon, the name, the box that opens and closes it (an ancestor of another unit:
    its name in grey, nothing else) }
  T := Rect(R.Left, R.Top, R.Right, R.Top + FHeadH);
  Back := clBtnFace;
  if B.Foreign then Fore := clGrayText else Fore := clBtnText;
  if Sel and (FSelMember < 0) then UITitleColors(Back, Fore, Focus);
  UIFill(DC, T, Back);
  if B.HasButton then
  begin
    E := ButtonRect(B);
    UIDrawExpandBox(DC, E.Left, E.Top, B.Open, E.Right - E.Left);
    T.Right := E.Left - S(IconGap);
  end
  else
    T.Right := T.Right - S(Pad);
  T.Left := T.Left + S(Pad);
  if not B.Foreign then
  begin
    PaintIcon(DC, B.Icon, T.Left, T.Top + (FHeadH - FIcon) div 2);
    T.Left := T.Left + FIcon + S(IconGap);
  end;
  if not B.Outside then SelectObject(DC, FBoldFont.Handle);
  UIText(DC, B.Name, T, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, Fore);
  SelectObject(DC, FFont.Handle);
  { the compartments }
  for I := 0 to High(B.Seps) do UIHLine(DC, R.Left, R.Right, R.Top + B.Seps[I], clBtnShadow);
  if B.Shown then
    for I := 0 to B.Members.Count - 1 do
    begin
      M := TDiagramMember(B.Members[I]);
      T := Rect(R.Left + 1, R.Top + M.Top, R.Right - 1, R.Top + M.Top + FRowH);
      Text := clWindowText;
      if Sel and (I = FSelMember) then
        if Focus then
        begin
          UIFill(DC, T, clHighlight);
          Text := clHighlightText;
        end
        else
          UIFill(DC, T, UISelectionTint(clWindow));
      PaintIcon(DC, M.Icon, R.Left + S(Pad), T.Top + (FRowH - FIcon) div 2);
      T.Left := R.Left + S(Pad) + FIcon + S(IconGap);
      T.Right := R.Right - S(Pad);
      UIText(DC, M.Caption, T, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, Text);
    end;
  { the border: the title colour around the selected box, red around a marked one }
  if Sel and (FSelMember < 0) then
  begin
    UITitleColors(Back, Fore, Focus);
    UIFrame(DC, R, Back);
  end
  else if B.Marked then
    UIFrame(DC, R, UIErrorRed)
  else
    UIDrawBorder(DC, R);
end;

{ where a line to Base ends: under its triangle, or at its box's bottom under an open arrow head }
function TSdDiagramView.LinkEnd(Base: TObject; Open: Boolean): Integer;
begin
  Result := TDiagramBox(Base).R.Bottom;
  if not Open then Inc(Result, S(ArrowLen));
end;

{ the x of the lanes' lines up to Base: its middle, an open head's beside the triangle there }
function TSdDiagramView.LinkX(Base: TObject; Open: Boolean): Integer;
begin
  Result := TDiagramBox(Base).Center;
  if Open and TDiagramBox(Base).Derived then Inc(Result, S(2 * ArrowHalf + 4));
end;

{ the lines from the boxes to their bases, then their arrow heads over them - a hollow triangle (one for every
  line at a base), or an open one -, in three passes: the plain lines (Pass 0), the marked ones
  in red (1), the chosen box's in the selection's colour (2) - with straight lines (many of them) the
  others fade to FadePercent of their colour while a box is chosen. A quiet line, one other lines imply
  (FHideIndirect) and one between two groups' frames are drawn only in the chosen box's pass. With lanes a
  line runs up and along (TRoute) to the base's arrow head under its middle; with corners (TRoute.Pts, the
  bands) through them; else straight between the sides of the two boxes that face each other
  (FacingEnds), its arrow head along it. A line whose bounds miss View (the part of the diagram in the
  window) is not drawn }
procedure TSdDiagramView.PaintLinks(DC: HDC; Pass: Integer; const View: TRect);
const
  DashStyle: array[0..1] of DWORD = (DashOn, DashOff);
var
  I, K, N, CX, PX, Tip: Integer;
  B, Base: TDiagramBox;
  Line: TColor;
  Pen, DashPen, OldPen: HPEN;
  LB: TLogBrush;
  Heads, OpenHeads: TGpPoints;
  SP, TP: TPoint;

  function PassOf(Box: TDiagramBox; K: Integer): Integer;
  begin
    if (FSel <> nil) and ((Box = FSel) or (Box.BaseBoxes[K] = FSel)) then Result := 2
    else if not LinkAlways(Box, K) then Result := -1
    else if Box.LinkMarked[K] then Result := 1
    else Result := 0;
  end;

  { the line can reach View: every route lies within the two boxes' extent, its lane and its arrow
    head - or its corners' }
  function InView(Box, ABase: TDiagramBox; K: Integer): Boolean;
  var
    R: TRect;
  begin
    if Length(Box.Routes[K].Pts) > 1 then
    begin
      R := PathBounds(Box.Routes[K].Pts);
      InflateRect(R, S(ArrowHalf) + 1, S(ArrowHalf) + 1);
    end
    else
    begin
      R.Left := Min(Box.R.Left, ABase.R.Left);
      R.Right := Max(Box.R.Right, ABase.R.Right);
      R.Top := Min(Box.R.Top, ABase.R.Top);
      R.Bottom := Max(Box.R.Bottom, ABase.R.Bottom) + S(ArrowLen);
      if FLanes and Box.Routes[K].Long then
      begin
        R.Left := Min(R.Left, Box.Routes[K].Lane);
        R.Bottom := Max(R.Bottom, Box.Routes[K].Below);
      end;
      InflateRect(R, S(ArrowHalf) + 1, S(BusTop + BusCount * BusStep));
    end;
    Result := (R.Left < View.Right) and (R.Right > View.Left) and (R.Top < View.Bottom) and (R.Bottom > View.Top);
  end;

begin
  case Pass of
    0: Line := clGrayText;
    1: Line := UIErrorRed;
  else
    Line := clHighlight;
  end;
  if (Pass < 2) and (FSel <> nil) and not FLanes then Line := UIBlend(Line, clWindow, FadePercent);
  Pen := CreatePen(PS_SOLID, 1, ColorToRGB(Line));
  LB.lbStyle := BS_SOLID;
  LB.lbColor := ColorToRGB(Line);
  LB.lbHatch := 0;
  DashPen := ExtCreatePen(PS_COSMETIC or PS_USERSTYLE, 1, LB, 2, @DashStyle);
  OldPen := SelectObject(DC, Pen);
  Heads := nil;
  OpenHeads := nil;
  try
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      CX := B.Center;
      for K := 0 to B.BaseBoxes.Count - 1 do
      begin
        if PassOf(B, K) <> Pass then Continue;
        Base := TDiagramBox(B.BaseBoxes[K]);
        if not InView(B, Base, K) then Continue;
        PX := LinkX(Base, B.OpenHead[K]);
        Tip := Base.R.Bottom;
        if Length(B.Routes[K].Pts) > 1 then
        begin
          { through its corners, the arrow head along the last stretch }
          if B.Dashed[K] then SelectObject(DC, DashPen);
          PathLine(DC, B.Routes[K].Pts, Line, B.Dashed[K]);
          SelectObject(DC, Pen);
          N := High(B.Routes[K].Pts);
          AddHead(B.Routes[K].Pts[N - 1], B.Routes[K].Pts[N], S(ArrowLen), S(ArrowHalf), 0, OpenHeads);
        end
        else if FLanes then
        begin
          with B.Routes[K] do
          begin
            EdgeLine(DC, True, CX, Bus, B.R.Top - 1, Line, B.Dashed[K]);
            if Long then
            begin
              EdgeLine(DC, False, Bus, CX, Lane, Line, B.Dashed[K]);
              EdgeLine(DC, True, Lane, Below, Bus, Line, B.Dashed[K]);
              EdgeLine(DC, False, Below, Lane, PX, Line, B.Dashed[K]);
              EdgeLine(DC, True, PX, LinkEnd(Base, B.OpenHead[K]), Below, Line, B.Dashed[K]);
            end
            else
            begin
              EdgeLine(DC, False, Bus, CX, PX, Line, B.Dashed[K]);
              EdgeLine(DC, True, PX, LinkEnd(Base, B.OpenHead[K]), Bus, Line, B.Dashed[K]);
            end;
          end;
          SP := Point(PX, Tip + S(ArrowLen));
          TP := Point(PX, Tip);
          if B.OpenHead[K] then AddHead(SP, TP, S(ArrowLen), S(ArrowHalf), 0, OpenHeads)
          else AddHead(SP, TP, S(ArrowLen), S(ArrowHalf), 0, Heads);
        end
        else
        begin
          { from the box's side that faces the base to the base's side that faces the box }
          FacingEnds(B.R, Base.R, SP, TP);
          if B.Dashed[K] then SelectObject(DC, DashPen) else SelectObject(DC, Pen);
          MoveToEx(DC, SP.X, SP.Y, nil);
          LineTo(DC, TP.X, TP.Y);
          SelectObject(DC, Pen);
          AddHead(SP, TP, S(ArrowLen), S(ArrowHalf), 0, OpenHeads);
        end;
      end;
    end;
    GdipDrawHeads(DC, Heads, clWindow, Line);
    GdipDrawHeads(DC, OpenHeads, clNone, Line);
  finally
    SelectObject(DC, OldPen);
    DeleteObject(DashPen);
    DeleteObject(Pen);
  end;
end;

{ the groups: dlLayers - each a frame on a light ground under the lines and boxes, then (Heads) its caption -
  a folder's icon, its name, its count - in a head on top, over the lines; dlBands - each band's caption in
  grey, left of the trunk (Heads) }
procedure TSdDiagramView.PaintGroups(DC: HDC; const View: TRect; Heads: Boolean);
var
  I: Integer;
  G: TDiagramGroup;
  R, T: TRect;
begin
  for I := 0 to FGroups.Count - 1 do
  begin
    G := TDiagramGroup(FGroups[I]);
    if not IntersectRect(R, G.R, View) then Continue;
    R := G.R;
    if FLayout = dlBands then
    begin
      if not Heads then Continue;
      SelectObject(DC, FBoldFont.Handle);
      UIText(DC, GroupTitle(G), R, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, clGrayText);
      SelectObject(DC, FFont.Handle);
      Continue;
    end;
    if not Heads then
    begin
      UIFill(DC, R, UIBlend(clBtnFace, clWindow, 35));
      UIFrame(DC, R, clBtnShadow);
      Continue;
    end;
    T := Rect(R.Left + 1, R.Top + 1, R.Right - 1, R.Top + FHeadH);
    UIFill(DC, T, UIBlend(clBtnFace, clWindow, 80));
    UIHLine(DC, R.Left + 1, R.Right - 1, T.Bottom, UIBlend(clBtnShadow, clWindow, 50));
    Inc(T.Left, S(Pad));
    Dec(T.Right, S(Pad));
    PaintIcon(DC, iiFolder, T.Left, T.Top + (FHeadH - FIcon) div 2);
    Inc(T.Left, FIcon + S(IconGap));
    SelectObject(DC, FBoldFont.Handle);
    UIText(DC, GroupTitle(G), T,
      DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, clGrayText);
    SelectObject(DC, FFont.Handle);
  end;
end;

{ dlLayers with groups: a line from frame to frame for the boxes' lines between two groups - wider for more
  of them, their count in its middle, dashed when all are, red when one is marked, faded while a box is
  chosen; those other group lines imply (FHideIndirect) left out }
procedure TSdDiagramView.PaintGroupLinks(DC: HDC; const View: TRect);
const
  DashStyle: array[0..1] of DWORD = (DashOn, DashOff);
var
  I, W, HW: Integer;
  L: TDiagramGroupLink;
  Line: TColor;
  Pen, OldPen: HPEN;
  LB: TLogBrush;
  SP, TP: TPoint;
  Heads: TGpPoints;
  R, Bounds: TRect;
  Text: string;
begin
  if (FLayout <> dlLayers) or (FGroupLinks.Count = 0) then Exit;
  for I := 0 to FGroupLinks.Count - 1 do
  begin
    L := TDiagramGroupLink(FGroupLinks[I]);
    if L.Hidden then Continue;
    SP := L.SP;
    TP := L.TP;
    Bounds := Rect(Min(SP.X, TP.X), Min(SP.Y, TP.Y), Max(SP.X, TP.X) + 1, Max(SP.Y, TP.Y) + 1);
    InflateRect(Bounds, S(ArrowLen) + 4, S(ArrowLen) + FRowH);
    if not IntersectRect(R, Bounds, View) then Continue;
    if L.Marked then Line := UIErrorRed else Line := clGrayText;
    if FSel <> nil then Line := UIBlend(Line, clWindow, FadePercent);
    W := 1 + Min(2, L.Count div 5);
    LB.lbStyle := BS_SOLID;
    LB.lbColor := ColorToRGB(Line);
    LB.lbHatch := 0;
    if L.Dashed then
      Pen := ExtCreatePen(PS_GEOMETRIC or PS_USERSTYLE or PS_ENDCAP_FLAT, W, LB, 2, @DashStyle)
    else
      Pen := ExtCreatePen(PS_GEOMETRIC or PS_SOLID or PS_ENDCAP_FLAT, W, LB, 0, nil);
    { a wide line's head: its sides 2 px wide at most, so that those side by side stay apart, and back by what their
      join stands out at the tip: it would lie over the frame's edge }
    HW := Min(W, 2);
    Heads := nil;
    AddHead(SP, TP, S(ArrowLen), S(ArrowHalf) + W div 3, HW - 1, Heads);
    OldPen := SelectObject(DC, Pen);
    try
      MoveToEx(DC, SP.X, SP.Y, nil);
      LineTo(DC, TP.X, TP.Y);
    finally
      SelectObject(DC, OldPen);
      DeleteObject(Pen);
    end;
    GdipDrawHeads(DC, Heads, clNone, Line, HW);
    { the count in a small box in the middle }
    Text := IntToStr(L.Count);
    W := UITextWidth(DC, Text) + 2 * S(3);
    R := Rect((SP.X + TP.X) div 2 - W div 2, (SP.Y + TP.Y) div 2 - FRowH div 2, 0, 0);
    R.Right := R.Left + W;
    R.Bottom := R.Top + FRowH;
    UIFill(DC, R, clWindow);
    UIFrame(DC, R, Line);
    UIText(DC, Text, R, DT_SINGLELINE or DT_CENTER or DT_VCENTER or DT_NOPREFIX, Line);
  end;
end;

{ dlMatrix, in client coordinates: the cells - the chosen row and column tinted, the diagonal grey, a cell
  where the row's box links to the column's (an interface's use in the selection's colour, an
  implementation's lighter, a circular reference's red), each group's square framed on the diagonal -,
  then the rows' heads at the left and the columns' numbers at the top over them, both staying as the cells
  scroll }
procedure TSdDiagramView.PaintMatrix(DC: HDC; CW, CH: Integer);
var
  I, K, X, Y, HB, HR, Bottom, Right: Integer;
  B, Base, Col, First, Last: TDiagramBox;
  G: TDiagramGroup;
  Grid, Back, Fore, C: TColor;
  R: TRect;
  Focus: Boolean;

  function RowY(Box: TDiagramBox): Integer;
  begin
    Result := Box.R.Top - FOrigin.Y;
  end;

  function ColX(Box: TDiagramBox): Integer;
  begin
    Result := Box.ColX - FOrigin.X;
  end;

begin
  HB := MatrixHeadBottom;
  HR := MatrixHeadRight;
  Focus := Focused;
  Right := Min(CW, FSize.X - S(Margin) - FOrigin.X);
  Bottom := Min(CH, FSize.Y - S(Margin) - FOrigin.Y);
  Grid := UIBlend(clBtnShadow, clWindow, 25);
  Col := TDiagramBox(FSelCol);
  if Col = nil then Col := TDiagramBox(FSel);
  { the chosen row and column }
  if FSel <> nil then
    UIFill(DC, Rect(HR, RowY(TDiagramBox(FSel)), Right, RowY(TDiagramBox(FSel)) + FCell), UISelectionTint(clWindow));
  if Col <> nil then UIFill(DC, Rect(ColX(Col), HB, ColX(Col) + FCell, Bottom), UISelectionTint(clWindow));
  { the groups' caption lines across the cells }
  for I := 0 to FGroups.Count - 1 do
  begin
    G := TDiagramGroup(FGroups[I]);
    if G.Boxes.Count = 0 then Continue;
    Y := G.R.Top - FOrigin.Y;
    if (Y + FRowH > HB) and (Y < CH) then UIFill(DC, Rect(HR, Y, Right, Y + FRowH), UIBlend(clBtnFace, clWindow, 60));
  end;
  { the grid }
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    X := ColX(B);
    if (X + FCell > HR) and (X < CW) then UIVLine(DC, X + FCell - 1, HB, Bottom, Grid);
    Y := RowY(B);
    if (Y + FCell > HB) and (Y < CH) then UIHLine(DC, HR, Right, Y + FCell - 1, Grid);
  end;
  { the cells }
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    Y := RowY(B);
    if (Y + FCell <= HB) or (Y >= CH) then Continue;
    X := ColX(B);
    if (X + FCell > HR) and (X < CW) then UIFill(DC, Rect(X, Y, X + FCell - 1, Y + FCell - 1), clBtnFace);
    for K := 0 to B.BaseBoxes.Count - 1 do
    begin
      Base := TDiagramBox(B.BaseBoxes[K]);
      X := ColX(Base);
      if (X + FCell <= HR) or (X >= CW) then Continue;
      if B.LinkMarked[K] then C := UIErrorRed
      else if B.Dashed[K] then C := UIBlend(clHighlight, clWindow, 45)
      else C := clHighlight;
      UIFill(DC, Rect(X + S(3), Y + S(3), X + FCell - 1 - S(3), Y + FCell - 1 - S(3)), C);
    end;
  end;
  { each group's square on the diagonal }
  for I := 0 to FGroups.Count - 1 do
  begin
    G := TDiagramGroup(FGroups[I]);
    First := nil;
    Last := nil;
    for K := 0 to FOrder.Count - 1 do
      if TDiagramBox(FOrder[K]).Group = G then
      begin
        if First = nil then First := FOrder[K];
        Last := FOrder[K];
      end;
    if First <> nil then
      UIFrame(DC, Rect(ColX(First) - 1, RowY(First) - 1, ColX(Last) + FCell, RowY(Last) + FCell), clBtnShadow);
  end;
  { the chosen cell }
  if (FSel <> nil) and (FSelCol <> nil) then
    UIFrame(DC, Rect(ColX(TDiagramBox(FSelCol)) - 1, RowY(TDiagramBox(FSel)) - 1, ColX(TDiagramBox(FSelCol)) + FCell,
      RowY(TDiagramBox(FSel)) + FCell), clHighlight);
  { the rows' heads }
  UIFill(DC, Rect(0, HB, HR, CH), clWindow);
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    Y := RowY(B);
    if (Y + FCell <= HB) or (Y >= CH) then Continue;
    R := Rect(S(Margin), Y, HR, Y + FCell - 1);
    Back := clBtnFace;
    if B.Marked then Fore := UIErrorRed else Fore := clBtnText;
    if B = FSel then UITitleColors(Back, Fore, Focus);
    UIFill(DC, R, Back);
    R.Left := R.Left + S(Pad);
    R.Right := R.Left + FNumW;
    UIText(DC, IntToStr(B.Num), R, DT_SINGLELINE or DT_VCENTER or DT_RIGHT or DT_NOPREFIX, Fore);
    R.Left := R.Right + S(IconGap);
    PaintIcon(DC, B.Icon, R.Left, Y + (FCell - FIcon) div 2);
    R.Left := R.Left + FIcon + S(IconGap);
    R.Right := HR - S(Pad);
    if B = FHub then SelectObject(DC, FBoldFont.Handle);
    UIText(DC, B.Name, R, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, Fore);
    SelectObject(DC, FFont.Handle);
  end;
  for I := 0 to FGroups.Count - 1 do
  begin
    G := TDiagramGroup(FGroups[I]);
    Y := G.R.Top - FOrigin.Y;
    if (G.Boxes.Count = 0) or (Y + FRowH <= HB) or (Y >= CH) then Continue;
    R := Rect(S(Margin), Y, CW, Y + FRowH);
    SelectObject(DC, FBoldFont.Handle);
    UIText(DC, GroupTitle(G), R,
      DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, clGrayText);
    SelectObject(DC, FFont.Handle);
  end;
  UIVLine(DC, HR - 1, HB, Bottom, clBtnShadow);
  { the columns' numbers }
  UIFill(DC, Rect(0, FTopSpace, CW, HB), clWindow);
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    X := ColX(B);
    if (X + FCell <= HR) or (X >= CW) then Continue;
    R := Rect(X, HB - FCell, X + FCell - 1, HB - 1);
    Back := clBtnFace;
    Fore := clBtnText;
    if B = Col then UITitleColors(Back, Fore, Focus);
    UIFill(DC, R, Back);
    UIText(DC, IntToStr(B.Num), R, DT_SINGLELINE or DT_VCENTER or DT_CENTER or DT_NOPREFIX, Fore);
  end;
  UIHLine(DC, HR, Right, HB - 1, clBtnShadow);
end;

{ where the small picture of the whole diagram goes in a client of CW x CH - at its bottom right, while the
  diagram is larger than the window (else an empty rectangle) -, and its size to the diagram's }
function TSdDiagramView.MiniRect(CW, CH: Integer; out Scale: Double): TRect;
var
  H, MaxW, MaxH: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  Scale := 0;
  if not FMinimap or (FOrder.Count = 0) or (FSize.X <= 0) or (FSize.Y <= 0) or
    ((FSize.X <= CW) and (FSize.Y <= CH)) then Exit;
  H := Abs(Font.Height);
  if H = 0 then H := 12;
  MaxW := Min(MiniWidth * H, CW div 3);
  MaxH := Min(MiniHeight * H, (CH - FTopSpace) div 3);
  if (MaxW < 24) or (MaxH < 24) then Exit;
  Scale := Min(MaxW / FSize.X, MaxH / FSize.Y);
  Result.Right := CW - MiniMargin;
  Result.Bottom := CH - MiniMargin;
  Result.Left := Result.Right - Max(8, Round(FSize.X * Scale));
  Result.Top := Result.Bottom - Max(8, Round(FSize.Y * Scale));
end;

{ the small picture (MiniRect): the diagram's boxes (a matrix: its cells), the part in the window framed;
  FMiniR and FMiniScale for the mouse }
procedure TSdDiagramView.PaintMinimap(DC: HDC; CW, CH: Integer);
var
  I, K, D: Integer;
  Scale: Double;
  R, V: TRect;
  B, Base: TDiagramBox;
  C: TColor;

  function MR(const A: TRect): TRect;
  begin
    Result := Rect(R.Left + Round(A.Left * Scale), R.Top + Round(A.Top * Scale),
      R.Left + Max(Round(A.Left * Scale) + 1, Round(A.Right * Scale)),
      R.Top + Max(Round(A.Top * Scale) + 1, Round(A.Bottom * Scale)));
  end;

begin
  R := MiniRect(CW, CH, Scale);
  FMiniR := R;
  if IsRectEmpty(R) then Exit;
  FMiniScale := Scale;
  UIFill(DC, R, clWindow);
  if FLayout = dlMatrix then
  begin
    D := Max(1, Round(FCell * Scale));
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      for K := 0 to B.BaseBoxes.Count - 1 do
      begin
        Base := TDiagramBox(B.BaseBoxes[K]);
        if B.LinkMarked[K] then C := UIErrorRed else C := clHighlight;
        V.Left := R.Left + Round(Base.ColX * Scale);
        V.Top := R.Top + Round(B.R.Top * Scale);
        UIFill(DC, Rect(V.Left, V.Top, V.Left + D, V.Top + D), C);
      end;
    end;
  end
  else
  begin
    if FLayout = dlLayers then
      for I := 0 to FGroups.Count - 1 do
        UIFrame(DC, MR(TDiagramGroup(FGroups[I]).R), UIBlend(clBtnShadow, clWindow, 50));
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      if B = FSel then C := clHighlight
      else if B.Marked then C := UIErrorRed
      else C := UIBlend(clBtnShadow, clWindow, 70);
      UIFill(DC, MR(B.R), C);
    end;
  end;
  { the part in the window }
  V := MR(Rect(FOrigin.X, FOrigin.Y, FOrigin.X + CW, FOrigin.Y + CH));
  IntersectRect(V, V, R);
  UIFrame(DC, V, clHighlight);
  InflateRect(V, -1, -1);
  if not IsRectEmpty(V) then UIFrame(DC, V, clHighlight);
  InflateRect(R, 1, 1);
  UIFrame(DC, R, clBtnShadow);
end;

{ the whole client drawn on a kept bitmap (UIBufferDC), then the client copied to the screen in one
  piece - the client exactly: TSdControl's buffered painting copies the canvas's clip box, which a
  DC given with WM_PRINTCLIENT need not keep inside the client (the border, the scroll bars) }
procedure TSdDiagramView.Paint;
var
  DC: HDC;
  Saved, CW, CH, I: Integer;
  View, R: TRect;
begin
  DC := UIBufferDC(FPaintBuf, Self);
  CW := Max(1, ClientWidth);
  CH := Max(1, ClientHeight);
  { the bitmap is kept: the state the drawing gives its DC - the fonts selected, the background
    mode, the origin - goes again afterwards }
  Saved := SaveDC(DC);
  try
    UIFill(DC, Rect(0, 0, CW, CH), clWindow);
    SetBkMode(DC, TRANSPARENT);
    SelectObject(DC, FFont.Handle);
    if FOrder.Count = 0 then
    begin
      if FEmptyText <> '' then
      begin
        R := Rect(Margin, Margin + FTopSpace, CW - Margin, CH - Margin);
        SelectObject(DC, Font.Handle);
        UIText(DC, FEmptyText, R, DT_CENTER or DT_WORDBREAK or DT_NOPREFIX, clGrayText);
      end;
    end
    else if FLayout = dlMatrix then
      PaintMatrix(DC, CW, CH)
    else
    begin
      SetWindowOrgEx(DC, FOrigin.X, FOrigin.Y, nil);
      View := Rect(FOrigin.X, FOrigin.Y, FOrigin.X + CW, FOrigin.Y + CH);
      { the groups' frames and captions under all; the lines - they run behind the boxes they pass -, the
        marked ones over the others, the chosen box's over all }
      PaintGroups(DC, View, False);
      PaintGroupLinks(DC, View);
      PaintLinks(DC, 0, View);
      PaintLinks(DC, 1, View);
      PaintLinks(DC, 2, View);
      PaintGroups(DC, View, True);
      for I := 0 to FOrder.Count - 1 do
        if IntersectRect(R, TDiagramBox(FOrder[I]).R, View) then PaintBox(DC, FOrder[I]);
      SetWindowOrgEx(DC, 0, 0, nil);
    end;
    PaintMinimap(DC, CW, CH);
    PaintControlsGround(DC);
  finally
    RestoreDC(DC, Saved);
  end;
  BitBlt(Canvas.Handle, 0, 0, CW, CH, DC, 0, 0, SRCCOPY);
end;

{ --- test mode --- }

function TSdDiagramView.StateText: string;
var
  Sel: string;
  B: TDiagramBox;
  I, Open: Integer;
begin
  Sel := '';
  if FSel <> nil then
  begin
    B := TDiagramBox(FSel);
    Sel := B.Name;
    if FSelMember >= 0 then Sel := Sel + '.' + TDiagramMember(B.Members[FSelMember]).Plain;
  end;
  Open := 0;
  for I := 0 to FBoxes.Count - 1 do
    if TDiagramBox(FBoxes[I]).Open then Inc(Open);
  Result := Format('%d|%s|%d,%d|%dx%d|%d|%d', [FOrder.Count, Sel, FOrigin.X, FOrigin.Y, FSize.X, FSize.Y,
    FZoom, Open]);
end;

procedure TSdDiagramView.BoxesText(List: TStrings);
var
  I, J: Integer;
  B: TDiagramBox;
  E: TRect;
  Button, Bases, Members: string;
begin
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    Bases := '';
    for J := 0 to B.BaseBoxes.Count - 1 do
    begin
      if Bases <> '' then Bases := Bases + ',';
      if B.Dashed[J] then Bases := Bases + '~';
      if B.LinkMarked[J] then Bases := Bases + '!';
      if B.OpenHead[J] and (FArrow = daTriangle) then Bases := Bases + '>';
      Bases := Bases + TDiagramBox(B.BaseBoxes[J]).Name;
    end;
    Members := '';
    if B.Shown then
      for J := 0 to B.Members.Count - 1 do
        with TDiagramMember(B.Members[J]) do
          Members := Members + Format('%s@%d,', [Plain, B.R.Top + Top - FOrigin.Y]);
    Button := '';
    if B.HasButton then
    begin
      E := ButtonRect(B);
      Button := Format('%d,%d', [(E.Left + E.Right) div 2 - FOrigin.X, (E.Top + E.Bottom) div 2 - FOrigin.Y]);
    end;
    List.Add(Format('%s|%s|%d|%d,%d,%d,%d|%s|%s|%s', [B.Name, B.Kind, Ord(B.Open),
      B.R.Left - FOrigin.X, B.R.Top - FOrigin.Y, B.R.Right - FOrigin.X, B.R.Bottom - FOrigin.Y,
      Button, Bases, Members]));
  end;
end;

end.
