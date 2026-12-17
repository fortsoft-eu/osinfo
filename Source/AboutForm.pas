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

Last modified for version 2.0.0.0
}

unit AboutForm;

interface

uses
    Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, Menus,
    PersistWindowState, LinkLabel, SelectionEdit;

type
    TAboutProduct = record
        Name: string;
        Description: string;
        WebsiteUrl: string;
        CopyrightNotice: WideString;
    end;

    TStaticText = class(LinkLabel.TLinkLabel);
    TMemo = class(StdCtrls.TMemo)
    private
        FUpdatingScrollBar: Boolean;
    protected
        procedure CreateWnd; override;
        procedure WndProc(var Message: TMessage); override;
    public
        procedure UpdateScrollBar;
    end;

    TAboutForm = class(TForm)
        ProductIcon: TImage;
        ProductLabel: TLabel;
        WebsiteLabel: TLabel;
        LinkLabel: TStaticText;
        LicenseMemo: TMemo;
        CloseButton: TButton;
        ProductMenu: TPopupMenu;
        CopyProductItem: TMenuItem;
        WebsiteMenu: TPopupMenu;
        OpenWebsiteItem: TMenuItem;
        WebsiteSeparatorItem: TMenuItem;
        CopyWebsiteItem: TMenuItem;
        InformationSeparatorItem: TMenuItem;
        CopyInformationItem: TMenuItem;
        procedure FormCreate(Sender: TObject);
        procedure FormResize(Sender: TObject);
        procedure CloseButtonClick(Sender: TObject);
        procedure OpenWebsiteClick(Sender: TObject);
        procedure CopyWebsiteClick(Sender: TObject);
        procedure CopyInformationClick(Sender: TObject);
    private
        FProduct: TAboutProduct;
        FShowModal: Boolean;
        FSelection: TSelectionEditHandler;
        FFindReturnTarget: TCustomEdit;
        FWindowState: TPersistWindowState;
        FPrinting: Boolean;
        FOwnerWindow: HWND;
        FModalDialog: Boolean;
        FDialogDpi: Integer;
        FLayoutReady: Boolean;
        FLayoutBusy: Boolean;
        FProductText: WideString;
        procedure ApplyWindowMode;
        procedure UpdateTopmost;
        function ShowForm(OwnerWindow: HWND; ModalDialog: Boolean): Integer;
        function ReadProductVersion: string;
        function LoadLicenseText: string;
        procedure FitToWorkArea;
        procedure CopyText(const Text: WideString; const ErrorText: string);
    protected
        procedure CreateParams(var Params: TCreateParams); override;
        procedure CreateWnd; override;
        procedure Activate; override;
        procedure DoHide; override;
        procedure KeyDown(var Key: Word; Shift: TShiftState); override;
        procedure WndProc(var Message: TMessage); override;
        procedure WMUpdateUIState(var Message: TMessage); message WM_UPDATEUISTATE;
        function DialogUnits(X, Y: Integer): TSize;
        procedure AlignWebsiteBaseline;
        procedure LayoutControls(NaturalSize: Boolean);
    public
        constructor Create(AOwner: TComponent; const Product: TAboutProduct; ShowModal: Boolean); reintroduce;
        destructor Destroy; override;
        procedure AfterConstruction; override;
        property DialogDpi: Integer read FDialogDpi;
        procedure ShowAbout(OwnerWindow: HWND);
        procedure Refresh;
        procedure ShowFind;
        function FindNext(Reverse: Boolean = False): Boolean;
        procedure PrintReport;
        property FindReturnTarget: TCustomEdit read FFindReturnTarget write FFindReturnTarget;
        function ApplyStyle(UpdateFont: Boolean = True): Boolean;
        property ProductText: WideString read FProductText;
    end;

implementation

uses
    Math, ShellAPI, WindowStateGeometry, FindForm, ModernPrintDialog;

const
    LicenseWidth96Dpi = 508;
    LicenseHeight96Dpi = 267;

{$R *.dfm}

