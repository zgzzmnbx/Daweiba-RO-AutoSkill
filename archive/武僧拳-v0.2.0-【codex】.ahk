#Requires AutoHotkey v2.0
#SingleInstance Force

; RO 当前以管理员权限运行，脚本必须使用相同权限才能发送输入。
if !A_IsAdmin && EnvGet("RO_AHK_TEST_MODE") != "1"
{
    try
        Run '*RunAs "' A_AhkPath '" /restart "' A_ScriptFullPath '"'
    catch
        MsgBox "RO 正在以管理员权限运行。请允许脚本取得管理员权限。", "武僧拳"
    ExitApp
}

; ==================== 按键与时间快速修改区 ====================
TriggerKey := "f"                              ; 按住这个键启动武僧拳；当前是 F。
SequenceKeys := ["g", "t", "t", "g", "r"]     ; 循环顺序：G → T → T → G → R。
SequenceIntervalsMs := [800, 300, 300, 300, 800] ; 每个按键之后到下一动作的等待时间；最后一项是 R 到左键。
AuxiliaryKey := "a"                            ; 同时不断释放的喝药/单键技能；当前是 A。
KeyPressDurationMs := 20                        ; G、T、R、A 每次保持按下的时间。
MousePressDurationMs := 30                      ; 鼠标左键保持按下的时间。
CycleDelayAfterClickMs := 2200                  ; 左键结束后到下一轮 G 的等待时间。
AuxiliaryIntervalMs := 100                      ; 自动按 A 的频率。
; =============================================================

GameWindow := "ahk_exe game.exe"
SequenceActive := false
AuxiliaryActive := false
SequenceIndex := 1
LeftButtonHeld := false

if SequenceKeys.Length != SequenceIntervalsMs.Length
    throw Error("SequenceKeys 与 SequenceIntervalsMs 的项目数量必须一致。")

HotIfWinActive GameWindow
Hotkey "$" TriggerKey, StartAutomation
Hotkey "$" TriggerKey " up", StopAutomation
HotIf()

StartAutomation(*)
{
    global SequenceActive, AuxiliaryActive, SequenceIndex
    if SequenceActive
        return
    SequenceActive := true
    AuxiliaryActive := true
    SequenceIndex := 1
    UseAuxiliary()
    RunSequenceStep()
}

RunSequenceStep()
{
    global SequenceActive, SequenceIndex, SequenceKeys, SequenceIntervalsMs
    global TriggerKey, GameWindow, KeyPressDurationMs

    if !SequenceActive || !GetKeyState(TriggerKey, "P") || !WinActive(GameWindow)
    {
        StopSequence()
        return
    }

    SendConfiguredKey SequenceKeys[SequenceIndex], KeyPressDurationMs
    DelayMs := SequenceIntervalsMs[SequenceIndex]

    if SequenceIndex < SequenceKeys.Length
    {
        SequenceIndex += 1
        SetTimer RunSequenceStep, -DelayMs
    }
    else
        SetTimer ClickAfterSequence, -DelayMs
}

ClickAfterSequence()
{
    global SequenceActive, TriggerKey, GameWindow, MousePressDurationMs
    global CycleDelayAfterClickMs, SequenceIndex, LeftButtonHeld

    if !SequenceActive || !GetKeyState(TriggerKey, "P") || !WinActive(GameWindow)
    {
        StopSequence()
        return
    }

    SendEvent "{LButton down}"
    LeftButtonHeld := true
    Sleep MousePressDurationMs
    ReleaseLeftButton()
    SequenceIndex := 1
    SetTimer RunSequenceStep, -CycleDelayAfterClickMs
}

UseAuxiliary()
{
    global AuxiliaryActive, TriggerKey, AuxiliaryKey, AuxiliaryIntervalMs
    global GameWindow, KeyPressDurationMs

    if !AuxiliaryActive || !GetKeyState(TriggerKey, "P") || !WinActive(GameWindow)
    {
        StopAuxiliary()
        return
    }

    SendConfiguredKey AuxiliaryKey, KeyPressDurationMs
    SetTimer UseAuxiliary, -AuxiliaryIntervalMs
}

SendConfiguredKey(KeyName, PressDurationMs)
{
    SendEvent "{" KeyName " down}"
    Sleep PressDurationMs
    SendEvent "{" KeyName " up}"
}

StopAutomation(*)
{
    StopSequence()
    StopAuxiliary()
}

StopSequence()
{
    global SequenceActive
    SequenceActive := false
    SetTimer RunSequenceStep, 0
    SetTimer ClickAfterSequence, 0
    ReleaseLeftButton()
}

StopAuxiliary()
{
    global AuxiliaryActive
    AuxiliaryActive := false
    SetTimer UseAuxiliary, 0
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

F12::
{
    StopAutomation()
    SendEvent "{LButton up}"
    ExitApp
}
