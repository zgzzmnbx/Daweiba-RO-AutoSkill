#Requires AutoHotkey v2.0
#SingleInstance Force

; 关闭 SendEvent 自带的额外按键/鼠标延迟，实际保持时间完全由面板参数控制。
SetKeyDelay -1, -1
SetMouseDelay -1

; RO 当前以管理员权限运行，脚本必须使用相同权限才能发送输入。
; RO_AHK_TEST_MODE 仅用于自动语法检查，正常双击运行时不会设置。
if !A_IsAdmin && EnvGet("RO_AHK_TEST_MODE") != "1"
{
    try
        Run '*RunAs "' A_AhkPath '" /restart "' A_ScriptFullPath '"'
    catch
        MsgBox "RO 正在以管理员权限运行。请允许控制面板取得管理员权限。", "大尾巴 RO技能自动释放"
    ExitApp
}

ConfigPath := A_ScriptDir "\大尾巴RO技能自动释放-config.ini"
GameWindow := "ahk_exe game.exe"
ScriptVersion := "v0.7.0"       ; 显示在窗口标题和面板右上角的脚本版本号。

; ==================== 内置默认值 ====================
; 正常使用时请直接在面板中修改；保存后写入 INI 并立即生效。
MainFeatureEnabled := true      ; 主技能功能总开关。
BuffFeatureEnabled := true      ; 一键 Buff 功能总开关。

TriggerKey := "d"               ; 按住后启动 E 和鼠标左键循环。
SkillKey := "e"                 ; 需要后接鼠标左键的主技能键。
KeyPressDurationMs := 5          ; 主技能键每次保持按下的时间。
SkillReadyDelayMs := 5           ; E 到鼠标左键的间隔。
MousePressDurationMs := 5        ; 鼠标左键保持按下的时间。
CycleDelayMs := 5                ; 左键结束后到下一轮 E 的等待时间；四项合计20ms。

BuffTriggerKey := "1"           ; 物理按一下这个键，启动一键 Buff。
BuffSequenceKeys := ["2", "3", "4", "5"] ; Buff 按键释放顺序。
BuffIntervalMs := 200            ; Buff 序列中相邻按键的间隔。
; ===================================================

AutomationEnabled := true
SkillActive := false
MainTimerResolutionActive := false
BuffActive := false
BuffTriggerHeld := false
BuffSequenceIndex := 1
LeftButtonHeld := false
RegisteredTriggerKey := ""
RegisteredBuffTriggerKey := ""

LoadSettings()
ValidateSettings()
BuildGui()
SetupTrayMenu()
RegisterDynamicHotkeys()
SetTimer UpdateStatus, 250

MainGui.Show("w610 h605")

LoadSettings()
{
    global MainFeatureEnabled, BuffFeatureEnabled
    global ConfigPath, TriggerKey, SkillKey
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs
    global BuffTriggerKey, BuffSequenceKeys, BuffIntervalMs

    if !FileExist(ConfigPath)
    {
        WriteSettings()
        return
    }

    MainFeatureEnabled := IniRead(ConfigPath, "Features", "MainEnabled", MainFeatureEnabled ? 1 : 0) != "0"
    BuffFeatureEnabled := IniRead(ConfigPath, "Features", "BuffEnabled", BuffFeatureEnabled ? 1 : 0) != "0"

    TriggerKey := Trim(IniRead(ConfigPath, "Main", "TriggerKey", TriggerKey))
    SkillKey := Trim(IniRead(ConfigPath, "Main", "SkillKey", SkillKey))
    KeyPressDurationMs := Integer(IniRead(ConfigPath, "Main", "KeyPressDurationMs", KeyPressDurationMs))
    SkillReadyDelayMs := Integer(IniRead(ConfigPath, "Main", "SkillReadyDelayMs", SkillReadyDelayMs))
    MousePressDurationMs := Integer(IniRead(ConfigPath, "Main", "MousePressDurationMs", MousePressDurationMs))
    CycleDelayMs := Integer(IniRead(ConfigPath, "Main", "CycleDelayMs", CycleDelayMs))

    BuffTriggerKey := Trim(IniRead(ConfigPath, "Buff", "TriggerKey", BuffTriggerKey))
    BuffSequenceKeys := ParseKeyList(IniRead(ConfigPath, "Buff", "SequenceKeys", KeysToCsv(BuffSequenceKeys)))
    BuffIntervalMs := Integer(IniRead(ConfigPath, "Buff", "IntervalMs", BuffIntervalMs))
    RemoveLegacySettings()
}

