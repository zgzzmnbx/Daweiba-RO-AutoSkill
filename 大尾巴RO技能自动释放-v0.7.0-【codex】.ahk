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
AuxiliaryFeatureEnabled := false ; 主技能运行时是否同步发送辅助键，默认关闭。
BurstFeatureEnabled := true     ; 限时高速连按功能总开关。
BuffFeatureEnabled := true      ; 一键 Buff 功能总开关。

TriggerKey := "d"               ; 按住后启动 E、鼠标左键和辅助键循环。
SkillKey := "e"                 ; 需要后接鼠标左键的主技能键。
AuxiliaryKey := "a"             ; 自动喝药或单键技能快捷键。
KeyPressDurationMs := 5          ; E、A 等键每次保持按下的时间。
SkillReadyDelayMs := 5           ; E 到鼠标左键的间隔。
MousePressDurationMs := 5        ; 鼠标左键保持按下的时间。
CycleDelayMs := 5                ; 左键结束后到下一轮 E 的等待时间；四项合计20ms。
AuxiliaryIntervalMs := 30        ; 按住触发键时，自动发送辅助键的频率。

BurstTriggerKey := "a"          ; 物理按一下这个键，启动限时高速连按。
BurstOutputKey := "a"           ; 高速连按实际发送的按键。
BurstDurationSeconds := 30       ; 高速连按持续秒数。
BurstIntervalMs := 1             ; 两次高速按键之间的间隔。
BurstKeyPressDurationMs := 1     ; 高速按键每次保持按下的时间。

BuffTriggerKey := "1"           ; 物理按一下这个键，启动一键 Buff。
BuffSequenceKeys := ["2", "3", "4", "5"] ; Buff 按键释放顺序。
BuffIntervalMs := 200            ; Buff 序列中相邻按键的间隔。
; ===================================================

AutomationEnabled := true
SkillActive := false
AuxiliaryActive := false
MainTimerResolutionActive := false
BurstActive := false
BurstTriggerHeld := false
BurstEndTick := 0
BurstTimerResolutionActive := false
BurstBatchSize := 4             ; 每批发送4次后让出执行权，保证主技能和 Buff 能及时运行。
BuffActive := false
BuffTriggerHeld := false
BuffSequenceIndex := 1
LeftButtonHeld := false
RegisteredTriggerKey := ""
RegisteredBurstTriggerKey := ""
RegisteredBuffTriggerKey := ""

LoadSettings()
ValidateSettings()
BuildGui()
SetupTrayMenu()
RegisterDynamicHotkeys()
SetTimer UpdateStatus, 250

MainGui.Show("w610 h870")

