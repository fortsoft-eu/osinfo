object AboutForm: TAboutForm
    Left = 192
    Top = 107
    BorderIcons = [biSystemMenu]
    BorderStyle = bsSingle
    Caption = 'About'
    ClientHeight = 431
    ClientWidth = 538
    Color = clBtnFace
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -11
    Font.Name = 'MS Sans Serif'
    Font.Style = []
    Position = poDefaultPosOnly
    OnCreate = FormCreate
    OnResize = FormResize
    PixelsPerInch = 96
    TextHeight = 13
    object ProductIcon: TImage
        Left = 12
        Top = 13
        Width = 32
        Height = 32
    end
    object ProductLabel: TLabel
        Left = 56
        Top = 7
        Width = 470
        Height = 78
        AutoSize = False
        ShowAccelChar = False
        WordWrap = True
        PopupMenu = ProductMenu
    end
    object WebsiteLabel: TLabel
        Left = 56
        Top = 95
        Width = 44
        Height = 13
        AutoSize = False
        Caption = 'Website:'
        PopupMenu = ProductMenu
    end
    object LinkLabel: TStaticText
        Left = 106
        Top = 95
        Width = 151
        Height = 13
        ParentColor = True
        ShowHint = True
        TabOrder = 0
        TabStop = True
        PopupMenu = WebsiteMenu
        OnClick = OpenWebsiteClick
    end
    object LicenseMemo: TMemo
        Left = 12
        Top = 118
        Width = 514
        Height = 267
        Anchors = [akLeft, akTop, akRight, akBottom]
        Font.Charset = ANSI_CHARSET
        Font.Color = clWindowText
        Font.Height = -11
        Font.Name = 'Consolas'
        Font.Style = []
        HideSelection = False
        ParentFont = False
        Color = clBtnFace
        ReadOnly = True
        ScrollBars = ssBoth
        TabOrder = 1
        WordWrap = False
    end
    object CloseButton: TButton
        Left = 451
        Top = 395
        Width = 75
        Height = 23
        Anchors = [akRight, akBottom]
        Cancel = True
        Caption = '&Close'
        Default = True
        TabOrder = 2
        OnClick = CloseButtonClick
    end
    object ProductMenu: TPopupMenu
        object CopyProductItem: TMenuItem
            Caption = 'Copy &information'
            OnClick = CopyInformationClick
        end
    end
    object WebsiteMenu: TPopupMenu
        object OpenWebsiteItem: TMenuItem
            Caption = '&Open in default browser'
            OnClick = OpenWebsiteClick
        end
        object WebsiteSeparatorItem: TMenuItem
            Caption = '-'
        end
        object CopyWebsiteItem: TMenuItem
            Caption = 'Copy &URL'
            OnClick = CopyWebsiteClick
        end
        object InformationSeparatorItem: TMenuItem
            Caption = '-'
        end
        object CopyInformationItem: TMenuItem
            Caption = 'Copy &information'
            OnClick = CopyInformationClick
        end
    end
end