WriteSettings()
{
    global MainFeatureEnabled, BuffFeatureEnabled
    global ConfigPath, TriggerKey, SkillKey
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs
    global BuffTriggerKey, BuffSequenceKeys, BuffIntervalMs

    RemoveLegacySettings()
    IniWrite MainFeatureEnabled ? 1 : 0, ConfigPath, "Features", "MainEnabled"
    IniWrite BuffFeatureEnabled ? 1 : 0, ConfigPath, "Features", "BuffEnabled"

    IniWrite TriggerKey, ConfigPath, "Main", "TriggerKey"
    IniWrite SkillKey, ConfigPath, "Main", "SkillKey"
    IniWrite KeyPressDurationMs, ConfigPath, "Main", "KeyPressDurationMs"
    IniWrite SkillReadyDelayMs, ConfigPath, "Main", "SkillReadyDelayMs"
    IniWrite MousePressDurationMs, ConfigPath, "Main", "MousePressDurationMs"
    IniWrite CycleDelayMs, ConfigPath, "Main", "CycleDelayMs"

    IniWrite BuffTriggerKey, ConfigPath, "Buff", "TriggerKey"
    IniWrite KeysToCsv(BuffSequenceKeys), ConfigPath, "Buff", "SequenceKeys"
    IniWrite BuffIntervalMs, ConfigPath, "Buff", "IntervalMs"
}

ValidateSettings()
{
    global TriggerKey, SkillKey, BuffTriggerKey, BuffSequenceKeys
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs, BuffIntervalMs

    for KeyName in [TriggerKey, SkillKey, BuffTriggerKey]
    {
        if KeyName = ""
            throw Error("按键名称不能为空。")
    }

    if StrLower(TriggerKey) = StrLower(BuffTriggerKey)
        throw Error("主技能和一键 Buff 的触发键不能相同。")

    if BuffSequenceKeys.Length < 1
        throw Error("Buff 按键序列至少需要一个按键。")
    for KeyName in BuffSequenceKeys
    {
        if KeyName = ""
            throw Error("Buff 按键序列不能包含空项。")
    }

    for Value in [KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs,
        CycleDelayMs, BuffIntervalMs]
    {
        if Value < 1
            throw Error("所有时间参数必须是大于0的整数。")
    }
}

RemoveLegacySettings()
{
    global ConfigPath
    if !FileExist(ConfigPath)
        return

    ; 清理旧版主面板的辅助键和限时高速连按配置，避免残留字段继续造成误解。
    try IniDelete ConfigPath, "Features", "BurstEnabled"
    try IniDelete ConfigPath, "Main", "AuxiliaryEnabled"
    try IniDelete ConfigPath, "Main", "AuxiliaryKey"
    try IniDelete ConfigPath, "Main", "AuxiliaryIntervalMs"
    try IniDelete ConfigPath, "Burst"
}

ParseKeyList(Text)
{
    Normalized := StrReplace(Trim(Text), "，", ",")
    if Normalized = ""
        throw Error("Buff 按键序列不能为空。")

    Keys := []
    for Part in StrSplit(Normalized, ",")
    {
        KeyName := Trim(Part)
        if KeyName = ""
            throw Error("Buff 按键序列不能包含空项；请用英文逗号分隔。")
        Keys.Push(KeyName)
    }
    return Keys
}

KeysToCsv(Keys)
{
    Result := ""
    for Index, KeyName in Keys
        Result .= (Index > 1 ? "," : "") KeyName
    return Result
}

KeyListsEqual(LeftKeys, RightKeys)
{
    if LeftKeys.Length != RightKeys.Length
        return false
    for Index, KeyName in LeftKeys
    {
        if KeyName != RightKeys[Index]
            return false
    }
    return true
}

