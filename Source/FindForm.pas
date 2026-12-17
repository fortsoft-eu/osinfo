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

unit FindForm;

interface

uses
    Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, PersistWindowState,
    SelectionEdit, WindowStateGeometry;

type
    TComboBox = class(StdCtrls.TComboBox)
    private
        FSelectionEdit: TCustomEdit;
    protected
        procedure ComboWndProc(var Message: TMessage; ComboWnd: HWND; ComboProc: Pointer); override;
        procedure CreateWnd; override;
        procedure DestroyWnd; override;
        procedure DropDown; override;
    public
        procedure SelectAll; override;
    end;

    TFindTextMatch = record
        Start: Integer;
        Length: Integer;
    end;
    TFindTextMatches = array of TFindTextMatch;

    TFindForm = class(TForm)
        FindLabel: TLabel;
        QueryCombo: TComboBox;
        MatchCaseCheck: TCheckBox;
        BackwardCheck: TCheckBox;
        WholeWordsCheck: TCheckBox;
        StartsWithCheck: TCheckBox;
        EndsWithCheck: TCheckBox;
        RegexCheck: TCheckBox;
        NextButton: TButton;
        CloseButton: TButton;
        procedure FormCreate(Sender: TObject);
        procedure FormResize(Sender: TObject);
        procedure QueryChanged(Sender: TObject);
        procedure QuerySelected(Sender: TObject);
        procedure RegexChanged(Sender: TObject);
        procedure NextButtonClick(Sender: TObject);
        procedure CloseButtonClick(Sender: TObject);
    private
        FSmallIcon: HICON;
        FTarget: TCustomEdit;
        FHistory: TStringList;
        FSizeGrip: TSizeGrip;
        FWindowState: TPersistWindowState;
        FMatches: TFindTextMatches;
        FLastTarget: TCustomEdit;
        FLastStart: Integer;
        FLastLength: Integer;
        FLayoutReady: Boolean;
        FLayoutBusy: Boolean;
        FPositionInitialized: Boolean;
        function Options: Integer;
        procedure ApplyOptions(Value: Integer);
        procedure RememberSearch;
        procedure CollectMatches;
        function ControlTextBaseline(Control: TControl; TextFont: TFont): Integer;
        procedure AlignControlBaseline(Control: TControl; TextFont: TFont; Baseline: Integer);
        procedure LayoutControls(UseDefaultWidth: Boolean = False);
        procedure ApplySystemFont;
        procedure LoadWindowIcons;
        procedure CenterOnTarget;
    protected
        procedure CreateParams(var Params: TCreateParams); override;
        procedure DoHide; override;
        procedure CreateWnd; override;
        procedure DoShow; override;
        procedure WndProc(var Message: TMessage); override;
        procedure WMUpdateUIState(var Message: TMessage); message WM_UPDATEUISTATE;
        procedure WMSysCommand(var Message: TMessage); message WM_SYSCOMMAND;
        procedure KeyDown(var Key: Word; Shift: TShiftState); override;
        procedure Notification(Component: TComponent; Operation: TOperation); override;
    public
        destructor Destroy; override;
        procedure AfterConstruction; override;
        procedure SetTarget(Target: TCustomEdit);
        procedure ShowFind(Target: TCustomEdit);
        function FindNext(Reverse: Boolean = False): Boolean;
        property Target: TCustomEdit read FTarget;
    end;

function GetFindForm(CreateIfNeeded: Boolean): TFindForm;
procedure RetargetVisibleFind(Target: TCustomEdit; ModalDialog: Boolean);
procedure ReleaseFindTarget(Target, ReturnTarget: TCustomEdit);

var
    FindHelpRequested: TNotifyEvent;

implementation

uses
    Math, ComCtrls, RichEdit, regexpr;

type
    TGetWindowTheme = function(Window: HWND): THandle; stdcall;
    TGetThemeContentRect = function(Theme: THandle; DC: HDC; Part, State: Integer;
        const Bounds: TRect; out Content: TRect): HRESULT; stdcall;
    TGetThemePartSize = function(Theme: THandle; DC: HDC; Part, State: Integer; Bounds: PRect;
        SizeType: Integer; out Size: TSize): HRESULT; stdcall;

const
    UnicodeCodePage = 1200;
    RawTextFlag = 4;
    DefaultWidthInDialogUnits = 240;
    MinimumWidthAt96Dpi = 380;

var
    SearchForm: TFindForm;
    ThemeLibrary: HMODULE;
    GetWindowTheme: TGetWindowTheme;
    GetThemeContentRect: TGetThemeContentRect;
    GetThemePartSize: TGetThemePartSize;

{$R *.dfm}

// Creates Find as an independent window with its own taskbar presence.
procedure TFindForm.CreateParams(var Params: TCreateParams);
begin
    inherited CreateParams(Params);
    Params.WndParent := 0;
    Params.ExStyle := Params.ExStyle or WS_EX_APPWINDOW;
