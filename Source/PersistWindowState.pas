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

unit PersistWindowState;

{$B-}

interface

uses
    Windows, Messages, SysUtils, Classes, Controls, Forms, WindowStateGeometry;

type
    TWindowDetectionOptions = (wdDefault, wdTitleContains, wdTitleStartsWith, wdTitleEndsWith,
        wdTitleEquals, wdNoDetection);
    TPersistWindowStateSavingOptions = (pwsNone, pwsRegistry);
    TPersistWindowStateData = record
        X: Integer;
        Y: Integer;
        Width: Integer;
        Height: Integer;
        Maximized: Boolean;
        Minimized: Boolean;
        TopMost: Boolean;
        RestoreMaximized: Boolean;
    end;
    TPersistWindowStateEventArgs = record
        RegistryKey: HKEY;
        ErrorCode: DWORD;
    end;
    TPersistWindowStateEvent = procedure(Sender: TObject;
        const Arguments: TPersistWindowStateEventArgs) of object;
    TExistingFormSearch = record
        Target: HWND;
        Existing: HWND;
        PropertyName: string;
        Title: string;
        Options: TWindowDetectionOptions;
    end;
    PExistingFormSearch = ^TExistingFormSearch;
    TVersionResourceTranslation = packed record
        Language: Word;
        CodePage: Word;
    end;
    PVersionResourceTranslation = ^TVersionResourceTranslation;

    TPersistWindowState = class(TComponent)
    private
        FWindow: HWND;
        FForm: TForm;
        FInstanceMutex: THandle;
        FOriginalWindowProc: TWndMethod;
        FAttached: Boolean;
        FRegistrationLocked: Boolean;
        FAllowSaveMinimized: Boolean;
        FAllowSaveTopMost: Boolean;
        FDisableSaveHeight: Boolean;
        FDisableSavePosition: Boolean;
        FDisableSaveSize: Boolean;
        FDisableSaveWidth: Boolean;
        FDisableSaveWindowState: Boolean;
        FFixHeight: Boolean;
        FFixWidth: Boolean;
        FPlaceOnScreenAfterLoad: Boolean;
        FSingleInstance: Boolean;
        FUseWindowsDefaultLocation: Boolean;
        FUseWindowsDefaultSize: Boolean;
        FHasState: Boolean;
        FApplying: Boolean;
        FRestoredShowState: Boolean;
        FDetectionOptions: TWindowDetectionOptions;
        FSavingOptions: TPersistWindowStateSavingOptions;
        FRegistryPath: string;
        FIdentity: string;
        FInstanceProperty: string;
        FInitialTitle: string;
        FState: TPersistWindowStateData;
        FErrorCode: DWORD;
        FOnError: TPersistWindowStateEvent;
        FOnLoaded: TPersistWindowStateEvent;
        FOnSaved: TPersistWindowStateEvent;
        procedure ReportError(Code: DWORD; Key: HKEY = 0);
        procedure InitializeRegistryPath;
        procedure LoadLegacyDialogPosition(Target: TForm);
        procedure ReportDialogStateError(Sender: TObject; const Arguments: TPersistWindowStateEventArgs);
        procedure ReadRegistry;
        procedure WriteRegistry;
        function ReadValue(Key: HKEY; const Suffix: string; ValueType: DWORD; Data: Pointer;
            Bytes: DWORD): DWORD;
        function WriteValue(Key: HKEY; const Suffix: string; ValueType: DWORD; Data: Pointer;
            Bytes: DWORD): Boolean;
        function CanSaveWindowState: Boolean;
        function CanSaveSize: Boolean;
        function RegisterForm(Target: HWND; out AlreadyRunning: Boolean): Boolean;
        procedure ReleaseRegistrationLock;
        procedure UnregisterForm;
        procedure Capture;
        function FitToWorkArea: Boolean;
        function IsNextWindow(Target: HWND; const Skip: array of HWND): Boolean;
        procedure WindowProc(var Message: TMessage);
        procedure SetParent(Value: TForm);
    public
        constructor Create(AOwner: TComponent); override;
        destructor Destroy; override;
        function Attach(Target: TForm; const FormIdentity: string = 'Window'): Boolean;
        procedure Detach;
        procedure Load(const Saved: TPersistWindowStateData);
        function Save: TPersistWindowStateData;
        procedure Show;
        procedure Restore;
        procedure BringToFront;
        procedure SetVisible(Target: HWND; const Skip: array of HWND);
        property Parent: TForm read FForm write SetParent;
        property Window: HWND read FWindow;
        property IsAttached: Boolean read FAttached;
        property State: TPersistWindowStateData read FState;
        property ErrorCode: DWORD read FErrorCode;
        property RegistryPath: string read FRegistryPath write FRegistryPath;
        property SavingOptions: TPersistWindowStateSavingOptions read FSavingOptions write FSavingOptions;
        property DetectionOptions: TWindowDetectionOptions read FDetectionOptions write FDetectionOptions;
        property AllowSaveMinimized: Boolean read FAllowSaveMinimized write FAllowSaveMinimized;
        property AllowSaveTopMost: Boolean read FAllowSaveTopMost write FAllowSaveTopMost;
        property DisableSaveHeight: Boolean read FDisableSaveHeight write FDisableSaveHeight;
        property DisableSavePosition: Boolean read FDisableSavePosition write FDisableSavePosition;
        property DisableSaveSize: Boolean read FDisableSaveSize write FDisableSaveSize;
        property DisableSaveWidth: Boolean read FDisableSaveWidth write FDisableSaveWidth;
        property DisableSaveWindowState: Boolean read FDisableSaveWindowState write FDisableSaveWindowState;
        property FixHeight: Boolean read FFixHeight write FFixHeight;
        property FixWidth: Boolean read FFixWidth write FFixWidth;
        property PlaceOnScreenAfterLoad: Boolean read FPlaceOnScreenAfterLoad write FPlaceOnScreenAfterLoad;
        property SingleInstance: Boolean read FSingleInstance write FSingleInstance;
        property UseWindowsDefaultLocation: Boolean
            read FUseWindowsDefaultLocation write FUseWindowsDefaultLocation;
        property UseWindowsDefaultSize: Boolean read FUseWindowsDefaultSize write FUseWindowsDefaultSize;
        property OnError: TPersistWindowStateEvent read FOnError write FOnError;
        property OnLoaded: TPersistWindowStateEvent read FOnLoaded write FOnLoaded;
        property OnSaved: TPersistWindowStateEvent read FOnSaved write FOnSaved;
    end;