BuildGui()
{
    global MainGui, TriggerEdit, SkillEdit
    global KeyPressEdit, SkillReadyEdit, MousePressEdit, CycleDelayEdit
    global BuffTriggerEdit, BuffSequenceEdit, BuffIntervalEdit
    global MainFeatureCheckbox, BuffFeatureCheckbox
    global PauseButton, RuntimeStatusText, MainStatusText, BuffStatusText
    global MainFeatureEnabled, BuffFeatureEnabled
    global TriggerKey, SkillKey
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs
    global BuffTriggerKey, BuffSequenceKeys, BuffIntervalMs
    global ScriptVersion

    MainGui := Gui("+MinSize610x605", "大尾巴 RO技能自动释放 " ScriptVersion)
    MainGui.BackColor := "F4F6F8"
    MainGui.SetFont("s10", "Microsoft YaHei UI")

    MainGui.SetFont("s16 w700 c1F2937")
    MainGui.AddText("x20 y14 w460", "大尾巴 RO技能自动释放")
    MainGui.SetFont("s10 w700 c175CD3")
    MainGui.AddText("x500 y20 w90 Right", ScriptVersion)
    MainGui.SetFont("s9 w400 c667085")
    MainGui.AddText("x20 y48 w570", "主技能和一键 Buff 可独立开关；参数保存后立即生效，关闭面板时脚本继续运行。")

    MainGui.SetFont("s11 w700 c1F2937")
    MainGui.AddGroupBox("x15 y78 w580 h255", "按住触发：主技能 + 鼠标")
    MainGui.SetFont("s9 w600 c175CD3")
    MainFeatureCheckbox := MainGui.AddCheckbox("x445 y78 w135 " (MainFeatureEnabled ? "Checked" : ""), "启用主技能")
    MainGui.SetFont("s9 w400 c344054")
    AddField("触发键", "按住该键启动主技能循环", 108, &TriggerEdit, TriggerKey)
    AddField("主技能键", "先按此键，再单击鼠标左键", 143, &SkillEdit, SkillKey)
    AddField("按键保持时间（ms）", "主技能键的按住时间", 178, &KeyPressEdit, KeyPressDurationMs)
    AddField("技能准备间隔（ms）", "主技能键到鼠标左键", 213, &SkillReadyEdit, SkillReadyDelayMs)
    AddField("左键保持时间（ms）", "鼠标左键按住时间", 248, &MousePressEdit, MousePressDurationMs)
    AddField("下一轮等待（ms）", "左键结束到下一轮主技能键", 283, &CycleDelayEdit, CycleDelayMs)
    MainGui.SetFont("s8 c667085")
    MainGui.AddText("x35 y318 w540", "速度参考：四项时间合计不超过 142 ms，理论上可达到每秒 7 轮；当前内置合计 20 ms。")

    MainGui.SetFont("s11 w700 c1F2937")
    MainGui.AddGroupBox("x15 y355 w580 h145", "一键 Buff")
    MainGui.SetFont("s9 w600 c175CD3")
    BuffFeatureCheckbox := MainGui.AddCheckbox("x445 y355 w135 " (BuffFeatureEnabled ? "Checked" : ""), "启用一键 Buff")
    MainGui.SetFont("s9 w400 c344054")
    MainGui.AddText("x35 y386 w105", "触发键")
    BuffTriggerEdit := MainGui.AddEdit("x145 y381 w115", BuffTriggerKey)
    MainGui.AddText("x300 y386 w135", "按键间隔（ms）")
    BuffIntervalEdit := MainGui.AddEdit("x440 y381 w115 Number", BuffIntervalMs)
    MainGui.AddText("x35 y421 w105", "Buff 按键顺序")
    BuffSequenceEdit := MainGui.AddEdit("x145 y416 w410", KeysToCsv(BuffSequenceKeys))
    MainGui.SetFont("s8 c667085")
    MainGui.AddText("x145 y451 w410", "使用英文逗号分隔，例如：2,3,4,5。按一下触发键后依次释放。")

    MainGui.SetFont("s9 w600 cFFFFFF")
    SaveButton := MainGui.AddButton("x20 y520 w195 h34 Background2563EB", "保存参数并立即生效")
    PauseButton := MainGui.AddButton("x225 y520 w115 h34", "暂停全部")
    HideButton := MainGui.AddButton("x350 y520 w105 h34", "隐藏面板")
    ExitButton := MainGui.AddButton("x465 y520 w125 h34", "退出脚本")
    ; 状态栏拆成独立控件，便于为不同运行状态分别着色。
    MainGui.SetFont("s9 w400 c344054")
    MainGui.AddText("x20 y570 w42 h25", "状态：")
    RuntimeStatusText := MainGui.AddText("x62 y570 w78 h25", "待命")
    MainStatusText := MainGui.AddText("x145 y570 w130 h25", "主技能：开")
    BuffStatusText := MainGui.AddText("x300 y570 w150 h25", "Buff：开")

    SaveButton.OnEvent("Click", SaveAndApply)
    MainFeatureCheckbox.OnEvent("Click", ApplyFeatureSwitches)
    BuffFeatureCheckbox.OnEvent("Click", ApplyFeatureSwitches)
    PauseButton.OnEvent("Click", TogglePause)
    HideButton.OnEvent("Click", HidePanel)
    ExitButton.OnEvent("Click", ExitScript)
    MainGui.OnEvent("Close", HidePanel)
    MainGui.OnEvent("Escape", HidePanel)
}