end;

// Saves the Find window placement for the current instance.
procedure TFindForm.DoHide;
begin
    if FWindowState <> nil then
    begin
        FWindowState.Save;
    end;
    inherited DoHide;
end;

// Enables dialog shortcuts and attaches in-memory window placement.
procedure TFindForm.AfterConstruction;
begin
    inherited AfterConstruction;
    KeyPreview := True;
    FWindowState := AttachDialogWindowState(Self, '');
end;

// Returns the shared Find instance and creates it when requested.
function GetFindForm(CreateIfNeeded: Boolean): TFindForm;
begin
    if CreateIfNeeded and (SearchForm = nil) then
    begin
        SearchForm := TFindForm.Create(nil);
    end;
    Result := SearchForm;
end;

// Switches an open Find window to the active editor and enables it for a modal owner.
procedure RetargetVisibleFind(Target: TCustomEdit; ModalDialog: Boolean);
var
    Search: TFindForm;
begin
    Search := GetFindForm(False);
    if (Search <> nil) and Search.Visible then
    begin
        Search.SetTarget(Target);
        if ModalDialog and not IsWindowEnabled(Search.Handle) then
        begin
            EnableWindow(Search.Handle, True);
            SetWindowPos(Search.Handle, HWND_TOP, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
        end;
    end;
end;

// Transfers the search target when an editor closes or closes Find if no target remains.
procedure ReleaseFindTarget(Target, ReturnTarget: TCustomEdit);
var
    Index: Integer;
    Candidate: TForm;
    Component: TComponent;
    Search: TFindForm;
begin
    Search := GetFindForm(False);
    if (Search = nil) or (Search.Target <> Target) then
    begin
        Exit;
    end;
    for Index := 0 to Screen.FormCount - 1 do
    begin
        Candidate := Screen.Forms[Index];
        if Candidate.Visible then
        begin
            Component := Candidate.FindComponent('LicenseMemo');
            if Component = nil then
            begin
                Component := Candidate.FindComponent('InformationMemo');
            end;
            if (Component is TCustomEdit) and (Component <> Target) then
            begin
                Search.SetTarget(TCustomEdit(Component));
                Exit;
            end;
        end;
    end;
    Search.SetTarget(ReturnTarget);
    if ReturnTarget = nil then
    begin
        Search.Close;
    end;
end;

// Writes streamed RichEdit text to a memory buffer and reports an allocation failure.
function WriteText(Stream: Longint; Buffer: PByte; Count: Longint; var Written: Longint): Longint; stdcall;
begin
    try
        Written := TMemoryStream(Stream).Write(Buffer^, Count);
        Result := ERROR_SUCCESS;
    except
        on E: EOutOfMemory do
        begin
            Written := 0;
            Result := ERROR_NOT_ENOUGH_MEMORY;
        end;
    end;
end;

// Reads plain ANSI text through EM_STREAMOUT for older RichEdit versions.
function ReadRichEditAnsiText(Window: HWND): AnsiString;
var
    Buffer: TMemoryStream;
    Stream: TEditStream;
begin
    Buffer := TMemoryStream.Create;
    try
        Stream.dwCookie := Longint(Buffer);
        Stream.dwError := 0;
        Stream.pfnCallback := WriteText;
        SendMessage(Window, EM_STREAMOUT, SF_TEXT, LPARAM(@Stream));
        if Stream.dwError <> ERROR_SUCCESS then
        begin
            raise EReadError.Create(SysErrorMessage(Stream.dwError));
        end;
        SetString(Result, PChar(Buffer.Memory), Buffer.Size);
    finally
        Buffer.Free;
    end;
end;

// Reads text and determines whether the RichEdit selection uses Unicode offsets.
function ReadRichEditText(Window: HWND; out UnicodeOffsets: Boolean): WideString;
var
    TextLength: TGetTextLengthEx;
    TextInfo: TGetTextEx;
    Count: Integer;
begin
    UnicodeOffsets := False;
    TextLength.flags := GTL_NUMCHARS;
    TextLength.codepage := UnicodeCodePage;
    Count := SendMessage(Window, EM_GETTEXTLENGTHEX, WPARAM(@TextLength), 0);
    if Count <= 0 then
    begin
        Result := WideString(ReadRichEditAnsiText(Window));
        Exit;
    end;
    SetLength(Result, Count);
    FillChar(TextInfo, SizeOf(TextInfo), 0);
    TextInfo.cb := (Count + 1) * SizeOf(WideChar);
    TextInfo.flags := RawTextFlag;
    TextInfo.codepage := UnicodeCodePage;
    Count := SendMessage(Window, EM_GETTEXTEX, WPARAM(@TextInfo), LPARAM(PWideChar(Result)));
    if Count > 0 then
    begin
        SetLength(Result, Count);
        UnicodeOffsets := True;
    end
    else
    begin
        Result := WideString(ReadRichEditAnsiText(Window));
    end;
end;

// Tests whether a character belongs to a word for whole-word search.
function IsWordCharacter(Character: WideChar): Boolean;
var
    Native: AnsiString;
    CharacterTypes: array[0..3] of Word;
begin
    if Character = '_' then
    begin
        Result := True;
    end
    else if Win32Platform = VER_PLATFORM_WIN32_WINDOWS then
    begin
        Native := AnsiString(Character);
        Result := GetStringTypeExA(LOCALE_USER_DEFAULT, CT_CTYPE1, PChar(Native), Length(Native),
            CharacterTypes[0])
            and (CharacterTypes[0] and (C1_ALPHA or C1_DIGIT) <> 0);
    end
    else
    begin
        Result := IsCharAlphaNumericW(Character);
    end;
end;

// Maintains the query edit's left inset when Windows or VCL sets its margins or font.
procedure TComboBox.ComboWndProc(var Message: TMessage; ComboWnd: HWND; ComboProc: Pointer);
begin
    if (ComboWnd = EditHandle) and (Message.Msg = EM_SETMARGINS) then
    begin
        Message.WParam := Message.WParam or EC_LEFTMARGIN;
        Message.LParam := Message.LParam and $FFFF0000 or 1;
    end;
    inherited ComboWndProc(Message, ComboWnd, ComboProc);
    if (ComboWnd = EditHandle) and (Message.Msg = WM_SETFONT) then
    begin
        SendMessage(EditHandle, EM_SETMARGINS, EC_LEFTMARGIN, 1);
    end;
end;

// Configures the native query edit and attaches selection handling.
procedure TComboBox.CreateWnd;
begin
    inherited CreateWnd;
    if EditHandle <> 0 then
    begin
        SetWindowLong(EditHandle, GWL_STYLE, GetWindowLong(EditHandle, GWL_STYLE) and not ES_NOHIDESEL);
        SendMessage(EditHandle, EM_SETMARGINS, EC_LEFTMARGIN, 1);
        SendMessage(EditHandle, EM_SETLIMITTEXT, $7FFFFFFE, 0);
        FSelectionEdit := CreateNativeSelectionEdit(EditHandle);
    end;
end;

// Detaches selection handling before destroying the native combo window.
procedure TComboBox.DestroyWnd;
begin
    FreeAndNil(FSelectionEdit);
    inherited DestroyWnd;
end;

// Selects the query text while the combo's edit has focus.
procedure TComboBox.SelectAll;
begin
    if (EditHandle <> 0) and (GetFocus = EditHandle) then
    begin
        inherited SelectAll;
    end;
end;

// Measures saved queries and widens the dropdown only as needed.
procedure TComboBox.DropDown;
var
    Index: Integer;
    Width: Integer;
    ItemWidth: Integer;
    Padding: Integer;
begin
    Canvas.Font.Assign(Font);
    Width := ClientWidth;
    Padding := 2 * GetSystemMetrics(SM_CXEDGE) + GetSystemMetrics(SM_CXVSCROLL);
    for Index := 0 to Items.Count - 1 do
    begin
        ItemWidth := Canvas.TextWidth(Items[Index]) + Padding;
        if ItemWidth > Width then
        begin
            Width := ItemWidth;
        end;
    end;
    SendMessage(Handle, CB_SETDROPPEDWIDTH, Width, 0);
    inherited DropDown;
end;

// Loads the Find icons after the native window is created.
procedure TFindForm.CreateWnd;
begin
    inherited CreateWnd;
    LoadWindowIcons;
end;

// Loads the large and small Find icons from the executable resources.
procedure TFindForm.LoadWindowIcons;
var
    LargeIcon: HICON;
    SmallIcon: HICON;
    Error: DWORD;
begin
    LargeIcon := LoadImage(HInstance, 'SEARCHICON', IMAGE_ICON,
        GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), 0);
    if LargeIcon = 0 then
    begin
        RaiseLastOSError;
    end;
    SmallIcon := LoadImage(HInstance, 'SEARCHICON', IMAGE_ICON,
        GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), 0);
    if SmallIcon = 0 then
    begin
        Error := GetLastError;
        DestroyIcon(LargeIcon);
        raise EOSError.Create('Cannot load the small Find icon: ' + SysErrorMessage(Error));
    end;
    Icon.Handle := LargeIcon;
    SendMessage(Handle, WM_SETICON, ICON_SMALL, SmallIcon);
    if FSmallIcon <> 0 then
    begin
        DestroyIcon(FSmallIcon);
    end;
    FSmallIcon := SmallIcon;
