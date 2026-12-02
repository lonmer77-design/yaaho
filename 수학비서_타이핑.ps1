# 수학비서 내신 PDF 자동 타이핑 시작 (Windows 작업 스케줄러가 매일 03:30에 실행)
# 클라우드 예약 작업이 02:00에 PDF를 받아 두면, 이 스크립트가 PC에서 직접
# 3.14 수학학원 자동 타이핑 창에 오늘 받은 PDF를 넣고 [작업 시작]을 누른 뒤
# 결과를 텔레그램(@yang_report2_bot)으로 보낸다. Claude 권한 승인이 필요 없다.
#
# 시험 실행:  powershell -ExecutionPolicy Bypass -File 수학비서_타이핑.ps1 -DryRun
#   (-DryRun: 버튼을 누르지 않고 확인·보고만 함. 보고 앞에 [시험] 표시)
param([switch]$DryRun, [switch]$NoTelegram)

$ErrorActionPreference = 'Stop'
$AX        = 'C:\Users\baboy\AX'
$AppDir    = 'C:\Users\baboy\Desktop\3.14 수학학원DB'
$Downloads = 'C:\Users\baboy\Downloads'
$ChatId    = '9047350149'
$EnvFile   = 'C:\Users\baboy\.claude\channels\telegram\.env'
# 자동 타이핑 창을 최대화했을 때의 버튼 위치(화면 좌표, 1920x1080 기준)
$BtnAddFile  = @(950, 160)    # + 파일 추가
$BtnClearAll = @(1067, 160)   # 01 Typing 의 전체 지우기
$BtnStart    = @(1810, 75)    # ▶ 작업 시작

$today  = (Get-Date).Date
$stamp  = Get-Date -Format 'yyyyMMdd'
New-Item -ItemType Directory -Force "$AX\logs" | Out-Null
$LogFile = "$AX\logs\타이핑_$stamp.txt"
function Write-Log($m) { $l = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m; Add-Content -Path $LogFile -Value $l -Encoding UTF8; Write-Output $l }

Add-Type -AssemblyName System.Drawing, System.Windows.Forms, UIAutomationClient, UIAutomationTypes
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Text;
public class AxWin {
 [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
 [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int c);
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint f,uint x,uint y,uint d,UIntPtr e);
 [DllImport("user32.dll")] public static extern void keybd_event(byte v,byte s,uint f,UIntPtr e);
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h,out RECT r);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")] public static extern int GetClassName(IntPtr h,StringBuilder s,int n);
 public delegate bool EnumProc(IntPtr h,IntPtr l);
 [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p,IntPtr l);
 public struct RECT{public int L,T,R,B;}
 public static IntPtr FindDialog(uint pid){
  IntPtr found=IntPtr.Zero;
  EnumWindows((h,l)=>{ uint p; GetWindowThreadProcessId(h,out p);
    if(p==pid && IsWindowVisible(h)){ var sb=new StringBuilder(64); GetClassName(h,sb,64);
      if(sb.ToString()=="#32770"){ found=h; return false; } }
    return true; },IntPtr.Zero);
  return found;
 }
}
"@
[AxWin]::SetProcessDPIAware() | Out-Null

function Send-Report([string]$text, [string]$photo) {
    if ($DryRun) { $text = "[시험] " + $text }
    Write-Log "보고: $text"
    if ($NoTelegram) { return }
    try {
        $line = (Get-Content $EnvFile -Encoding UTF8 | Where-Object { $_ -match '^TELEGRAM_BOT_TOKEN=' } | Select-Object -First 1)
        $token = ($line -replace '^TELEGRAM_BOT_TOKEN=', '').Trim()
        $body = [Text.Encoding]::UTF8.GetBytes((@{ chat_id = $ChatId; text = $text } | ConvertTo-Json -Compress))
        Invoke-RestMethod -Uri "https://api.telegram.org/bot$token/sendMessage" -Method Post -ContentType 'application/json; charset=utf-8' -Body $body | Out-Null
        if ($photo -and (Test-Path $photo)) {
            # sendPhoto (multipart) - PowerShell 5.1 용 수동 구성
            $b = [Guid]::NewGuid().ToString(); $nl = "`r`n"; $enc = [Text.Encoding]::UTF8
            $ms = New-Object IO.MemoryStream
            $pre = "--$b${nl}Content-Disposition: form-data; name=`"chat_id`"${nl}${nl}$ChatId${nl}--$b${nl}Content-Disposition: form-data; name=`"photo`"; filename=`"screen.png`"${nl}Content-Type: image/png${nl}${nl}"
            $x = $enc.GetBytes($pre); $ms.Write($x, 0, $x.Length)
            $x = [IO.File]::ReadAllBytes($photo); $ms.Write($x, 0, $x.Length)
            $x = $enc.GetBytes("${nl}--$b--${nl}"); $ms.Write($x, 0, $x.Length)
            Invoke-RestMethod -Uri "https://api.telegram.org/bot$token/sendPhoto" -Method Post -ContentType "multipart/form-data; boundary=$b" -Body $ms.ToArray() | Out-Null
        }
    } catch { Write-Log "텔레그램 전송 실패: $($_.Exception.Message)" }
}

