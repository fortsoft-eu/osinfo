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

unit WindowStateGeometry;

{$B-}

interface

uses
    Windows, Messages, Types, MultiMon, Controls, Forms;

type
    TSizeGrip = class(TWinControl)
    protected
        procedure CreateParams(var Params: TCreateParams); override;
    public
        class procedure UpdateForNotificationArea(var Grip: TSizeGrip; Parent: TWinControl);
    end;

    TMonitorWorkArea = record
        Monitor: TRect;
        Work: TRect;
    end;
    TMonitorWorkAreas = array of TMonitorWorkArea;
    TWindowStateEdges = array of Longint;
    TMonitorCollection = record
        Areas: TMonitorWorkAreas;
        Error: DWORD;
    end;
    PMonitorCollection = ^TMonitorCollection;
    TPlacementCandidate = record
        Bounds: TRect;
        Area: Int64;
        Distance: Int64;
        Found: Boolean;
    end;

function ReadMonitorWorkAreas(out Areas: TMonitorWorkAreas): DWORD;
function ReadWindowMonitorWorkArea(Window: HWND; out Area: TMonitorWorkArea): Boolean;
function NearestMonitorWorkArea(const Bounds: TRect; const Areas: TMonitorWorkAreas): Integer;
function FitWindowToWorkAreas(var Bounds: TRect; const Areas: TMonitorWorkAreas; ResizeWidth,
    ResizeHeight: Boolean; const Minimum: TSize): Boolean;
function ConvertWorkspaceBounds(Window: HWND; Bounds: TRect; ToScreen: Boolean): TRect;
function ReadNormalWindowBounds(Window: HWND; out Bounds: TRect): Boolean;
function TrackingLimits(Window: HWND): TMinMaxInfo;
function ConstrainDimension(Value, Minimum, Maximum: Longint): Longint;

function UpdateDialogMetrics(Window: HWND; const Message: TMessage; var DialogDpi: Integer): Boolean;

implementation

uses
    SysUtils;

// Adds a monitor's full bounds and work area to the current enumeration.
function CollectMonitor(Monitor: HMONITOR; Context: HDC; Rectangle: PRect; Parameter: LPARAM): BOOL; stdcall;
var
    Collection: PMonitorCollection;
    Information: TMonitorInfo;
    Index: Integer;
begin
    Collection := PMonitorCollection(Parameter);
    FillChar(Information, SizeOf(Information), 0);
    Information.cbSize := SizeOf(Information);
    Result := False;
    if not GetMonitorInfo(Monitor, @Information) then
    begin
        Collection^.Error := GetLastError;
        Exit;
    end;
    Result := True;
    if IsRectEmpty(Information.rcWork) then
    begin
        Exit;
    end;
    Index := Length(Collection^.Areas);
    SetLength(Collection^.Areas, Index + 1);
    Collection^.Areas[Index].Monitor := Information.rcMonitor;
    Collection^.Areas[Index].Work := Information.rcWork;
end;

// Enumerates the work areas of the connected monitors.
function ReadMonitorWorkAreas(out Areas: TMonitorWorkAreas): DWORD;
var
    Collection: TMonitorCollection;
begin
    Collection.Error := ERROR_SUCCESS;
    SetLength(Collection.Areas, 0);
    SetLength(Areas, 0);
    if EnumDisplayMonitors(0, nil, @CollectMonitor, LPARAM(@Collection))
        and (Length(Collection.Areas) > 0) then
    begin
        Areas := Collection.Areas;
        Result := ERROR_SUCCESS;
    end
    else if Collection.Error <> ERROR_SUCCESS then
    begin
        Result := Collection.Error;
    end
    else
    begin
        Result := ERROR_GEN_FAILURE;
    end;
end;

// Reads the work area of the monitor nearest to a window.
function ReadWindowMonitorWorkArea(Window: HWND; out Area: TMonitorWorkArea): Boolean;
var
    Native: TMonitorInfo;
begin
    FillChar(Native, SizeOf(Native), 0);
    Native.cbSize := SizeOf(Native);
    Result := GetMonitorInfo(MonitorFromWindow(Window, MONITOR_DEFAULTTONEAREST), @Native);
    if Result then
    begin
        Area.Monitor := Native.rcMonitor;
        Area.Work := Native.rcWork;
    end;
end;

// Returns the squared distance between two coordinate offsets.
function Distance(X, Y: Longint): Int64;
begin
    Result := Int64(X) * X + Int64(Y) * Y;
end;

