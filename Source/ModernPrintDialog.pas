{
This is open-source software licensed under the terms of the MIT License.

Copyright (c) 2026 Petr Červinka - FortSoft <cervinka@fortsoft.eu>

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

Last modified for version 1.1.1.1
}

unit ModernPrintDialog;

interface

uses
    Windows, Messages, SysUtils, Classes, Graphics;

type
    TModernPrintDialog = class
    private
        FWindow: HWND;
        FOwner: HWND;
        FSource: TObject;
        FClosing: Boolean;
        function GetBusy: Boolean;
        procedure WindowProc(var Message: TMessage);
    public
        constructor Create;
        destructor Destroy; override;
        procedure Show(Owner: HWND; const Title, Text: string; Font: TFont; FontDpi: Integer);
        procedure Cancel;
        procedure CancelForWindow(Owner: HWND);
        property Busy: Boolean read GetBusy;
    end;

function UseModernPrintDialog: Boolean;

procedure PrintInformation(Owner: HWND; const Title, Text, Selection: string; Font: TFont; FontDpi: Integer;
    WordWrap: Boolean);
procedure CancelInformationPrint(Owner: HWND);
procedure ShowPrintError(Owner: HWND; const Details: string);

implementation

uses
    ActiveX, Forms, Math, CommDlg;