LoadSettings()
{
    global MainFeatureEnabled, AuxiliaryFeatureEnabled, BurstFeatureEnabled, BuffFeatureEnabled
    global ConfigPath, TriggerKey, SkillKey, AuxiliaryKey
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs, AuxiliaryIntervalMs
    global BurstTriggerKey, BurstOutputKey, BurstDurationSeconds
    global BurstIntervalMs, BurstKeyPressDurationMs
    global BuffTriggerKey, BuffSequenceKeys, BuffIntervalMs

    if !FileExist(ConfigPath)
    {
        WriteSettings()
        return
    }

    MainFeatureEnabled := IniRead(ConfigPath, "Features", "MainEnabled", MainFeatureEnabled ? 1 : 0) != "0"
    AuxiliaryFeatureEnabled := IniRead(ConfigPath, "Main", "AuxiliaryEnabled", AuxiliaryFeatureEnabled ? 1 : 0) != "0"
    BurstFeatureEnabled := IniRead(ConfigPath, "Features", "BurstEnabled", BurstFeatureEnabled ? 1 : 0) != "0"
    BuffFeatureEnabled := IniRead(ConfigPath, "Features", "BuffEnabled", BuffFeatureEnabled ? 1 : 0) != "0"

    TriggerKey := Trim(IniRead(ConfigPath, "Main", "TriggerKey", TriggerKey))
    SkillKey := Trim(IniRead(ConfigPath, "Main", "SkillKey", SkillKey))
    AuxiliaryKey := Trim(IniRead(ConfigPath, "Main", "AuxiliaryKey", AuxiliaryKey))
    KeyPressDurationMs := Integer(IniRead(ConfigPath, "Main", "KeyPressDurationMs", KeyPressDurationMs))
    SkillReadyDelayMs := Integer(IniRead(ConfigPath, "Main", "SkillReadyDelayMs", SkillReadyDelayMs))
    MousePressDurationMs := Integer(IniRead(ConfigPath, "Main", "MousePressDurationMs", MousePressDurationMs))
    CycleDelayMs := Integer(IniRead(ConfigPath, "Main", "CycleDelayMs", CycleDelayMs))
    AuxiliaryIntervalMs := Integer(IniRead(ConfigPath, "Main", "AuxiliaryIntervalMs", AuxiliaryIntervalMs))

    BurstTriggerKey := Trim(IniRead(ConfigPath, "Burst", "TriggerKey", BurstTriggerKey))
    BurstOutputKey := Trim(IniRead(ConfigPath, "Burst", "OutputKey", BurstOutputKey))
    BurstDurationSeconds := Integer(IniRead(ConfigPath, "Burst", "DurationSeconds", BurstDurationSeconds))
    BurstIntervalMs := Integer(IniRead(ConfigPath, "Burst", "IntervalMs", BurstIntervalMs))
    BurstKeyPressDurationMs := Integer(IniRead(ConfigPath, "Burst", "KeyPressDurationMs", BurstKeyPressDurationMs))

    BuffTriggerKey := Trim(IniRead(ConfigPath, "Buff", "TriggerKey", BuffTriggerKey))
    BuffSequenceKeys := ParseKeyList(IniRead(ConfigPath, "Buff", "SequenceKeys", KeysToCsv(BuffSequenceKeys)))
    BuffIntervalMs := Integer(IniRead(ConfigPath, "Buff", "IntervalMs", BuffIntervalMs))
}

WriteSettings()
{
    global MainFeatureEnabled, AuxiliaryFeatureEnabled, BurstFeatureEnabled, BuffFeatureEnabled
    global ConfigPath, TriggerKey, SkillKey, AuxiliaryKey
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs, AuxiliaryIntervalMs
    global BurstTriggerKey, BurstOutputKey, BurstDurationSeconds
    global BurstIntervalMs, BurstKeyPressDurationMs
    global BuffTriggerKey, BuffSequenceKeys, BuffIntervalMs

    IniWrite MainFeatureEnabled ? 1 : 0, ConfigPath, "Features", "MainEnabled"
    IniWrite BurstFeatureEnabled ? 1 : 0, ConfigPath, "Features", "BurstEnabled"
    IniWrite BuffFeatureEnabled ? 1 : 0, ConfigPath, "Features", "BuffEnabled"

    IniWrite TriggerKey, ConfigPath, "Main", "TriggerKey"
    IniWrite SkillKey, ConfigPath, "Main", "SkillKey"
    IniWrite AuxiliaryFeatureEnabled ? 1 : 0, ConfigPath, "Main", "AuxiliaryEnabled"
    IniWrite AuxiliaryKey, ConfigPath, "Main", "AuxiliaryKey"
    IniWrite KeyPressDurationMs, ConfigPath, "Main", "KeyPressDurationMs"
    IniWrite SkillReadyDelayMs, ConfigPath, "Main", "SkillReadyDelayMs"
    IniWrite MousePressDurationMs, ConfigPath, "Main", "MousePressDurationMs"
    IniWrite CycleDelayMs, ConfigPath, "Main", "CycleDelayMs"
    IniWrite AuxiliaryIntervalMs, ConfigPath, "Main", "AuxiliaryIntervalMs"

    IniWrite BurstTriggerKey, ConfigPath, "Burst", "TriggerKey"
    IniWrite BurstOutputKey, ConfigPath, "Burst", "OutputKey"
    IniWrite BurstDurationSeconds, ConfigPath, "Burst", "DurationSeconds"
    IniWrite BurstIntervalMs, ConfigPath, "Burst", "IntervalMs"
    IniWrite BurstKeyPressDurationMs, ConfigPath, "Burst", "KeyPressDurationMs"

    IniWrite BuffTriggerKey, ConfigPath, "Buff", "TriggerKey"
    IniWrite KeysToCsv(BuffSequenceKeys), ConfigPath, "Buff", "SequenceKeys"
    IniWrite BuffIntervalMs, ConfigPath, "Buff", "IntervalMs"
}