end;

// Converts the dialog's punctuation to ASCII on older Windows versions.
function ReplaceUiPunctuation(const Text: WideString): WideString;
var
    Index: Integer;
begin
    Result := Text;
    if Win32MajorVersion >= 5 then
    begin
        Exit;
    end;
    Result := '';
    for Index := 1 to Length(Text) do
    begin
        case Text[Index] of
            #$2013, #$2014:
                Result := Result + '-';
            #$2026:
                Result := Result + '...';
        else
            Result := Result + Text[Index];
        end;
    end;
end;

// Initializes the Find caption, history, font, and control layout.
procedure TFindForm.FormCreate(Sender: TObject);
begin
    Caption := ReplaceUiPunctuation(WideString(Application.Title + ' ') + WideChar($2014) + ' Find');
    FHistory := TStringList.Create;
    FLastLength := -1;
    ApplySystemFont;
    FLayoutReady := True;
    LayoutControls(True);
end;

// Applies the Windows message font to the search dialog.
procedure TFindForm.ApplySystemFont;
var
    Metrics: TNonClientMetrics;
    DialogFont: HFONT;
begin
    FillChar(Metrics, SizeOf(Metrics), 0);
    Metrics.cbSize := SizeOf(Metrics);
    if SystemParametersInfo(SPI_GETNONCLIENTMETRICS, SizeOf(Metrics), @Metrics, 0) then
    begin
        DialogFont := CreateFontIndirect(Metrics.lfMessageFont);
        if DialogFont <> 0 then
        begin
            Font.Handle := DialogFont;
        end;
    end;