type
    THString = Pointer;
    TFloatPoint = record
        X: Single;
        Y: Single;
    end;
    TFloatSize = record
        Width: Single;
        Height: Single;
    end;
    TFloatRect = record
        Left: Single;
        Top: Single;
        Right: Single;
        Bottom: Single;
    end;
    TPrintImageableRect = record
        X: Single;
        Y: Single;
        Width: Single;
        Height: Single;
    end;
    TPrintPageDescription = record
        PageSize: TFloatSize;
        Imageable: TPrintImageableRect;
        DpiX: UINT;
        DpiY: UINT;
    end;
    TPrintMatrix = record
        M11: Single;
        M12: Single;
        M21: Single;
        M22: Single;
        DX: Single;
        DY: Single;
    end;
    TPrintColor = record
        Red: Single;
        Green: Single;
        Blue: Single;
        Alpha: Single;
    end;
    TPrintLineMetric = record
        Length: UINT;
        TrailingSpaces: UINT;
        NewlineLength: UINT;
        Height: Single;
        Baseline: Single;
        IsTrimmed: BOOL;
    end;
    TPrintFontMetrics = record
        UnitsPerEm: Word;
        Ascent: Word;
        Descent: Word;
        LineGap: Smallint;
        CapHeight: Word;
        XHeight: Word;
        UnderlinePosition: Smallint;
        UnderlineThickness: Word;
        StrikePosition: Smallint;
        StrikeThickness: Word;
    end;
    TPrintGlyphMetrics = record
        LeftBearing: Integer;
        AdvanceWidth: UINT;
        RightBearing: Integer;
        TopBearing: Integer;
        AdvanceHeight: UINT;
        BottomBearing: Integer;
        VerticalOrigin: Integer;
    end;
    TPrintTextureDescription = record
        Width: UINT;
        Height: UINT;
        MipLevels: UINT;
        ArraySize: UINT;
        Format: UINT;
        SampleCount: UINT;
        SampleQuality: UINT;
        Usage: UINT;
        BindFlags: UINT;
        CpuFlags: UINT;
        MiscFlags: UINT;
    end;
    TPrintBitmapProperties = record
        Format: UINT;
        AlphaMode: UINT;
        DpiX: Single;
        DpiY: Single;
        Options: UINT;
        ColorContext: Pointer;
    end;
    TPrintTextRange = record
        Start: UINT;
        Length: UINT;
    end;
    TPrintControlProperties = record
        FontSubset: UINT;
        RasterDpi: Single;
        ColorSpace: UINT;
    end;
    IPrintInspectable = interface(IUnknown)
        ['{AF86E2E0-B12D-4C6A-9C5A-D7AA65101E90}']
        function GetIids(out Count: UINT; out Ids: Pointer): HRESULT; stdcall;
        function GetRuntimeClassName(out Name: THString): HRESULT; stdcall;
        function GetTrustLevel(out Level: Integer): HRESULT; stdcall;
    end;
    IPrintDocumentSource = interface(IPrintInspectable)
        ['{DEDC0C30-F1EB-47DF-AAE6-ED5427511F01}']
    end;
    IPrintAgileObject = interface(IUnknown)
        ['{94EA2B94-E9CC-49E0-C0FF-EE64CA8F5B90}']
    end;
    IPrintRequestedHandler = interface(IUnknown)
        ['{8A8CB877-70C5-54CE-8B42-D790E2914859}']
        function Invoke(Sender, Arguments: Pointer): HRESULT; stdcall;
    end;
    IPrintSourceRequestedHandler = interface(IUnknown)
        ['{6C109FA8-5CB6-4B3A-8663-F39CB02DC9B4}']
        function Invoke(Arguments: Pointer): HRESULT; stdcall;
    end;
    IPrintCompletedHandler = interface(IUnknown)
        ['{B0B02549-B9AD-5226-898A-7B563B46640C}']
        function Invoke(Sender, Arguments: Pointer): HRESULT; stdcall;
    end;
    IPrintUiCompletedHandler = interface(IUnknown)
        ['{C1D3D1A2-AE17-5A5F-B5A2-BDCC8844889A}']
        function Invoke(Operation: Pointer; Status: Integer): HRESULT; stdcall;
    end;
    IPrintPreviewPages = interface(IUnknown)
        ['{0B31CC62-D7EC-4747-9D6E-F2537D870F2B}']
        function Paginate(CurrentPage: UINT; Options: Pointer): HRESULT; stdcall;
        function MakePage(Page: UINT; Width, Height: Single): HRESULT; stdcall;
    end;
    IPrintDocumentPages = interface(IUnknown)
        ['{A96BB1DB-172E-4667-82B5-AD97A252318F}']
        function GetPreviewPageCollection(Target: Pointer; out Collection: Pointer): HRESULT; stdcall;
        function MakeDocument(Options, Target: Pointer): HRESULT; stdcall;
    end;
    TRoInitialize = function(Kind: UINT): HRESULT; stdcall;
    TRoUninitialize = procedure; stdcall;
    TRoGetActivationFactory = function(Name: THString; const Id: TGUID; out Factory): HRESULT; stdcall;
    TCreateHString = function(Text: PWideChar; Length: UINT; out Value: THString): HRESULT; stdcall;
    TDeleteHString = function(Value: THString): HRESULT; stdcall;
    TCreateD2DFactory = function(Kind: UINT; const Id: TGUID; Options: Pointer;
        out Factory: IUnknown): HRESULT; stdcall;
    TCreateDWriteFactory = function(Kind: UINT; const Id: TGUID; out Factory: IUnknown): HRESULT; stdcall;
    TCreateGraphicsDevice = function(Adapter: Pointer; Driver: UINT; Software: HMODULE; Flags: UINT;
        Levels: Pointer; LevelCount, SdkVersion: UINT; out Device: IUnknown; Level, Context: Pointer):
        HRESULT; stdcall;
    TCreateMarshaler = function(const Outer: IUnknown; out Marshaler: IUnknown): HRESULT; stdcall;

    TQueryPrintInterface = function(This: Pointer; const Id: TGUID; out Value: IUnknown): HRESULT; stdcall;

    TModernPrintPage = record
        Start: UINT;
        Length: UINT;
    end;
    TModernPrintPages = array of TModernPrintPage;
    TModernPrintGraphics = class
    private
        FReport: WideString;
        FFont: TLogFontW;
        FFontDpi: UINT;
        FMargins: TRect;
        FPages: TModernPrintPages;
        FDescription: TPrintPageDescription;
        FContent: TFloatRect;
        FFactory: IUnknown;
        FGraphics: IUnknown;
        FDevice: IUnknown;
        FContext: IUnknown;
        FInk: IUnknown;
        FTextFactory: IUnknown;
        FTextFormat: IUnknown;
        FPreview: IUnknown;
        FDocument: IUnknown;
        function InitializeGraphics: HRESULT;
        function InitializeTextFormat: HRESULT;
        function BuildPages: HRESULT;
    public
        constructor Create(const Report: WideString; const Font: TLogFontW; FontDpi: UINT;
            const Margins: TRect);
        function Prepare(Options: Pointer): HRESULT;
        function CreatePage(Page: UINT; out Commands: IUnknown): HRESULT;
        function GetPreview(Target: Pointer): HRESULT;
        function PublishPageCount: HRESULT;
        function MakePage(Page: UINT; Width, Height: Single): HRESULT;
        function MakeDocument(Options, Target: Pointer; Canceled: PInteger): HRESULT;
        procedure Close;
        function PageCount: UINT;
    end;

    TGetObjectResult = function(This: Pointer; out Value: IUnknown): HRESULT; stdcall;
    TCreateWithObject = function(This, Argument: Pointer; out Value: IUnknown): HRESULT; stdcall;
    TCreateDeviceContext = function(This: Pointer; Options: UINT; out Value: IUnknown): HRESULT; stdcall;
    TCreateBrush = function(This, Color, Properties: Pointer; out Value: IUnknown): HRESULT; stdcall;
    TCreateFont = function(This: Pointer; const Font: TLogFontW; out Value: IUnknown): HRESULT; stdcall;
    TGetFontMetrics = procedure(This: Pointer; out Value: TPrintFontMetrics); stdcall;
    TGetInteger = function(This: Pointer): Integer; stdcall;
    TGetNameLength = function(This: Pointer; Index: UINT; out Length: UINT): HRESULT; stdcall;
    TGetName = function(This: Pointer; Index: UINT; Text: PWideChar; Capacity: UINT): HRESULT; stdcall;
    TCreateTextFormat = function(This: Pointer; Family: PWideChar; Collection: Pointer;
        Weight, Style, Stretch: Integer; Size: Single; Locale: PWideChar; out Format: IUnknown):
        HRESULT; stdcall;
    TGetGlyphs = function(This, Codes: Pointer; Count: UINT; Indices: Pointer): HRESULT; stdcall;
    TGetGlyphMetrics = function(This, Indices: Pointer; Count: UINT; Metrics: Pointer;
        Sideways: BOOL): HRESULT; stdcall;
    TSetTabStop = function(This: Pointer; Width: Single): HRESULT; stdcall;
    TCreateTextLayout = function(This: Pointer; Text: PWideChar; Length: UINT; Format: Pointer;
        Width, Height: Single; out Layout: IUnknown): HRESULT; stdcall;
    TGetLineMetrics = function(This, Lines: Pointer; Capacity: UINT; out Count: UINT): HRESULT; stdcall;
    TGetPageDescription = function(This: Pointer; Page: UINT;
        out Description: TPrintPageDescription): HRESULT; stdcall;
    TSetTextDecoration = function(This: Pointer; Enabled: BOOL; Range: TPrintTextRange): HRESULT; stdcall;
    TSetObject = procedure(This, Value: Pointer); stdcall;
    TSetDpi = procedure(This: Pointer; X, Y: Single); stdcall;
    TSetMatrix = procedure(This: Pointer; const Matrix: TPrintMatrix); stdcall;
    TSetInteger = procedure(This: Pointer; Value: UINT); stdcall;
    TDrawVoid = procedure(This: Pointer); stdcall;
    TClearColor = procedure(This: Pointer; const Color: TPrintColor); stdcall;
    TPushClip = procedure(This: Pointer; const Bounds: TFloatRect; Mode: UINT); stdcall;
    TDrawTextLayout = procedure(This: Pointer; Origin: TFloatPoint; Layout, Brush: Pointer;
        Options: UINT); stdcall;
    TEndDraw = function(This, FirstTag, SecondTag: Pointer): HRESULT; stdcall;
    TCloseObject = function(This: Pointer): HRESULT; stdcall;
    TGetPackageTarget = function(This: Pointer; const Target, Id: TGUID; out Value: IUnknown):
        HRESULT; stdcall;
    TSetPageCount = function(This: Pointer; Kind, Count: UINT): HRESULT; stdcall;
    TDrawPreviewPage = function(This: Pointer; Page: UINT; Surface: Pointer; X, Y: Single): HRESULT; stdcall;
    TCreateTexture = function(This: Pointer; const Description: TPrintTextureDescription;
        Initial: Pointer; out Texture: IUnknown): HRESULT; stdcall;
    TCreateBitmap = function(This, Surface: Pointer; const Properties: TPrintBitmapProperties;
        out Bitmap: IUnknown): HRESULT; stdcall;
    TDrawImage = procedure(This, Image, Offset, Bounds: Pointer; Interpolation, Composite: UINT); stdcall;
    TCreatePrintControl = function(This, Imaging, Target: Pointer; const Properties: TPrintControlProperties;
        out Control: IUnknown): HRESULT; stdcall;
    TAddPrintPage = function(This, Commands: Pointer; Size: TFloatSize;
        Ticket, FirstTag, SecondTag: Pointer): HRESULT; stdcall;
    TPrintLineMetrics = array of TPrintLineMetric;

    TModernPrintSource = class(TInterfacedObject, IUnknown, IPrintInspectable, IPrintDocumentSource,
            IPrintAgileObject, IPrintDocumentPages,
            IPrintPreviewPages, IPrintRequestedHandler, IPrintSourceRequestedHandler, IPrintCompletedHandler,
            IPrintUiCompletedHandler)
    private
        FLock: TRTLCriticalSection;
        FCanceled: Longint;
        FTarget: HWND;
        FCompletionMessage: UINT;
        FTitle: WideString;
        FGraphics: TModernPrintGraphics;
        FMarshaler: IUnknown;
        FManager: IUnknown;
        FTask: IUnknown;
        FOperation: IUnknown;
        FRequestedToken: Int64;
        FCompletedToken: Int64;
        FRequested: Boolean;
        FCompleted: Boolean;
        FApartment: Boolean;
        FNotified: Boolean;
        FFailed: Boolean;
        procedure Complete(Failure: Boolean);
        function TaskRequested(Sender, Arguments: Pointer): HRESULT; stdcall;
        function SourceRequested(Arguments: Pointer): HRESULT; stdcall;
        function TaskCompleted(Sender, Arguments: Pointer): HRESULT; stdcall;
        function UiCompleted(Operation: Pointer; Status: Integer): HRESULT; stdcall;
        function IPrintRequestedHandler.Invoke = TaskRequested;
        function IPrintSourceRequestedHandler.Invoke = SourceRequested;
        function IPrintCompletedHandler.Invoke = TaskCompleted;
        function IPrintUiCompletedHandler.Invoke = UiCompleted;
    protected
        function QueryInterface(const Id: TGUID; out Value): HRESULT; stdcall;
    public
        constructor Create(Target: HWND; CompletionMessage: UINT; const Title, Text: WideString;
            const Font: TLogFontW; FontDpi: UINT; const Margins: TRect);
        destructor Destroy; override;
        procedure Retain;
        function ReleaseReference: Integer;
        function Show(Owner: HWND): HRESULT;
        function Close: Boolean;
        function GetIids(out Count: UINT; out Ids: Pointer): HRESULT; stdcall;
        function GetRuntimeClassName(out Name: THString): HRESULT; stdcall;
        function GetTrustLevel(out Level: Integer): HRESULT; stdcall;
        function GetPreviewPageCollection(Target: Pointer; out Collection: Pointer): HRESULT; stdcall;
        function Paginate(CurrentPage: UINT; Options: Pointer): HRESULT; stdcall;
        function MakePage(Page: UINT; Width, Height: Single): HRESULT; stdcall;
        function MakeDocument(Options, Target: Pointer): HRESULT; stdcall;
    end;

    TGetForWindow = function(This: Pointer; Owner: HWND; const Id: TGUID;
        out Value: IUnknown): HRESULT; stdcall;
    TAddHandler = function(This, Handler: Pointer; out Token: Int64): HRESULT; stdcall;
    TRemoveHandler = function(This: Pointer; Token: Int64): HRESULT; stdcall;
    TSetHandler = function(This, Handler: Pointer): HRESULT; stdcall;
    TGetObject = function(This: Pointer; out Value: IUnknown): HRESULT; stdcall;
    TCreateTask = function(This: Pointer; Title: THString; Handler: Pointer; out Task: IUnknown):
        HRESULT; stdcall;
    TSetSource = function(This, Source: Pointer): HRESULT; stdcall;
    TGetCompletion = function(This: Pointer; out Completion: Integer): HRESULT; stdcall;
    TGetBoolResult = function(This: Pointer; out Value: Byte): HRESULT; stdcall;
    TAsyncAction = function(This: Pointer): HRESULT; stdcall;
    TGetAsyncError = function(This: Pointer; out Value: HRESULT): HRESULT; stdcall;

    TModernWindowsVersion = record
        Size: DWORD;
        Major: DWORD;
        Minor: DWORD;
        Build: DWORD;
        Platform: DWORD;
        ServicePack: array[0..127] of WideChar;
    end;
    TRtlGetVersion = function(var Version: TModernWindowsVersion): Longint; stdcall;