// Applies the owner and dialog frame when About is created in modal mode.
procedure TAboutForm.CreateParams(var Params: TCreateParams);
begin
    inherited CreateParams(Params);
    if FModalDialog then
    begin
        Params.WndParent := FOwnerWindow;
        Params.ExStyle := Params.ExStyle and not WS_EX_APPWINDOW or WS_EX_DLGMODALFRAME;
    end
    else
    begin
        Params.WndParent := 0;
        Params.ExStyle := Params.ExStyle or WS_EX_APPWINDOW;
    end;
end;

// Removes system-menu commands that are unavailable for the fixed-size About window.
procedure TAboutForm.CreateWnd;
var
    SysMenu: HMENU;
begin
    inherited CreateWnd;
    SysMenu := GetSystemMenu(Handle, False);
    if not (biMinimize in BorderIcons) then
    begin
        DeleteMenu(SysMenu, SC_TASKLIST, MF_BYCOMMAND);
        DeleteMenu(SysMenu, 7, MF_BYPOSITION);
        DeleteMenu(SysMenu, 5, MF_BYPOSITION);
        DeleteMenu(SysMenu, SC_MINIMIZE, MF_BYCOMMAND);
        DeleteMenu(SysMenu, SC_RESTORE, MF_BYCOMMAND);
    end;
    DeleteMenu(SysMenu, SC_MAXIMIZE, MF_BYCOMMAND);
    DeleteMenu(SysMenu, SC_SIZE, MF_BYCOMMAND);
end;

// Updates the native owner, extended style, and frame for the current dialog mode.
procedure TAboutForm.ApplyWindowMode;
var
    Style: Longint;
begin
    Style := GetWindowLong(Handle, GWL_EXSTYLE);
    if FModalDialog then
    begin
        Style := Style and not WS_EX_APPWINDOW or WS_EX_DLGMODALFRAME;
        SetWindowLong(Handle, GWL_HWNDPARENT, FOwnerWindow);
    end
    else
    begin
        Style := Style and not WS_EX_DLGMODALFRAME or WS_EX_APPWINDOW;
        SetWindowLong(Handle, GWL_HWNDPARENT, 0);
    end;
    SetWindowLong(Handle, GWL_EXSTYLE, Style);
    SetWindowPos(Handle, 0, 0, 0, 0, 0,
        SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE or SWP_FRAMECHANGED);
end;

// Shows or restores About and returns its modal result when it is opened as a dialog.
function TAboutForm.ShowForm(OwnerWindow: HWND; ModalDialog: Boolean): Integer;
var
    RestoreOwner: Boolean;
begin
    Result := mrNone;
    if Visible then
    begin
        if IsIconic(Handle) then
        begin
            ShowWindow(Handle, SW_RESTORE);
        end;
        BringToFront;
        Exit;
    end;
    FOwnerWindow := OwnerWindow;
    FModalDialog := ModalDialog;
    ApplyWindowMode;
    UpdateTopmost;
    if FModalDialog then
    begin
        RestoreOwner := IsWindow(FOwnerWindow) and IsWindowEnabled(FOwnerWindow);
        if RestoreOwner then
        begin
            EnableWindow(FOwnerWindow, False);
        end;
        try
            Result := ShowModal;
        finally
            if RestoreOwner and IsWindow(FOwnerWindow) then
            begin
                EnableWindow(FOwnerWindow, True);
            end;
            FModalDialog := False;
            ApplyWindowMode;
        end;
    end
    else
    begin
        Show;
        BringToFront;
    end;
end;

// Keeps About at the same topmost level as its owner.
procedure TAboutForm.UpdateTopmost;
var
    Position: HWND;