end;

// Releases search history, saved placement, and the small window icon.
destructor TFindForm.Destroy;
begin
    FHistory.Free;
    try
        if FWindowState <> nil then
    begin
        FWindowState.Save;
    end;
    FreeAndNil(FWindowState);
    inherited Destroy;
    finally
        if FSmallIcon <> 0 then
        begin
            DestroyIcon(FSmallIcon);
        end;
    end;
end;

// Measures the rendered text baseline using the control font, inset, and theme.
function TFindForm.ControlTextBaseline(Control: TControl; TextFont: TFont): Integer;
var
    Metrics: TTextMetric;
    DC: HDC;
    Previous: HGDIOBJ;
    Bounds: TRect;
    Content: TRect;
    Origin: TPoint;
    Theme: THandle;
    TextTop: Integer;
    TextHeight: Integer;
    Kind: Longint;
    Glyph: TSize;
    Window: HWND;
    Status: HRESULT;
begin
    Origin := Control.Parent.ClientToScreen(Point(Control.Left, Control.Top));
    Window := Control.Parent.Handle;
    if Control is TWinControl then
    begin
        Window := TWinControl(Control).Handle;
        Origin := Point(0, 0);
        Windows.ClientToScreen(Window, Origin);
    end;
    DC := GetDC(Window);
    Previous := SelectObject(DC, TextFont.Handle);
    try
        GetTextMetrics(DC, Metrics);
    finally
        SelectObject(DC, Previous);
        ReleaseDC(Window, DC);
    end;
    TextTop := 0;
    if Control is TWinControl then
    begin
        Windows.GetClientRect(Window, Bounds);
        if Control is TCustomComboBox then
        begin
            Window := GetWindow(Window, GW_CHILD);
            Origin := Point(0, 0);
            Windows.ClientToScreen(Window, Origin);
            SendMessage(Window, EM_GETRECT, 0, LPARAM(@Bounds));
            TextTop := Bounds.Top;
        end
        else if (Control is TButton) or (Control is TCheckBox) then
        begin
            Theme := 0;
            if Assigned(GetWindowTheme) then
            begin
                Theme := GetWindowTheme(Window);
            end;
            TextHeight := Metrics.tmHeight;
            Kind := GetWindowLong(Window, GWL_STYLE) and $0F;
            if Theme = 0 then
            begin
                Dec(Bounds.Bottom, GetSystemMetrics(SM_CYBORDER));
            end
            else if (Kind in [BS_PUSHBUTTON, BS_DEFPUSHBUTTON])
                and Assigned(GetThemeContentRect) then
            begin
                if GetThemeContentRect(Theme, 0, 1, 1, Bounds, Content) = S_OK then
                begin
                    Bounds := Content;
                end;
            end
            else if (Kind in [BS_CHECKBOX, BS_AUTOCHECKBOX]) and Assigned(GetThemePartSize) then
            begin
                Status := GetThemePartSize(Theme, 0, 3, 1, nil, 1, Glyph);
                if (Status = S_OK) and (Glyph.cy > TextHeight) then
                begin
                    TextHeight := Glyph.cy;
                end;
            end;
            TextTop := Bounds.Top + (Bounds.Bottom - Bounds.Top - TextHeight) div 2;
        end;
    end;
    Result := Origin.Y + TextTop + Metrics.tmAscent;
