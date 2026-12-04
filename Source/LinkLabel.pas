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

unit LinkLabel;

interface

uses
    Windows, Messages, Classes, Graphics, Controls;

type
    TLinkLabel = class(TCustomControl)
    protected
        procedure Paint; override;
        procedure WMSetCursor(var Message: TWMSetCursor); message WM_SETCURSOR;
        procedure WndProc(var Message: TMessage); override;
        procedure KeyDown(var Key: Word; Shift: TShiftState); override;
        procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
        procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
        procedure WMSetFocus(var Message: TWMSetFocus); message WM_SETFOCUS;
        procedure WMKillFocus(var Message: TWMKillFocus); message WM_KILLFOCUS;
    public
        constructor Create(AOwner: TComponent); override;
    published
        property Caption;
        property Font;
        property ParentFont;
        property ParentColor;
        property TabOrder;
        property TabStop;
        property Hint;
        property ShowHint;
        property PopupMenu;
        property OnClick;
    end;

implementation

// Initializes the link's cursor and keyboard navigation.
constructor TLinkLabel.Create(AOwner: TComponent);
begin
    inherited Create(AOwner);
    ParentColor := True;
    TabStop := True;
    Cursor := crHandPoint;
end;

// Uses the system hand cursor when it is available for the link.
procedure TLinkLabel.WMSetCursor(var Message: TWMSetCursor);
var
    Hand: HCURSOR;
begin
    if Message.HitTest = HTCLIENT then
    begin
        Hand := LoadCursor(0, IDC_HAND);
        if Hand <> 0 then
        begin
            Windows.SetCursor(Hand);
            Message.Result := 1;
            Exit;
        end;
    end;
    inherited;
end;

// Draws the underlined link text and its keyboard focus rectangle.
procedure TLinkLabel.Paint;
var
    Bounds: TRect;
begin
    Canvas.Brush.Color := Color;
    Canvas.FillRect(ClientRect);
    Canvas.Font.Assign(Font);
    Canvas.Font.Color := clBlue;
    Canvas.Font.Style := Canvas.Font.Style + [fsUnderline];
    Bounds := ClientRect;
    DrawText(Canvas.Handle, PChar(Caption), Length(Caption), Bounds,
        DT_LEFT or DT_TOP or DT_SINGLELINE or DT_NOPREFIX);
    if Focused and (Perform($0129, 0, 0) and 1 = 0) then
    begin
        Canvas.DrawFocusRect(ClientRect);
    end;
end;

// Keeps Enter and Space available for activating a focused link.
procedure TLinkLabel.WndProc(var Message: TMessage);
begin
    inherited WndProc(Message);
    if (Message.Msg = WM_GETDLGCODE) and (Message.WParam in [VK_RETURN, VK_SPACE]) then
    begin
        Message.Result := Message.Result or DLGC_WANTALLKEYS;
    end;
end;

// Activates the focused link with Enter or Space.
procedure TLinkLabel.KeyDown(var Key: Word; Shift: TShiftState);
begin
    if Key in [VK_RETURN, VK_SPACE] then
    begin
        Key := 0;
        Click;
    end
    else
    begin
        inherited KeyDown(Key, Shift);
    end;
end;

// Moves keyboard focus to the link on a left-button press.
procedure TLinkLabel.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
    if Button = mbLeft then
    begin
        SetFocus;
    end;
    inherited MouseDown(Button, Shift, X, Y);
end;

// Activates the link when the middle mouse button is released.
procedure TLinkLabel.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
    inherited MouseUp(Button, Shift, X, Y);
    if Button = mbMiddle then
    begin
        Click;
    end;
end;

// Repaints the link when it receives keyboard focus.
procedure TLinkLabel.WMSetFocus(var Message: TWMSetFocus);
begin
    inherited;
    Invalidate;
end;

// Repaints the link when it loses keyboard focus.
procedure TLinkLabel.WMKillFocus(var Message: TWMKillFocus);
begin
    inherited;
    Invalidate;
end;

end.