// Chooses the monitor with the best overlap or nearest work area for the bounds.
function NearestMonitorWorkArea(const Bounds: TRect; const Areas: TMonitorWorkAreas): Integer;
var
    Index: Integer;
    Monitor: TRect;
    Intersection: TRect;
    Area: Int64;
    Greatest: Int64;
    Closest: Int64;
    Separation: Int64;
    DX: Longint;
    DY: Longint;
begin
    Result := 0;
    Greatest := -1;
    Closest := 0;
    for Index := 0 to Length(Areas) - 1 do
    begin
        Monitor := Areas[Index].Monitor;
        FillChar(Intersection, SizeOf(Intersection), 0);
        IntersectRect(Intersection, Bounds, Monitor);
        Area := (Int64(Intersection.Right) - Intersection.Left)
            * (Int64(Intersection.Bottom) - Intersection.Top);
        DX := 0;
        DY := 0;
        if Bounds.Right < Monitor.Left then
        begin
            DX := Monitor.Left - Bounds.Right;
        end
        else if Monitor.Right < Bounds.Left then
        begin
            DX := Bounds.Left - Monitor.Right;
        end;
        if Bounds.Bottom < Monitor.Top then
        begin
            DY := Monitor.Top - Bounds.Bottom;
        end
        else if Monitor.Bottom < Bounds.Top then
        begin
            DY := Bounds.Top - Monitor.Bottom;
        end;
        Separation := Distance(DX, DY);
        if (Area > Greatest) or (Area = Greatest) and (Separation < Closest) then
        begin
            Result := Index;
            Greatest := Area;
            Closest := Separation;
        end;
    end;
end;

// Keeps a coordinate within its permitted interval.
function ClampPosition(Value, Minimum, Maximum: Longint): Longint;
begin
    if (Value < Minimum) or (Maximum < Minimum) then
    begin
        Result := Minimum;
    end
    else if Value > Maximum then
    begin
        Result := Maximum;
    end
    else
    begin
        Result := Value;
    end;
end;

// Keeps the placement with the largest visible area and the shortest move.
procedure ConsiderCandidate(const Bounds, Requested: TRect; var Best: TPlacementCandidate);
var
    Area: Int64;
    Separation: Int64;
begin
    Area := (Int64(Bounds.Right) - Bounds.Left) * (Int64(Bounds.Bottom) - Bounds.Top);
    Separation := Distance(Bounds.Left - Requested.Left, Bounds.Top - Requested.Top);
    if not Best.Found or (Area > Best.Area) or (Area = Best.Area) and (Separation < Best.Distance) then
    begin
        Best.Bounds := Bounds;
        Best.Area := Area;
        Best.Distance := Separation;
        Best.Found := True;
    end;
end;

// Checks whether the available region fully contains the proposed bounds.
function RegionContains(Available, Rectangle, Outside: HRGN; const Bounds: TRect): Boolean;
begin
    Result := SetRectRgn(Rectangle, Bounds.Left, Bounds.Top, Bounds.Right, Bounds.Bottom)
        and (CombineRgn(Outside, Rectangle, Available, RGN_DIFF) = NULLREGION);
end;

// Adds a distinct monitor edge to the sorted list of placement boundaries.
procedure InsertEdge(var Edges: TWindowStateEdges; var Count: Integer; Value: Longint);
var
    Index: Integer;
    Current: Integer;
begin
    Index := 0;
    while (Index < Count) and (Edges[Index] < Value) do
    begin
        Inc(Index);
    end;
    if (Index < Count) and (Edges[Index] = Value) then
    begin
        Exit;
    end;
    for Current := Count downto Index + 1 do
    begin
        Edges[Current] := Edges[Current - 1];
    end;
    Edges[Index] := Value;
    Inc(Count);
end;

// Finds visible window bounds while respecting allowed resizing and minimum dimensions.
function FitWindowToWorkAreas(var Bounds: TRect; const Areas: TMonitorWorkAreas; ResizeWidth,
    ResizeHeight: Boolean; const Minimum: TSize): Boolean;
var
    Available: HRGN;
    Rectangle: HRGN;
    Outside: HRGN;
    XEdges: TWindowStateEdges;
    YEdges: TWindowStateEdges;
    Best: TPlacementCandidate;
    Work: TRect;
    Space: TRect;
    Candidate: TRect;
    Count: Integer;
    Index: Integer;
    XCount: Integer;
    YCount: Integer;
    Left: Integer;
    Right: Integer;
    Top: Integer;
    Bottom: Integer;
    Width: Longint;
    Height: Longint;
    CandidateWidth: Longint;
    CandidateHeight: Longint;
    X: Longint;
    Y: Longint;