const
    PrintAsyncInfoId: TGUID = '{00000036-0000-0000-C000-000000000046}';
    PrintAsyncBoolId: TGUID = '{CDB5EFB3-5788-509D-9BE1-71CCB8A3362A}';
    PrintManagerInteropId: TGUID = '{C5435A42-8D43-4E7B-A68A-EF311E392087}';
    PrintManagerId: TGUID = '{FF2A9694-8C99-44FD-AE4A-19D9AA9A0F0A}';
    PrintOptionsCoreId: TGUID = '{1BDBB474-4ED1-41EB-BE3C-72D18ED67337}';
    PrintPreviewTargetId: TGUID = '{1A6DD0AD-1E2A-4E99-A5BA-91F17818290E}';
    PrintD2DFactoryId: TGUID = '{BB12D362-DAEE-4B9A-AA1D-14BA401CFA1F}';
    PrintDWriteFactoryId: TGUID = '{B859EE5A-D838-4B5B-A2E8-1ADC7D93DB48}';
    PrintDxgiDeviceId: TGUID = '{54EC77FA-1377-44E6-8C32-88FD5F44C84C}';
    PrintDxgiSurfaceId: TGUID = '{CAFCB56C-6AC3-4889-BF47-9E23BBD260EC}';
    PrintImagingFactoryClass: TGUID = '{CACAF262-9370-4615-A13B-9F5539DA4C0A}';
    PrintImagingFactoryId: TGUID = '{EC5EC8A9-C395-4314-9C77-54D7A935FF70}';
    PrintComAbort = HRESULT($80004004);
    PrintInvalidArgument = HRESULT($80070057);
    PrintOutOfMemory = HRESULT($8007000E);
    PrintUnexpected = HRESULT($8000FFFF);
    PrintChangedApartment = HRESULT($80010106);
    PrintMarshalerId: TGUID = '{00000003-0000-0000-C000-000000000046}';

    ModernPrintCompletedMessage = WM_APP + 121;
    PrintCanceled = HRESULT($800704C7);

var
    ModernPrint: TModernPrintDialog;
    RuntimeModule: HMODULE;
    GraphicsModule: HMODULE;
    DrawingModule: HMODULE;
    TextModule: HMODULE;
    RuntimeLoaded: Boolean;

    RoInitialize: TRoInitialize;
    RoUninitialize: TRoUninitialize;
    RoGetActivationFactory: TRoGetActivationFactory;
    CreateHString: TCreateHString;
    DeleteHString: TDeleteHString;
    CreateD2DFactory: TCreateD2DFactory;
    CreateDWriteFactory: TCreateDWriteFactory;
    CreateGraphicsDevice: TCreateGraphicsDevice;
    CreatePrintMarshaler: TCreateMarshaler;

// Returns the function pointer at a COM interface's specified vtable slot.
function ComMethod(ObjectPointer: Pointer; Slot: Integer): Pointer;
begin
    Result := PPointer(Cardinal(PPointer(ObjectPointer)^) + Cardinal(Slot) * SizeOf(Pointer))^;
end;

// Queries an interface from a raw COM object pointer.
function QueryPrintInterface(ObjectPointer: Pointer; const Id: TGUID; out Value: IUnknown): HRESULT;
begin
    Value := nil;
    Result := TQueryPrintInterface(ComMethod(ObjectPointer, 0))(ObjectPointer, Id, Value);
end;

// Records a failed operation reported by the Windows print callbacks.
procedure PrintCallbackError(const Operation: string; Status: HRESULT);
begin
    if Status < 0 then
    begin
        OutputDebugString(PChar('Melmek printing: ' + Operation + ' failed (0x' + IntToHex(Status, 8)
            + ').'));
    end;
end;

// Converts a Pascal exception into an HRESULT that COM can return safely.
function PrintCallbackException(const Operation: string; Error: Exception): HRESULT;
begin
    OutputDebugString(PChar('Melmek printing: ' + Operation + ': ' + Error.ClassName + ': ' + Error.Message));
    if Error is EOutOfMemory then
    begin
        Result := PrintOutOfMemory;
    end
    else
    begin
        Result := E_FAIL;
    end;
end;

// Loads the Windows Runtime and graphics functions required for modern printing.
function LoadModernPrintRuntime: HRESULT;
begin
    if RuntimeLoaded then
    begin
        Result := S_OK;
        Exit;
    end;
    if RuntimeModule = 0 then
    begin
        RuntimeModule := LoadLibraryEx('combase.dll', 0, $00000800);
    end;
    if GraphicsModule = 0 then
    begin
        GraphicsModule := LoadLibraryEx('d3d11.dll', 0, $00000800);
    end;
    if DrawingModule = 0 then
    begin
        DrawingModule := LoadLibraryEx('d2d1.dll', 0, $00000800);
    end;
    if TextModule = 0 then
    begin
        TextModule := LoadLibraryEx('dwrite.dll', 0, $00000800);
    end;
    if (RuntimeModule = 0) or (GraphicsModule = 0) or (DrawingModule = 0) or (TextModule = 0) then
    begin
        Result := HRESULT($8007007E);
        Exit;
    end;
    @RoInitialize := GetProcAddress(RuntimeModule, 'RoInitialize');
    @RoUninitialize := GetProcAddress(RuntimeModule, 'RoUninitialize');
    @RoGetActivationFactory := GetProcAddress(RuntimeModule, 'RoGetActivationFactory');
    @CreateHString := GetProcAddress(RuntimeModule, 'WindowsCreateString');
    @DeleteHString := GetProcAddress(RuntimeModule, 'WindowsDeleteString');
    @CreateGraphicsDevice := GetProcAddress(GraphicsModule, 'D3D11CreateDevice');
    @CreateD2DFactory := GetProcAddress(DrawingModule, 'D2D1CreateFactory');
    @CreateDWriteFactory := GetProcAddress(TextModule, 'DWriteCreateFactory');
    @CreatePrintMarshaler := GetProcAddress(GetModuleHandle('ole32.dll'), 'CoCreateFreeThreadedMarshaler');
    RuntimeLoaded := Assigned(RoInitialize) and Assigned(RoUninitialize) and Assigned(RoGetActivationFactory)
        and Assigned(CreateHString) and Assigned(DeleteHString) and Assigned(CreateGraphicsDevice)
        and Assigned(CreateD2DFactory) and Assigned(CreateDWriteFactory) and Assigned(CreatePrintMarshaler);
    if RuntimeLoaded then
    begin
        Result := S_OK;
    end
    else
    begin
        Result := HRESULT($8007007F);
    end;
end;

// Stores the print text and font information used for layout.
constructor TModernPrintGraphics.Create(const Report: WideString; const Font: TLogFontW; FontDpi: UINT;
    const Margins: TRect);
begin
    inherited Create;
    FReport := Report;
    FFont := Font;
    FFontDpi := FontDpi;
    FMargins := Margins;
end;

// Creates the Direct2D device context, brushes, and DirectWrite text format.
function TModernPrintGraphics.InitializeGraphics: HRESULT;
var
    Options: UINT;
    Dxgi: IUnknown;
    Color: TPrintColor;
begin
    if (FContext <> nil) and (FInk <> nil) and (FTextFormat <> nil) then
    begin
        Result := S_OK;
        Exit;
    end;
    Result := LoadModernPrintRuntime;
    if Result >= 0 then
    begin
        Options := 0;
        Result := CreateD2DFactory(1, PrintD2DFactoryId, @Options, FFactory);
    end;
    if Result >= 0 then
    begin
        Result := CreateGraphicsDevice(nil, 5, 0, $20, nil, 0, 7, FGraphics, nil, nil);
    end;
    if Result >= 0 then
    begin
        Result := FGraphics.QueryInterface(PrintDxgiDeviceId, Dxgi);
    end;
    if Result >= 0 then
    begin
        Result := TCreateWithObject(ComMethod(Pointer(FFactory), 17))(Pointer(FFactory), Pointer(Dxgi),
            FDevice);
    end;
    if Result >= 0 then
    begin
        Result := TCreateDeviceContext(ComMethod(Pointer(FDevice), 4))(Pointer(FDevice), 0, FContext);
    end;
    if Result >= 0 then
    begin
        FillChar(Color, SizeOf(Color), 0);
        Color.Alpha := 1;
        Result := TCreateBrush(ComMethod(Pointer(FContext), 8))(Pointer(FContext), @Color, nil, FInk);
    end;
    if Result >= 0 then
    begin
        Result := CreateDWriteFactory(0, PrintDWriteFactoryId, FTextFactory);
    end;
    if Result >= 0 then
    begin
        Result := InitializeTextFormat;
    end;
end;

// Creates and configures the text format from the application's print font.
function TModernPrintGraphics.InitializeTextFormat: HRESULT;
var
    Interop: IUnknown;
    Font: IUnknown;
    Family: IUnknown;
    Names: IUnknown;
    Face: IUnknown;
    Name: WideString;
    NameLength: UINT;
    Metrics: TPrintFontMetrics;
    Advance: TPrintGlyphMetrics;
    Space: UINT;
    Glyph: Word;
    Size: Single;
    Weight: Integer;
    Style: Integer;
    Stretch: Integer;
    Locale: array[0..84] of WideChar;