begin
    Position := HWND_NOTOPMOST;
    if IsWindow(FOwnerWindow) and (GetWindowLong(FOwnerWindow, GWL_EXSTYLE) and WS_EX_TOPMOST <> 0) then
    begin
        Position := HWND_TOPMOST;
    end;
    SetWindowPos(Handle, Position, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
end;

// Enables form shortcuts and attaches window placement to the completed form.
procedure TAboutForm.AfterConstruction;
begin
    inherited AfterConstruction;
    KeyPreview := True;
    FWindowState := AttachDialogWindowState(Self, DialogWindowRegistryPath);
end;

// Applies the license edit's left inset and raises its text limit.
procedure TMemo.CreateWnd;
begin
    inherited CreateWnd;
    SendMessage(Handle, EM_SETMARGINS, EC_LEFTMARGIN, 1);
    SendMessage(Handle, EM_SETLIMITTEXT, $7FFFFFFE, 0);
end;

// Shows the horizontal scrollbar when a license line exceeds the available text width.
procedure TMemo.UpdateScrollBar;
var
    DC: HDC;
    Previous: HGDIOBJ;
    Bounds: TRect;
    Format: TRect;
    Needed: Boolean;
    Visible: Boolean;
    Text: string;
begin
    if FUpdatingScrollBar or not HandleAllocated then
    begin
        Exit;
    end;
    DC := GetDC(Handle);
    if DC = 0 then
    begin
        Exit;
    end;
    Previous := SelectObject(DC, Font.Handle);
    try
        Text := Self.Text;
        Bounds := Rect(0, 0, 0, 0);
        DrawText(DC, PChar(Text), Length(Text), Bounds, DT_CALCRECT or DT_NOPREFIX or DT_EXPANDTABS);
    finally
        SelectObject(DC, Previous);
        ReleaseDC(Handle, DC);
    end;
    SendMessage(Handle, EM_GETRECT, 0, LPARAM(@Format));
    Needed := Bounds.Right - Bounds.Left > Format.Right - Format.Left;
    Visible := GetWindowLong(Handle, GWL_STYLE) and WS_HSCROLL <> 0;
    if Needed <> Visible then
    begin
        FUpdatingScrollBar := True;
        try
            if not Needed then
            begin
                SendMessage(Handle, WM_HSCROLL, SB_LEFT, 0);
            end;
            ShowScrollBar(Handle, SB_HORZ, Needed);
        finally
            FUpdatingScrollBar := False;
        end;
    end;
end;

// Routes the context menu to the native edit and maintains text inset and scrollbar state.
procedure TMemo.WndProc(var Message: TMessage);
begin
    if Message.Msg = WM_CONTEXTMENU then
    begin
        SetFocus;
        Message.Result := CallWindowProc(DefWndProc, WindowHandle, Message.Msg,
            Message.WParam, Message.LParam);
        Exit;
    end;
    if Message.Msg = EM_SETMARGINS then
    begin
        Message.WParam := Message.WParam or EC_LEFTMARGIN;
        Message.LParam := Message.LParam and $FFFF0000 or 1;
    end;
    inherited WndProc(Message);
    if (Message.Msg = WM_GETDLGCODE)
        and (Message.WParam in [VK_RETURN, VK_ESCAPE, VK_TAB]) then
    begin
        Message.Result := Message.Result and not DLGC_WANTALLKEYS;
    end;
    if Message.Msg = WM_SETFONT then
    begin
        SendMessage(Handle, EM_SETMARGINS, EC_LEFTMARGIN, 1);
    end;
    if (Message.Msg = WM_SIZE) or (Message.Msg = WM_SETFONT)
        or (Message.Msg = WM_SETTEXT) or (Message.Msg = $031A) then
    begin
        UpdateScrollBar;
    end;
end;

// Makes the license edit the target of an open Find window when About becomes active.
procedure TAboutForm.Activate;
begin
    inherited Activate;
    RetargetVisibleFind(LicenseMemo, FModalDialog);
end;

// Cancels printing, saves placement, and releases the license edit as the search target.
procedure TAboutForm.DoHide;
begin
    CancelInformationPrint(Handle);
    if FWindowState <> nil then
    begin
        FWindowState.Save;
    end;
    inherited DoHide;
    ReleaseFindTarget(LicenseMemo, FFindReturnTarget);
end;

// Refreshes About after a system metric, theme, display, or DPI change.
procedure TAboutForm.WndProc(var Message: TMessage);
begin
    inherited WndProc(Message);
    if UpdateDialogMetrics(WindowHandle, Message, FDialogDpi) then
    begin
        ApplyStyle;
    end;
end;

// Invalidates the form and its child controls after keyboard cues change.
procedure TAboutForm.WMUpdateUIState(var Message: TMessage);
begin
    inherited;
    RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_ALLCHILDREN);
end;

// Opens the shared Find window for the license text.
procedure TAboutForm.ShowFind;
begin
    GetFindForm(True).ShowFind(LicenseMemo);