AddField(Label, Hint, Y, &ControlVar, Value)
{
    global MainGui
    MainGui.AddText("x35 y" Y + 4 " w175", Label)
    ControlVar := MainGui.AddEdit("x215 y" Y " w125", Value)
    MainGui.SetFont("s8 c667085")
    MainGui.AddText("x355 y" Y + 4 " w195", Hint)
    MainGui.SetFont("s9 c344054")
}

SaveAndApply(*)
{
    global MainFeatureCheckbox, BuffFeatureCheckbox
    global TriggerEdit, SkillEdit
    global KeyPressEdit, SkillReadyEdit, MousePressEdit, CycleDelayEdit
    global BuffTriggerEdit, BuffSequenceEdit, BuffIntervalEdit
    global MainFeatureEnabled, BuffFeatureEnabled
    global TriggerKey, SkillKey
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs
    global BuffTriggerKey, BuffSequenceKeys, BuffIntervalMs

    try
    {
        NewTriggerKey := Trim(TriggerEdit.Value)
        NewSkillKey := Trim(SkillEdit.Value)
        NewKeyPress := ReadPositiveInteger(KeyPressEdit, "按键保持时间")
        NewSkillReady := ReadPositiveInteger(SkillReadyEdit, "技能准备间隔")
        NewMousePress := ReadPositiveInteger(MousePressEdit, "左键保持时间")
        NewCycleDelay := ReadPositiveInteger(CycleDelayEdit, "下一轮等待")
        NewBuffTrigger := Trim(BuffTriggerEdit.Value)
        NewBuffSequence := ParseKeyList(BuffSequenceEdit.Value)
        NewBuffInterval := ReadPositiveInteger(BuffIntervalEdit, "Buff 按键间隔")

        if NewTriggerKey = "" || NewSkillKey = ""
            throw Error("主循环的两个按键名称不能为空。")
        if NewBuffTrigger = ""
            throw Error("一键 Buff 的触发键不能为空。")
        if StrLower(NewTriggerKey) = StrLower(NewBuffTrigger)
            throw Error("主技能和一键 Buff 的触发键不能相同。")
    }
    catch Error as Err
    {
        MsgBox Err.Message, "配置未保存", "Icon!"
        return
    }

    NewMainEnabled := MainFeatureCheckbox.Value = 1
    NewBuffEnabled := BuffFeatureCheckbox.Value = 1

    MainChanged := NewMainEnabled != MainFeatureEnabled
        || NewTriggerKey != TriggerKey || NewSkillKey != SkillKey
        || NewKeyPress != KeyPressDurationMs || NewSkillReady != SkillReadyDelayMs
        || NewMousePress != MousePressDurationMs || NewCycleDelay != CycleDelayMs
    BuffChanged := NewBuffEnabled != BuffFeatureEnabled
        || NewBuffTrigger != BuffTriggerKey || !KeyListsEqual(NewBuffSequence, BuffSequenceKeys)
        || NewBuffInterval != BuffIntervalMs

    ; 只停止参数发生变化的功能，其他功能继续运行。
    if MainChanged
        StopAutomation()
    if BuffChanged
        StopBuff()
    UnregisterDynamicHotkeys()

    MainFeatureEnabled := NewMainEnabled
    BuffFeatureEnabled := NewBuffEnabled
    TriggerKey := NewTriggerKey
    SkillKey := NewSkillKey
    KeyPressDurationMs := NewKeyPress
    SkillReadyDelayMs := NewSkillReady
    MousePressDurationMs := NewMousePress
    CycleDelayMs := NewCycleDelay
    BuffTriggerKey := NewBuffTrigger
    BuffSequenceKeys := NewBuffSequence
    BuffIntervalMs := NewBuffInterval

    try
    {
        ValidateSettings()
        RegisterDynamicHotkeys()
        WriteSettings()
        UpdateStatus()
        MsgBox "配置已保存，并且已经立即生效。", "大尾巴 RO技能自动释放"
    }
    catch Error as Err
        MsgBox "热键注册失败：`n" Err.Message, "配置错误", "Iconx"
}