end;

// Moves a control vertically to place its text on the requested baseline.
procedure TFindForm.AlignControlBaseline(Control: TControl; TextFont: TFont; Baseline: Integer);
var
    Offset: Integer;
begin
    Offset := Baseline - ControlTextBaseline(Control, TextFont);
    if Offset <> 0 then
    begin
        Control.Top := Control.Top + Offset;
    end;
end;

// Sizes the dialog and aligns the query row, search options, and buttons.
procedure TFindForm.LayoutControls(UseDefaultWidth: Boolean);
var
    UnitX: Integer;
    UnitY: Integer;
    MarginX: Integer;
    MarginY: Integer;
    GapX: Integer;
    GapY: Integer;
    RowTop: Integer;
    InputLeft: Integer;
    FirstWidth: Integer;
    SecondWidth: Integer;
    OptionHeight: Integer;
    Step: Integer;
    Index: Integer;
    CaptionWidth: Integer;
    ButtonX: Integer;
    FrameWidth: Integer;
    FixedHeight: Integer;
    Baseline: Integer;
    Checks: array[0..5] of TCheckBox;
begin
    if not FLayoutReady or FLayoutBusy or IsIconic(Handle) then
    begin
        Exit;
    end;
    FLayoutBusy := True;
    try
        Canvas.Font.Assign(Font);
        UnitX := (Canvas.TextWidth('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz') div 26 + 1) div 2;
        UnitY := Canvas.TextHeight('Ag');
        MarginX := MulDiv(7, UnitX, 4);
        MarginY := MulDiv(7, UnitY, 8);
        GapX := MulDiv(4, UnitX, 4);
        GapY := MulDiv(3, UnitY, 8);
        InputLeft := Max(MulDiv(50, UnitX, 4), MarginX + Canvas.TextWidth(FindLabel.Caption) + GapX);
        Checks[0] := MatchCaseCheck;
        Checks[1] := BackwardCheck;
        Checks[2] := WholeWordsCheck;
        Checks[3] := StartsWithCheck;
        Checks[4] := EndsWithCheck;
        Checks[5] := RegexCheck;
        FirstWidth := MulDiv(92, UnitX, 4) - MarginX;
        SecondWidth := 0;
        OptionHeight := Max(MulDiv(9, UnitY, 8), UnitY + GetSystemMetrics(SM_CYBORDER) * 2);
        for Index := 0 to High(Checks) do
        begin
            CaptionWidth := Canvas.TextWidth(StringReplace(Checks[Index].Caption, '&', '', [rfReplaceAll]))
                + GetSystemMetrics(SM_CXMENUCHECK) + GapX;
            if Index < 3 then
            begin
                FirstWidth := Max(FirstWidth, CaptionWidth + GapX);
            end
            else
            begin
                SecondWidth := Max(SecondWidth, CaptionWidth);
            end;
        end;
        FrameWidth := Width - ClientWidth;
        Constraints.MinWidth := Max(MulDiv(MinimumWidthAt96Dpi, Screen.PixelsPerInch, 96),
            Max(MarginX + FirstWidth + SecondWidth + GapX + NextButton.Width,
                InputLeft + MulDiv(129, UnitX, 4) + GapX + NextButton.Width) + MarginX + FrameWidth);
        if UseDefaultWidth then
        begin
            Width := Max(Constraints.MinWidth, MulDiv(DefaultWidthInDialogUnits, UnitX, 4) + FrameWidth);
        end
        else if Width < Constraints.MinWidth then
        begin
            Width := Constraints.MinWidth;
        end;
        RowTop := MulDiv(6, UnitY, 8);
        ButtonX := ClientWidth - MarginX - NextButton.Width;
        FindLabel.SetBounds(MarginX, RowTop, InputLeft - MarginX - GapX, UnitY);
        QueryCombo.SetBounds(InputLeft, RowTop, ButtonX - GapX - InputLeft, QueryCombo.Height);
        NextButton.SetBounds(ButtonX, RowTop, NextButton.Width, NextButton.Height);
        Baseline := ControlTextBaseline(QueryCombo, QueryCombo.Font);
        AlignControlBaseline(FindLabel, FindLabel.Font, Baseline);
        AlignControlBaseline(NextButton, NextButton.Font, Baseline);
        RowTop := Max(QueryCombo.Top + QueryCombo.Height, NextButton.Top + NextButton.Height) + GapY;
        Step := OptionHeight + MulDiv(1, UnitY, 8);
        for Index := 0 to High(Checks) do
        begin
            if Index < 3 then
            begin
                Checks[Index].SetBounds(MarginX, RowTop + Index * Step, FirstWidth - GapX, OptionHeight);
            end
            else
            begin
                Checks[Index].SetBounds(MarginX + FirstWidth, RowTop + (Index - 3) * Step,
                    ButtonX - GapX - MarginX - FirstWidth, OptionHeight);
            end;
        end;
        CloseButton.SetBounds(ButtonX, RowTop + 2 * Step, CloseButton.Width, CloseButton.Height);
        Baseline := ControlTextBaseline(WholeWordsCheck, WholeWordsCheck.Font);
        AlignControlBaseline(CloseButton, CloseButton.Font, Baseline);
        Constraints.MaxHeight := 0;
        Constraints.MinHeight := 0;
        ClientHeight := CloseButton.Top + CloseButton.Height + MarginY;
        FixedHeight := Height;
        Constraints.MinHeight := FixedHeight;
        Constraints.MaxHeight := FixedHeight;
        if FSizeGrip <> nil then
        begin
            SetWindowPos(FSizeGrip.Handle, HWND_BOTTOM, ClientWidth - GetSystemMetrics(SM_CXVSCROLL),
                ClientHeight - GetSystemMetrics(SM_CYHSCROLL), GetSystemMetrics(SM_CXVSCROLL),
                GetSystemMetrics(SM_CYHSCROLL), SWP_NOACTIVATE or SWP_SHOWWINDOW);
        end;
    finally
        FLayoutBusy := False;
    end;