end;

// Finds another license match and applies the requested direction reversal.
function TAboutForm.FindNext(Reverse: Boolean): Boolean;
var
    Search: TFindForm;
begin
    Search := GetFindForm(True);
    Search.SetTarget(LicenseMemo);
    Result := Search.FindNext(Reverse);
end;

// Prints the license text or its selection and guards against overlapping print requests.
procedure TAboutForm.PrintReport;
begin
    if FPrinting then
    begin
        Exit;
    end;
    FPrinting := True;
    try
        try
            PrintInformation(Handle, Caption, LicenseMemo.Text, LicenseMemo.SelText,
                LicenseMemo.Font, DialogDpi, LicenseMemo.WordWrap);
        except
            on E: Exception do
            begin
                ShowPrintError(Handle, E.Message);
            end;
        end;
    finally
        FPrinting := False;
    end;
end;

// Dispatches the Find, Find Next, Print, and Close shortcuts.
procedure TAboutForm.KeyDown(var Key: Word; Shift: TShiftState);
begin
    if (Key = Ord('F')) and (ssCtrl in Shift) then
    begin
        Key := 0;
        ShowFind;
    end
    else if Key = VK_F3 then
    begin
        Key := 0;
        FindNext(ssShift in Shift);
    end
    else if (Key = Ord('P')) and (ssCtrl in Shift) then
    begin
        Key := 0;
        PrintReport;
    end
    else if Key = VK_ESCAPE then
    begin
        Key := 0;
        Close;
    end
    else
    begin
        inherited KeyDown(Key, Shift);
    end;
end;

// Stores product metadata and dialog mode before the form resource is loaded.
constructor TAboutForm.Create(AOwner: TComponent; const Product: TAboutProduct; ShowModal: Boolean);
begin
    FProduct := Product;
    FShowModal := ShowModal;
    FDialogDpi := Screen.PixelsPerInch;
    inherited Create(AOwner);
end;

// Opens About using the modal or modeless mode selected at construction.
procedure TAboutForm.ShowAbout(OwnerWindow: HWND);
begin
    ShowForm(OwnerWindow, FShowModal);
end;

// Loads the license, installs edit selection, and lays out the product information.
procedure TAboutForm.FormCreate(Sender: TObject);
begin
    if not FShowModal then
    begin
        BorderIcons := [biSystemMenu, biMinimize];
    end;
    LicenseMemo.Text := LoadLicenseText;
    FSelection := TSelectionEditHandler.Create(Self, LicenseMemo);
    FLayoutReady := True;
    Refresh;
    ApplyStyle;
    ActiveControl := CloseButton;
end;

// Releases edit selection and saves window placement before the form is destroyed.
destructor TAboutForm.Destroy;
begin
    FreeAndNil(FSelection);
    if FWindowState <> nil then
    begin
        FWindowState.Save;
    end;
    FreeAndNil(FWindowState);
    inherited Destroy;
end;

// Reads the product version from the executable's version resource.
function TAboutForm.ReadProductVersion: string;
var
    FileName: string;
    Size: DWORD;
    Handle: DWORD;
    Buffer: Pointer;
    Info: PVSFixedFileInfo;
    InfoSize: UINT;