begin
    Size := 0;
    if FFontDpi = 0 then
    begin
        Result := PrintInvalidArgument;
        Exit;
    end;
    Result := TGetObjectResult(ComMethod(Pointer(FTextFactory), 17))(Pointer(FTextFactory), Interop);
    if Result >= 0 then
    begin
        Result := TCreateFont(ComMethod(Pointer(Interop), 3))(Pointer(Interop), FFont, Font);
    end;
    if Result >= 0 then
    begin
        Result := TGetObjectResult(ComMethod(Pointer(Font), 3))(Pointer(Font), Family);
    end;
    if Result >= 0 then
    begin
        Result := TGetObjectResult(ComMethod(Pointer(Family), 6))(Pointer(Family), Names);
    end;
    if Result >= 0 then
    begin
        Result := TGetNameLength(ComMethod(Pointer(Names), 7))(Pointer(Names), 0, NameLength);
    end;
    if Result >= 0 then
    begin
        if NameLength >= MaxInt div SizeOf(WideChar) then
        begin
            Result := PrintOutOfMemory;
            Exit;
        end;
        SetLength(Name, NameLength);
        Result := TGetName(ComMethod(Pointer(Names), 8))(Pointer(Names), 0, PWideChar(Name), NameLength + 1);
    end;
    if Result >= 0 then
    begin
        TGetFontMetrics(ComMethod(Pointer(Font), 11))(Pointer(Font), Metrics);
        Size := FFont.lfHeight * 96.0 / FFontDpi;
        if Size < 0 then
        begin
            Size := -Size;
        end
        else if Size > 0 then
        begin
            Size := Size * Metrics.UnitsPerEm / (Metrics.Ascent + Metrics.Descent);
        end
        else
        begin
            Size := 12;
        end;
        FillChar(Locale, SizeOf(Locale), 0);
        GetLocaleInfoW(LOCALE_USER_DEFAULT, $5C, Locale, Length(Locale));
        Weight := TGetInteger(ComMethod(Pointer(Font), 4))(Pointer(Font));
        Style := TGetInteger(ComMethod(Pointer(Font), 6))(Pointer(Font));
        Stretch := TGetInteger(ComMethod(Pointer(Font), 5))(Pointer(Font));
        Result := TCreateTextFormat(ComMethod(Pointer(FTextFactory), 15))(Pointer(FTextFactory),
            PWideChar(Name), nil, Weight, Style, Stretch, Size, Locale, FTextFormat);
    end;
    if Result >= 0 then
    begin
        Result := TGetObjectResult(ComMethod(Pointer(Font), 13))(Pointer(Font), Face);
    end;
    Space := 32;
    if Result >= 0 then
    begin
        Result := TGetGlyphs(ComMethod(Pointer(Face), 11))(Pointer(Face), @Space, 1, @Glyph);
    end;
    if Result >= 0 then
    begin
        Result := TGetGlyphMetrics(ComMethod(Pointer(Face), 10))(Pointer(Face), @Glyph, 1, @Advance, False);
    end;
    if Result >= 0 then
    begin
        Result := TSetTabStop(ComMethod(Pointer(FTextFormat), 8))(Pointer(FTextFormat),
            8.0 * Advance.AdvanceWidth * Size / Metrics.UnitsPerEm);
    end;
    if Result < 0 then
    begin
        FTextFormat := nil;
    end;
end;

// Splits the text layout into pages that fit the printable content area.
function TModernPrintGraphics.BuildPages: HRESULT;
var
    Layout: IUnknown;
    Lines: TPrintLineMetrics;
    Width: Single;
    Height: Single;
    Used: Single;
    Count: UINT;
    Index: UINT;
    Position: UINT;
    Page: Integer;
begin
    SetLength(FPages, 0);
    Width := FContent.Right - FContent.Left;
    Height := FContent.Bottom - FContent.Top;
    if (Width <= 0) or (Height <= 0) then
    begin
        Result := PrintInvalidArgument;
        Exit;
    end;
    Result := TCreateTextLayout(ComMethod(Pointer(FTextFactory), 18))(Pointer(FTextFactory),
        PWideChar(FReport), Length(FReport), Pointer(FTextFormat), Width, Height, Layout);
    Count := 0;
    if Result >= 0 then
    begin
        Result := TGetLineMetrics(ComMethod(Pointer(Layout), 59))(Pointer(Layout), nil, 0, Count);
        if Result = HRESULT($8007007A) then
        begin
            Result := S_OK;
        end;
    end;
    if Result >= 0 then
    begin
        if (Count = 0) or (Count > UINT(MaxInt div SizeOf(TPrintLineMetric))) then
        begin
            Result := PrintOutOfMemory;
            Exit;
        end;
        SetLength(Lines, Count);
        SetLength(FPages, Count);
        Result := TGetLineMetrics(ComMethod(Pointer(Layout), 59))(Pointer(Layout), @Lines[0], Count, Count);
    end;
    if Result >= 0 then
    begin
        Page := 0;
        Used := 0;
        Position := 0;
        for Index := 0 to Count - 1 do
        begin
            if (Lines[Index].Length = 0) and (Index > 0) then
            begin
                Break;
            end;
            if Lines[Index].Height > Height then
            begin
                SetLength(FPages, 0);
                Result := PrintInvalidArgument;
                Exit;
            end;
            if (Used > 0) and (Used + Lines[Index].Height > Height) then
            begin
                Inc(Page);
                FPages[Page].Start := Position;
                Used := 0;
            end;
            Inc(FPages[Page].Length, Lines[Index].Length);
            Inc(Position, Lines[Index].Length);
            Used := Used + Lines[Index].Height;
        end;
        SetLength(FPages, Page + 1);
    end;
end;

// Reads the chosen print options and refreshes the page layout when they change.
function TModernPrintGraphics.Prepare(Options: Pointer): HRESULT;
var
    Core: IUnknown;
    Margins: TFloatRect;
begin
    Result := InitializeGraphics;
    if Result >= 0 then
    begin
        Result := QueryPrintInterface(Options, PrintOptionsCoreId, Core);
    end;
    if Result >= 0 then
    begin
        Result := TGetPageDescription(ComMethod(Pointer(Core), 6))(Pointer(Core), 0, FDescription);
    end;
    if Result >= 0 then
    begin
        Margins.Left := FMargins.Left * 96.0 / 2540;
        Margins.Top := FMargins.Top * 96.0 / 2540;
        Margins.Right := FDescription.PageSize.Width - FMargins.Right * 96.0 / 2540;
        Margins.Bottom := FDescription.PageSize.Height - FMargins.Bottom * 96.0 / 2540;
        FContent.Left := FDescription.Imageable.X;
        FContent.Top := FDescription.Imageable.Y;
        FContent.Right := FContent.Left + FDescription.Imageable.Width;
        FContent.Bottom := FContent.Top + FDescription.Imageable.Height;
        if FContent.Left < Margins.Left then
        begin
            FContent.Left := Margins.Left;
        end;
        if FContent.Top < Margins.Top then
        begin
            FContent.Top := Margins.Top;
        end;
        if FContent.Right > Margins.Right then
        begin
            FContent.Right := Margins.Right;
        end;
        if FContent.Bottom > Margins.Bottom then
        begin
            FContent.Bottom := Margins.Bottom;
        end;
        Result := BuildPages;
    end;
end;

// Renders a report page into a Direct2D command list.
function TModernPrintGraphics.CreatePage(Page: UINT; out Commands: IUnknown): HRESULT;
var
    Layout: IUnknown;
    Range: TPrintTextRange;
    Matrix: TPrintMatrix;
    Color: TPrintColor;
    Origin: TFloatPoint;
    Mode: UINT;
    Start: PWideChar;