end;

// Updates the resize grip and refreshes the Find layout when the window opens.
procedure TFindForm.DoShow;
begin
    inherited DoShow;
    TSizeGrip.UpdateForNotificationArea(FSizeGrip, Self);
    if FSizeGrip <> nil then
    begin
        LayoutControls;
    end;
end;

// Reflows the Find controls when the window changes size.
procedure TFindForm.FormResize(Sender: TObject);
begin
    LayoutControls;
end;

// Reapplies the font and layout after a settings, theme, or DPI change.
procedure TFindForm.WndProc(var Message: TMessage);
begin
    inherited WndProc(Message);
    if (Message.Msg = WM_SETTINGCHANGE) or (Message.Msg = $031A) or (Message.Msg = $02E0) then
    begin
        if FLayoutReady then
        begin
            ApplySystemFont;
            LayoutControls;
        end;
    end;
end;

// Invalidates the form and its child controls after keyboard cues change.
procedure TFindForm.WMUpdateUIState(var Message: TMessage);
begin
    inherited;
    RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_ALLCHILDREN);
end;

// Keeps the active window focused when Alt invokes menu mode without a mnemonic.
procedure TFindForm.WMSysCommand(var Message: TMessage);
begin
    if (Message.WParam and $FFF0 = SC_KEYMENU) and (Message.LParam = 0) then
    begin
        Message.Result := 0;
        Exit;
    end;
    inherited;
end;

// Handles Help, Find Next, reverse Enter, and Escape shortcuts.
procedure TFindForm.KeyDown(var Key: Word; Shift: TShiftState);
begin
    if (Key = VK_F1) and Assigned(FindHelpRequested) then
    begin
        Key := 0;
        FindHelpRequested(Self);
    end
    else if Key = VK_F3 then
    begin
        Key := 0;
        FindNext(ssShift in Shift);
    end
    else if (Key = VK_RETURN)
        and (Shift = [ssShift])
        and NextButton.Enabled
        and not QueryCombo.DroppedDown then
    begin
        Key := 0;
        FindNext(True);
        QueryCombo.SelectAll;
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

// Clears the search target and closes Find if the target component is destroyed.
procedure TFindForm.Notification(Component: TComponent; Operation: TOperation);
begin
    inherited Notification(Component, Operation);
    if (Operation = opRemove) and (Component = FTarget) then
    begin
        FTarget := nil;
        FLastTarget := nil;
        Close;
    end;
end;

// Attaches destruction notification to the active edit and invalidates the search state.
procedure TFindForm.SetTarget(Target: TCustomEdit);
begin
    if FTarget <> Target then
    begin
        if FTarget <> nil then
        begin
            FTarget.RemoveFreeNotification(Self);
        end;
        FTarget := Target;
        FLastTarget := nil;
        if FTarget <> nil then
        begin
            FTarget.FreeNotification(Self);
        end;
    end;
    QueryChanged(nil);
end;

// Centers the first Find window over its target and fits it to the monitor work area.
procedure TFindForm.CenterOnTarget;
var
    ParentForm: TCustomForm;
    Area: TMonitorWorkArea;
    X: Integer;
    Y: Integer;
begin
    ParentForm := GetParentForm(FTarget);
    if ParentForm = nil then
    begin
        Exit;
    end;
    X := ParentForm.Left + (ParentForm.Width - Width) div 2;
    Y := ParentForm.Top + (ParentForm.Height - Height) div 2;
    if ReadWindowMonitorWorkArea(ParentForm.Handle, Area) then
    begin
        X := Max(Area.Work.Left, Min(X, Area.Work.Right - Width));
        Y := Max(Area.Work.Top, Min(Y, Area.Work.Bottom - Height));
    end;
    SetBounds(X, Y, Width, Height);
    FPositionInitialized := True;
