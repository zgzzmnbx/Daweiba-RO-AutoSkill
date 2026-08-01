#Requires AutoHotkey v2.0
#SingleInstance Force

; 显式控制按下时间，不使用 SendEvent 自带的额外延迟。
SetKeyDelay -1, -1

; RO 当前以管理员权限运行，脚本使用相同权限才能稳定发送输入。
; RO_AHK_TEST_MODE 仅用于自动启动检查，正常双击运行时不会设置。
if !A_IsAdmin && EnvGet("RO_AHK_TEST_MODE") != "1"
{
    try
        Run '*RunAs "' A_AhkPath '" /restart "' A_ScriptFullPath '"'
    catch
        MsgBox "RO 正在以管理员权限运行。请允许独立连点脚本取得管理员权限。", "大尾巴独立连点(喝药)"
    ExitApp
}

ConfigPath := A_ScriptDir "\大尾巴独立连点(喝药)-config.ini"
GameWindow := "ahk_exe game.exe"
ScriptVersion := "v0.2.0"

; ==================== 内置默认值 ====================
; 正常使用请直接在面板修改，保存后写入独立 INI 并立即生效。
FeatureEnabled := true          ; 独立连点总开关。
TriggerKey := "a"               ; 物理按一下开始，再按一次提前停止。
OutputKey := "a"                ; 实际连续发送的喝药快捷键。
DurationSeconds := 5            ; 每轮连续喝药持续时间，单位：秒。
KeyPressDurationMs := 10        ; 每次按键保持时间，单位：毫秒。
IntervalMs := 10                ; 松开到下一次按下的间隔，单位：毫秒。
BatchSize := 4                  ; 每批次数；批次后让出执行权以便及时停止。
; ===================================================

AutomationEnabled := true
BurstActive := false
TriggerHeld := false
BurstEndTick := 0
TimerResolutionActive := false
RegisteredTriggerKey := ""

LoadSettings()
ValidateSettings()
BuildGui()
SetupTrayMenu()
RegisterHotkeys()
OnExit Cleanup
SetTimer UpdateStatus, 100

MainGui.Show("w560 h470")

LoadSettings()
{
    global ConfigPath, FeatureEnabled, TriggerKey, OutputKey
    global DurationSeconds, KeyPressDurationMs, IntervalMs

    if !FileExist(ConfigPath)
    {
        WriteSettings()
        return
    }

    FeatureEnabled := IniRead(ConfigPath, "Feature", "Enabled", FeatureEnabled ? 1 : 0) != "0"
    TriggerKey := Trim(IniRead(ConfigPath, "Potion", "TriggerKey", TriggerKey))
    OutputKey := Trim(IniRead(ConfigPath, "Potion", "OutputKey", OutputKey))
    DurationSeconds := Integer(IniRead(ConfigPath, "Potion", "DurationSeconds", DurationSeconds))
    KeyPressDurationMs := Integer(IniRead(ConfigPath, "Potion", "KeyPressDurationMs", KeyPressDurationMs))
    IntervalMs := Integer(IniRead(ConfigPath, "Potion", "IntervalMs", IntervalMs))
}

WriteSettings()
{
    global ConfigPath, FeatureEnabled, TriggerKey, OutputKey
    global DurationSeconds, KeyPressDurationMs, IntervalMs

    IniWrite FeatureEnabled ? 1 : 0, ConfigPath, "Feature", "Enabled"
    IniWrite TriggerKey, ConfigPath, "Potion", "TriggerKey"
    IniWrite OutputKey, ConfigPath, "Potion", "OutputKey"
    IniWrite DurationSeconds, ConfigPath, "Potion", "DurationSeconds"
    IniWrite KeyPressDurationMs, ConfigPath, "Potion", "KeyPressDurationMs"
    IniWrite IntervalMs, ConfigPath, "Potion", "IntervalMs"
}

ValidateSettings()
{
    global TriggerKey, OutputKey, DurationSeconds
    global KeyPressDurationMs, IntervalMs, BatchSize

    ValidateValues(TriggerKey, OutputKey, DurationSeconds, KeyPressDurationMs, IntervalMs)
    if BatchSize < 1
        throw Error("批次必须是大于0的整数。")
}

