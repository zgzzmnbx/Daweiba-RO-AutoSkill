#Requires AutoHotkey v2.0
#SingleInstance Force

; ==================== 快速设置区 ====================
GameWindow := "ahk_exe game.exe" ; 只在 RO 游戏窗口位于前台时响应。
TriggerKey := "a"                ; 物理按一下这个键，开始或提前停止连点。
OutputKey := "a"                 ; 实际连续发送的喝药快捷键。
DurationSeconds := 5             ; 每次自动喝药持续时间，单位：秒。
KeyPressDurationMs := 10         ; 每次 A 保持按下的时间，单位：毫秒。
IntervalMs := 10                 ; 每次松开 A 后到下一次按下的间隔，单位：毫秒。
BatchSize := 4                   ; 每批发送次数；批次结束后让出执行权，便于随时停止。
; ===================================================

; 显式控制按下时间，不使用 SendEvent 自带的额外延迟。
SetKeyDelay -1, -1

; RO 当前以管理员权限运行，脚本使用相同权限才能稳定发送输入。
; RO_AHK_TEST_MODE 仅用于自动启动检查，正常双击运行时不会设置。
if !A_IsAdmin && EnvGet("RO_AHK_TEST_MODE") != "1"
{
    try
        Run '*RunAs "' A_AhkPath '" /restart "' A_ScriptFullPath '"'
    catch
        MsgBox "RO 正在以管理员权限运行。请允许独立喝药脚本取得管理员权限。", "大尾巴 独立连点喝药"
    ExitApp
}

ValidateSettings()

BurstActive := false
TriggerHeld := false
BurstEndTick := 0
TimerResolutionActive := false

RegisterHotkeys()
OnExit Cleanup
A_IconTip := "大尾巴 独立连点喝药：按 A 运行5秒"

ValidateSettings()
{
    global TriggerKey, OutputKey, DurationSeconds
    global KeyPressDurationMs, IntervalMs, BatchSize

    if Trim(TriggerKey) = "" || Trim(OutputKey) = ""
        throw Error("触发键和输出键不能为空。")
    for Value in [DurationSeconds, KeyPressDurationMs, IntervalMs, BatchSize]
    {
        if !IsInteger(Value) || Value < 1
            throw Error("持续时间、按住时间、间隔和批次必须是大于0的整数。")
    }
}

RegisterHotkeys()
{
    global GameWindow, TriggerKey

    HotIfWinActive GameWindow
    ; $ 前缀确保脚本发送的 A 不会再次触发本热键。
    Hotkey "$" TriggerKey, TogglePotionBurst, "On"
    Hotkey "$" TriggerKey " up", ReleaseTrigger, "On"
    HotIf()
}

TogglePotionBurst(*)
{
    global TriggerHeld, BurstActive

    if TriggerHeld
        return
    TriggerHeld := true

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
}

RunPotionBatch()
{
    global GameWindow, BurstActive, BurstEndTick, BatchSize
    global OutputKey, KeyPressDurationMs, IntervalMs

    if !BurstActive
        return
    if A_TickCount >= BurstEndTick
    {
        StopPotionBurst()
        return
    }
    if !WinActive(GameWindow)
    {
        StopPotionBurst()
        return
    }

    Loop BatchSize
    {
        if !BurstActive || A_TickCount >= BurstEndTick || !WinActive(GameWindow)
            break

        SendEvent "{" OutputKey " down}"
        DllCall("Sleep", "UInt", KeyPressDurationMs)
        SendEvent "{" OutputKey " up}"
        DllCall("Sleep", "UInt", IntervalMs)
    }

    if !BurstActive
        return
    if A_TickCount >= BurstEndTick
        StopPotionBurst()
    else if !WinActive(GameWindow)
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
}

Cleanup(*)
{
    StopPotionBurst()
}

ExitPotionScript(*)
{
    StopPotionBurst()
    ExitApp
}

F12::ExitPotionScript()