begin
    Commands := nil;
    if Page >= UINT(Length(FPages)) then
    begin
        Result := PrintInvalidArgument;
        Exit;
    end;
    Start := PWideChar(Cardinal(PWideChar(FReport)) + FPages[Page].Start * SizeOf(WideChar));
    Result := TCreateTextLayout(ComMethod(Pointer(FTextFactory), 18))(Pointer(FTextFactory), Start,
        FPages[Page].Length, Pointer(FTextFormat), FContent.Right - FContent.Left,
        FContent.Bottom - FContent.Top, Layout);
    Range.Start := 0;
    Range.Length := FPages[Page].Length;
    if (Result >= 0) and (FFont.lfUnderline <> 0) then
    begin
        Result := TSetTextDecoration(ComMethod(Pointer(Layout), 36))(Pointer(Layout), True, Range);
    end;
    if (Result >= 0) and (FFont.lfStrikeOut <> 0) then
    begin
        Result := TSetTextDecoration(ComMethod(Pointer(Layout), 37))(Pointer(Layout), True, Range);
    end;
    if Result >= 0 then
    begin
        Result := TGetObjectResult(ComMethod(Pointer(FContext), 67))(Pointer(FContext), Commands);
    end;
    if Result >= 0 then
    begin
        TSetObject(ComMethod(Pointer(FContext), 74))(Pointer(FContext), Pointer(Commands));
        TSetDpi(ComMethod(Pointer(FContext), 51))(Pointer(FContext), 96, 96);
        FillChar(Matrix, SizeOf(Matrix), 0);
        Matrix.M11 := 1;
        Matrix.M22 := 1;
        TSetMatrix(ComMethod(Pointer(FContext), 30))(Pointer(FContext), Matrix);
        Mode := 2;
        if FFont.lfQuality = NONANTIALIASED_QUALITY then
        begin
            Mode := 3;
        end;
        TSetInteger(ComMethod(Pointer(FContext), 34))(Pointer(FContext), Mode);
        TDrawVoid(ComMethod(Pointer(FContext), 48))(Pointer(FContext));
        Color.Red := 1;
        Color.Green := 1;
        Color.Blue := 1;
        Color.Alpha := 1;
        TClearColor(ComMethod(Pointer(FContext), 47))(Pointer(FContext), Color);
        TPushClip(ComMethod(Pointer(FContext), 45))(Pointer(FContext), FContent, 1);
        Origin.X := FContent.Left;
        Origin.Y := FContent.Top;
        TDrawTextLayout(ComMethod(Pointer(FContext), 28))(Pointer(FContext), Origin,
            Pointer(Layout), Pointer(FInk), 1);
        TDrawVoid(ComMethod(Pointer(FContext), 46))(Pointer(FContext));
        Result := TEndDraw(ComMethod(Pointer(FContext), 49))(Pointer(FContext), nil, nil);
        TSetObject(ComMethod(Pointer(FContext), 74))(Pointer(FContext), nil);
    end;
    if Result >= 0 then
    begin
        Result := TCloseObject(ComMethod(Pointer(Commands), 5))(Pointer(Commands));
    end;
    if Result < 0 then
    begin
        Commands := nil;
    end;
end;

// Acquires the Windows print preview target.
function TModernPrintGraphics.GetPreview(Target: Pointer): HRESULT;
begin
    Result := TGetPackageTarget(ComMethod(Target, 4))(Target, PrintPreviewTargetId, PrintPreviewTargetId,
        FPreview);
end;

// Reports the current page count to the print preview target.
function TModernPrintGraphics.PublishPageCount: HRESULT;
begin
    Result := S_OK;
    if FPreview <> nil then
    begin
        Result := TSetPageCount(ComMethod(Pointer(FPreview), 3))(Pointer(FPreview), 0, Length(FPages));
    end;
end;

// Renders the requested page for the Windows print preview.
function TModernPrintGraphics.MakePage(Page: UINT; Width, Height: Single): HRESULT;
var
    Commands: IUnknown;
    Texture: IUnknown;
    Surface: IUnknown;
    Bitmap: IUnknown;
    Description: TPrintTextureDescription;
    Properties: TPrintBitmapProperties;
    Color: TPrintColor;
    DpiX: Single;
    DpiY: Single;
begin
    if Page = $FFFFFFFF then
    begin
        Page := 1;
    end;
    if Page = 0 then
    begin
        Result := PrintInvalidArgument;
        Exit;
    end;
    DpiX := 0;
    DpiY := 0;
    Result := CreatePage(Page - 1, Commands);
    FillChar(Description, SizeOf(Description), 0);
    Description.Width := Trunc(Width + 0.5);
    Description.Height := Trunc(Height + 0.5);
    Description.MipLevels := 1;
    Description.ArraySize := 1;
    Description.Format := 87;
    Description.SampleCount := 1;
    Description.BindFlags := $20 or $08;
    if Result >= 0 then
    begin
        Result := TCreateTexture(ComMethod(Pointer(FGraphics), 5))(Pointer(FGraphics), Description, nil,
            Texture);
    end;
    if Result >= 0 then
    begin
        Result := Texture.QueryInterface(PrintDxgiSurfaceId, Surface);
    end;
    FillChar(Properties, SizeOf(Properties), 0);
    Properties.Format := 87;
    Properties.AlphaMode := 3;
    Properties.DpiX := 96;
    Properties.DpiY := 96;
    Properties.Options := 1;
    if Result >= 0 then
    begin
        Result := TCreateBitmap(ComMethod(Pointer(FContext), 62))(Pointer(FContext), Pointer(Surface),
            Properties, Bitmap);
    end;
    if Result >= 0 then
    begin
        DpiX := Width * 96 / FDescription.PageSize.Width;
        DpiY := Height * 96 / FDescription.PageSize.Height;
        TSetObject(ComMethod(Pointer(FContext), 74))(Pointer(FContext), Pointer(Bitmap));
        TSetDpi(ComMethod(Pointer(FContext), 51))(Pointer(FContext), DpiX, DpiY);
        TDrawVoid(ComMethod(Pointer(FContext), 48))(Pointer(FContext));
        Color.Red := 1;
        Color.Green := 1;
        Color.Blue := 1;
        Color.Alpha := 1;
        TClearColor(ComMethod(Pointer(FContext), 47))(Pointer(FContext), Color);
        TDrawImage(ComMethod(Pointer(FContext), 83))(Pointer(FContext), Pointer(Commands), nil, nil, 1, 0);
        Result := TEndDraw(ComMethod(Pointer(FContext), 49))(Pointer(FContext), nil, nil);
        TSetObject(ComMethod(Pointer(FContext), 74))(Pointer(FContext), nil);
    end;
    if Result >= 0 then
    begin
        if FPreview = nil then
        begin
            Result := PrintUnexpected;
        end
        else
        begin
            Result := TDrawPreviewPage(ComMethod(Pointer(FPreview), 4))(Pointer(FPreview), Page,
                Pointer(Surface), DpiX, DpiY);
        end;
    end;
end;

// Submits the requested pages to the Windows print document target.
function TModernPrintGraphics.MakeDocument(Options, Target: Pointer; Canceled: PInteger): HRESULT;
var
    Imaging: IUnknown;
    Printing: IUnknown;
    Commands: IUnknown;
    Properties: TPrintControlProperties;
    Page: Integer;
begin
    FDocument := IUnknown(Target);
    try
        Result := Prepare(Options);
        if Result >= 0 then
        begin
            Result := CoCreateInstance(PrintImagingFactoryClass, nil, CLSCTX_INPROC_SERVER,
                PrintImagingFactoryId, Imaging);
        end;
        if Result >= 0 then
        begin
            Properties.FontSubset := 0;
            Properties.RasterDpi := 300;
            Properties.ColorSpace := 1;
            Result := TCreatePrintControl(ComMethod(Pointer(FDevice), 5))(Pointer(FDevice), Pointer(Imaging),
                Target, Properties, Printing);
        end;
        Page := 0;
        while (Result >= 0) and (Page < Length(FPages)) do
        begin
            if Canceled^ <> 0 then
            begin
                Result := PrintComAbort;
            end
            else
            begin
                Result := CreatePage(Page, Commands);
            end;
            if Result >= 0 then
            begin
                Result := TAddPrintPage(ComMethod(Pointer(Printing), 3))(Pointer(Printing), Pointer(Commands),
                    FDescription.PageSize, nil, nil, nil);
            end;
            Inc(Page);
        end;
        if Result >= 0 then
        begin
            Result := TCloseObject(ComMethod(Pointer(Printing), 4))(Pointer(Printing));
        end;
        if Result < 0 then
        begin
            TCloseObject(ComMethod(Target, 5))(Target);
        end;
    finally
        FDocument := nil;
    end;
end;

// Closes the document target and releases preview and document references.
procedure TModernPrintGraphics.Close;
begin
    if FDocument <> nil then
    begin
        TCloseObject(ComMethod(Pointer(FDocument), 5))(Pointer(FDocument));
    end;
    FPreview := nil;
    FDocument := nil;
end;

// Returns the number of pages in the current layout.
function TModernPrintGraphics.PageCount: UINT;
begin
    Result := Length(FPages);
end;

// Creates the print source and initializes its callback and graphics state.
constructor TModernPrintSource.Create(Target: HWND; CompletionMessage: UINT; const Title, Text: WideString;
    const Font: TLogFontW; FontDpi: UINT; const Margins: TRect);
begin
    inherited Create;
    InitializeCriticalSection(FLock);
    FTarget := Target;
    FCompletionMessage := CompletionMessage;
    FTitle := Title;
    FGraphics := TModernPrintGraphics.Create(Text, Font, FontDpi, Margins);
end;

// Releases the print source and its synchronization resources.
destructor TModernPrintSource.Destroy;
begin
    FGraphics.Free;
    DeleteCriticalSection(FLock);
    inherited Destroy;
end;

// Holds the print source alive while an asynchronous callback is pending.
procedure TModernPrintSource.Retain;
begin
    _AddRef;
end;

// Releases a retained reference to the print source.
function TModernPrintSource.ReleaseReference: Integer;
begin
    Result := _Release;
end;