function AttachSingleInstance(Target: TForm): Boolean;
function AttachDialogWindowState(Target: TForm; const RegistryPath: string): TPersistWindowState;

var
    DialogWindowRegistryPath: string = '';

implementation

uses
    Registry;

const
    TopMostStateFlag = $01;
    RestoreMaximizedStateFlag = $02;
    PlacementProperty = 'FortSoft.PersistWindowState';

// Compares a window title with the pattern using the configured detection options.
function TitleMatches(const Title, Pattern: string; Options: TWindowDetectionOptions): Boolean;
var
    TitleLength: Integer;
    PatternLength: Integer;
begin
    Result := Options = wdDefault;
    if Result then
    begin
        Exit;
    end;
    TitleLength := Length(Title);
    PatternLength := Length(Pattern);
    if TitleLength < PatternLength then
    begin
        Exit;
    end;
    case Options of
        wdTitleEquals:
        begin
            Result := Title = Pattern;
        end;
        wdTitleStartsWith:
        begin
            Result := Copy(Title, 1, PatternLength) = Pattern;
        end;
        wdTitleEndsWith:
        begin
            Result := Copy(Title, TitleLength - PatternLength + 1, PatternLength) = Pattern;
        end;
    else
        Result := (PatternLength = 0) or (Pos(Pattern, Title) > 0);
    end;
end;

// Reads a window caption into an appropriately sized string.
function CopyWindowCaption(Window: HWND): string;
var
    Count: Integer;
begin
    Count := GetWindowTextLength(Window);
    SetLength(Result, Count);
    if Count > 0 then
    begin
        SetLength(Result, GetWindowText(Window, PChar(Result), Count + 1));
    end;
end;

// Finds another window registered under the same form identity.
function FindExistingForm(Window: HWND; Parameter: LPARAM): BOOL; stdcall;
var
    Search: PExistingFormSearch;
begin
    Search := PExistingFormSearch(Parameter);
    Result := True;
    if (Window <> Search^.Target) and (GetProp(Window, PChar(Search^.PropertyName)) <> 0) then
    begin
        if TitleMatches(CopyWindowCaption(Window), Search^.Title, Search^.Options) then
        begin
            Search^.Existing := Window;
            Result := False;
        end;
    end;
end;

// Derives a stable window registration suffix from the executable and form identity.
procedure HashIdentity(const Text: WideString; var First, Second: DWORD);
var
    Index: Integer;
    Value: Word;
begin
    for Index := 1 to Length(Text) do
    begin
        Value := Ord(Text[Index]);
        First := DWORD(Int64(First xor Value) * 16777619 and $FFFFFFFF);
        Second := DWORD(Int64(Second xor Value) * 65599 and $FFFFFFFF);
    end;
end;

// Restores a minimized instance and brings its window to the foreground.
procedure BringWindowToFront(Target: HWND);
var
    Popup: HWND;
begin
    if IsIconic(Target) then
    begin
        ShowWindow(Target, SW_RESTORE);
    end
    else if not IsWindowVisible(Target) then
    begin
        ShowWindow(Target, SW_SHOW);
    end;
    Popup := GetLastActivePopup(Target);
    if IsWindowVisible(Popup) and IsWindowEnabled(Popup) then
    begin
        Target := Popup;
    end;
    SetForegroundWindow(Target);
end;

// Attaches single-instance behavior and surfaces a previously registered window.
function AttachSingleInstance(Target: TForm): Boolean;
var
    Placement: TPersistWindowState;
    Failure: DWORD;
begin
    Placement := TPersistWindowState.Create(Target);
    Placement.SingleInstance := True;
    Placement.SavingOptions := pwsNone;
    Placement.RegistryPath := '';
    Placement.UseWindowsDefaultLocation := False;
    Placement.UseWindowsDefaultSize := False;
    Placement.PlaceOnScreenAfterLoad := False;
    Result := Placement.Attach(Target, Target.ClassName);
    if Result then
    begin
        Exit;
    end;
    Failure := Placement.ErrorCode;
    Placement.Free;
    if Failure <> ERROR_SUCCESS then
    begin
        Application.MessageBox(PChar(SysErrorMessage(Failure)), PChar(Application.Title),
            MB_OK or MB_ICONERROR);
        ExitCode := 1;
    end;
end;

// Asks Windows for the default placement of a window with the requested size.
function ReadWindowsDefaultBounds(Width, Height: Integer; out Bounds: TRect): Boolean;
var
    PositionWindow: HWND;
begin
    PositionWindow := CreateWindowEx(WS_EX_NOACTIVATE, 'STATIC', '', WS_OVERLAPPED,
        Integer(CW_USEDEFAULT), Integer(CW_USEDEFAULT), Width, Height, 0, 0, HInstance, nil);
    Result := PositionWindow <> 0;
    if not Result then
    begin
        Exit;
    end;
    Result := GetWindowRect(PositionWindow, Bounds);
    DestroyWindow(PositionWindow);
end;

// Initializes the component's placement defaults and registry options.
constructor TPersistWindowState.Create(AOwner: TComponent);
begin
    inherited Create(AOwner);
    FPlaceOnScreenAfterLoad := True;
    FUseWindowsDefaultLocation := True;
    FUseWindowsDefaultSize := True;
    FDetectionOptions := wdDefault;
    FSavingOptions := pwsRegistry;
    FState.X := Integer(CW_USEDEFAULT);
    FState.Y := Integer(CW_USEDEFAULT);
    InitializeRegistryPath;
end;

// Detaches the window and releases its registration resources.
destructor TPersistWindowState.Destroy;
begin
    Detach;
    inherited Destroy;
end;

// Derives the default registry path from the executable's product metadata.
procedure TPersistWindowState.InitializeRegistryPath;
var
    ModuleName: array[0..MAX_PATH - 1] of Char;
    Information: Pointer;
    Translations: PVersionResourceTranslation;
    Translation: PVersionResourceTranslation;
    Company: PChar;
    Product: PChar;
    Query: string;
    Length: DWORD;
    Bytes: DWORD;
    Ignored: DWORD;
    TranslationBytes: UINT;
    CompanyLength: UINT;
    ProductLength: UINT;
    Index: Integer;