ValidateValues(NewTrigger, NewOutput, NewDuration, NewPress, NewInterval)
{
    if Trim(NewTrigger) = "" || Trim(NewOutput) = ""
        throw Error("触发键和输出键不能为空。")
    for Value in [NewDuration, NewPress, NewInterval]
    {
        if !IsInteger(Value) || Value < 1
            throw Error("持续时间、按住时间和间隔必须是大于0的整数。")
    }
}

BuildGui()
{
    global MainGui, FeatureCheckbox, TriggerEdit, OutputEdit
    global DurationEdit, PressEdit, IntervalEdit
    global SaveButton, PauseButton, RuntimeStatusText, FeatureStatusText
    global FeatureEnabled, TriggerKey, OutputKey, DurationSeconds
    global KeyPressDurationMs, IntervalMs, ScriptVersion

    MainGui := Gui("+MinSize560x470", "大尾巴独立连点(喝药) " ScriptVersion)
    MainGui.BackColor := "F4F6F8"
    MainGui.SetFont("s10", "Microsoft YaHei UI")

    MainGui.SetFont("s16 w700 c1F2937")
    MainGui.AddText("x20 y14 w420", "大尾巴独立连点(喝药)")
    MainGui.SetFont("s10 w700 c175CD3")
    MainGui.AddText("x455 y20 w80 Right", ScriptVersion)
    MainGui.SetFont("s9 w400 c667085")
    MainGui.AddText("x20 y48 w520", "独立进程运行；按一下触发5秒连点，再按一次提前停止。")

    MainGui.SetFont("s11 w700 c1F2937")
    MainGui.AddGroupBox("x15 y78 w530 h265", "按一下触发：连续喝药")
    MainGui.SetFont("s9 w600 c175CD3")
    FeatureCheckbox := MainGui.AddCheckbox("x390 y78 w145 " (FeatureEnabled ? "Checked" : ""), "启用独立连点")
    MainGui.SetFont("s9 w400 c344054")
    AddField("触发键", "按一下开始，再按一次停止", 110, &TriggerEdit, TriggerKey)
    AddField("输出键", "实际连续发送的喝药键", 150, &OutputEdit, OutputKey)
    AddField("持续时间（秒）", "到期后自动停止", 190, &DurationEdit, DurationSeconds, true)
    AddField("按住时间（ms）", "每次按键保持时间", 230, &PressEdit, KeyPressDurationMs, true)
    AddField("按键间隔（ms）", "松开到下一次按下", 270, &IntervalEdit, IntervalMs, true)
    MainGui.SetFont("s8 c667085")
    MainGui.AddText("x35 y313 w485", "默认10 + 10 ms，理论请求约50次/秒；实际喝药速度受游戏冷却限制。")

    MainGui.SetFont("s9 w600 cFFFFFF")
    SaveButton := MainGui.AddButton("x20 y365 w200 h34 Background2563EB", "保存参数并立即生效")
    PauseButton := MainGui.AddButton("x230 y365 w95 h34", "暂停全部")
    HideButton := MainGui.AddButton("x335 y365 w95 h34", "隐藏面板")
    ExitButton := MainGui.AddButton("x440 y365 w100 h34", "退出脚本")

    MainGui.SetFont("s9 w400 c344054")
    MainGui.AddText("x20 y425 w42 h25", "状态：")
    RuntimeStatusText := MainGui.AddText("x62 y425 w180 h25", "待命")
    FeatureStatusText := MainGui.AddText("x285 y425 w180 h25", "独立连点：开")

    SaveButton.OnEvent("Click", SaveAndApply)
    FeatureCheckbox.OnEvent("Click", ApplyFeatureSwitch)
    PauseButton.OnEvent("Click", TogglePause)
    HideButton.OnEvent("Click", HidePanel)
    ExitButton.OnEvent("Click", ExitScript)
    MainGui.OnEvent("Close", HidePanel)
    MainGui.OnEvent("Escape", HidePanel)
}