// Exposes the COM interfaces implemented by the print source.
function TModernPrintSource.QueryInterface(const Id: TGUID; out Value): HRESULT;
begin
    if IsEqualGUID(Id, PrintMarshalerId) and (FMarshaler <> nil) then
    begin
        Result := FMarshaler.QueryInterface(Id, Value);
    end
    else
    begin
        Result := inherited QueryInterface(Id, Value);
    end;
end;

// Returns the interface identifier advertised by the Windows Runtime print source.
function TModernPrintSource.GetIids(out Count: UINT; out Ids: Pointer): HRESULT;
begin
    if (@Count = nil) or (@Ids = nil) then
    begin
        Result := E_POINTER;
        Exit;
    end;
    Count := 0;
    Ids := CoTaskMemAlloc(SizeOf(TGUID));
    if Ids = nil then
    begin
        Result := PrintOutOfMemory;
        Exit;
    end;
    PGUID(Ids)^ := IPrintDocumentSource;
    Count := 1;
    Result := S_OK;
end;

// Returns the Windows Runtime name of the print source.
function TModernPrintSource.GetRuntimeClassName(out Name: THString): HRESULT;
const
    ClassName: WideString = 'MediaInfo.PrintDocumentSource';
begin
    if @Name = nil then
    begin
        Result := E_POINTER;
        Exit;
    end;
    Name := nil;
    Result := LoadModernPrintRuntime;
    if Result >= 0 then
    begin
        Result := CreateHString(PWideChar(ClassName), Length(ClassName), Name);
    end;
end;

// Reports the print source's Windows Runtime trust level.
function TModernPrintSource.GetTrustLevel(out Level: Integer): HRESULT;
begin
    if @Level = nil then
    begin
        Result := E_POINTER;
        Exit;
    end;
    Level := 0;
    Result := S_OK;
end;

// Registers the print task handler and opens the Windows print dialog for the owner.
function TModernPrintSource.Show(Owner: HWND): HRESULT;
const
    ManagerClass: WideString = 'Windows.Graphics.Printing.PrintManager';
var
    Interop: IUnknown;
    Requested: IPrintRequestedHandler;
    UiHandler: IPrintUiCompletedHandler;
    Name: THString;
begin
    IsMultiThread := True;
    Result := LoadModernPrintRuntime;
    if Result >= 0 then
    begin
        Result := RoInitialize(0);
        FApartment := Result >= 0;
        if Result = PrintChangedApartment then
        begin
            Result := S_OK;
        end;
    end;
    if Result >= 0 then
    begin
        Result := CreatePrintMarshaler(Self as IPrintDocumentSource, FMarshaler);
    end;
    Name := nil;
    if Result >= 0 then
    begin
        Result := CreateHString(PWideChar(ManagerClass), Length(ManagerClass), Name);
    end;
    if Result >= 0 then
    begin
        Result := RoGetActivationFactory(Name, PrintManagerInteropId, Interop);
    end;
    if Name <> nil then
    begin
        DeleteHString(Name);
    end;
    if Result >= 0 then
    begin
        Result := TGetForWindow(ComMethod(Pointer(Interop), 6))(Pointer(Interop), Owner, PrintManagerId,
            FManager);
    end;
    if Result >= 0 then
    begin
        Requested := Self as IPrintRequestedHandler;
        Result := TAddHandler(ComMethod(Pointer(FManager), 6))(Pointer(FManager), Pointer(Requested),
            FRequestedToken);
        FRequested := Result >= 0;
    end;
    if Result >= 0 then
    begin
        Result := TGetForWindow(ComMethod(Pointer(Interop), 7))(Pointer(Interop), Owner, PrintAsyncBoolId,
            FOperation);
    end;
    if Result >= 0 then
    begin
        UiHandler := Self as IPrintUiCompletedHandler;
        Result := TSetHandler(ComMethod(Pointer(FOperation), 6))(Pointer(FOperation), Pointer(UiHandler));
    end;
    if FCanceled <> 0 then
    begin
        Close;
    end;
end;

// Cancels the print source and disconnects its task and dialog callbacks.
function TModernPrintSource.Close: Boolean;
var
    OldTask: IUnknown;
    OldManager: IUnknown;
    OldOperation: IUnknown;
    Async: IUnknown;
    HadRequested: Boolean;
    HadCompleted: Boolean;
begin
    InterlockedExchange(FCanceled, 1);
    EnterCriticalSection(FLock);
    try
        FTarget := 0;
        OldTask := FTask;
        OldManager := FManager;
        OldOperation := FOperation;
        HadRequested := FRequested;
        HadCompleted := FCompleted;
        FRequested := False;
        FCompleted := False;
        FManager := nil;
        FTask := nil;
        FOperation := nil;
        FGraphics.Close;
        Result := FFailed;
    finally
        LeaveCriticalSection(FLock);
    end;
    if HadCompleted then
    begin
        TRemoveHandler(ComMethod(Pointer(OldTask), 16))(Pointer(OldTask), FCompletedToken);
    end;
    if HadRequested then
    begin
        TRemoveHandler(ComMethod(Pointer(OldManager), 7))(Pointer(OldManager), FRequestedToken);
    end;
    if OldOperation <> nil then
    begin
        if OldOperation.QueryInterface(PrintAsyncInfoId, Async) >= 0 then
        begin
            TAsyncAction(ComMethod(Pointer(Async), 9))(Pointer(Async));
            TAsyncAction(ComMethod(Pointer(Async), 10))(Pointer(Async));
        end;
    end;
    Async := nil;
    OldOperation := nil;
    OldTask := nil;
    OldManager := nil;
    if FApartment then
    begin
        FApartment := False;
        RoUninitialize;
    end;
end;

// Posts print completion to the owning window once.
procedure TModernPrintSource.Complete(Failure: Boolean);
begin
    EnterCriticalSection(FLock);
    try
        FFailed := FFailed or Failure;
        if not FNotified and (FTarget <> 0) then
        begin
            FNotified := True;
            Retain;
            if not PostMessage(FTarget, FCompletionMessage, 0, LPARAM(Self)) then
            begin
                ReleaseReference;
            end;
        end;
    finally
        LeaveCriticalSection(FLock);
    end;
end;

// Creates the Windows print task and subscribes to its completion event.
function TModernPrintSource.TaskRequested(Sender, Arguments: Pointer): HRESULT;
var
    Request: IUnknown;
    Handler: IPrintSourceRequestedHandler;
    Completion: IPrintCompletedHandler;
    Title: THString;
begin
    try
        EnterCriticalSection(FLock);
        try
            if FCanceled <> 0 then
            begin
                Result := PrintComAbort;
            end
            else
            begin
                Result := TGetObject(ComMethod(Arguments, 6))(Arguments, Request);
            end;
            Title := nil;
            if Result >= 0 then
            begin
                Result := CreateHString(PWideChar(FTitle), Length(FTitle), Title);
            end;
            if Result >= 0 then
            begin
                Handler := Self as IPrintSourceRequestedHandler;
                Result := TCreateTask(ComMethod(Pointer(Request), 7))(Pointer(Request), Title,
                    Pointer(Handler), FTask);
            end;
            if Title <> nil then
            begin
                DeleteHString(Title);
            end;
            if Result >= 0 then
            begin
                Completion := Self as IPrintCompletedHandler;
                Result := TAddHandler(ComMethod(Pointer(FTask), 15))(Pointer(FTask), Pointer(Completion),
                    FCompletedToken);
                FCompleted := Result >= 0;
            end;
        finally
            LeaveCriticalSection(FLock);
        end;
    except
        on E: Exception do
        begin
            Result := PrintCallbackException('creating the print task', E);
        end;
    end;
    if (Result < 0) and (FCanceled = 0) then
    begin
        PrintCallbackError('creating the print task', Result);
        Complete(True);
    end;
end;

// Supplies the report's document source to the requested print task.
function TModernPrintSource.SourceRequested(Arguments: Pointer): HRESULT;
var
    Source: IPrintDocumentSource;
begin
    try
        if FCanceled <> 0 then
        begin
            Result := PrintComAbort;
        end
        else
        begin
            Source := Self as IPrintDocumentSource;
            Result := TSetSource(ComMethod(Arguments, 7))(Arguments, Pointer(Source));
        end;
    except
        on E: Exception do
        begin
            Result := PrintCallbackException('supplying the print source', E);
        end;
    end;
end;

// Converts the completed Windows print task into the local completion state.
function TModernPrintSource.TaskCompleted(Sender, Arguments: Pointer): HRESULT;
var
    Completion: Integer;
begin
    try
        Result := TGetCompletion(ComMethod(Arguments, 6))(Arguments, Completion);
        Complete((Result < 0) or (Completion = 2));
    except
        on E: Exception do
        begin
            Result := PrintCallbackException('completing the print task', E);
            Complete(True);
        end;
    end;
end;