begin
    Result := False;
    Count := Length(Areas);
    if (Count = 0) or IsRectEmpty(Bounds) then
    begin
        Exit;
    end;
    Available := CreateRectRgn(0, 0, 0, 0);
    Rectangle := CreateRectRgn(0, 0, 0, 0);
    Outside := CreateRectRgn(0, 0, 0, 0);
    try
        if (Available = 0) or (Rectangle = 0) or (Outside = 0) then
        begin
            SetLastError(ERROR_NOT_ENOUGH_MEMORY);
            Exit;
        end;
        SetLength(XEdges, 2 * Count);
        SetLength(YEdges, 2 * Count);
        XCount := 0;
        YCount := 0;
        for Index := 0 to Count - 1 do
        begin
            Work := Areas[Index].Work;
            SetRectRgn(Rectangle, Work.Left, Work.Top, Work.Right, Work.Bottom);
            CombineRgn(Available, Available, Rectangle, RGN_OR);
            InsertEdge(XEdges, XCount, Work.Left);
            InsertEdge(XEdges, XCount, Work.Right);
            InsertEdge(YEdges, YCount, Work.Top);
            InsertEdge(YEdges, YCount, Work.Bottom);
        end;
        FillChar(Best, SizeOf(Best), 0);
        Width := Bounds.Right - Bounds.Left;
        Height := Bounds.Bottom - Bounds.Top;
        if not RegionContains(Available, Rectangle, Outside, Bounds) then
        begin
            for Left := 0 to XCount - 1 do
            begin
                for Right := Left + 1 to XCount - 1 do
                begin
                    for Top := 0 to YCount - 1 do
                    begin
                        for Bottom := Top + 1 to YCount - 1 do
                        begin
                            Space := Rect(XEdges[Left], YEdges[Top], XEdges[Right], YEdges[Bottom]);
                            if not ResizeWidth and (Width > Space.Right - Space.Left)
                                or not ResizeHeight and (Height > Space.Bottom - Space.Top)
                                or not RegionContains(Available, Rectangle, Outside, Space) then
                            begin
                                Continue;
                            end;
                            CandidateWidth := Width;
                            CandidateHeight := Height;
                            if ResizeWidth and (Width > Space.Right - Space.Left) then
                            begin
                                CandidateWidth := Space.Right - Space.Left;
                            end;
                            if ResizeHeight and (Height > Space.Bottom - Space.Top) then
                            begin
                                CandidateHeight := Space.Bottom - Space.Top;
                            end;
                            if (CandidateWidth < Minimum.cx) or (CandidateHeight < Minimum.cy) then
                            begin
                                Continue;
                            end;
                            X := ClampPosition(Bounds.Left, Space.Left, Space.Right - CandidateWidth);
                            Y := ClampPosition(Bounds.Top, Space.Top, Space.Bottom - CandidateHeight);
                            Candidate := Rect(X, Y, X + CandidateWidth, Y + CandidateHeight);
                            ConsiderCandidate(Candidate, Bounds, Best);
                        end;
                    end;
                end;
            end;
            if not Best.Found then
            begin
                Work := Areas[NearestMonitorWorkArea(Bounds, Areas)].Work;
                if ResizeWidth and (Width > Work.Right - Work.Left) then
                begin
                    Width := Work.Right - Work.Left;
                    if Width < Minimum.cx then
                    begin
                        Width := Minimum.cx;
                    end;
                end;
                if ResizeHeight and (Height > Work.Bottom - Work.Top) then
                begin
                    Height := Work.Bottom - Work.Top;
                    if Height < Minimum.cy then
                    begin
                        Height := Minimum.cy;
                    end;
                end;
                X := ClampPosition(Bounds.Left, Work.Left, Work.Right - Width);
                Y := ClampPosition(Bounds.Top, Work.Top, Work.Bottom - Height);
                Best.Bounds := Rect(X, Y, X + Width, Y + Height);
                Best.Found := True;
            end;
        end;
        if Best.Found then
        begin
            Bounds := Best.Bounds;
        end;
        Result := Best.Found;
    finally
        DeleteObject(Outside);
        DeleteObject(Rectangle);
        DeleteObject(Available);
    end;
end;

// Converts normal window placement between workspace and screen coordinates.
function ConvertWorkspaceBounds(Window: HWND; Bounds: TRect; ToScreen: Boolean): TRect;
var
    Current: TMonitorWorkArea;
    Areas: TMonitorWorkAreas;
    Index: Integer;
    X: Longint;
    Y: Longint;