begin
    Length := GetModuleFileName(0, ModuleName, SizeOf(ModuleName));
    if (Length = 0) or (Length >= SizeOf(ModuleName)) then
    begin
        Exit;
    end;
    Ignored := 0;
    Bytes := GetFileVersionInfoSize(ModuleName, Ignored);
    if Bytes = 0 then
    begin
        Exit;
    end;
    GetMem(Information, Bytes);
    try
        if not GetFileVersionInfo(ModuleName, 0, Bytes, Information) then
        begin
            Exit;
        end;
        if not VerQueryValue(Information, '\VarFileInfo\Translation', Pointer(Translations),
            TranslationBytes) then
        begin
            Exit;
        end;
        for Index := 0 to TranslationBytes div SizeOf(TVersionResourceTranslation) - 1 do
        begin
            Translation := PVersionResourceTranslation(Cardinal(Translations)
                + Cardinal(Index) * SizeOf(TVersionResourceTranslation));
            Query := Format('\StringFileInfo\%.4X%.4X\CompanyName',
                [Translation^.Language, Translation^.CodePage]);
            if not VerQueryValue(Information, PChar(Query), Pointer(Company), CompanyLength)
                or (CompanyLength <= 1) then
            begin
                Continue;
            end;
            if Company^ = #0 then
            begin
                Continue;
            end;
            Query := Format('\StringFileInfo\%.4X%.4X\ProductName',
                [Translation^.Language, Translation^.CodePage]);
            if not VerQueryValue(Information, PChar(Query), Pointer(Product), ProductLength)
                or (ProductLength <= 1) then
            begin
                Continue;
            end;
            if Product^ = #0 then
            begin
                Continue;
            end;
            FRegistryPath := 'Software\' + string(Company) + '\' + string(Product);
            Break;
        end;
    finally
        FreeMem(Information);
    end;
end;

// Records the last status code and invokes the registered error callback.
procedure TPersistWindowState.ReportError(Code: DWORD; Key: HKEY);
var
    Arguments: TPersistWindowStateEventArgs;
begin
    FErrorCode := Code;
    if Assigned(FOnError) then
    begin
        Arguments.RegistryKey := Key;
        Arguments.ErrorCode := Code;
        FOnError(Self, Arguments);
    end;
end;

// Reads and validates one registry value for the current window identity.
function TPersistWindowState.ReadValue(Key: HKEY; const Suffix: string; ValueType: DWORD;
    Data: Pointer; Bytes: DWORD): DWORD;
var
    Name: string;
    ActualType: DWORD;
    ActualBytes: DWORD;
begin
    if Data = nil then
    begin
        ReportError(ERROR_INVALID_PARAMETER, Key);
        Result := ERROR_INVALID_PARAMETER;
        Exit;
    end;
    Name := FIdentity + Suffix;
    ActualType := 0;
    ActualBytes := Bytes;
    Result := RegQueryValueEx(Key, PChar(Name), nil, @ActualType, Data, @ActualBytes);
    if Result = ERROR_FILE_NOT_FOUND then
    begin
        Exit;
    end;
    if (Result = ERROR_MORE_DATA)
        or (Result = ERROR_SUCCESS) and ((ActualType <> ValueType) or (ActualBytes <> Bytes)) then
    begin
        Result := ERROR_INVALID_DATA;
    end;
    if Result <> ERROR_SUCCESS then
    begin
        ReportError(Result, Key);
    end;
end;

// Writes one registry value for the current window identity.
function TPersistWindowState.WriteValue(Key: HKEY; const Suffix: string; ValueType: DWORD;
    Data: Pointer; Bytes: DWORD): Boolean;
var
    Name: string;
    Code: DWORD;
begin
    Name := FIdentity + Suffix;
    Code := RegSetValueEx(Key, PChar(Name), 0, ValueType, Data, Bytes);
    Result := Code = ERROR_SUCCESS;
    if not Result then
    begin
        ReportError(Code, Key);
    end;
end;

// Checks whether the current form configuration allows its show state to be saved.
function TPersistWindowState.CanSaveWindowState: Boolean;
var
    Style: Longint;
begin
    Style := 0;
    if FWindow <> 0 then
    begin
        Style := GetWindowLong(FWindow, GWL_STYLE);
    end;
    Result := not FDisableSaveWindowState
        and (Style and WS_SYSMENU <> 0)
        and ((Style and WS_MAXIMIZEBOX <> 0) or FAllowSaveMinimized and (Style and WS_MINIMIZEBOX <> 0));
end;

// Checks whether the current form permits saving its dimensions.
function TPersistWindowState.CanSaveSize: Boolean;
begin
    Result := (FWindow <> 0)
        and not FDisableSaveSize
        and (GetWindowLong(FWindow, GWL_STYLE) and WS_THICKFRAME <> 0);
end;

// Loads the configured window position, size, and state from the registry.
procedure TPersistWindowState.ReadRegistry;
var
    Key: HKEY;
    Code: DWORD;
    Location: TPoint;
    Size: TSize;
    ShowState: DWORD;
    Current: DWORD;
    Flags: DWORD;
begin
    if (FSavingOptions <> pwsRegistry) or (FRegistryPath = '') then
    begin
        Exit;
    end;
    Code := RegOpenKeyEx(HKEY_CURRENT_USER, PChar(FRegistryPath), 0, KEY_QUERY_VALUE, Key);
    if Code = ERROR_FILE_NOT_FOUND then
    begin
        Exit;
    end;
    if Code <> ERROR_SUCCESS then
    begin
        ReportError(Code);
        Exit;
    end;
    try
        FillChar(Location, SizeOf(Location), 0);
        Code := ERROR_FILE_NOT_FOUND;
        if not FDisableSavePosition then
        begin
            Code := ReadValue(Key, 'Location', REG_BINARY, @Location, SizeOf(Location));
        end;
        if Code = ERROR_SUCCESS then
        begin
            if (Location.X >= -100000) and (Location.X <= 100000)
                and (Location.Y >= -100000) and (Location.Y <= 100000) then
            begin
                FState.X := Location.X;
                FState.Y := Location.Y;
            end
            else
            begin
                ReportError(ERROR_INVALID_DATA, Key);
            end;
        end;
        FillChar(Size, SizeOf(Size), 0);
        Code := ERROR_FILE_NOT_FOUND;
        if CanSaveSize then
        begin
            Code := ReadValue(Key, 'Size', REG_BINARY, @Size, SizeOf(Size));
        end;
        if Code = ERROR_SUCCESS then
        begin
            if (Size.cx >= 0) and (Size.cx <= 100000) and (Size.cy >= 0) and (Size.cy <= 100000) then
            begin
                if not FDisableSaveWidth and not FFixWidth and (Size.cx <> 0) then
                begin
                    FState.Width := Size.cx;
                end;
                if not FDisableSaveHeight and not FFixHeight and (Size.cy <> 0) then
                begin
                    FState.Height := Size.cy;
                end;
            end
            else
            begin
                ReportError(ERROR_INVALID_DATA, Key);
            end;
        end;
        ShowState := 0;
        Code := ERROR_FILE_NOT_FOUND;
        if CanSaveWindowState or FAllowSaveTopMost then
        begin
            Code := ReadValue(Key, 'State', REG_DWORD, @ShowState, SizeOf(ShowState));
        end;
        if Code = ERROR_SUCCESS then
        begin
            Current := LoWord(ShowState);
            Flags := HiWord(ShowState);
            if CanSaveWindowState then
            begin
                FState.RestoreMaximized := (Current = 2) or (Flags and RestoreMaximizedStateFlag <> 0);
                FState.Minimized := (Current = 1) and FAllowSaveMinimized;
                FState.Maximized := (Current = 2)
                    or (Current = 1) and not FAllowSaveMinimized and FState.RestoreMaximized;
                FRestoredShowState := True;
            end;
            if FAllowSaveTopMost then
            begin
                FState.TopMost := Flags and TopMostStateFlag <> 0;
            end;
        end;
    finally
        RegCloseKey(Key);
    end;