// Handles cancellation, failure, or completion of the asynchronous print dialog.
function TModernPrintSource.UiCompleted(Operation: Pointer; Status: Integer): HRESULT;
var
    Shown: Byte;
    Completion: HRESULT;
    Info: IUnknown;
    StatusResult: HRESULT;
begin
    try
        Shown := 0;
        if Status = 1 then
        begin
            Completion := TGetBoolResult(ComMethod(Operation, 8))(Operation, Shown);
        end
        else
        begin
            Completion := PrintComAbort;
        end;
        if Status = 3 then
        begin
            StatusResult := QueryPrintInterface(Operation, PrintAsyncInfoId, Info);
            if StatusResult >= 0 then
            begin
                StatusResult := TGetAsyncError(ComMethod(Pointer(Info), 8))(Pointer(Info), Completion);
            end;
            if StatusResult < 0 then
            begin
                Completion := StatusResult;
            end;
            PrintCallbackError('opening the system print UI', Completion);
        end;
        if (Completion < 0) or (Shown = 0) then
        begin
            Complete(Status = 3);
        end;
        Result := S_OK;
    except
        on E: Exception do
        begin
            Result := PrintCallbackException('completing the print UI', E);
            Complete(True);
        end;
    end;
end;

// Provides the page collection for the Windows print preview.
function TModernPrintSource.GetPreviewPageCollection(Target: Pointer; out Collection: Pointer): HRESULT;
begin
    if @Collection = nil then
    begin
        Result := E_POINTER;
        Exit;
    end;
    Collection := nil;
    try
        EnterCriticalSection(FLock);
        try
            if FCanceled <> 0 then
            begin
                Result := PrintComAbort;
            end
            else
            begin
                Result := FGraphics.GetPreview(Target);
            end;
            if Result >= 0 then
            begin
                Result := QueryInterface(IPrintPreviewPages, Collection);
            end;
        finally
            LeaveCriticalSection(FLock);
        end;
    except
        on E: Exception do
        begin
            Result := PrintCallbackException('creating the preview collection', E);
        end;
    end;
    PrintCallbackError('creating the preview collection', Result);
end;

// Refreshes the page layout and reports the count under the print lock.
function TModernPrintSource.Paginate(CurrentPage: UINT; Options: Pointer): HRESULT;
begin
    try
        EnterCriticalSection(FLock);
        try
            if FCanceled <> 0 then
            begin
                Result := PrintComAbort;
            end
            else
            begin
                Result := FGraphics.Prepare(Options);
            end;
            if Result >= 0 then
            begin
                Result := FGraphics.PublishPageCount;
            end;
        finally
            LeaveCriticalSection(FLock);
        end;
    except
        on E: Exception do
        begin
            Result := PrintCallbackException('paginating the document', E);
        end;
    end;
    PrintCallbackError('paginating the document', Result);
end;

// Generates a preview page if the print source is still active.
function TModernPrintSource.MakePage(Page: UINT; Width, Height: Single): HRESULT;
begin
    try
        EnterCriticalSection(FLock);
        try
            if FCanceled <> 0 then
            begin
                Result := PrintComAbort;
            end
            else
            begin
                Result := FGraphics.MakePage(Page, Width, Height);
            end;
        finally
            LeaveCriticalSection(FLock);
        end;
    except
        on E: Exception do
        begin
            Result := PrintCallbackException('rendering a preview page', E);
        end;
    end;
    PrintCallbackError('rendering a preview page', Result);
end;

// Generates the print document if the print source is still active.
function TModernPrintSource.MakeDocument(Options, Target: Pointer): HRESULT;
begin
    try
        EnterCriticalSection(FLock);
        try
            if FCanceled <> 0 then
            begin
                Result := PrintComAbort;
            end
            else
            begin
                Result := FGraphics.MakeDocument(Options, Target, @FCanceled);
            end;
        finally
            LeaveCriticalSection(FLock);
        end;
    except
        on E: Exception do
        begin
            Result := PrintCallbackException('rendering the print document', E);
        end;
    end;
    if (Result < 0) and (FCanceled = 0) then
    begin
        PrintCallbackError('rendering the print document', Result);
        Complete(True);
    end;
end;

// Checks whether the running Windows version supports the modern print dialog.
function UseModernPrintDialog: Boolean;
var
    Module: HMODULE;
    GetVersion: TRtlGetVersion;
    Version: TModernWindowsVersion;
begin
    Result := False;
    Module := GetModuleHandle('ntdll.dll');
    if Module = 0 then
    begin
        Exit;
    end;
    @GetVersion := GetProcAddress(Module, 'RtlGetVersion');
    if not Assigned(GetVersion) then
    begin
        Exit;
    end;
    FillChar(Version, SizeOf(Version), 0);
    Version.Size := SizeOf(Version);
    Result := (GetVersion(Version) = 0) and (Version.Major >= 10) and (Version.Build >= 22000);
end;

// Creates the hidden window used to receive print completion.
constructor TModernPrintDialog.Create;
begin
    inherited Create;
    FWindow := AllocateHWnd(WindowProc);
end;

// Cancels pending printing and releases the completion window.
destructor TModernPrintDialog.Destroy;
begin
    Cancel;
    DeallocateHWnd(FWindow);
    inherited Destroy;
end;

// Reports whether a modern print request or cancellation is in progress.
function TModernPrintDialog.GetBusy: Boolean;
begin
    Result := (FSource <> nil) or FClosing;
end;

// Starts modern printing with the current report text and font.
procedure TModernPrintDialog.Show(Owner: HWND; const Title, Text: string; Font: TFont; FontDpi: Integer);
var
    Description: TLogFontW;
    Source: TModernPrintSource;
    Status: HRESULT;
begin
    if Busy then
    begin
        Exit;
    end;
    if GetObjectW(Font.Handle, SizeOf(Description), @Description) = 0 then
    begin
        RaiseLastOSError;
    end;
    FOwner := Owner;
    Source := TModernPrintSource.Create(FWindow, ModernPrintCompletedMessage, WideString(Title),
        WideString(Text), Description, FontDpi, Rect(1270, 1270, 1270, 1270));
    Source.Retain;
    FSource := Source;
    Source.Retain;
    try
        try
            Status := Source.Show(Owner);
        except
            Cancel;
            raise;
        end;
        if Status < 0 then
        begin
            Cancel;
            if Status <> PrintCanceled then
            begin
                raise Exception.CreateFmt('The Windows print UI could not be opened (0x%.8X).',
                    [DWORD(Status)]);
            end;
        end;
    finally
        Source.ReleaseReference;
    end;
end;

// Cancels the active print request and releases its callback state.
procedure TModernPrintDialog.Cancel;
var
    Source: TModernPrintSource;
    Message: TMsg;
begin
    if FClosing then
    begin
        Exit;
    end;
    FClosing := True;
    try
        Source := TModernPrintSource(FSource);
        FSource := nil;
        FOwner := 0;
        if Source <> nil then
        begin
            Source.Close;
            Source.ReleaseReference;
        end;
        while PeekMessage(Message, FWindow, ModernPrintCompletedMessage, ModernPrintCompletedMessage,
            PM_REMOVE) do
        begin
            TModernPrintSource(Message.LParam).ReleaseReference;
        end;
    finally
        FClosing := False;
    end;
end;

// Cancels printing associated with the supplied owner window.
procedure TModernPrintDialog.CancelForWindow(Owner: HWND);
begin
    if FOwner = Owner then
    begin
        Cancel;
    end;
end;

// Receives asynchronous print completion and releases the finished source.
procedure TModernPrintDialog.WindowProc(var Message: TMessage);
var
    Completed: TModernPrintSource;
    Owner: HWND;
    Failed: Boolean;
begin
    if Message.Msg = ModernPrintCompletedMessage then
    begin
        Completed := TModernPrintSource(Message.LParam);
        Failed := False;
        Owner := 0;
        if Completed = FSource then
        begin
            FClosing := True;
            try
                FSource := nil;
                Owner := FOwner;
                FOwner := 0;
                Failed := Completed.Close;
                Completed.ReleaseReference;
            finally
                FClosing := False;
            end;
        end;
        Completed.ReleaseReference;
        if Failed and IsWindow(Owner) then
        begin
            ShowPrintError(Owner, 'The document could not be printed.');
        end;
        Message.Result := 0;
    end
    else
    begin
        Message.Result := DefWindowProc(FWindow, Message.Msg, Message.WParam, Message.LParam);
    end;
end;

// Checks whether the current process has an enabled Administrators group.
function IsPrintProcessAdministrator: Boolean;
const
    EnabledGroup = $00000004;
var
    Token: THandle;
    Authority: TSIDIdentifierAuthority;
    AdministratorSid: PSID;
    Groups: PTokenGroups;
    BufferSize: DWORD;
    Index: Integer;