end;

// Sets the active edit, opens Find, and focuses the search query.
procedure TFindForm.ShowFind(Target: TCustomEdit);
begin
    SetTarget(Target);
    if Target = nil then
    begin
        Exit;
    end;
    if not FPositionInitialized then
    begin
        CenterOnTarget;
    end;
    Show;
    BringToFront;
    QueryCombo.SetFocus;
    QueryCombo.SelectAll;
end;

// Encodes the current search options for a history entry.
function TFindForm.Options: Integer;
begin
    Result := Ord(MatchCaseCheck.Checked) or Ord(BackwardCheck.Checked) shl 1
        or Ord(WholeWordsCheck.Checked) shl 2 or Ord(StartsWithCheck.Checked) shl 3
        or Ord(EndsWithCheck.Checked) shl 4 or Ord(RegexCheck.Checked) shl 5;
end;

// Restores the search options saved with a history entry.
procedure TFindForm.ApplyOptions(Value: Integer);
begin
    MatchCaseCheck.Checked := Value and 1 <> 0;
    BackwardCheck.Checked := Value and 2 <> 0;
    WholeWordsCheck.Checked := Value and 4 <> 0;
    StartsWithCheck.Checked := Value and 8 <> 0;
    EndsWithCheck.Checked := Value and 16 <> 0;
    RegexCheck.Checked := Value and 32 <> 0;
    RegexChanged(nil);
end;

// Records the current query and options in the search history.
procedure TFindForm.RememberSearch;
var
    Index: Integer;
    Query: string;
begin
    Query := QueryCombo.Text;
    Index := FHistory.IndexOf(Query);
    if Index >= 0 then
    begin
        FHistory.Delete(Index);
    end;
    FHistory.InsertObject(0, Query, TObject(Options));
    while FHistory.Count > 30 do
    begin
        FHistory.Delete(FHistory.Count - 1);
    end;
    QueryCombo.Items.Assign(FHistory);
    QueryCombo.Text := Query;
end;

// Enables Find Next when a query and a target editor are present.
procedure TFindForm.QueryChanged(Sender: TObject);
begin
    NextButton.Enabled := (FTarget <> nil) and (QueryCombo.Text <> '');
end;

// Applies the settings associated with the selected history entry.
procedure TFindForm.QuerySelected(Sender: TObject);
begin
    if QueryCombo.ItemIndex >= 0 then
    begin
        ApplyOptions(Integer(QueryCombo.Items.Objects[QueryCombo.ItemIndex]));
    end;
    QueryChanged(nil);
end;

// Updates the options that are available when regular-expression search is enabled.
procedure TFindForm.RegexChanged(Sender: TObject);
begin
    WholeWordsCheck.Enabled := not RegexCheck.Checked;
    StartsWithCheck.Enabled := not RegexCheck.Checked;
    EndsWithCheck.Enabled := not RegexCheck.Checked;
end;

// Collects match ranges in the edit control's native index format.
procedure TFindForm.CollectMatches;
var
    Text: WideString;
    Query: WideString;
    Regex: TRegExpr;
    Position: Integer;
    Length: Integer;
    Index: Integer;
    UnicodeOffsets: Boolean;
    Matches: Boolean;
    Edge: Boolean;