function Save-Screen([string]$path) {
    $bmp = New-Object System.Drawing.Bitmap 1920, 1080
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $bmp.Size)
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
}

function Click-At($xy) {
    [AxWin]::SetCursorPos($xy[0], $xy[1]) | Out-Null; Start-Sleep -Milliseconds 200
    [AxWin]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 80
    [AxWin]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
}

function Bring-Front([IntPtr]$h) {
    [AxWin]::ShowWindow($h, 3) | Out-Null                       # 최대화
    [AxWin]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero)           # Alt 눌렀다 떼기: 백그라운드에서도 앞으로 가져오기 허용
    [AxWin]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
    [AxWin]::BringWindowToTop($h) | Out-Null
    [AxWin]::SetForegroundWindow($h) | Out-Null
    Start-Sleep -Milliseconds 800
    return ([AxWin]::GetForegroundWindow() -eq $h)
}

function Wait-Dialog([uint32]$procId, [int]$sec) {
    for ($i = 0; $i -lt $sec * 4; $i++) { $d = [AxWin]::FindDialog($procId); if ($d -ne [IntPtr]::Zero) { return $d }; Start-Sleep -Milliseconds 250 }
    return [IntPtr]::Zero
}

function Find-Ui($root, $ctrlType, $prop, $value) {
    $c1 = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, $ctrlType)
    $c2 = New-Object Windows.Automation.PropertyCondition($prop, $value)
    return $root.FindFirst([Windows.Automation.TreeScope]::Descendants, (New-Object Windows.Automation.AndCondition($c1, $c2)))
}

