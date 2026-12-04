object FindForm: TFindForm
    Left = 192
    Top = 107
    BorderIcons = [biSystemMenu, biMinimize]
    BorderStyle = bsSizeable
    Caption = 'Melmek - Find'
    ClientHeight = 116
    ClientWidth = 440
    Color = clBtnFace
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -11
    Font.Name = 'MS Sans Serif'
    Font.Style = []
    Position = poDesigned
    OnCreate = FormCreate
    OnResize = FormResize
    PixelsPerInch = 96
    TextHeight = 13
    object FindLabel: TLabel
        Left = 10
        Top = 14
        Width = 59
        Height = 13
        AutoSize = False
        Caption = '&Find what:'
        FocusControl = QueryCombo
    end
    object QueryCombo: TComboBox
        Left = 75
        Top = 10
        Width = 274
        Height = 21
        TabOrder = 0
        OnChange = QueryChanged
        OnSelect = QuerySelected
    end
    object MatchCaseCheck: TCheckBox
        Left = 10
        Top = 40
        Width = 157
        Height = 17
        Caption = 'Match &case'
        TabOrder = 1
    end
    object BackwardCheck: TCheckBox
        Left = 10
        Top = 61
        Width = 157
        Height = 17
        Caption = 'Search &backward'
        TabOrder = 2
    end
    object WholeWordsCheck: TCheckBox
        Left = 10
        Top = 82
        Width = 157
        Height = 17
        Caption = 'Match &whole word only'
        TabOrder = 3
    end
    object StartsWithCheck: TCheckBox
        Left = 174
        Top = 40
        Width = 157
        Height = 17
        Caption = 'Be&ginning of line'
        TabOrder = 4
    end
    object EndsWithCheck: TCheckBox
        Left = 174
        Top = 61
        Width = 157
        Height = 17
        Caption = '&End of line'
        TabOrder = 5
    end
    object RegexCheck: TCheckBox
        Left = 174
        Top = 82
        Width = 157
        Height = 17
        Caption = '&Regular expression'
        TabOrder = 6
        OnClick = RegexChanged
    end
    object NextButton: TButton
        Left = 355
        Top = 9
        Width = 75
        Height = 23
        Caption = 'Find &Next'
        Default = True
        Enabled = False
        TabOrder = 7
        OnClick = NextButtonClick
    end
    object CloseButton: TButton
        Left = 355
        Top = 81
        Width = 75
        Height = 23
        Cancel = True
        Caption = '&Close'
        TabOrder = 8
        OnClick = CloseButtonClick
    end
end