begin
    Result := '?';
    FileName := ParamStr(0);
    Size := GetFileVersionInfoSize(PChar(FileName), Handle);
    if Size = 0 then
    begin
        OutputDebugString(PChar(FProduct.Name + ': could not read the application version resource size.'));
        Exit;
    end;
    GetMem(Buffer, Size);
    try
        if not GetFileVersionInfo(PChar(FileName), 0, Size, Buffer) then
        begin
            OutputDebugString(PChar(FProduct.Name + ': could not read the application version resource.'));
            Exit;
        end;
        if not VerQueryValue(Buffer, '\', Pointer(Info), InfoSize) or (Info = nil)
            or (InfoSize < SizeOf(Info^)) or (Info^.dwSignature <> $FEEF04BD) then
        begin
            OutputDebugString(PChar(FProduct.Name + ': the application version resource is invalid.'));
            Exit;
        end;
        Result := Format('%d.%d.%d.%d', [HiWord(Info^.dwProductVersionMS), LoWord(Info^.dwProductVersionMS),
            HiWord(Info^.dwProductVersionLS), LoWord(Info^.dwProductVersionLS)]);
    finally
        FreeMem(Buffer);
    end;
end;

// Removes diacritics from the license text for the ANSI license edit.
function LicenseEditorText(const Text: WideString): WideString;
const
    LatinSupplementBases = 'AAAAAA CEEEEIIII NOOOOO  UUUUY  aaaaaa ceeeeiiii nooooo  uuuuy y';
    LatinExtendedBases = 'AaAaAaCcCcCcCcDd  EeEeEeEeEeGgGgGgGgHh  IiIiIiIiI   JjKk LlLlLl    NnNnNn   OoOoO'
        + 'o  RrRrRrSsSsSsSsTtTt  UuUuUuUuUuUuWwYyYZzZzZz                                 Oo             Uu  '
        + '                          AaIiOoUuUuUuUuUu AaAa    GGKkOoOo  j   Gg  NnAa    AaAaEeEeIiIiOoOoRrRrU'
        + 'uUuSsTt  Hh      AaEeOoOoOoOoYy                            ';
    LatinAdditionalBases = 'AaBbBbBbCcDdDdDdDdDdEeEeEeEeEeFfGgHhHhHhHhHhIiIiKkKkKkLlLlLlLlMmMmMmNnNnNnNnOoO'
        + 'oOoOoPpPpRrRrRrRrSsSsSsSsSsTtTtTtTtUuUuUuUuUuVvVvWwWwWwWwWwXxXxYyZzZzZzhtwy      AaAaAaAaAaAaAaAaA'
        + 'aAaAaAaEeEeEeEeEeEeEeEeIiIiOoOoOoOoOoOoOoOoOoOoOoOoUuUuUuUuUuUuUuYyYyYyYy      ';
var
    Index: Integer;
    Count: Integer;
    Code: Integer;
    Base: Char;
begin
    SetLength(Result, Length(Text));
    Count := 0;
    for Index := 1 to Length(Text) do
    begin
        Code := Ord(Text[Index]);
        Base := ' ';
        case Code of
            $00C0..$00FF:
                Base := LatinSupplementBases[Code - $00C0 + 1];
            $0100..$024F:
                Base := LatinExtendedBases[Code - $0100 + 1];
            $1E00..$1EFF:
                Base := LatinAdditionalBases[Code - $1E00 + 1];
            $0300..$036F:
                Continue;
        end;
        Inc(Count);
        if Base <> ' ' then
        begin
            Result[Count] := WideChar(Base);
        end
        else
        begin
            Result[Count] := Text[Index];
        end;
    end;
    SetLength(Result, Count);
end;

// Loads and prepares the embedded license for display in the edit control.
function TAboutForm.LoadLicenseText: string;
var
    Stream: TResourceStream;
    Bytes: UTF8String;
    Text: WideString;
    Lines: TStringList;
    Heading: string;
    Index: Integer;
    Space: Boolean;
begin
    Result := 'License resource unavailable.';
    try
        Stream := TResourceStream.Create(HInstance, 'LICENSE', RT_RCDATA);
        try
            SetLength(Bytes, Stream.Size);
            if Length(Bytes) > 0 then
            begin
                Stream.ReadBuffer(Bytes[1], Length(Bytes));
            end;
        finally
            Stream.Free;
        end;
        Text := UTF8Decode(Bytes);
        if (Text <> '') and (Text[1] = WideChar($FEFF)) then
        begin
            Delete(Text, 1, 1);
        end;
        Lines := TStringList.Create;
        try
            Lines.Text := LicenseEditorText(Text);
            while (Lines.Count > 0) and (Trim(Lines[0]) = '') do
            begin
                Lines.Delete(0);
            end;
            if Lines.Count > 0 then
            begin
                Heading := '';
                Space := False;
                for Index := 1 to Length(Lines[0]) do
                begin
                    if Lines[0][Index] in [#9, #10, #13, ' '] then
                    begin
                        Space := True;
                    end
                    else
                    begin
                        if Space and (Heading <> '') then
                        begin
                            Heading := Heading + ' ';
                        end;
                        Heading := Heading + Lines[0][Index];
                        Space := False;
                    end;
                end;
                if SameText(Heading, 'MIT License') then
                begin
                    Lines.Delete(0);
                end;
            end;
            Result := Trim(Lines.Text);
        finally
            Lines.Free;
        end;
    except
        on E: Exception do
        begin
            OutputDebugString(PChar(FProduct.Name + ' could not load the license: '
                + E.ClassName + ': ' + E.Message));
        end;
    end;
end;

// Updates the caption, product details, and website link.
procedure TAboutForm.Refresh;
begin
    Caption := 'About ' + FProduct.Name;
    FProductText := WideString(FProduct.Name) + #13#10 + FProduct.Description + #13#10#13#10'Version: '
        + WideString(ReadProductVersion) + #13#10 + FProduct.CopyrightNotice
        + #13#10'Target platform: Win32 (x86)';
    ProductLabel.Caption := FProductText;
    WebsiteLabel.Caption := 'Website:';
    LinkLabel.Caption := FProduct.WebsiteUrl;
    LinkLabel.Hint := 'Visit ' + FProduct.WebsiteUrl;
    LayoutControls(True);
end;

// Applies the current dialog font, license font, icon, and layout.
function TAboutForm.ApplyStyle(UpdateFont: Boolean): Boolean;
var
    Metrics: TNonClientMetrics;
    DialogFont: HFONT;
    Description: TLogFont;
    LicenseFont: HFONT;
    Size: Integer;
    LoadedIcon: HICON;
begin
    if UpdateFont then
    begin
        FillChar(Metrics, SizeOf(Metrics), 0);
        Metrics.cbSize := SizeOf(Metrics);
        Result := SystemParametersInfo(SPI_GETNONCLIENTMETRICS, SizeOf(Metrics), @Metrics, 0);
        if not Result then
        begin
            Exit;
        end;
        Metrics.lfMessageFont.lfHeight := MulDiv(Metrics.lfMessageFont.lfHeight, FDialogDpi,
            Screen.PixelsPerInch);
        DialogFont := CreateFontIndirect(Metrics.lfMessageFont);
        Result := DialogFont <> 0;
        if not Result then
        begin
            Exit;
        end;
        Font.Handle := DialogFont;
    end;
    Icon.Assign(Application.Icon);
    LayoutControls(True);
    RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_FRAME or RDW_ALLCHILDREN);
    FillChar(Description, SizeOf(Description), 0);
    Description.lfHeight := -MulDiv(8, DialogDpi, 72);
    Description.lfWeight := FW_NORMAL;
    Description.lfCharSet := ANSI_CHARSET;
    Description.lfPitchAndFamily := FIXED_PITCH or FF_MODERN;
    StrPCopy(Description.lfFaceName, 'Consolas');
    LicenseFont := CreateFontIndirect(Description);
    Result := LicenseFont <> 0;
    if not Result then
    begin
        Exit;
    end;
    LicenseMemo.Font.Handle := LicenseFont;
    Size := 32;
    if DialogDpi >= 130 then
    begin
        Size := 48;
    end;
    LoadedIcon := LoadImage(HInstance, 'MAINICON', IMAGE_ICON, Size, Size, 0);
    Result := LoadedIcon <> 0;
    if Result then
    begin
        ProductIcon.Picture.Icon.Handle := LoadedIcon;
        ProductIcon.SetBounds(ProductIcon.Left, ProductIcon.Top, Size, Size);
    end;
    LayoutControls(True);
    LicenseMemo.UpdateScrollBar;
end;

// Converts dialog units to pixels using the current form font.
function TAboutForm.DialogUnits(X, Y: Integer): TSize;
var
    UnitX: Integer;
    UnitY: Integer;
begin
    Canvas.Font.Assign(Font);
    UnitX := Canvas.TextWidth('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz');
    UnitX := (UnitX div 26 + 1) div 2;
    UnitY := Canvas.TextHeight('Ag');
    Result.cx := MulDiv(X, UnitX, 4);
    Result.cy := MulDiv(Y, UnitY, 8);
end;

// Aligns the website label and link using their rendered font metrics.
procedure TAboutForm.AlignWebsiteBaseline;
var
    LabelOrigin: TPoint;
    LinkOrigin: TPoint;
    LabelMetrics: TTextMetric;
    LinkMetrics: TTextMetric;
    Offset: Integer;
begin
    LabelOrigin := WebsiteLabel.ClientToScreen(Point(0, 0));
    LinkOrigin := LinkLabel.ClientToScreen(Point(0, 0));
    Canvas.Font.Assign(WebsiteLabel.Font);
    GetTextMetrics(Canvas.Handle, LabelMetrics);
    Canvas.Font.Assign(LinkLabel.Font);
    Canvas.Font.Style := Canvas.Font.Style + [fsUnderline];
    GetTextMetrics(Canvas.Handle, LinkMetrics);
    Offset := LabelOrigin.Y + LabelMetrics.tmAscent - LinkOrigin.Y - LinkMetrics.tmAscent;
    if Offset <> 0 then
    begin
        LinkLabel.Top := LinkLabel.Top + Offset;
    end;
end;

// Positions the product information, license edit, and Close button.
procedure TAboutForm.LayoutControls(NaturalSize: Boolean);
var
    Margin: TSize;
    Gap: TSize;
    Offset: TSize;
    Bounds: TRect;
    ProductHeight: Integer;
    ProductWidth: Integer;
    WebsiteHeight: Integer;
    LinkWidth: Integer;
    TextTop: Integer;
    ButtonY: Integer;
begin
    if not FLayoutReady or FLayoutBusy or IsIconic(Handle) then
    begin
        Exit;
    end;
    FLayoutBusy := True;
    try
        Margin := DialogUnits(8, 8);
        Gap := DialogUnits(4, 6);
        TextTop := LicenseMemo.Top;
        if NaturalSize then
        begin
            Offset := DialogUnits(10, 4);
            ClientWidth := MulDiv(LicenseWidth96Dpi, DialogDpi, 96) + 2 * Offset.cx;
            ProductIcon.SetBounds(Margin.cx, Margin.cy, ProductIcon.Width, ProductIcon.Height);
            Offset.cx := ProductIcon.Left + ProductIcon.Width + ProductIcon.Left;
            Canvas.Font.Assign(Font);
            ProductWidth := Max(1, ClientWidth - Margin.cx - Offset.cx);
            Bounds := Rect(0, 0, ProductWidth, 0);
            ProductHeight := DrawText(Canvas.Handle, PChar(ProductLabel.Caption),
                Length(ProductLabel.Caption), Bounds, DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
            ProductLabel.SetBounds(Offset.cx, Offset.cy, ProductWidth, ProductHeight);
            WebsiteHeight := Canvas.TextHeight(WebsiteLabel.Caption);
            WebsiteLabel.SetBounds(Offset.cx, Offset.cy + ProductHeight + Gap.cy,
                Canvas.TextWidth(WebsiteLabel.Caption), WebsiteHeight);
            LinkWidth := Min(Canvas.TextWidth(LinkLabel.Caption),
                ClientWidth - Margin.cx - WebsiteLabel.Left - WebsiteLabel.Width - Gap.cx);
            LinkLabel.SetBounds(WebsiteLabel.Left + WebsiteLabel.Width + Gap.cx, WebsiteLabel.Top,
                Max(1, LinkWidth), WebsiteHeight);
            AlignWebsiteBaseline;
            TextTop := WebsiteLabel.Top + WebsiteHeight + Gap.cy;
            ClientHeight := TextTop + MulDiv(LicenseHeight96Dpi, DialogDpi, 96)
                + Gap.cy + CloseButton.Height + Margin.cy;
        end;
        ButtonY := ClientHeight - Margin.cy - CloseButton.Height;
        CloseButton.SetBounds(ClientWidth - Margin.cx - CloseButton.Width, ButtonY,
            CloseButton.Width, CloseButton.Height);
        LicenseMemo.SetBounds(Margin.cx, TextTop, Max(1, ClientWidth - 2 * Margin.cx),
            Max(1, ButtonY - Gap.cy - TextTop));
    finally
        FLayoutBusy := False;
    end;
    if NaturalSize then
    begin
        FitToWorkArea;
    end;
end;

// Keeps the About window within the work area of its monitor.
procedure TAboutForm.FitToWorkArea;
var
    Area: TMonitorWorkArea;
    NewWidth: Integer;
    NewHeight: Integer;
    X: Integer;
    Y: Integer;
begin
    if not ReadWindowMonitorWorkArea(Handle, Area) then
    begin
        Exit;
    end;
    NewWidth := Min(Width, Area.Work.Right - Area.Work.Left);
    NewHeight := Min(Height, Area.Work.Bottom - Area.Work.Top);
    X := Max(Area.Work.Left, Min(Left, Area.Work.Right - NewWidth));
    Y := Max(Area.Work.Top, Min(Top, Area.Work.Bottom - NewHeight));
    SetWindowPos(Handle, 0, X, Y, NewWidth, NewHeight, SWP_NOZORDER or SWP_NOACTIVATE);
end;

// Repositions the controls after the window size changes.
procedure TAboutForm.FormResize(Sender: TObject);
begin
    LayoutControls(False);
end;

// Opens the product website through the Windows shell.
procedure TAboutForm.OpenWebsiteClick(Sender: TObject);
var
    Status: HINST;
begin
    Status := ShellExecute(Handle, 'open', PChar(FProduct.WebsiteUrl), nil, nil, SW_SHOWNORMAL);
    if Status <= 32 then
    begin
        Application.MessageBox('The website could not be opened in the default browser.',
            PChar(FProduct.Name), MB_OK or MB_ICONERROR);
    end;
end;

// Copies the supplied text in the clipboard format supported by the running Windows version.
procedure TAboutForm.CopyText(const Text: WideString; const ErrorText: string);
var
    Data: HGLOBAL;
    Target: Pointer;
    ByteCount: Integer;
    Format: UINT;
    AnsiText: string;
begin
    if Win32Platform = VER_PLATFORM_WIN32_NT then
    begin
        ByteCount := (Length(Text) + 1) * SizeOf(WideChar);
        Format := CF_UNICODETEXT;
    end
    else
    begin
        AnsiText := Text;
        ByteCount := Length(AnsiText) + 1;
        Format := CF_TEXT;
    end;
    Data := GlobalAlloc(GMEM_MOVEABLE, ByteCount);
    if Data = 0 then
    begin
        Application.MessageBox(PChar(ErrorText), PChar(FProduct.Name), MB_OK or MB_ICONERROR);
        Exit;
    end;
    try
        Target := GlobalLock(Data);
        if Target = nil then
        begin
            Application.MessageBox(PChar(ErrorText), PChar(FProduct.Name), MB_OK or MB_ICONERROR);
            Exit;
        end;
        try
            if Format = CF_UNICODETEXT then
            begin
                Move(PWideChar(Text)^, Target^, ByteCount);
            end
            else
            begin
                Move(PChar(AnsiText)^, Target^, ByteCount);
            end;
        finally
            GlobalUnlock(Data);
        end;
        if not OpenClipboard(Handle) then
        begin
            Application.MessageBox(PChar(ErrorText), PChar(FProduct.Name), MB_OK or MB_ICONERROR);
            Exit;
        end;
        try
            if not EmptyClipboard or (SetClipboardData(Format, Data) = 0) then
            begin
                Application.MessageBox(PChar(ErrorText), PChar(FProduct.Name), MB_OK or MB_ICONERROR);
                Exit;
            end;
            Data := 0;
        finally
            CloseClipboard;
        end;
    finally
        if Data <> 0 then
        begin
            GlobalFree(Data);
        end;
    end;
end;

// Copies the product website address to the clipboard.
procedure TAboutForm.CopyWebsiteClick(Sender: TObject);
begin
    CopyText(FProduct.WebsiteUrl, 'The URL could not be copied to the clipboard.');
end;

// Copies the displayed product details and website address to the clipboard.
procedure TAboutForm.CopyInformationClick(Sender: TObject);
begin
    CopyText(FProductText + #13#10'Website: ' + FProduct.WebsiteUrl,
        'The information could not be copied to the clipboard.');
end;

// Closes About.
procedure TAboutForm.CloseButtonClick(Sender: TObject);
begin
    Close;
end;

end.