$shot = "$AX\logs\타이핑_$stamp.png"
try {
    Write-Log "시작 (DryRun=$DryRun)"

    # 1. 화면 잠금 확인 (잠겨 있으면 클릭이 안 됨)
    if (Get-Process LogonUI -ErrorAction SilentlyContinue) {
        Send-Report "수학비서 타이핑: 실패 - PC 화면이 잠겨 있어 타이핑을 시작하지 못했어요. 잠금을 풀고 직접 시작해 주세요."; exit 1
    }

    # 2. 오늘 받은 PDF
    $pdfs = @(Get-ChildItem $Downloads -Filter '*.pdf' -File | Where-Object { $_.Name -like '내신 20*년*' -and $_.LastWriteTime -ge $today } | Sort-Object Name)
    $partial = @(Get-ChildItem $Downloads -Filter '*.crdownload' -File -ErrorAction SilentlyContinue)
    # 이미 결과 한글 파일이 만들어진 PDF는 다시 넣지 않는다 (같은 날 재실행해도 이어서만 처리)
    $typedHwp = @(Get-ChildItem "$AppDir\output" -Filter '*.hwp' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    $before = $pdfs.Count
    $pdfs = @($pdfs | Where-Object { $b = $_.BaseName + '_결과_'; -not ($typedHwp | Where-Object { $_.StartsWith($b) }) })
    Write-Log "이미 타이핑된 $($before - $pdfs.Count)개 제외"
    Write-Log "오늘 받은 PDF $($pdfs.Count)개, 받는 중 $($partial.Count)개"
    if ($pdfs.Count -eq 0) { Send-Report "수학비서 타이핑: 건너뜀 - 새로 타이핑할 PDF가 없어요(오늘 받은 것이 없거나 이미 모두 처리됨)."; exit 0 }
    if ($partial.Count -gt 0) { Send-Report "수학비서 타이핑: 실패 - 아직 다운로드 중인 파일이 있어요($($partial.Count)개). 확인이 필요해요."; exit 1 }

    # 3. 자동 타이핑 창
    $p = Get-Process Math314 -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like '*자동 타이핑*' } | Select-Object -First 1
    if (-not $p) { Send-Report "수학비서 타이핑: 실패 - 자동 타이핑 창이 닫혀 있어요. 바탕화면 [3.14 수학학원DB] > 시작하기 > 자동 타이핑 창을 열어 두면 다음부터 자동으로 시작돼요. (오늘 PDF $($pdfs.Count)개는 다운로드 폴더에 있어요)"; exit 1 }
    $h = $p.MainWindowHandle

    # 4. 이전 작업이 아직 도는지 (최근 10분 안에 프로그램 기록이 바뀌었으면 진행 중으로 봄)
    $recent = Get-ChildItem "$AppDir\data", "$AppDir\logs", "$AppDir\output" -Recurse -File -ErrorAction SilentlyContinue |
              Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-10) -and $_.Name -notlike '*.sqlite3-shm' } | Select-Object -First 1
    if ($recent) { Send-Report "수학비서 타이핑: 건너뜀 - 이전 타이핑이 아직 진행 중이라 새로 시작하지 않았어요. 오늘 PDF $($pdfs.Count)개는 다운로드 폴더에 있어요."; exit 0 }

    if ($DryRun) { Send-Report "수학비서 타이핑 점검: 오늘 PDF $($pdfs.Count)개, 타이핑 창 열림, 진행 중인 작업 없음. 실제 실행이면 지금 시작했을 거예요."; exit 0 }

    # 5. 창을 맨 앞으로
    if (-not (Bring-Front $h)) { Start-Sleep 2; if (-not (Bring-Front $h)) { Send-Report "수학비서 타이핑: 실패 - 타이핑 창을 맨 앞으로 가져오지 못했어요."; exit 1 } }

    # 6. 01 Typing 전체 지우기 (확인 창이 뜨면 '예/확인')
    Click-At $BtnClearAll
    $dlg = Wait-Dialog $p.Id 3
    if ($dlg -ne [IntPtr]::Zero) {
        $root = [Windows.Automation.AutomationElement]::FromHandle($dlg)
        $btns = $root.FindAll([Windows.Automation.TreeScope]::Descendants, (New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::Button)))
        $yes = $btns | Where-Object { $_.Current.Name -match '^(예|확인|OK|Yes|지우기)' } | Select-Object -First 1
        if ($yes) { $yes.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Write-Log "지우기 확인: $($yes.Current.Name)" }
        else { Write-Log "지우기 확인 창 버튼을 못 찾음: $(($btns | ForEach-Object { $_.Current.Name }) -join ',')" }
        Start-Sleep 1
    }
    Bring-Front $h | Out-Null

    # 7. + 파일 추가 -> Windows 열기 창에 오늘 파일 이름 넣기
    # 열기 창의 '파일 이름' 칸(id 1148)은 Edit가 아니라 Pane으로 잡히므로 종류 구분 없이 id로 찾고,
    # 값 넣기(ValuePattern)가 안 되면 클립보드 붙여넣기로 넣는다. (2026-12-02 수정: 03:30 첫 실행 실패 원인)
    function Enter-DialogText([IntPtr]$dlgH, [string]$text) {
        $root = [Windows.Automation.AutomationElement]::FromHandle($dlgH)
        $cond = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::AutomationIdProperty, '1148')
        $els = $root.FindAll([Windows.Automation.TreeScope]::Descendants, $cond)
        if ($els.Count -eq 0) { throw '파일 이름 입력칸(1148)을 못 찾음' }
        $done = $false
        foreach ($e in $els) {
            if ($done) { break }
            $vp = $null
            try { if ($e.TryGetCurrentPattern([Windows.Automation.ValuePattern]::Pattern, [ref]$vp)) { $vp.SetValue($text); $done = $true } } catch {}
        }
        if (-not $done) {
            [AxWin]::SetForegroundWindow($dlgH) | Out-Null; Start-Sleep -Milliseconds 500
            foreach ($e in $els) { try { $e.SetFocus(); break } catch {} }
            Set-Clipboard -Value $text; Start-Sleep -Milliseconds 300
            [System.Windows.Forms.SendKeys]::SendWait('^a'); [System.Windows.Forms.SendKeys]::SendWait('^v')
        }
        Start-Sleep -Milliseconds 600
        [AxWin]::SetForegroundWindow($dlgH) | Out-Null; Start-Sleep -Milliseconds 300
        [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
    }
    # 파일 이름 입력칸은 약 260자까지만 받는다(2026-12-02: 20개 중 6개만 들어간 원인). 230자씩 나눠서 여러 번 추가한다.
    $chunks = @(); $cur = @(); $len = 0
    foreach ($pf in $pdfs) {
        $q = '"' + $pf.Name + '"'
        if ($cur.Count -gt 0 -and ($len + $q.Length + 1) -gt 230) { $chunks += ,$cur; $cur = @(); $len = 0 }
        $cur += $pf.Name; $len += $q.Length + 1
    }
    if ($cur.Count -gt 0) { $chunks += ,$cur }
    Write-Log "파일 이름을 $($chunks.Count)번에 나눠 추가"
    for ($ci = 0; $ci -lt $chunks.Count; $ci++) {
        if ($ci -gt 0) { Bring-Front $h | Out-Null; Start-Sleep 1 }
        Click-At $BtnAddFile
        $dlg = Wait-Dialog $p.Id 10
        if ($dlg -eq [IntPtr]::Zero) { Save-Screen $shot; Send-Report "수학비서 타이핑: 실패 - 파일 추가 창이 열리지 않았어요. ($($ci+1)/$($chunks.Count)번째)" $shot; exit 1 }
        Enter-DialogText $dlg $Downloads        # 다운로드 폴더로 이동
        Start-Sleep 2
        Enter-DialogText $dlg (($chunks[$ci] | ForEach-Object { '"' + $_ + '"' }) -join ' ')
        for ($i = 0; $i -lt 40 -and ([AxWin]::FindDialog($p.Id) -ne [IntPtr]::Zero); $i++) { Start-Sleep -Milliseconds 250 }
        if ([AxWin]::FindDialog($p.Id) -ne [IntPtr]::Zero) { Save-Screen $shot; Send-Report "수학비서 타이핑: 실패 - 파일 추가 창이 닫히지 않았어요. 화면을 확인해 주세요. ($($ci+1)/$($chunks.Count)번째)" $shot; exit 1 }
        Write-Log "추가 $($ci+1)/$($chunks.Count): $($chunks[$ci].Count)개"
        Start-Sleep 2
    }
    Write-Log "파일 $($pdfs.Count)개 추가 요청 완료"

    # 8. ▶ 작업 시작
    Bring-Front $h | Out-Null
    $clickTime = Get-Date
    Click-At $BtnStart
    Write-Log "작업 시작 클릭"

    # 9. 시작 확인: 5분 안에 프로그램 기록이 새로 생기면 시작된 것
    $started = $false
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep 10
        $new = Get-ChildItem "$AppDir\data", "$AppDir\logs" -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt $clickTime -and $_.Name -notlike '*.sqlite3*' } | Select-Object -First 1
        if ($new) { $started = $true; break }
    }
    Save-Screen $shot
    $schools = ($pdfs | ForEach-Object { if ($_.Name -match ' (\S+고) ') { $Matches[1] } }) -join ', '
    if ($started) { Send-Report "수학비서 타이핑: 성공 - 오늘 PDF $($pdfs.Count)개 자동 타이핑을 시작했어요. ($schools)" $shot }
    else { Send-Report "수학비서 타이핑: 확인 필요 - [작업 시작]을 눌렀지만 5분 동안 진행 기록이 없어요. 화면을 확인해 주세요. (PDF $($pdfs.Count)개)" $shot }
    # 10. 개수 확인: 프로그램이 받은 작업 수(첫 파일 완료 때 기록되는 '남은 N개' + 1)가 넣은 파일 수와 같은지 (최대 15분 대기)
    $total = $null
    for ($i = 0; $i -lt 90 -and $null -eq $total; $i++) {
        $rl = Get-ChildItem "$AppDir\logs" -Filter 'run_*.txt' -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt $clickTime } | Sort-Object LastWriteTime | Select-Object -First 1
        if ($rl) { $m = [regex]::Match((Get-Content $rl.FullName -Encoding UTF8 -TotalCount 3) -join ' ', '남은 (\d+)개'); if ($m.Success) { $total = [int]$m.Groups[1].Value + 1 } }
        if ($null -eq $total) { Start-Sleep 10 }
    }
    if ($null -eq $total) { Send-Report "수학비서 타이핑 확인: 프로그램이 받은 파일 수를 15분 안에 확인하지 못했어요. 타이핑 창을 확인해 주세요. (넣은 파일 $($pdfs.Count)개)" }
    elseif ($total -eq $pdfs.Count) { Send-Report "수학비서 타이핑 확인: 프로그램이 $total 개를 모두 받았어요. (넣은 파일 $($pdfs.Count)개와 일치)" }
    else { Save-Screen $shot; Send-Report "수학비서 타이핑 확인 필요: 넣은 파일은 $($pdfs.Count)개인데 프로그램이 받은 건 $total 개예요. 나머지는 다시 실행하면 이어서 처리돼요." $shot }
}
catch {
    Write-Log "오류: $($_.Exception.Message)"
    try { Save-Screen $shot } catch {}
    Send-Report "수학비서 타이핑: 실패 - 스크립트 오류: $($_.Exception.Message)" $shot
    exit 1
}