begin
    SetLength(FMatches, 0);
    if FTarget is TCustomRichEdit then
    begin
        Text := ReadRichEditText(FTarget.Handle, UnicodeOffsets);
    end
    else
    begin
        UnicodeOffsets := False;
        Text := WideString(FTarget.Text);
    end;
    Query := WideString(QueryCombo.Text);
    if RegexCheck.Checked then
    begin
        Regex := TRegExpr.Create;
    end
    else
    begin
        Regex := nil;
    end;
    try
        if Regex <> nil then
        begin
            Regex.ModifierI := not MatchCaseCheck.Checked;
            Regex.ModifierM := True;
            Regex.ModifierS := False;
            Regex.Expression := Query;
            Regex.InputString := Text;
        end;
        Position := 1;
        while Position <= System.Length(Text) + 1 do
        begin
            Matches := False;
            Length := System.Length(Query);
            if Regex <> nil then
            begin
                if not Regex.ExecPos(Position) then
                begin
                    Break;
                end;
                Position := Regex.MatchPos[0];
                Length := Regex.MatchLen[0];
                Matches := True;
            end
            else
            begin
                if Position + Length - 1 > System.Length(Text) then
                begin
                    Break;
                end;
                if MatchCaseCheck.Checked then
                begin
                    Matches := Copy(Text, Position, Length) = Query;
                end
                else
                begin
                    Matches := WideCompareText(Copy(Text, Position, Length), Query) = 0;
                end;
                if WholeWordsCheck.Checked and Matches then
                begin
                    if Position > 1 then
                    begin
                        Matches := not IsWordCharacter(Text[Position - 1]);
                    end;
                    if Matches and (Position + Length <= System.Length(Text)) then
                    begin
                        Matches := not IsWordCharacter(Text[Position + Length]);
                    end;
                end;
                if Matches and (StartsWithCheck.Checked or EndsWithCheck.Checked) then
                begin
                    Edge := StartsWithCheck.Checked
                        and ((Position = 1) or (Text[Position - 1] = #10) or (Text[Position - 1] = #13));
                    Edge := Edge or EndsWithCheck.Checked and ((Position + Length > System.Length(Text))
                        or (Text[Position + Length] = #10) or (Text[Position + Length] = #13));
                    Matches := Edge;
                end;
            end;
            if Matches then
            begin
                Index := System.Length(FMatches);
                SetLength(FMatches, Index + 1);
                if UnicodeOffsets then
                begin
                    FMatches[Index].Start := Position - 1;
                    FMatches[Index].Length := Length;
                end
                else
                begin
                    FMatches[Index].Start := System.Length(AnsiString(Copy(Text, 1, Position - 1)));
                    FMatches[Index].Length := System.Length(AnsiString(Copy(Text, Position, Length)));
                end;
                Inc(Position, Max(1, Length));
            end
            else
            begin
                Inc(Position);
            end;
        end;
    finally
        Regex.Free;
    end;
end;

// Finds and selects the next match, with Shift reversing the configured direction.
function TFindForm.FindNext(Reverse: Boolean): Boolean;
var
    Index: Integer;
    Selected: Integer;
    Start: Integer;
    Finish: Integer;
    RepeatEmpty: Boolean;
begin
    Result := False;
    if FTarget = nil then
    begin
        Exit;
    end;
    if QueryCombo.Text = '' then
    begin
        ShowFind(FTarget);
        Exit;
    end;
    RememberSearch;
    try
        CollectMatches;
    except
        on E: Exception do
        begin
            Application.MessageBox(PChar('Regular expression: ' + E.Message), PChar(Application.Title),
                MB_OK or MB_ICONERROR);
            Exit;
        end;
    end;
    if Length(FMatches) = 0 then
    begin
        Application.MessageBox('No match was found.', PChar(Application.Title), MB_OK or MB_ICONINFORMATION);
        Exit;
    end;
    Start := FTarget.SelStart;
    Finish := Start + FTarget.SelLength;
    RepeatEmpty := (FLastTarget = FTarget) and (FLastLength = 0)
        and (Start = Finish) and (Start = FLastStart);
    Selected := 0;
    if BackwardCheck.Checked <> Reverse then
    begin
        Selected := High(FMatches);
        for Index := High(FMatches) downto 0 do
        begin
            if (FMatches[Index].Start + FMatches[Index].Length <= Start)
                and not (RepeatEmpty and (FMatches[Index].Length = 0)
                    and (FMatches[Index].Start = Start)) then
            begin
                Selected := Index;
                Break;
            end;
        end;
    end
    else
    begin
        for Index := 0 to High(FMatches) do
        begin
            if (FMatches[Index].Start >= Finish)
                and not (RepeatEmpty and (FMatches[Index].Length = 0)
                    and (FMatches[Index].Start = Start)) then
            begin
                Selected := Index;
                Break;
            end;
        end;
    end;
    FLastTarget := FTarget;
    FLastStart := FMatches[Selected].Start;
    FLastLength := FMatches[Selected].Length;
    FTarget.SelStart := FLastStart;
    FTarget.SelLength := FLastLength;
    FTarget.Perform(EM_SCROLLCARET, 0, 0);
    Result := True;
end;

// Finds the next match using the current Shift key state.
procedure TFindForm.NextButtonClick(Sender: TObject);
begin
    FindNext(GetKeyState(VK_SHIFT) < 0);
    QueryCombo.SelectAll;
end;

// Closes the Find window.
procedure TFindForm.CloseButtonClick(Sender: TObject);
begin
    Close;
end;

initialization
    SearchForm := nil;
    ThemeLibrary := LoadLibrary('uxtheme.dll');
    if ThemeLibrary <> 0 then
    begin
        @GetWindowTheme := GetProcAddress(ThemeLibrary, 'GetWindowTheme');
        @GetThemeContentRect := GetProcAddress(ThemeLibrary, 'GetThemeBackgroundContentRect');
        @GetThemePartSize := GetProcAddress(ThemeLibrary, 'GetThemePartSize');
    end;

finalization
    FreeAndNil(SearchForm);
    if ThemeLibrary <> 0 then
    begin
        FreeLibrary(ThemeLibrary);
    end;

end.