end;

// Persists the configured window position, size, and state to the registry.
procedure TPersistWindowState.WriteRegistry;
var
    Key: HKEY;
    Code: DWORD;
    Disposition: DWORD;
    ReadResult: DWORD;
    Previous: DWORD;
    ShowState: DWORD;
    Flags: DWORD;
    Value: DWORD;
    Location: TPoint;
    Size: TSize;
    Success: Boolean;
    Arguments: TPersistWindowStateEventArgs;
begin
    Code := RegCreateKeyEx(HKEY_CURRENT_USER, PChar(FRegistryPath), 0, nil, 0,
        KEY_QUERY_VALUE or KEY_SET_VALUE, nil, Key, @Disposition);
    if Code <> ERROR_SUCCESS then
    begin
        ReportError(Code);
        Exit;
    end;
    try
        Success := True;
        if not FDisableSavePosition then
        begin
            Location := Point(FState.X, FState.Y);
            Success := WriteValue(Key, 'Location', REG_BINARY, @Location, SizeOf(Location)) and Success;
        end;
        if CanSaveSize and (not FDisableSaveWidth or not FDisableSaveHeight) then
        begin
            FillChar(Size, SizeOf(Size), 0);
            ReadResult := ERROR_SUCCESS;
            if FDisableSaveWidth or FDisableSaveHeight then
            begin
                ReadResult := ReadValue(Key, 'Size', REG_BINARY, @Size, SizeOf(Size));
            end;
            if (ReadResult = ERROR_SUCCESS) or (ReadResult = ERROR_FILE_NOT_FOUND) then
            begin
                if not FDisableSaveWidth then
                begin
                    Size.cx := FState.Width;
                end;
                if not FDisableSaveHeight then
                begin
                    Size.cy := FState.Height;
                end;
                Success := WriteValue(Key, 'Size', REG_BINARY, @Size, SizeOf(Size)) and Success;
            end
            else
            begin
                Success := False;
            end;
        end;
        if CanSaveWindowState or FAllowSaveTopMost then
        begin
            Previous := 0;
            ReadResult := ERROR_SUCCESS;
            if not CanSaveWindowState or not FAllowSaveTopMost then
            begin
                ReadResult := ReadValue(Key, 'State', REG_DWORD, @Previous, SizeOf(Previous));
            end;
            if (ReadResult = ERROR_SUCCESS) or (ReadResult = ERROR_FILE_NOT_FOUND) then
            begin
                ShowState := LoWord(Previous);
                Flags := HiWord(Previous);
                if CanSaveWindowState then
                begin
                    ShowState := 0;
                    if FState.Minimized and FAllowSaveMinimized then
                    begin
                        ShowState := 1;
                    end
                    else if FState.Maximized or FState.Minimized and FState.RestoreMaximized then
                    begin
                        ShowState := 2;
                    end;
                    if FState.RestoreMaximized then
                    begin
                        Flags := Flags or RestoreMaximizedStateFlag;
                    end
                    else
                    begin
                        Flags := Flags and not RestoreMaximizedStateFlag;
                    end;
                end;
                if FAllowSaveTopMost then
                begin
                    if FState.TopMost then
                    begin
                        Flags := Flags or TopMostStateFlag;
                    end
                    else
                    begin
                        Flags := Flags and not TopMostStateFlag;
                    end;
                end;
                Value := DWORD(ShowState or Flags shl 16);
                Success := WriteValue(Key, 'State', REG_DWORD, @Value, SizeOf(Value)) and Success;
            end
            else
            begin
                Success := False;
            end;
        end;
        if Success and Assigned(FOnSaved) then
        begin
            Arguments.RegistryKey := Key;
            Arguments.ErrorCode := ERROR_SUCCESS;
            FOnSaved(Self, Arguments);
        end;
    finally
        RegCloseKey(Key);
    end;
end;

// Registers the form identity and checks for an existing instance.
function TPersistWindowState.RegisterForm(Target: HWND; out AlreadyRunning: Boolean): Boolean;
var
    ModuleName: array[0..MAX_PATH - 1] of Char;
    FileName: string;
    First: DWORD;
    Second: DWORD;
    Count: DWORD;
    Lock: DWORD;
    Failure: DWORD;
    Search: TExistingFormSearch;
    Enumerated: BOOL;