begin
    Result := False;
    if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, Token) then
    begin
        RaiseLastOSError;
    end;
    try
        BufferSize := 0;
        GetTokenInformation(Token, TokenGroups, nil, 0, BufferSize);
        if GetLastError <> ERROR_INSUFFICIENT_BUFFER then
        begin
            RaiseLastOSError;
        end;
        GetMem(Groups, BufferSize);
        try
            if not GetTokenInformation(Token, TokenGroups, Groups, BufferSize, BufferSize) then
            begin
                RaiseLastOSError;
            end;
            FillChar(Authority, SizeOf(Authority), 0);
            Authority.Value[5] := 5;
            if not AllocateAndInitializeSid(Authority, 2, 32, 544, 0, 0, 0, 0, 0, 0,
                AdministratorSid) then
            begin
                RaiseLastOSError;
            end;
            try
                for Index := 0 to Integer(Groups.GroupCount) - 1 do
                begin
                    if EqualSid(Groups.Groups[Index].Sid, AdministratorSid)
                        and (Groups.Groups[Index].Attributes and EnabledGroup <> 0) then
                    begin
                        Result := True;
                        Break;
                    end;
                end;
            finally
                FreeSid(AdministratorSid);
            end;
        finally
            FreeMem(Groups);
        end;
    finally
        CloseHandle(Token);
    end;
end;

// Displays a print failure to the window that requested printing.
procedure ShowPrintError(Owner: HWND; const Details: string);
begin
    MessageBox(Owner, PChar(Details), PChar(Application.Title + ' - Print'), MB_OK or MB_ICONERROR);
end;

// Prepares report lines for the available page width and wrapping preference.
function PreparePrintLines(const Text: string; Canvas: TCanvas; MaxWidth: Integer;
    WordWrap: Boolean): TStringList;
var
    LogicalLines: TStringList;
    Index: Integer;
    Line: string;
    Count: Integer;
    BreakAt: Integer;
    Position: Integer;
begin
    Result := TStringList.Create;
    LogicalLines := TStringList.Create;
    try
        try
            LogicalLines.Text := Text;
            for Index := 0 to LogicalLines.Count - 1 do
            begin
                Line := LogicalLines[Index];
                while WordWrap and (Canvas.TextWidth(Line) > MaxWidth) and (Line <> '') do
                begin
                    Count := Length(Line);
                    while (Count > 1) and (Canvas.TextWidth(Copy(Line, 1, Count)) > MaxWidth) do
                    begin
                        Dec(Count);
                    end;
                    BreakAt := Count;
                    Position := Count;
                    while Position > 1 do
                    begin
                        if Line[Position] in [' ', #9] then
                        begin
                            BreakAt := Position;
                            Break;
                        end;
                        Dec(Position);
                    end;
                    Result.Add(Copy(Line, 1, BreakAt));
                    Delete(Line, 1, BreakAt);
                end;
                Result.Add(Line);
            end;
        except
            Result.Free;
            raise;
        end;
    finally
        LogicalLines.Free;
    end;
end;

// Sends the prepared report pages to the printer device context.
procedure PrintPages(DC: HDC; const Title: string; Lines: TStrings; Font: HFONT; MarginX, MarginY, Width,
    LineHeight, PerPage, FirstPage, LastPage: Integer);
var
    Job: TDocInfo;
    PreviousFont: HGDIOBJ;
    Page: Integer;
    Index: Integer;
    FirstLine: Integer;
    Line: string;
    Bounds: TRect;
begin
    FillChar(Job, SizeOf(Job), 0);
    Job.cbSize := SizeOf(Job);
    Job.lpszDocName := PChar(Title);
    Win32Check(StartDoc(DC, Job) > 0);
    try
        for Page := FirstPage to LastPage do
        begin
            Win32Check(StartPage(DC) > 0);
            PreviousFont := SelectObject(DC, Font);
            try
                FirstLine := (Page - 1) * PerPage;
                for Index := FirstLine to Min(Lines.Count - 1, FirstLine + PerPage - 1) do
                begin
                    Line := Lines[Index];
                    Bounds := Rect(MarginX, MarginY + (Index - FirstLine) * LineHeight,
                        Width - MarginX, MarginY + (Index - FirstLine + 1) * LineHeight);
                    DrawText(DC, PChar(Line), Length(Line), Bounds,
                        DT_LEFT or DT_TOP or DT_NOPREFIX or DT_SINGLELINE or DT_EXPANDTABS);
                end;
            finally
                SelectObject(DC, PreviousFont);
            end;
            Win32Check(EndPage(DC) > 0);
        end;
        Win32Check(EndDoc(DC) > 0);
    except
        AbortDoc(DC);
        raise;
    end;
end;

// Lays out and prints a report using the classic dialog's selected printer.
procedure PrintClassicDocument(const Dialog: TPrintDlg; const Title, Text: string; Font: TFont;
    FontDpi: Integer; WordWrap: Boolean);
var
    Canvas: TCanvas;
    Lines: TStringList;
    DpiY: Integer;
    MarginX: Integer;
    MarginY: Integer;
    Width: Integer;
    LineHeight: Integer;
    PerPage: Integer;
    PageCount: Integer;
    FirstPage: Integer;
    LastPage: Integer;
begin
    Canvas := TCanvas.Create;
    try
        Canvas.Handle := Dialog.hDC;
        DpiY := GetDeviceCaps(Dialog.hDC, LOGPIXELSY);
        Canvas.Font.Assign(Font);
        Canvas.Font.Height := MulDiv(Font.Height, DpiY, FontDpi);
        MarginX := MulDiv(100, GetDeviceCaps(Dialog.hDC, LOGPIXELSX), 254);
        MarginY := MulDiv(100, DpiY, 254);
        Width := GetDeviceCaps(Dialog.hDC, HORZRES);
        LineHeight := Max(1, Canvas.TextHeight('Ag'));
        PerPage := Max(1, (GetDeviceCaps(Dialog.hDC, VERTRES) - 2 * MarginY) div LineHeight);
        Lines := PreparePrintLines(Text, Canvas, Max(1, Width - 2 * MarginX), WordWrap);
        try
            PageCount := Max(1, (Lines.Count + PerPage - 1) div PerPage);
            FirstPage := 1;
            LastPage := PageCount;
            if Dialog.Flags and PD_PAGENUMS <> 0 then
            begin
                FirstPage := Max(1, Dialog.nFromPage);
                LastPage := Min(PageCount, Dialog.nToPage);
            end;
            if FirstPage > LastPage then
            begin
                raise Exception.Create('The selected page range is outside the document.');
            end;
            PrintPages(Dialog.hDC, Title, Lines, Canvas.Font.Handle, MarginX, MarginY, Width,
                LineHeight, PerPage, FirstPage, LastPage);
        finally
            Lines.Free;
        end;
    finally
        Canvas.Free;
    end;
end;

// Selects the modern or classic print path and prints the requested report text.
procedure PrintInformation(Owner: HWND; const Title, Text, Selection: string; Font: TFont; FontDpi: Integer;
    WordWrap: Boolean);
var
    Dialog: TPrintDlg;
    Content: string;
begin
    if UseModernPrintDialog and not IsPrintProcessAdministrator then
    begin
        if ModernPrint = nil then
        begin
            ModernPrint := TModernPrintDialog.Create;
        end;
        ModernPrint.Show(Owner, Title, Text, Font, FontDpi);
        Exit;
    end;
    FillChar(Dialog, SizeOf(Dialog), 0);
    Dialog.lStructSize := SizeOf(Dialog);
    Dialog.hwndOwner := Owner;
    Dialog.Flags := PD_RETURNDC or PD_HIDEPRINTTOFILE or PD_USEDEVMODECOPIESANDCOLLATE;
    if Selection = '' then
    begin
        Dialog.Flags := Dialog.Flags or PD_NOSELECTION;
    end;
    Dialog.nMinPage := 1;
    Dialog.nMaxPage := 9999;
    Dialog.nFromPage := Dialog.nMinPage;
    Dialog.nToPage := Dialog.nMaxPage;
    Dialog.nCopies := 1;
    try
        if not PrintDlg(Dialog) then
        begin
            Exit;
        end;
        Content := Text;
        if Dialog.Flags and PD_SELECTION <> 0 then
        begin
            Content := Selection;
        end;
        PrintClassicDocument(Dialog, Title, Content, Font, FontDpi, WordWrap);
    finally
        if Dialog.hDC <> 0 then
        begin
            DeleteDC(Dialog.hDC);
        end;
        if Dialog.hDevMode <> 0 then
        begin
            GlobalFree(Dialog.hDevMode);
        end;
        if Dialog.hDevNames <> 0 then
        begin
            GlobalFree(Dialog.hDevNames);
        end;
    end;
end;

// Cancels an active modern print request belonging to the supplied window.
procedure CancelInformationPrint(Owner: HWND);
begin
    if ModernPrint <> nil then
    begin
        ModernPrint.CancelForWindow(Owner);
    end;
end;

initialization
    ModernPrint := nil;

finalization
    FreeAndNil(ModernPrint);

end.