AddField(Label, Hint, Y, &ControlVar, Value, NumberOnly := false)
{
    global MainGui
    MainGui.AddText("x35 y" Y + 4 " w135", Label)
    ControlVar := MainGui.AddEdit("x180 y" Y " w120 " (NumberOnly ? "Number" : ""), Value)
    MainGui.SetFont("s8 c667085")
    MainGui.AddText("x320 y" Y + 4 " w200", Hint)
    MainGui.SetFont("s9 c344054")
}

SaveAndApply(*)
{
    global TriggerEdit, OutputEdit, DurationEdit, PressEdit, IntervalEdit
    global TriggerKey, OutputKey, DurationSeconds, KeyPressDurationMs, IntervalMs

    try
    {
        NewTrigger := Trim(TriggerEdit.Value)
        NewOutput := Trim(OutputEdit.Value)
        NewDuration := ReadPositiveInteger(DurationEdit, "持续时间")
        NewPress := ReadPositiveInteger(PressEdit, "按住时间")
        NewInterval := ReadPositiveInteger(IntervalEdit, "按键间隔")
        ValidateValues(NewTrigger, NewOutput, NewDuration, NewPress, NewInterval)
    }
    catch Error as Err
    {
        MsgBox Err.Message, "配置未保存", "Icon!"
        return
    }

    StopPotionBurst()
    UnregisterHotkeys()
    TriggerKey := NewTrigger
    OutputKey := NewOutput
    DurationSeconds := NewDuration
    KeyPressDurationMs := NewPress
    IntervalMs := NewInterval

    try
    {
        RegisterHotkeys()
        WriteSettings()
        UpdateStatus()
        MsgBox "配置已保存，并且已经立即生效。", "大尾巴独立连点(喝药)"
    }
    catch Error as Err
        MsgBox "热键注册失败：`n" Err.Message, "配置错误", "Iconx"
}

ApplyFeatureSwitch(*)
{
    global FeatureCheckbox, FeatureEnabled

    NewEnabled := FeatureCheckbox.Value = 1
    if FeatureEnabled && !NewEnabled
        StopPotionBurst()
    UnregisterHotkeys()
    FeatureEnabled := NewEnabled

    try
    {
        RegisterHotkeys()
        WriteSettings()
        UpdateStatus()
    }
    catch Error as Err
        MsgBox "功能开关应用失败：`n" Err.Message, "配置错误", "Iconx"
}

ReadPositiveInteger(Control, Name)
{
    RawValue := Trim(Control.Value)
    if !RegExMatch(RawValue, "^\d+$") || Integer(RawValue) < 1
        throw Error(Name "必须是大于0的整数。")
    return Integer(RawValue)
}

RegisterHotkeys()
{
    global GameWindow, TriggerKey, FeatureEnabled, RegisteredTriggerKey

    HotIfWinActive GameWindow
    if FeatureEnabled
    {
        ; $ 前缀确保脚本发送的按键不会反向触发本热键。
        Hotkey "$" TriggerKey, TogglePotionBurst, "On"
        Hotkey "$" TriggerKey " up", ReleaseTrigger, "On"
        RegisteredTriggerKey := TriggerKey
    }
    HotIf()
}

UnregisterHotkeys()
{
    global GameWindow, RegisteredTriggerKey

    HotIfWinActive GameWindow
    if RegisteredTriggerKey != ""
    {
        try Hotkey "$" RegisteredTriggerKey, "Off"
        try Hotkey "$" RegisteredTriggerKey " up", "Off"
    }
    HotIf()
    RegisteredTriggerKey := ""
}

TogglePotionBurst(*)
{
    global AutomationEnabled, FeatureEnabled, TriggerHeld, BurstActive

    if TriggerHeld
        return
    TriggerHeld := true
    if !AutomationEnabled || !FeatureEnabled
        return

    if BurstActive
        StopPotionBurst()
    else
        StartPotionBurst()
}

ReleaseTrigger(*)
{
    global TriggerHeld
    TriggerHeld := false
}