begin
    Result := False;
    Count := GetModuleFileName(0, ModuleName, SizeOf(ModuleName));
    if (Count = 0) or (Count >= SizeOf(ModuleName)) then
    begin
        ReportError(ERROR_BUFFER_OVERFLOW);
        Exit;
    end;
    FileName := AnsiLowerCase(ExtractFileName(ModuleName));
    First := 2166136261;
    Second := 5381;
    HashIdentity(WideString(FileName), First, Second);
    HashIdentity(WideString(AnsiLowerCase(FIdentity)), First, Second);
    FInstanceProperty := Format('FortSoft.PersistWindowState.%.8X%.8X', [First, Second]);
    FInstanceMutex := CreateMutex(nil, False, PChar(FInstanceProperty));
    if FInstanceMutex = 0 then
    begin
        ReportError(GetLastError);
        Exit;
    end;
    Lock := WaitForSingleObject(FInstanceMutex, INFINITE);
    if (Lock <> WAIT_OBJECT_0) and (Lock <> WAIT_ABANDONED) then
    begin
        Failure := GetLastError;
        CloseHandle(FInstanceMutex);
        FInstanceMutex := 0;
        ReportError(Failure);
        Exit;
    end;
    FRegistrationLocked := True;
    AlreadyRunning := False;
    if FSingleInstance or (FDetectionOptions <> wdNoDetection) then
    begin
        Search.Target := Target;
        Search.Existing := 0;
        Search.PropertyName := FInstanceProperty;
        Search.Title := FInitialTitle;
        Search.Options := FDetectionOptions;
        if FSingleInstance then
        begin
            Search.Options := wdDefault;
        end;
        SetLastError(ERROR_SUCCESS);
        Enumerated := EnumWindows(@FindExistingForm, LPARAM(@Search));
        if not Enumerated and (Search.Existing = 0) then
        begin
            Failure := GetLastError;
            if Failure = ERROR_SUCCESS then
            begin
                Failure := ERROR_GEN_FAILURE;
            end;
            ReleaseRegistrationLock;
            CloseHandle(FInstanceMutex);
            FInstanceMutex := 0;
            ReportError(Failure);
            Exit;
        end;
        AlreadyRunning := Search.Existing <> 0;
        if FSingleInstance and (Search.Existing <> 0) then
        begin
            ReleaseRegistrationLock;
            CloseHandle(FInstanceMutex);
            FInstanceMutex := 0;
            BringWindowToFront(Search.Existing);
            SendMessage(Target, WM_CLOSE, 0, 0);
            Exit;
        end;
    end;
    Result := True;
end;

// Releases the mutex used to serialize window registration.
procedure TPersistWindowState.ReleaseRegistrationLock;
begin
    if FRegistrationLocked then
    begin
        ReleaseMutex(FInstanceMutex);
        FRegistrationLocked := False;
    end;
end;

// Clears the window registration and releases its lock.
procedure TPersistWindowState.UnregisterForm;
begin
    if (FWindow <> 0) and IsWindow(FWindow) then
    begin
        if Assigned(FOriginalWindowProc) then
        begin
            FForm.WindowProc := FOriginalWindowProc;
        end;
        RemoveProp(FWindow, PlacementProperty);
        RemoveProp(FWindow, PChar(FInstanceProperty));
    end;
    FWindow := 0;
    FForm := nil;
    FOriginalWindowProc := nil;
    FAttached := False;
    ReleaseRegistrationLock;
    if FInstanceMutex <> 0 then
    begin
        CloseHandle(FInstanceMutex);
        FInstanceMutex := 0;
    end;
end;

// Detaches the previous form and attaches the supplied form.
procedure TPersistWindowState.SetParent(Value: TForm);
begin
    if Value = FForm then
    begin
        Exit;
    end;
    Detach;
    if Value <> nil then
    begin
        Attach(Value, Value.Name);
    end;
end;

// Restores placement, registers the form, and installs the window message hook.
function TPersistWindowState.Attach(Target: TForm; const FormIdentity: string): Boolean;
var
    TargetWindow: HWND;
    Bounds: TRect;
    Defaults: TRect;
    Placed: TRect;
    Native: TWindowPlacement;
    Limits: TMinMaxInfo;
    Areas: TMonitorWorkAreas;
    Minimum: TSize;
    Arguments: TPersistWindowStateEventArgs;
    Key: HKEY;
    InsertAfter: HWND;
    Code: DWORD;
    Failure: DWORD;
    Flags: UINT;
    Style: Longint;
    Width: Integer;
    Height: Integer;
    RequestedWidth: Integer;
    RequestedHeight: Integer;
    X: Integer;
    Y: Integer;
    AlreadyRunning: Boolean;
    Visible: Boolean;
    InitialMaximized: Boolean;
    InitialMinimized: Boolean;
    InitialTopMost: Boolean;
    ResizeWidth: Boolean;
    ResizeHeight: Boolean;
    RestoreX: Boolean;
    RestoreY: Boolean;
    DefaultPosition: Boolean;
    DefaultWidth: Boolean;
    DefaultHeight: Boolean;
    DefaultSize: Boolean;
    Positioned: Boolean;
    Registered: Boolean;