begin
    if GetWindowLong(Window, GWL_EXSTYLE) and WS_EX_TOOLWINDOW = 0 then
    begin
        if ToScreen and ReadWindowMonitorWorkArea(Window, Current) then
        begin
            OffsetRect(Bounds, Current.Work.Left - Current.Monitor.Left,
                Current.Work.Top - Current.Monitor.Top);
            Result := Bounds;
            Exit;
        end;
        if ReadMonitorWorkAreas(Areas) = ERROR_SUCCESS then
        begin
            Index := NearestMonitorWorkArea(Bounds, Areas);
            X := Areas[Index].Work.Left - Areas[Index].Monitor.Left;
            Y := Areas[Index].Work.Top - Areas[Index].Monitor.Top;
            if not ToScreen then
            begin
                X := -X;
                Y := -Y;
            end;
            OffsetRect(Bounds, X, Y);
        end;
    end;
    Result := Bounds;
end;

// Reads the restored bounds even when the window is minimized or maximized.
function ReadNormalWindowBounds(Window: HWND; out Bounds: TRect): Boolean;
var
    Placement: TWindowPlacement;
begin
    if not IsIconic(Window) and not IsZoomed(Window) then
    begin
        Result := GetWindowRect(Window, Bounds);
        Exit;
    end;
    FillChar(Placement, SizeOf(Placement), 0);
    Placement.length := SizeOf(Placement);
    Result := GetWindowPlacement(Window, @Placement);
    if Result then
    begin
        Bounds := ConvertWorkspaceBounds(Window, Placement.rcNormalPosition, True);
    end;
end;

// Queries the native minimum and maximum tracking sizes.
function TrackingLimits(Window: HWND): TMinMaxInfo;
begin
    FillChar(Result, SizeOf(Result), 0);
    SendMessage(Window, WM_GETMINMAXINFO, 0, LPARAM(@Result));
end;

// Clamps a requested dimension to the native tracking limits.
function ConstrainDimension(Value, Minimum, Maximum: Longint): Longint;
begin
    if (Minimum > 0) and (Value < Minimum) then
    begin
        Value := Minimum;
    end;
    if (Maximum > 0) and (Value > Maximum) then
    begin
        Value := Maximum;
    end;
    Result := Value;
end;

// Finds the notification-area child of the taskbar.
function FindNotificationArea(Window: HWND; Found: LPARAM): BOOL; stdcall;
var
    ClassName: array[0..31] of Char;
begin
    Result := (GetClassName(Window, ClassName, Length(ClassName)) = 0) or (ClassName <> 'TrayNotifyWnd');
    if not Result then
    begin
        PBoolean(Found)^ := True;
    end;
end;

// Checks whether the running shell exposes a taskbar notification area.
function HasNotificationArea: Boolean;
var
    Taskbar: HWND;
begin
    Result := False;
    Taskbar := FindWindow('Shell_TrayWnd', nil);
    if Taskbar <> 0 then
    begin
        EnumChildWindows(Taskbar, @FindNotificationArea, LPARAM(@Result));
    end;
end;

// Creates a native scrollbar window in size-grip mode.
procedure TSizeGrip.CreateParams(var Params: TCreateParams);
begin
    inherited CreateParams(Params);
    CreateSubClass(Params, 'SCROLLBAR');
    Params.Style := Params.Style or SBS_SIZEGRIP or SBS_SIZEBOXBOTTOMRIGHTALIGN;
end;

// Creates or removes the native grip according to shell support.
class procedure TSizeGrip.UpdateForNotificationArea(var Grip: TSizeGrip; Parent: TWinControl);
begin
    if HasNotificationArea then
    begin
        if Grip = nil then
        begin
            Grip := TSizeGrip.Create(Parent);
            Grip.Parent := Parent;
        end;
    end
    else
    begin
        FreeAndNil(Grip);
    end;
end;

// Updates the dialog DPI and applies the bounds supplied by the system.
function UpdateDialogMetrics(Window: HWND; const Message: TMessage; var DialogDpi: Integer): Boolean;
var
    Bounds: TRect;
begin
    Result := (Message.Msg = $02E0) or (Message.Msg = WM_SETTINGCHANGE) or (Message.Msg = $031A)
        or (Message.Msg = WM_DISPLAYCHANGE);
    if Message.Msg = $02E0 then
    begin
        DialogDpi := HiWord(Message.WParam);
        if DialogDpi = 0 then
        begin
            DialogDpi := Screen.PixelsPerInch;
        end;
        if Message.LParam <> 0 then
        begin
            Bounds := PRect(Message.LParam)^;
            SetWindowPos(Window, 0, Bounds.Left, Bounds.Top, Bounds.Right - Bounds.Left,
                Bounds.Bottom - Bounds.Top, SWP_NOZORDER or SWP_NOACTIVATE);
        end;
    end;
end;

end.