StartPotionBurst()
{
    global GameWindow, DurationSeconds, BurstActive, BurstEndTick
    global TimerResolutionActive

    if !WinActive(GameWindow)
        return

    BurstActive := true
    BurstEndTick := A_TickCount + DurationSeconds * 1000
    DllCall("Winmm\timeBeginPeriod", "UInt", 1)
    TimerResolutionActive := true
    SetTimer RunPotionBatch, -1
    UpdateStatus()
}

RunPotionBatch()
{
    global AutomationEnabled, FeatureEnabled, GameWindow
    global BurstActive, BurstEndTick, BatchSize
    global OutputKey, KeyPressDurationMs, IntervalMs

    if !AutomationEnabled || !FeatureEnabled || !BurstActive
        return
    if A_TickCount >= BurstEndTick || !WinActive(GameWindow)
    {
        StopPotionBurst()
        return
    }

    Loop BatchSize
    {
        if !AutomationEnabled || !FeatureEnabled || !BurstActive
            || A_TickCount >= BurstEndTick || !WinActive(GameWindow)
            break

        SendEvent "{" OutputKey " down}"
        DllCall("Sleep", "UInt", KeyPressDurationMs)
        SendEvent "{" OutputKey " up}"
        DllCall("Sleep", "UInt", IntervalMs)
    }

    if !AutomationEnabled || !FeatureEnabled || !BurstActive
        StopPotionBurst()
    else if A_TickCount >= BurstEndTick || !WinActive(GameWindow)
        StopPotionBurst()
    else
        SetTimer RunPotionBatch, -1
}

StopPotionBurst()
{
    global BurstActive, OutputKey, TimerResolutionActive

    BurstActive := false
    SetTimer RunPotionBatch, 0
    SendEvent "{" OutputKey " up}"
    if TimerResolutionActive
    {
        DllCall("Winmm\timeEndPeriod", "UInt", 1)
        TimerResolutionActive := false
    }
    UpdateStatus()
}

TogglePause(*)
{
    global AutomationEnabled, PauseButton
    AutomationEnabled := !AutomationEnabled
    StopPotionBurst()
    PauseButton.Text := AutomationEnabled ? "暂停全部" : "启用全部"
    UpdateStatus()
}

UpdateStatus(*)
{
    global RuntimeStatusText, FeatureStatusText
    global AutomationEnabled, FeatureEnabled, BurstActive, BurstEndTick

    if !AutomationEnabled
        SetStatusControl(RuntimeStatusText, "已暂停", "D92D20")
    else if BurstActive
        SetStatusControl(RuntimeStatusText, "运行中：" Max(0, Ceil((BurstEndTick - A_TickCount) / 1000)) "秒", "039855")
    else
        SetStatusControl(RuntimeStatusText, "待命", "667085")

    if FeatureEnabled
        SetStatusControl(FeatureStatusText, "独立连点：开", "175CD3")
    else
        SetStatusControl(FeatureStatusText, "独立连点：关", "98A2B3")
}

SetStatusControl(Control, Text, Color)
{
    Control.Text := Text
    Control.SetFont("c" Color)
}

SetupTrayMenu()
{
    A_TrayMenu.Delete()
    A_TrayMenu.Add("显示控制面板`tF10", ShowPanel)
    A_TrayMenu.Add("暂停/启用全部", TogglePause)
    A_TrayMenu.Add()
    A_TrayMenu.Add("退出`tF12", ExitScript)
    A_TrayMenu.Default := "显示控制面板`tF10"
    A_TrayMenu.ClickCount := 1
    A_IconTip := "大尾巴独立连点(喝药)"
}

ShowPanel(*)
{
    global MainGui
    MainGui.Show("w560 h470")
    WinActivate MainGui.Hwnd
}

HidePanel(*)
{
    global MainGui
    MainGui.Hide()
}

Cleanup(*)
{
    StopPotionBurst()
}

ExitScript(*)
{
    StopPotionBurst()
    ExitApp
}

F10::ShowPanel()
F12::ExitScript()