begin
    Result := False;
    FErrorCode := ERROR_SUCCESS;
    if (Target = nil)
        or (FWindow <> 0)
        or (FormIdentity = '')
        or (Length(FormIdentity) >= MAX_PATH) then
    begin
        ReportError(ERROR_INVALID_PARAMETER);
        Exit;
    end;
    TargetWindow := Target.Handle;
    if GetProp(TargetWindow, PlacementProperty) <> 0 then
    begin
        ReportError(ERROR_ALREADY_EXISTS);
        Exit;
    end;
    if not ReadNormalWindowBounds(TargetWindow, Bounds) then
    begin
        ReportError(GetLastError);
        Exit;
    end;
    FIdentity := FormIdentity;
    FInitialTitle := CopyWindowCaption(TargetWindow);
    if not RegisterForm(TargetWindow, AlreadyRunning) then
    begin
        Exit;
    end;
    FWindow := TargetWindow;
    FForm := Target;
    Style := GetWindowLong(FWindow, GWL_STYLE);
    Visible := IsWindowVisible(FWindow);
    InitialMaximized := IsZoomed(FWindow);
    InitialMinimized := IsIconic(FWindow);
    InitialTopMost := GetWindowLong(FWindow, GWL_EXSTYLE) and WS_EX_TOPMOST <> 0;
    FRestoredShowState := FHasState;
    if not FHasState then
    begin
        FState.Maximized := InitialMaximized;
        FState.Minimized := InitialMinimized;
        FState.TopMost := InitialTopMost;
    end;
    ReadRegistry;
    if FWindow <> TargetWindow then
    begin
        Exit;
    end;
    Width := Bounds.Right - Bounds.Left;
    Height := Bounds.Bottom - Bounds.Top;
    ResizeWidth := CanSaveSize and not FDisableSaveWidth and not FFixWidth;
    ResizeHeight := CanSaveSize and not FDisableSaveHeight and not FFixHeight;
    if ResizeWidth and (FState.Width > 0) then
    begin
        Width := FState.Width;
    end;
    if ResizeHeight and (FState.Height > 0) then
    begin
        Height := FState.Height;
    end;
    RestoreX := not FDisableSavePosition and not AlreadyRunning and (FState.X <> Integer(CW_USEDEFAULT));
    RestoreY := not FDisableSavePosition and not AlreadyRunning and (FState.Y <> Integer(CW_USEDEFAULT));
    DefaultPosition := FUseWindowsDefaultLocation and (not RestoreX or not RestoreY);
    DefaultWidth := FUseWindowsDefaultSize
        and (Style and WS_THICKFRAME <> 0)
        and not FFixWidth
        and (not ResizeWidth or (FState.Width <= 0));
    DefaultHeight := FUseWindowsDefaultSize
        and (Style and WS_THICKFRAME <> 0)
        and not FFixHeight
        and (not ResizeHeight or (FState.Height <= 0));
    DefaultSize := DefaultWidth or DefaultHeight;
    if DefaultPosition or DefaultSize then
    begin
        RequestedWidth := Width;
        RequestedHeight := Height;
        if DefaultSize then
        begin
            RequestedWidth := Integer(CW_USEDEFAULT);
            RequestedHeight := Integer(CW_USEDEFAULT);
        end;
        if not ReadWindowsDefaultBounds(RequestedWidth, RequestedHeight, Defaults) then
        begin
            Failure := GetLastError;
            ReleaseRegistrationLock;
            UnregisterForm;
            ReportError(Failure);
            Exit;
        end;
        if DefaultPosition then
        begin
            Bounds.Left := Defaults.Left;
            Bounds.Top := Defaults.Top;
        end;
        if DefaultWidth then
        begin
            Width := Defaults.Right - Defaults.Left;
        end;
        if DefaultHeight then
        begin
            Height := Defaults.Bottom - Defaults.Top;
        end;
    end;
    Limits := TrackingLimits(FWindow);
    if (Style and WS_THICKFRAME <> 0) and not FFixWidth then
    begin
        Width := ConstrainDimension(Width, Limits.ptMinTrackSize.X, Limits.ptMaxTrackSize.X);
    end;
    if (Style and WS_THICKFRAME <> 0) and not FFixHeight then
    begin
        Height := ConstrainDimension(Height, Limits.ptMinTrackSize.Y, Limits.ptMaxTrackSize.Y);
    end;
    X := Bounds.Left;
    Y := Bounds.Top;
    if RestoreX then
    begin
        X := FState.X;
    end;
    if RestoreY then
    begin
        Y := FState.Y;
    end;
    Placed := Rect(X, Y, X + Width, Y + Height);
    if FPlaceOnScreenAfterLoad then
    begin
        Code := ReadMonitorWorkAreas(Areas);
        if Code = ERROR_SUCCESS then
        begin
            Minimum.cx := Limits.ptMinTrackSize.X;
            Minimum.cy := Limits.ptMinTrackSize.Y;
            FitWindowToWorkAreas(Placed, Areas, (Style and WS_THICKFRAME <> 0) and not FFixWidth,
                (Style and WS_THICKFRAME <> 0) and not FFixHeight, Minimum);
        end
        else
        begin
            ReportError(Code);
            if FWindow <> TargetWindow then
            begin
                Exit;
            end;
        end;
    end;
    FApplying := True;
    Flags := SWP_NOACTIVATE;
    InsertAfter := 0;
    if FAllowSaveTopMost then
    begin
        if FState.TopMost then
        begin
            InsertAfter := HWND_TOPMOST;
        end
        else
        begin
            InsertAfter := HWND_NOTOPMOST;
        end;
    end
    else
    begin
        Flags := Flags or SWP_NOZORDER;
    end;
    Positioned := False;
    if InitialMaximized or InitialMinimized then
    begin
        FillChar(Native, SizeOf(Native), 0);
        Native.length := SizeOf(Native);
        if GetWindowPlacement(FWindow, @Native) then
        begin
            Native.rcNormalPosition := ConvertWorkspaceBounds(FWindow, Placed, False);
            if not Visible then
            begin
                Native.showCmd := SW_HIDE;
            end
            else if InitialMinimized then
            begin
                Native.showCmd := SW_SHOWMINNOACTIVE;
            end
            else
            begin
                Native.showCmd := SW_SHOWMAXIMIZED;
            end;
            Positioned := SetWindowPlacement(FWindow, @Native);
            if Positioned and FAllowSaveTopMost then
            begin
                Positioned := SetWindowPos(FWindow, InsertAfter, 0, 0, 0, 0,
                    SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
            end;
        end;
    end
    else
    begin
        Positioned := SetWindowPos(FWindow, InsertAfter, Placed.Left, Placed.Top,
            Placed.Right - Placed.Left, Placed.Bottom - Placed.Top, Flags);
    end;
    Registered := Positioned
        and SetProp(FWindow, PlacementProperty, THandle(Self))
        and SetProp(FWindow, PChar(FInstanceProperty), FWindow);
    if Registered then
    begin
        FOriginalWindowProc := FForm.WindowProc;
        FForm.WindowProc := WindowProc;
        FAttached := True;
    end;
    FApplying := False;
    if not Registered then
    begin
        Failure := GetLastError;
        ReleaseRegistrationLock;
        UnregisterForm;
        if Failure = ERROR_SUCCESS then
        begin
            Failure := ERROR_GEN_FAILURE;
        end;
        ReportError(Failure);
        Exit;
    end;
    FState.X := Placed.Left;
    FState.Y := Placed.Top;
    FState.Width := Placed.Right - Placed.Left;
    FState.Height := Placed.Bottom - Placed.Top;
    if AlreadyRunning or not CanSaveWindowState or not FRestoredShowState then
    begin
        FState.Maximized := InitialMaximized;
        FState.Minimized := InitialMinimized;
    end
    else
    begin
        if FState.Minimized and (not FAllowSaveMinimized or (Style and WS_MINIMIZEBOX = 0)) then
        begin
            FState.Minimized := False;
            FState.Maximized := FState.RestoreMaximized;
        end;
        FState.Maximized := FState.Maximized and (Style and WS_MAXIMIZEBOX <> 0);
    end;
    FHasState := True;
    ReleaseRegistrationLock;
    if Visible then
    begin
        Show;
    end;
    if Assigned(FOnLoaded) then
    begin
        Key := 0;
        if (FSavingOptions = pwsRegistry) and (FRegistryPath <> '') then
        begin
            RegOpenKeyEx(HKEY_CURRENT_USER, PChar(FRegistryPath), 0, KEY_QUERY_VALUE, Key);
        end;
        try
            Arguments.RegistryKey := Key;
            Arguments.ErrorCode := ERROR_SUCCESS;
            FOnLoaded(Self, Arguments);
        finally
            if Key <> 0 then
            begin
                RegCloseKey(Key);
            end;
        end;
    end;
    Result := GetProp(TargetWindow, PlacementProperty) = THandle(Self);
end;

// Removes the current window hook and registration.
procedure TPersistWindowState.Detach;
begin
    Capture;
    UnregisterForm;
end;

// Accepts saved placement data and replaces invalid coordinates with defaults.
procedure TPersistWindowState.Load(const Saved: TPersistWindowStateData);
begin
    FState := Saved;
    if (FState.X < -100000) or (FState.X > 100000) then
    begin
        FState.X := Integer(CW_USEDEFAULT);
    end;
    if (FState.Y < -100000) or (FState.Y > 100000) then
    begin
        FState.Y := Integer(CW_USEDEFAULT);
    end;
    if (FState.Width < 0) or (FState.Width > 100000) then
    begin
        FState.Width := 0;
    end;
    if (FState.Height < 0) or (FState.Height > 100000) then
    begin
        FState.Height := 0;
    end;
    FHasState := True;
    FRestoredShowState := True;
end;

// Captures current placement and persists it when registry saving is enabled.
function TPersistWindowState.Save: TPersistWindowStateData;
var
    Arguments: TPersistWindowStateEventArgs;
begin
    if (FWindow <> 0) and FAttached then
    begin
        FErrorCode := ERROR_SUCCESS;
        Capture;
        if (FSavingOptions = pwsRegistry) and (FRegistryPath <> '') then
        begin
            WriteRegistry;
        end
        else if Assigned(FOnSaved) then
        begin
            Arguments.RegistryKey := 0;
            Arguments.ErrorCode := ERROR_SUCCESS;
            FOnSaved(Self, Arguments);
        end;
    end;
    Result := FState;
end;

// Shows the attached window using its restored show state.
procedure TPersistWindowState.Show;
var
    Placement: TWindowPlacement;
begin
    if FWindow = 0 then
    begin
        Exit;
    end;
    FApplying := True;
    if FState.Minimized then
    begin
        FillChar(Placement, SizeOf(Placement), 0);
        Placement.length := SizeOf(Placement);
        if GetWindowPlacement(FWindow, @Placement) then
        begin
            Placement.flags := 0;
            if FState.RestoreMaximized then
            begin
                Placement.flags := WPF_RESTORETOMAXIMIZED;
            end;
            Placement.showCmd := SW_SHOWMINNOACTIVE;
            if not SetWindowPlacement(FWindow, @Placement) then
            begin
                ReportError(GetLastError);
            end;
        end;
    end
    else
    begin
        if FState.Maximized then
        begin
            ShowWindow(FWindow, SW_SHOWMAXIMIZED);
        end
        else
        begin
            ShowWindow(FWindow, SW_SHOWNORMAL);
        end;
        SetForegroundWindow(FWindow);
    end;
    FApplying := False;
end;

// Restores the attached window from its minimized state.
procedure TPersistWindowState.Restore;
begin
    if (FWindow <> 0) and IsIconic(FWindow) then
    begin
        ShowWindow(FWindow, SW_RESTORE);
    end;
end;

// Restores and foregrounds the attached window.
procedure TPersistWindowState.BringToFront;
begin
    if FWindow <> 0 then
    begin
        BringWindowToFront(FWindow);
    end;
end;

// Checks whether the target is next in the eligible window Z order.
function TPersistWindowState.IsNextWindow(Target: HWND; const Skip: array of HWND): Boolean;
var
    Current: HWND;
    Index: Integer;
    Excluded: Boolean;
    Found: Boolean;
begin
    Result := False;
    Found := False;
    Current := GetTopWindow(0);
    while Current <> 0 do
    begin
        Excluded := False;
        for Index := 0 to Length(Skip) - 1 do
        begin
            if Skip[Index] = Current then
            begin
                Excluded := True;
                Break;
            end;
        end;
        if not Excluded and IsWindowVisible(Current) then
        begin
            if Found then
            begin
                Result := Current = FWindow;
                Exit;
            end;
            Found := Current = Target;
        end;
        Current := GetWindow(Current, GW_HWNDNEXT);
    end;
end;

// Restores or moves the attached window in the Z order relative to the target.
procedure TPersistWindowState.SetVisible(Target: HWND; const Skip: array of HWND);
begin
    if FWindow = 0 then
    begin
        Exit;
    end;
    if IsIconic(FWindow) then
    begin
        Restore;
        SetForegroundWindow(Target);
    end
    else if not IsNextWindow(Target, Skip) then
    begin
        BringWindowToFront(FWindow);
        SetForegroundWindow(Target);
    end;
end;

// Records the visible window's normal bounds, show state, and topmost flag.
procedure TPersistWindowState.Capture;
var
    Bounds: TRect;
    Placement: TWindowPlacement;
    Minimized: Boolean;
    Maximized: Boolean;
begin
    if (FWindow = 0) or FApplying or not IsWindowVisible(FWindow) then
    begin
        Exit;
    end;
    Minimized := IsIconic(FWindow);
    Maximized := IsZoomed(FWindow);
    if ReadNormalWindowBounds(FWindow, Bounds) then
    begin
        FState.X := Bounds.Left;
        FState.Y := Bounds.Top;
        FState.Width := Bounds.Right - Bounds.Left;
        FState.Height := Bounds.Bottom - Bounds.Top;
    end;
    if not Minimized then
    begin
        FState.RestoreMaximized := Maximized;
        FState.Maximized := Maximized;
    end
    else
    begin
        FillChar(Placement, SizeOf(Placement), 0);
        Placement.length := SizeOf(Placement);
        if GetWindowPlacement(FWindow, @Placement)
            and (Placement.flags and WPF_RESTORETOMAXIMIZED <> 0) then
        begin
            FState.RestoreMaximized := True;
        end;
    end;
    FState.Minimized := Minimized;
    FState.TopMost := GetWindowLong(FWindow, GWL_EXSTYLE) and WS_EX_TOPMOST <> 0;
end;

// Fits the visible window to the current monitor work areas.
function TPersistWindowState.FitToWorkArea: Boolean;
var
    Bounds: TRect;
    Areas: TMonitorWorkAreas;
    Limits: TMinMaxInfo;
    Minimum: TSize;
    Style: Longint;
    Code: DWORD;
    Changed: Boolean;
begin
    Result := False;
    if (FWindow = 0) or not FPlaceOnScreenAfterLoad or IsIconic(FWindow) or IsZoomed(FWindow) then
    begin
        Exit;
    end;
    if not GetWindowRect(FWindow, Bounds) then
    begin
        ReportError(GetLastError);
        Exit;
    end;
    Code := ReadMonitorWorkAreas(Areas);
    if Code <> ERROR_SUCCESS then
    begin
        ReportError(Code);
        Exit;
    end;
    Style := GetWindowLong(FWindow, GWL_STYLE);
    Limits := TrackingLimits(FWindow);
    Minimum.cx := Limits.ptMinTrackSize.X;
    Minimum.cy := Limits.ptMinTrackSize.Y;
    Changed := FitWindowToWorkAreas(Bounds, Areas, (Style and WS_THICKFRAME <> 0) and not FFixWidth,
        (Style and WS_THICKFRAME <> 0) and not FFixHeight, Minimum);
    Result := Changed and SetWindowPos(FWindow, 0, Bounds.Left, Bounds.Top,
        Bounds.Right - Bounds.Left, Bounds.Bottom - Bounds.Top, SWP_NOZORDER or SWP_NOACTIVATE);
end;

// Tracks placement changes and saves state before shutdown or window destruction.
procedure TPersistWindowState.WindowProc(var Message: TMessage);
var
    OriginalWindowProc: TWndMethod;
    Target: HWND;
    Info: PMinMaxInfo;
begin
    Target := FWindow;
    OriginalWindowProc := FOriginalWindowProc;
    if (Message.Msg = WM_DESTROY) or (Message.Msg = WM_QUERYENDSESSION) then
    begin
        Save;
        if GetProp(Target, PlacementProperty) <> THandle(Self) then
        begin
            OriginalWindowProc(Message);
            Exit;
        end;
    end;
    if Message.Msg = WM_NCDESTROY then
    begin
        UnregisterForm;
        OriginalWindowProc(Message);
        Exit;
    end;
    OriginalWindowProc(Message);
    if GetProp(Target, PlacementProperty) <> THandle(Self) then
    begin
        Exit;
    end;
    if (Message.Msg = WM_GETMINMAXINFO) and (FFixWidth or FFixHeight) then
    begin
        Info := PMinMaxInfo(Message.LParam);
        if FFixWidth then
        begin
            Info^.ptMinTrackSize.X := FState.Width;
            Info^.ptMaxTrackSize.X := FState.Width;
            Info^.ptMaxSize.X := FState.Width;
        end;
        if FFixHeight then
        begin
            Info^.ptMinTrackSize.Y := FState.Height;
            Info^.ptMaxTrackSize.Y := FState.Height;
            Info^.ptMaxSize.Y := FState.Height;
        end;
    end
    else if Message.Msg = WM_WINDOWPOSCHANGED then
    begin
        Capture;
    end
    else if (Message.Msg = WM_SETTINGCHANGE) or (Message.Msg = WM_DISPLAYCHANGE) then
    begin
        FitToWorkArea;
    end;
end;

// Imports the previously stored dialog position from legacy registry values.
procedure TPersistWindowState.LoadLegacyDialogPosition(Target: TForm);
var
    Reg: TRegistry;
    Saved: TPersistWindowStateData;
begin
    Reg := TRegistry.Create(KEY_QUERY_VALUE);
    try
        try
            if not Reg.OpenKeyReadOnly(FRegistryPath + '\' + Target.ClassName) then
            begin
                Exit;
            end;
            if not Reg.ValueExists('X') or not Reg.ValueExists('Y') then
            begin
                Exit;
            end;
            Saved := FState;
            Saved.X := Reg.ReadInteger('X');
            Saved.Y := Reg.ReadInteger('Y');
            Load(Saved);
        except
            on E: Exception do
            begin
                OutputDebugString(PChar('Could not read the old ' + Target.ClassName
                    + ' position: ' + E.ClassName + ': ' + E.Message));
            end;
        end;
    finally
        Reg.Free;
    end;
end;

// Reports a dialog placement error through the debugger output.
procedure TPersistWindowState.ReportDialogStateError(Sender: TObject;
    const Arguments: TPersistWindowStateEventArgs);
begin
    OutputDebugString(PChar('Could not persist ' + FRegistryPath + ': '
        + IntToStr(Arguments.ErrorCode) + ': ' + SysErrorMessage(Arguments.ErrorCode)));
end;

// Attaches placement with the dialog's size limits and configured storage.
function AttachDialogWindowState(Target: TForm; const RegistryPath: string): TPersistWindowState;
var
    X: Integer;
    Y: Integer;
    Resizable: Boolean;
begin
    Target.HandleNeeded;
    if Target.Position = poScreenCenter then
    begin
        X := (Screen.Width - Target.Width) div 2;
        Y := (Screen.Height - Target.Height) div 2;
        if X < 0 then
        begin
            X := 0;
        end;
        if Y < 0 then
        begin
            Y := 0;
        end;
        Target.SetBounds(X, Y, Target.Width, Target.Height);
    end;
    Target.Position := poDesigned;
    Result := TPersistWindowState.Create(Target);
    try
        Result.RegistryPath := RegistryPath;
        Result.DetectionOptions := wdNoDetection;
        Result.DisableSaveWindowState := not (biMaximize in Target.BorderIcons);
        Result.UseWindowsDefaultLocation := False;
        Result.UseWindowsDefaultSize := False;
        Resizable := Target.BorderStyle in [bsSizeable, bsSizeToolWin];
        Result.FixWidth := not Resizable
            or (Target.Constraints.MinWidth > 0)
            and (Target.Constraints.MinWidth = Target.Constraints.MaxWidth);
        Result.FixHeight := not Resizable
            or (Target.Constraints.MinHeight > 0)
            and (Target.Constraints.MinHeight = Target.Constraints.MaxHeight);
        if RegistryPath = '' then
        begin
            Result.SavingOptions := pwsNone;
        end
        else
        begin
            Result.LoadLegacyDialogPosition(Target);
        end;
        if not Result.Attach(Target, Target.ClassName) then
        begin
            raise Exception.Create('Cannot restore ' + Target.Caption
                + ': ' + SysErrorMessage(Result.ErrorCode));
        end;
        Result.OnError := Result.ReportDialogStateError;
        if not Result.DisableSaveWindowState and Result.State.Maximized then
        begin
            Target.WindowState := wsMaximized;
        end;
    except
        Result.Free;
        raise;
    end;
end;

end.