ApplyFeatureSwitches(*)
{
    global MainFeatureCheckbox, BuffFeatureCheckbox
    global MainFeatureEnabled, BuffFeatureEnabled

    NewMainEnabled := MainFeatureCheckbox.Value = 1
    NewBuffEnabled := BuffFeatureCheckbox.Value = 1

    ; 关闭哪一项只停止哪一项，不干扰另一项。
    if MainFeatureEnabled && !NewMainEnabled
        StopAutomation()
    if BuffFeatureEnabled && !NewBuffEnabled
        StopBuff()
    UnregisterDynamicHotkeys()

    MainFeatureEnabled := NewMainEnabled
    BuffFeatureEnabled := NewBuffEnabled

    try
    {
        RegisterDynamicHotkeys()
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

SetupTrayMenu()
{
    A_TrayMenu.Delete()
    A_TrayMenu.Add("显示控制面板`tF10", ShowPanel)
    A_TrayMenu.Add("暂停/启用全部", TogglePause)
    A_TrayMenu.Add()
    A_TrayMenu.Add("退出`tF12", ExitScript)
    A_TrayMenu.Default := "显示控制面板`tF10"
    A_TrayMenu.ClickCount := 1
    A_IconTip := "大尾巴 RO技能自动释放"
}

RegisterDynamicHotkeys()
{
    global GameWindow, TriggerKey, BuffTriggerKey
    global MainFeatureEnabled, BuffFeatureEnabled
    global RegisteredTriggerKey, RegisteredBuffTriggerKey

    HotIfWinActive GameWindow
    if MainFeatureEnabled
    {
        ; 旧热键可能已被 UnregisterDynamicHotkeys 设为 Off；重新绑定时必须显式 On。
        Hotkey "$" TriggerKey, StartAutomation, "On"
        Hotkey "$" TriggerKey " up", StopAutomation, "On"
        RegisteredTriggerKey := TriggerKey
    }
    if BuffFeatureEnabled
    {
        Hotkey "$" BuffTriggerKey, StartBuff, "On"
        Hotkey "$" BuffTriggerKey " up", ReleaseBuffTrigger, "On"
        RegisteredBuffTriggerKey := BuffTriggerKey
    }
    HotIf()
}

UnregisterDynamicHotkeys()
{
    global GameWindow, RegisteredTriggerKey, RegisteredBuffTriggerKey

    HotIfWinActive GameWindow
    if RegisteredTriggerKey != ""
    {
        try Hotkey "$" RegisteredTriggerKey, "Off"
        try Hotkey "$" RegisteredTriggerKey " up", "Off"
    }
    if RegisteredBuffTriggerKey != ""
    {
        try Hotkey "$" RegisteredBuffTriggerKey, "Off"
        try Hotkey "$" RegisteredBuffTriggerKey " up", "Off"
    }
    HotIf()
    RegisteredTriggerKey := ""
    RegisteredBuffTriggerKey := ""
}

StartAutomation(*)
{
    global AutomationEnabled, MainFeatureEnabled
    global SkillActive

    if !AutomationEnabled || !MainFeatureEnabled || SkillActive
        return

    BeginMainTimerResolution()
    SkillActive := true
    CastSkill()
}

CastSkill()
{
    global AutomationEnabled, MainFeatureEnabled, SkillActive, TriggerKey, SkillKey, GameWindow
    global SkillReadyDelayMs, MousePressDurationMs, CycleDelayMs, LeftButtonHeld
    global KeyPressDurationMs

    if !AutomationEnabled || !MainFeatureEnabled || !SkillActive || !GetKeyState(TriggerKey, "P") || !WinActive(GameWindow)
    {
        StopSkill()
        return
    }

    SendConfiguredKey SkillKey, KeyPressDurationMs
    DllCall("Sleep", "UInt", SkillReadyDelayMs)

    if !SkillActive || !GetKeyState(TriggerKey, "P") || !WinActive(GameWindow)
    {
        StopSkill()
        return
    }

    SendEvent "{LButton down}"
    LeftButtonHeld := true
    DllCall("Sleep", "UInt", MousePressDurationMs)
    ReleaseLeftButton()

    if !SkillActive || !GetKeyState(TriggerKey, "P") || !WinActive(GameWindow)
    {
        StopSkill()
        return
    }

    SetTimer CastSkill, -CycleDelayMs
}

StartBuff(*)
{
    global AutomationEnabled, BuffFeatureEnabled, BuffActive, BuffTriggerHeld
    global BuffSequenceIndex

    if BuffTriggerHeld
        return
    BuffTriggerHeld := true

    if !AutomationEnabled || !BuffFeatureEnabled || BuffActive
        return

    BuffActive := true
    BuffSequenceIndex := 1
    RunBuffStep()
}

ReleaseBuffTrigger(*)
{
    global BuffTriggerHeld
    BuffTriggerHeld := false
}

RunBuffStep()
{
    global AutomationEnabled, BuffFeatureEnabled, BuffActive, BuffSequenceIndex
    global BuffSequenceKeys, BuffIntervalMs, KeyPressDurationMs, GameWindow

    if !AutomationEnabled || !BuffFeatureEnabled || !BuffActive || !WinActive(GameWindow)
    {
        StopBuff()
        return
    }

    SendConfiguredKey BuffSequenceKeys[BuffSequenceIndex], KeyPressDurationMs

    if BuffSequenceIndex < BuffSequenceKeys.Length
    {
        BuffSequenceIndex += 1
        SetTimer RunBuffStep, -BuffIntervalMs
    }
    else
        StopBuff()
}

SendConfiguredKey(KeyName, PressDurationMs)
{
    ; Event 模式显式按下/松开，增强游戏对短按输入的识别。
    Critical true
    SendEvent "{" KeyName " down}"
    DllCall("Sleep", "UInt", PressDurationMs)
    SendEvent "{" KeyName " up}"
    Critical false
}

StopAutomation(*)
{
    StopSkill()
}

StopSkill()
{
    global SkillActive
    SkillActive := false
    SetTimer CastSkill, 0
    ReleaseLeftButton()
    EndMainTimerResolution()
}

BeginMainTimerResolution()
{
    global MainTimerResolutionActive
    if MainTimerResolutionActive
        return
    DllCall("Winmm\timeBeginPeriod", "UInt", 1)
    MainTimerResolutionActive := true
}

EndMainTimerResolution()
{
    global MainTimerResolutionActive
    if !MainTimerResolutionActive
        return
    DllCall("Winmm\timeEndPeriod", "UInt", 1)
    MainTimerResolutionActive := false
}

StopBuff()
{
    global BuffActive
    BuffActive := false
    SetTimer RunBuffStep, 0
}

StopAllAutomation()
{
    StopAutomation()
    StopBuff()
    ReleaseLeftButton()
}

ReleaseLeftButton()
{
    global LeftButtonHeld
    if LeftButtonHeld
    {
        SendEvent "{LButton up}"
        LeftButtonHeld := false
    }
}

TogglePause(*)
{
    global AutomationEnabled, PauseButton
    AutomationEnabled := !AutomationEnabled
    StopAllAutomation()
    PauseButton.Text := AutomationEnabled ? "暂停全部" : "启用全部"
    UpdateStatus()
}

UpdateStatus(*)
{
    global RuntimeStatusText, MainStatusText, BuffStatusText
    global AutomationEnabled, SkillActive, BuffActive
    global MainFeatureEnabled, BuffFeatureEnabled

    if !AutomationEnabled
        SetStatusControl(RuntimeStatusText, "已暂停", "D92D20")
    else if SkillActive || BuffActive
        SetStatusControl(RuntimeStatusText, "运行中", "039855")
    else
        SetStatusControl(RuntimeStatusText, "待命", "667085")

    if SkillActive
        SetStatusControl(MainStatusText, "主技能：运行", "0284C7")
    else if MainFeatureEnabled
        SetStatusControl(MainStatusText, "主技能：开", "175CD3")
    else
        SetStatusControl(MainStatusText, "主技能：关", "98A2B3")

    if BuffActive
        SetStatusControl(BuffStatusText, "Buff：释放中", "7C3AED")
    else if BuffFeatureEnabled
        SetStatusControl(BuffStatusText, "Buff：开", "175CD3")
    else
        SetStatusControl(BuffStatusText, "Buff：关", "98A2B3")
}

SetStatusControl(Control, Text, Color)
{
    Control.Text := Text
    Control.SetFont("c" Color)
}

ShowPanel(*)
{
    global MainGui
    MainGui.Show("w610 h605")
    WinActivate MainGui.Hwnd
}

HidePanel(*)
{
    global MainGui
    MainGui.Hide()
}

ExitScript(*)
{
    StopAllAutomation()
    SendEvent "{LButton up}"
    ExitApp
}

F10::ShowPanel()
F12::ExitScript()