ValidateSettings()
{
    global TriggerKey, SkillKey, AuxiliaryKey, BurstTriggerKey, BurstOutputKey
    global BuffTriggerKey, BuffSequenceKeys
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs, AuxiliaryIntervalMs, BurstDurationSeconds
    global BurstIntervalMs, BurstKeyPressDurationMs, BuffIntervalMs

    for KeyName in [TriggerKey, SkillKey, AuxiliaryKey, BurstTriggerKey, BurstOutputKey, BuffTriggerKey]
    {
        if KeyName = ""
            throw Error("按键名称不能为空。")
    }

    if StrLower(TriggerKey) = StrLower(BurstTriggerKey)
        || StrLower(TriggerKey) = StrLower(BuffTriggerKey)
        || StrLower(BurstTriggerKey) = StrLower(BuffTriggerKey)
        throw Error("主技能、高速连按和一键 Buff 的触发键不能相同。")

    if BuffSequenceKeys.Length < 1
        throw Error("Buff 按键序列至少需要一个按键。")
    for KeyName in BuffSequenceKeys
    {
        if KeyName = ""
            throw Error("Buff 按键序列不能包含空项。")
    }

    for Value in [KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs,
        CycleDelayMs, AuxiliaryIntervalMs, BurstDurationSeconds,
        BurstIntervalMs, BurstKeyPressDurationMs, BuffIntervalMs]
    {
        if Value < 1
            throw Error("所有时间参数必须是大于0的整数。")
    }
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
    global MainGui, TriggerEdit, SkillEdit, AuxiliaryEdit
    global KeyPressEdit, SkillReadyEdit, MousePressEdit, CycleDelayEdit, AuxiliaryIntervalEdit
    global BurstTriggerEdit, BurstOutputEdit, BurstDurationEdit, BurstIntervalEdit, BurstPressEdit
    global BuffTriggerEdit, BuffSequenceEdit, BuffIntervalEdit
    global MainFeatureCheckbox, AuxiliaryFeatureCheckbox, BurstFeatureCheckbox, BuffFeatureCheckbox
    global PauseButton, RuntimeStatusText, MainStatusText, BurstStatusText, BuffStatusText
    global MainFeatureEnabled, AuxiliaryFeatureEnabled, BurstFeatureEnabled, BuffFeatureEnabled
    global TriggerKey, SkillKey, AuxiliaryKey
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs, AuxiliaryIntervalMs
    global BurstTriggerKey, BurstOutputKey, BurstDurationSeconds
    global BurstIntervalMs, BurstKeyPressDurationMs
    global BuffTriggerKey, BuffSequenceKeys, BuffIntervalMs
    global ScriptVersion

    MainGui := Gui("+MinSize610x870", "大尾巴 RO技能自动释放 " ScriptVersion)
    MainGui.BackColor := "F4F6F8"
    MainGui.SetFont("s10", "Microsoft YaHei UI")

    MainGui.SetFont("s16 w700 c1F2937")
    MainGui.AddText("x20 y14 w460", "大尾巴 RO技能自动释放")
    MainGui.SetFont("s10 w700 c175CD3")
    MainGui.AddText("x500 y20 w90 Right", ScriptVersion)
    MainGui.SetFont("s9 w400 c667085")
    MainGui.AddText("x20 y48 w570", "三个功能可独立开关；参数保存后立即生效，关闭面板时脚本继续运行。")

    MainGui.SetFont("s11 w700 c1F2937")
    MainGui.AddGroupBox("x15 y78 w580 h345", "按住触发：主技能 + 鼠标（辅助键可选）")
    MainGui.SetFont("s9 w600 c175CD3")
    MainFeatureCheckbox := MainGui.AddCheckbox("x445 y78 w135 " (MainFeatureEnabled ? "Checked" : ""), "启用主技能")
    MainGui.SetFont("s9 w400 c344054")
    AddField("触发键", "按住该键启动全部循环", 108, &TriggerEdit, TriggerKey)
    AddField("主技能键", "先按此键，再单击鼠标左键", 143, &SkillEdit, SkillKey)
    MainGui.AddText("x35 y182 w175", "辅助键")
    AuxiliaryEdit := MainGui.AddEdit("x215 y178 w125", AuxiliaryKey)
    MainGui.SetFont("s9 w600 c175CD3")
    AuxiliaryFeatureCheckbox := MainGui.AddCheckbox("x355 y178 w185 " (AuxiliaryFeatureEnabled ? "Checked" : ""), "启用辅助键（默认关）")
    MainGui.SetFont("s9 w400 c344054")
    AddField("按键保持时间（ms）", "主技能键和辅助键的按住时间", 213, &KeyPressEdit, KeyPressDurationMs)
    AddField("技能准备间隔（ms）", "主技能键到鼠标左键", 248, &SkillReadyEdit, SkillReadyDelayMs)
    AddField("左键保持时间（ms）", "鼠标左键按住时间", 283, &MousePressEdit, MousePressDurationMs)
    AddField("下一轮等待（ms）", "左键结束到下一轮主技能键", 318, &CycleDelayEdit, CycleDelayMs)
    AddField("辅助键间隔（ms）", "数字越小越快", 353, &AuxiliaryIntervalEdit, AuxiliaryIntervalMs)
    MainGui.SetFont("s8 c667085")
    MainGui.AddText("x35 y393 w540", "速度参考：前四项时间合计不超过 142 ms，理论上可达到每秒 7 轮；当前内置合计 20 ms。")

    MainGui.SetFont("s11 w700 c1F2937")
    MainGui.AddGroupBox("x15 y435 w580 h175", "限时高速连按")
    MainGui.SetFont("s9 w600 c175CD3")
    BurstFeatureCheckbox := MainGui.AddCheckbox("x445 y435 w135 " (BurstFeatureEnabled ? "Checked" : ""), "启用高速连按")
    MainGui.SetFont("s9 w400 c344054")
    AddBurstField("触发键", 466, &BurstTriggerEdit, BurstTriggerKey)
    AddBurstField("输出键", 501, &BurstOutputEdit, BurstOutputKey)
    AddBurstField("持续时间（秒）", 536, &BurstDurationEdit, BurstDurationSeconds)
    MainGui.AddText("x300 y470 w135", "按键间隔（ms）")
    BurstIntervalEdit := MainGui.AddEdit("x440 y465 w115 Number", BurstIntervalMs)
    MainGui.AddText("x300 y505 w135", "按住时间（ms）")
    BurstPressEdit := MainGui.AddEdit("x440 y500 w115 Number", BurstKeyPressDurationMs)
    MainGui.SetFont("s8 c667085")
    MainGui.AddText("x35 y574 w540", "默认：物理按一下 A，连续高速发送 A 30 秒；1 ms 是请求值，实际速度受系统和游戏限制。")

    MainGui.SetFont("s11 w700 c1F2937")
    MainGui.AddGroupBox("x15 y620 w580 h145", "一键 Buff")
    MainGui.SetFont("s9 w600 c175CD3")
    BuffFeatureCheckbox := MainGui.AddCheckbox("x445 y620 w135 " (BuffFeatureEnabled ? "Checked" : ""), "启用一键 Buff")
    MainGui.SetFont("s9 w400 c344054")
    MainGui.AddText("x35 y651 w105", "触发键")
    BuffTriggerEdit := MainGui.AddEdit("x145 y646 w115", BuffTriggerKey)
    MainGui.AddText("x300 y651 w135", "按键间隔（ms）")
    BuffIntervalEdit := MainGui.AddEdit("x440 y646 w115 Number", BuffIntervalMs)
    MainGui.AddText("x35 y686 w105", "Buff 按键顺序")
    BuffSequenceEdit := MainGui.AddEdit("x145 y681 w410", KeysToCsv(BuffSequenceKeys))
    MainGui.SetFont("s8 c667085")
    MainGui.AddText("x145 y716 w410", "使用英文逗号分隔，例如：2,3,4,5。按一下触发键后依次释放。")

    MainGui.SetFont("s9 w600 cFFFFFF")
    SaveButton := MainGui.AddButton("x20 y785 w195 h34 Background2563EB", "保存参数并立即生效")
    PauseButton := MainGui.AddButton("x225 y785 w115 h34", "暂停全部")
    HideButton := MainGui.AddButton("x350 y785 w105 h34", "隐藏面板")
    ExitButton := MainGui.AddButton("x465 y785 w125 h34", "退出脚本")
    ; 状态栏拆成独立控件，便于为不同运行状态分别着色。
    MainGui.SetFont("s9 w400 c344054")
    MainGui.AddText("x20 y835 w42 h25", "状态：")
    RuntimeStatusText := MainGui.AddText("x62 y835 w78 h25", "待命")
    MainStatusText := MainGui.AddText("x145 y835 w110 h25", "主技能：开")
    BurstStatusText := MainGui.AddText("x260 y835 w150 h25", "高速：开")
    BuffStatusText := MainGui.AddText("x415 y835 w140 h25", "Buff：开")

    SaveButton.OnEvent("Click", SaveAndApply)
    MainFeatureCheckbox.OnEvent("Click", ApplyFeatureSwitches)
    AuxiliaryFeatureCheckbox.OnEvent("Click", ApplyFeatureSwitches)
    BurstFeatureCheckbox.OnEvent("Click", ApplyFeatureSwitches)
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

AddBurstField(Label, Y, &ControlVar, Value)
{
    global MainGui
    MainGui.AddText("x35 y" Y + 4 " w105", Label)
    ControlVar := MainGui.AddEdit("x145 y" Y " w115", Value)
}

SaveAndApply(*)
{
    global MainFeatureCheckbox, AuxiliaryFeatureCheckbox, BurstFeatureCheckbox, BuffFeatureCheckbox
    global TriggerEdit, SkillEdit, AuxiliaryEdit
    global KeyPressEdit, SkillReadyEdit, MousePressEdit, CycleDelayEdit, AuxiliaryIntervalEdit
    global BurstTriggerEdit, BurstOutputEdit, BurstDurationEdit, BurstIntervalEdit, BurstPressEdit
    global BuffTriggerEdit, BuffSequenceEdit, BuffIntervalEdit
    global MainFeatureEnabled, AuxiliaryFeatureEnabled, BurstFeatureEnabled, BuffFeatureEnabled
    global TriggerKey, SkillKey, AuxiliaryKey
    global KeyPressDurationMs, SkillReadyDelayMs, MousePressDurationMs
    global CycleDelayMs, AuxiliaryIntervalMs
    global BurstTriggerKey, BurstOutputKey, BurstDurationSeconds
    global BurstIntervalMs, BurstKeyPressDurationMs
    global BuffTriggerKey, BuffSequenceKeys, BuffIntervalMs

    try
    {
        NewTriggerKey := Trim(TriggerEdit.Value)
        NewSkillKey := Trim(SkillEdit.Value)
        NewAuxiliaryKey := Trim(AuxiliaryEdit.Value)
        NewKeyPress := ReadPositiveInteger(KeyPressEdit, "按键保持时间")
        NewSkillReady := ReadPositiveInteger(SkillReadyEdit, "技能准备间隔")
        NewMousePress := ReadPositiveInteger(MousePressEdit, "左键保持时间")
        NewCycleDelay := ReadPositiveInteger(CycleDelayEdit, "下一轮等待")
        NewAuxiliaryInterval := ReadPositiveInteger(AuxiliaryIntervalEdit, "辅助键间隔")
        NewBurstTrigger := Trim(BurstTriggerEdit.Value)
        NewBurstOutput := Trim(BurstOutputEdit.Value)
        NewBurstDuration := ReadPositiveInteger(BurstDurationEdit, "高速连按持续时间")
        NewBurstInterval := ReadPositiveInteger(BurstIntervalEdit, "高速连按间隔")
        NewBurstPress := ReadPositiveInteger(BurstPressEdit, "高速按键保持时间")
        NewBuffTrigger := Trim(BuffTriggerEdit.Value)
        NewBuffSequence := ParseKeyList(BuffSequenceEdit.Value)
        NewBuffInterval := ReadPositiveInteger(BuffIntervalEdit, "Buff 按键间隔")

        if NewTriggerKey = "" || NewSkillKey = "" || NewAuxiliaryKey = ""
            throw Error("主循环的三个按键名称不能为空。")
        if NewBurstTrigger = "" || NewBurstOutput = ""
            throw Error("高速连按的触发键和输出键不能为空。")
        if NewBuffTrigger = ""
            throw Error("一键 Buff 的触发键不能为空。")
        if StrLower(NewTriggerKey) = StrLower(NewBurstTrigger)
            || StrLower(NewTriggerKey) = StrLower(NewBuffTrigger)
            || StrLower(NewBurstTrigger) = StrLower(NewBuffTrigger)
            throw Error("主技能、高速连按和一键 Buff 的触发键不能相同。")
    }
    catch Error as Err
    {
        MsgBox Err.Message, "配置未保存", "Icon!"
        return
    }

    NewMainEnabled := MainFeatureCheckbox.Value = 1
    NewAuxiliaryEnabled := AuxiliaryFeatureCheckbox.Value = 1
    NewBurstEnabled := BurstFeatureCheckbox.Value = 1
    NewBuffEnabled := BuffFeatureCheckbox.Value = 1

    MainChanged := NewMainEnabled != MainFeatureEnabled || NewAuxiliaryEnabled != AuxiliaryFeatureEnabled
        || NewTriggerKey != TriggerKey || NewSkillKey != SkillKey || NewAuxiliaryKey != AuxiliaryKey
        || NewKeyPress != KeyPressDurationMs || NewSkillReady != SkillReadyDelayMs
        || NewMousePress != MousePressDurationMs || NewCycleDelay != CycleDelayMs
        || NewAuxiliaryInterval != AuxiliaryIntervalMs
    BurstChanged := NewBurstEnabled != BurstFeatureEnabled
        || NewBurstTrigger != BurstTriggerKey || NewBurstOutput != BurstOutputKey
        || NewBurstDuration != BurstDurationSeconds || NewBurstInterval != BurstIntervalMs
        || NewBurstPress != BurstKeyPressDurationMs
    BuffChanged := NewBuffEnabled != BuffFeatureEnabled
        || NewBuffTrigger != BuffTriggerKey || !KeyListsEqual(NewBuffSequence, BuffSequenceKeys)
        || NewBuffInterval != BuffIntervalMs

    ; 只停止参数发生变化的功能，其他功能继续运行。
    if MainChanged
        StopAutomation()
    if BurstChanged
        StopBurst()
    if BuffChanged
        StopBuff()
    UnregisterDynamicHotkeys()

    MainFeatureEnabled := NewMainEnabled
    AuxiliaryFeatureEnabled := NewAuxiliaryEnabled
    BurstFeatureEnabled := NewBurstEnabled
    BuffFeatureEnabled := NewBuffEnabled
    TriggerKey := NewTriggerKey
    SkillKey := NewSkillKey
    AuxiliaryKey := NewAuxiliaryKey
    KeyPressDurationMs := NewKeyPress
    SkillReadyDelayMs := NewSkillReady
    MousePressDurationMs := NewMousePress
    CycleDelayMs := NewCycleDelay
    AuxiliaryIntervalMs := NewAuxiliaryInterval
    BurstTriggerKey := NewBurstTrigger
    BurstOutputKey := NewBurstOutput
    BurstDurationSeconds := NewBurstDuration
    BurstIntervalMs := NewBurstInterval
    BurstKeyPressDurationMs := NewBurstPress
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
    global MainFeatureCheckbox, AuxiliaryFeatureCheckbox, BurstFeatureCheckbox, BuffFeatureCheckbox
    global MainFeatureEnabled, AuxiliaryFeatureEnabled, BurstFeatureEnabled, BuffFeatureEnabled
    global SkillActive, AuxiliaryActive

    NewMainEnabled := MainFeatureCheckbox.Value = 1
    NewAuxiliaryEnabled := AuxiliaryFeatureCheckbox.Value = 1
    NewBurstEnabled := BurstFeatureCheckbox.Value = 1
    NewBuffEnabled := BuffFeatureCheckbox.Value = 1

    ; 关闭哪一项只停止哪一项，不干扰另外两项。
    if MainFeatureEnabled && !NewMainEnabled
        StopAutomation()
    else if AuxiliaryFeatureEnabled && !NewAuxiliaryEnabled
        StopAuxiliary()
    if BurstFeatureEnabled && !NewBurstEnabled
        StopBurst()
    if BuffFeatureEnabled && !NewBuffEnabled
        StopBuff()
    UnregisterDynamicHotkeys()

    MainFeatureEnabled := NewMainEnabled
    AuxiliaryFeatureEnabled := NewAuxiliaryEnabled
    BurstFeatureEnabled := NewBurstEnabled
    BuffFeatureEnabled := NewBuffEnabled

    try
    {
        RegisterDynamicHotkeys()
        if AuxiliaryFeatureEnabled && SkillActive && !AuxiliaryActive
        {
            AuxiliaryActive := true
            SetTimer UseAuxiliary, -1
        }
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
    global GameWindow, TriggerKey, BurstTriggerKey, BuffTriggerKey
    global MainFeatureEnabled, BurstFeatureEnabled, BuffFeatureEnabled
    global RegisteredTriggerKey, RegisteredBurstTriggerKey, RegisteredBuffTriggerKey

    HotIfWinActive GameWindow
    if MainFeatureEnabled
    {
        ; 旧热键可能已被 UnregisterDynamicHotkeys 设为 Off；重新绑定时必须显式 On。
        Hotkey "$" TriggerKey, StartAutomation, "On"
        Hotkey "$" TriggerKey " up", StopAutomation, "On"
        RegisteredTriggerKey := TriggerKey
    }
    if BurstFeatureEnabled
    {
        Hotkey "$" BurstTriggerKey, StartBurst, "On"
        Hotkey "$" BurstTriggerKey " up", ReleaseBurstTrigger, "On"
        RegisteredBurstTriggerKey := BurstTriggerKey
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
    global GameWindow, RegisteredTriggerKey, RegisteredBurstTriggerKey, RegisteredBuffTriggerKey

    HotIfWinActive GameWindow
    if RegisteredTriggerKey != ""
    {
        try Hotkey "$" RegisteredTriggerKey, "Off"
        try Hotkey "$" RegisteredTriggerKey " up", "Off"
    }
    if RegisteredBurstTriggerKey != ""
    {
        try Hotkey "$" RegisteredBurstTriggerKey, "Off"
        try Hotkey "$" RegisteredBurstTriggerKey " up", "Off"
    }
    if RegisteredBuffTriggerKey != ""
    {
        try Hotkey "$" RegisteredBuffTriggerKey, "Off"
        try Hotkey "$" RegisteredBuffTriggerKey " up", "Off"
    }
    HotIf()
    RegisteredTriggerKey := ""
    RegisteredBurstTriggerKey := ""
    RegisteredBuffTriggerKey := ""
}

StartAutomation(*)
{
    global AutomationEnabled, MainFeatureEnabled, AuxiliaryFeatureEnabled
    global SkillActive, AuxiliaryActive

    if !AutomationEnabled || !MainFeatureEnabled || SkillActive
        return

    BeginMainTimerResolution()
    SkillActive := true
    AuxiliaryActive := AuxiliaryFeatureEnabled
    CastSkill()
    if AuxiliaryActive
        SetTimer UseAuxiliary, -1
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

UseAuxiliary()
{
    global AutomationEnabled, MainFeatureEnabled, AuxiliaryFeatureEnabled
    global AuxiliaryActive, TriggerKey, AuxiliaryKey
    global AuxiliaryIntervalMs, KeyPressDurationMs, GameWindow

    if !AutomationEnabled || !MainFeatureEnabled || !AuxiliaryFeatureEnabled
        || !AuxiliaryActive || !GetKeyState(TriggerKey, "P") || !WinActive(GameWindow)
    {
        StopAuxiliary()
        return
    }

    ; 主技能的辅助键保持独立运行；SendConfiguredKey 的 Critical 区确保
    ; 它不会与高速连按的单次按键发生按下/松开交叉。
    SendConfiguredKey AuxiliaryKey, KeyPressDurationMs
    SetTimer UseAuxiliary, -AuxiliaryIntervalMs
}

StartBurst(*)
{
    global AutomationEnabled, BurstFeatureEnabled, BurstActive, BurstTriggerHeld
    global BurstDurationSeconds, BurstEndTick, BurstTimerResolutionActive

    if BurstTriggerHeld
        return
    BurstTriggerHeld := true

    if !AutomationEnabled || !BurstFeatureEnabled || BurstActive
        return

    BurstActive := true
    BurstEndTick := A_TickCount + BurstDurationSeconds * 1000
    DllCall("Winmm\timeBeginPeriod", "UInt", 1)
    BurstTimerResolutionActive := true
    SetTimer RunBurstBatch, -1
}

ReleaseBurstTrigger(*)
{
    global BurstTriggerHeld
    BurstTriggerHeld := false
}

RunBurstBatch()
{
    global AutomationEnabled, BurstFeatureEnabled, BurstActive, BurstEndTick, GameWindow
    global BurstOutputKey, BurstIntervalMs, BurstKeyPressDurationMs, BurstBatchSize

    if !AutomationEnabled || !BurstFeatureEnabled || !BurstActive
        || A_TickCount >= BurstEndTick || !WinActive(GameWindow)
    {
        StopBurst()
        return
    }

    ; 每批只发送少量按键，随后退出当前线程并重新排队。
    ; 这样仍保持高速，同时让主技能和 Buff 的定时任务获得执行机会。
    Loop BurstBatchSize
    {
        if !AutomationEnabled || !BurstFeatureEnabled || !BurstActive
            || A_TickCount >= BurstEndTick || !WinActive(GameWindow)
        {
            StopBurst()
            return
        }

        SendConfiguredKey BurstOutputKey, BurstKeyPressDurationMs
        DllCall("Sleep", "UInt", BurstIntervalMs)
    }

    SetTimer RunBurstBatch, -1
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
    StopAuxiliary()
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

StopAuxiliary()
{
    global AuxiliaryActive
    AuxiliaryActive := false
    SetTimer UseAuxiliary, 0
}

StopBurst()
{
    global BurstActive, BurstTimerResolutionActive
    BurstActive := false
    SetTimer RunBurstBatch, 0
    if BurstTimerResolutionActive
    {
        DllCall("Winmm\timeEndPeriod", "UInt", 1)
        BurstTimerResolutionActive := false
    }
    UpdateStatus()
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
    StopBurst()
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
    global RuntimeStatusText, MainStatusText, BurstStatusText, BuffStatusText
    global AutomationEnabled, SkillActive, BurstActive, BurstEndTick, BuffActive
    global MainFeatureEnabled, BurstFeatureEnabled, BuffFeatureEnabled

    if !AutomationEnabled
        SetStatusControl(RuntimeStatusText, "已暂停", "D92D20")
    else if SkillActive || BurstActive || BuffActive
        SetStatusControl(RuntimeStatusText, "运行中", "039855")
    else
        SetStatusControl(RuntimeStatusText, "待命", "667085")

    if SkillActive
        SetStatusControl(MainStatusText, "主技能：运行", "0284C7")
    else if MainFeatureEnabled
        SetStatusControl(MainStatusText, "主技能：开", "175CD3")
    else
        SetStatusControl(MainStatusText, "主技能：关", "98A2B3")

    if BurstActive
        SetStatusControl(BurstStatusText, "高速：" Max(0, Ceil((BurstEndTick - A_TickCount) / 1000)) "秒", "D97706")
    else if BurstFeatureEnabled
        SetStatusControl(BurstStatusText, "高速：开", "175CD3")
    else
        SetStatusControl(BurstStatusText, "高速：关", "98A2B3")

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
    MainGui.Show("w610 h870")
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
