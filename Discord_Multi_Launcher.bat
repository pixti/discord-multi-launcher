<# : batch part (ASCII only) - do not edit this part
@echo off
setlocal
title Discord Multi Launcher
set "MDL_SELF=%~f0"
set "MDL_ARGS=%*"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "& ([ScriptBlock]::Create([IO.File]::ReadAllText($env:MDL_SELF, [Text.Encoding]::UTF8)))"
if errorlevel 1 pause
exit /b
#>
# =====================================================================
#  Discord Multi Launcher v1.0   made by 히나냥
#
#  - 프로필 = 프로필 폴더 안의 폴더 하나. 개수 제한 없음.
#  - 프로필마다 로그인과 디코 설정이 따로 저장돼요. 웹 디코 로그인은 필요 없어요.
#  - 메뉴 없이 바로 켜기 (메뉴의 S 로 바탕화면 바로 가기를 자동으로 만들 수 있어요)
#      "...\Discord_Multi_Launcher.bat" stream sub1    프로필 이름 (여러 개 가능)
#      "...\Discord_Multi_Launcher.bat" --group        일괄 켜기
#      "...\Discord_Multi_Launcher.bat" 0              기본 디스코드
#  - 고칠 때는 UTF-8(BOM 없음)로 저장하고, 맨 위 batch 부분은 그대로 두세요.
# =====================================================================

# ------------------------------- 설정 --------------------------------
$DiscordDir   = Join-Path $env:LOCALAPPDATA 'Discord'   # 디스코드 설치 폴더
$ProfileRoot  = Join-Path $DiscordDir 'Profiles'        # 프로필 폴더 (다른 곳에 두려면 예: 'C:\DiscordProfiles')
$CloseSeconds = 3     # 다 켜진 뒤 창이 닫히기까지 기다리는 시간(초)
$WaitSeconds  = 25    # 디코가 떴는지 확인하며 기다리는 최대 시간(초)
# ---------------------------------------------------------------------

$ErrorActionPreference = 'Stop'
$AppName     = 'Discord Multi Launcher'
$Version     = 'v1.0'
$Author      = '히나냥'
$ExeName     = 'Discord.exe'
$UpdateExe   = Join-Path $DiscordDir 'Update.exe'
$MainDataDir = Join-Path $env:APPDATA 'discord'
$InfoName    = 'launcher-info.json'                    # 프로필마다 메모와 일괄 켜기 설정을 저장하는 파일
$MainInfo    = Join-Path $ProfileRoot 'launcher-main.json'
$MainKey     = '*main*'
$NameRule    = '^[A-Za-z][A-Za-z0-9_-]{0,31}$'
$MarkerRule  = '^[A-Za-z0-9_.-]+$'
$Inv         = [Globalization.CultureInfo]::InvariantCulture
$SelfPath    = [string]$env:MDL_SELF
$RootFull    = ''
$MainFull    = ''
$State       = @{ Notice = (New-Object 'System.Collections.Generic.List[object]'); Lock = $null; ShowOld = $false; Sizes = @{} }
$OldRule     = '^prof_\d{8}_\d{6}$'                    # 예전 실행기가 실행할 때마다 만든 폴더 이름
# 한글 자판 상태로 누른 글자를 영문 키로 바꾸기 (두벌식)
$JamoFrom    = 'ㅂㅃㅈㅉㄷㄸㄱㄲㅅㅆㅛㅕㅑㅐㅒㅔㅖㅁㄴㅇㄹㅎㅗㅓㅏㅣㅋㅌㅊㅍㅠㅜㅡ'
$JamoTo      = 'qqwweerrttyuiooppasdfghjklzxcvbnm'


# ============================ 화면 출력 ==============================

function Out-Text([string]$Text, [string]$Color = '') {
    if ($Color) { Write-Host $Text -NoNewline -ForegroundColor $Color } else { Write-Host $Text -NoNewline }
}

function Out-Line([string]$Text = '', [string]$Color = '') {
    if ($Color) { Write-Host $Text -ForegroundColor $Color } else { Write-Host $Text }
}

function Add-Notice([string]$Text, [string]$Color = 'Gray') {
    $State.Notice.Add(@($Text, $Color))
}

# Read-Input 는 '!' 로 시작하는 입력을 PowerShell 자체 명령으로 가로채서, 콘솔에서 줄을 그대로 읽어요
function Read-Input([string]$Prompt) {
    if ($Prompt) { Out-Text ($Prompt + ': ') }
    try { return $Host.UI.ReadLine() } catch { return [Console]::ReadLine() }
}

function Wait-Enter([string]$Text = '  Enter를 누르면 메뉴로 돌아가요 ') {
    Out-Text $Text 'DarkGray'
    [void](Read-Input '')
}

# 콘솔에서 한글은 두 칸을 차지해서, 칸 맞춤은 글자 수가 아니라 화면 폭으로 계산해요
function Get-Width([string]$Text) {
    if (-not $Text) { return 0 }
    $w = 0
    foreach ($ch in $Text.ToCharArray()) {
        $c = [int]$ch
        if (($c -ge 0x1100 -and $c -le 0x115F) -or ($c -ge 0x2E80 -and $c -le 0xA4CF) -or
            ($c -ge 0xAC00 -and $c -le 0xD7A3) -or ($c -ge 0xF900 -and $c -le 0xFAFF) -or
            ($c -ge 0xFE30 -and $c -le 0xFE4F) -or ($c -ge 0xFF00 -and $c -le 0xFF60) -or
            ($c -ge 0xFFE0 -and $c -le 0xFFE6)) { $w += 2 } else { $w += 1 }
    }
    return $w
}

function Format-Cell([string]$Text, [int]$Width) {
    if ($null -eq $Text) { $Text = '' }
    if ((Get-Width $Text) -gt $Width) {
        $cut = ''
        foreach ($ch in $Text.ToCharArray()) {
            if ((Get-Width ($cut + $ch)) -gt ($Width - 2)) { break }
            $cut += $ch
        }
        if ($cut.Length -gt 0 -and [char]::IsHighSurrogate($cut[$cut.Length - 1])) { $cut = $cut.Substring(0, $cut.Length - 1) }
        $Text = $cut + '..'
    }
    return $Text + (' ' * [Math]::Max(0, $Width - (Get-Width $Text)))
}

function Format-When($Time) {
    if ($null -eq $Time) { return '-' }
    $days = ((Get-Date).Date - $Time.Date).Days
    if ($days -eq 0) { return '오늘 ' + $Time.ToString('HH:mm', $Inv) }
    if ($days -eq 1) { return '어제 ' + $Time.ToString('HH:mm', $Inv) }
    if ($days -ge 2 -and $days -le 6) { return ([string]$days + '일 전') }
    if ($Time.Year -eq (Get-Date).Year) { return $Time.ToString('MM-dd HH:mm', $Inv) }
    return $Time.ToString('yyyy-MM-dd', $Inv)
}

function Format-Full($Time) {
    if ($null -eq $Time) { return '-' }
    return $Time.ToString('yyyy-MM-dd HH:mm', $Inv)
}

function Format-Size([double]$Bytes) {
    if ($Bytes -ge 1GB) { return ('{0:0.0} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:0} MB' -f ($Bytes / 1MB)) }
    return ('{0:0} KB' -f ($Bytes / 1KB))
}

function Write-Keys([string]$Head, $Pairs) {
    Out-Text $Head 'DarkGray'
    for ($i = 0; $i -lt $Pairs.Count; $i += 2) {
        Out-Text $Pairs[$i] 'Yellow'
        Out-Text (' ' + $Pairs[$i + 1]) 'Gray'
        if ($i + 2 -lt $Pairs.Count) { Out-Text '   ' }
    }
    Out-Line ''
}


# ============================ 입력 처리 ==============================

function Convert-Jamo([string]$Text) {
    if ($Text.Length -ne 1) { return $Text }
    $i = $JamoFrom.IndexOf($Text, [StringComparison]::Ordinal)
    if ($i -ge 0) { return $JamoTo.Substring($i, 1) }
    return $Text
}

function Test-Yes([string]$Text) {
    return ($Text.Trim() -match '^(y|yes|ok|ㅛ|ㅇ|ㅇㅇ|네|예|응|어)$')
}

function Confirm-Ask([string]$Prompt, [bool]$Default) {
    $a = Read-Input $Prompt
    if ($null -eq $a -or $a.Trim() -eq '') { return $Default }
    return (Test-Yes $a)
}

function Test-Key {
    try { return [Console]::KeyAvailable } catch { return $false }
}

function Clear-Keys {
    try { while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) } } catch { }
}

function Split-Input([string]$Raw) {
    $s = $Raw.Trim()
    if ($s.Length -gt 0) { $s = (Convert-Jamo $s.Substring(0, 1)) + $s.Substring(1) }
    if ($s -match '^([A-Za-z*?!])\s*(.*)$') {
        return @{ Cmd = $Matches[1].ToLowerInvariant(); Arg = $Matches[2].Trim() }
    }
    return @{ Cmd = ''; Arg = $s }
}

# '2', '1,3', '1-3', '1~3', '1 3 5' -> 번호 배열. 잘못되면 $null
function ConvertTo-Indexes([string]$Text, [int]$Max) {
    $list = New-Object 'System.Collections.Generic.List[int]'
    $tokens = @($Text -split '[,\s]+' | Where-Object { $_ -ne '' })
    if ($tokens.Count -eq 0) { return $null }
    foreach ($t in $tokens) {
        if ($t -match '^(\d{1,4})[-~](\d{1,4})$') {
            $a = [int]$Matches[1]; $b = [int]$Matches[2]
            if ($a -gt $b) { $tmp = $a; $a = $b; $b = $tmp }
            if ($b -gt $Max) { return $null }
            for ($i = $a; $i -le $b; $i++) { if (-not $list.Contains($i)) { $list.Add($i) } }
        } elseif ($t -match '^\d{1,4}$') {
            $i = [int]$t
            if ($i -gt $Max) { return $null }
            if (-not $list.Contains($i)) { $list.Add($i) }
        } else {
            return $null
        }
    }
    return ,$list.ToArray()
}

# 번호 입력을 프로필 목록으로. 'A' = 기본 디스코드를 뺀 전부. 취소나 잘못된 입력은 $null
function Select-Targets([string]$Arg, $Profiles, [string]$Prompt, [bool]$AllowAll) {
    $a = $Arg
    if ($a -eq '' -and $Prompt) {
        $a = Read-Input $Prompt
        if ($null -eq $a) { return $null }
        $a = $a.Trim()
    }
    if ($a -eq '') { return $null }
    if ($AllowAll -and (Convert-Jamo $a) -ieq 'a') {
        return ,@($Profiles | Where-Object { -not $_.IsMain })
    }
    $idx = ConvertTo-Indexes $a ($Profiles.Count - 1)
    if ($null -eq $idx) { Add-Notice ('없는 번호이거나 잘못 입력했어요: ' + $a) 'Yellow'; return $null }
    return ,@($idx | ForEach-Object { $Profiles[$_] })
}


# ============================ 프로필 정보 ============================

function Get-Label($P) {
    if ($P.IsMain) { return '기본 디스코드' }
    return $P.Name
}

function Get-InfoPath($P) {
    if ($P.IsMain) { return $MainInfo }
    return (Join-Path $P.Dir $InfoName)
}

function Read-Info([string]$Path) {
    $info = @{ Memo = ''; Group = $null }
    if (Test-Path -LiteralPath $Path) {
        try {
            $j = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json
            if ($null -ne $j.memo)  { $info.Memo  = [string]$j.memo }
            if ($null -ne $j.group) { $info.Group = ($j.group -eq $true) }
        } catch { }
    }
    return $info
}

function Save-Info($P, [string]$Memo, [bool]$Group) {
    $path = Get-InfoPath $P
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    $json = [pscustomobject]@{ memo = $Memo; group = $Group } | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($path, $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Get-CleanMemo([string]$Text) {
    if ($null -eq $Text) { return '' }
    $t = ($Text -replace '[\x00-\x1F\x7F]', ' ').Trim()
    if ($t.Length -gt 60) { $t = $t.Substring(0, 60) }
    return $t
}

# 마지막 사용 = 그 프로필 디코가 마지막으로 데이터를 쓴 시각
function Get-LastUsed([string]$DataDir) {
    $latest = $null
    foreach ($dir in @((Join-Path (Join-Path $DataDir 'Local Storage') 'leveldb'), $DataDir)) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        try {
            foreach ($f in [IO.Directory]::GetFiles($dir)) {
                $t = [IO.File]::GetLastWriteTime($f)
                if ($null -eq $latest -or $t -gt $latest) { $latest = $t }
            }
        } catch { }
    }
    return $latest
}

function Get-NaturalKey([string]$Name) {
    return [regex]::Replace($Name.ToLowerInvariant(), '\d+', { param($m) $m.Value.PadLeft(12, '0') })
}

# 0번 = 기본 디스코드, 1번부터 = 프로필 폴더 안의 폴더들 (이름순, sub2 < sub10)
function Get-Profiles {
    $mi = Read-Info $MainInfo
    [pscustomobject]@{
        Key = $MainKey; Name = '기본 디스코드'; IsMain = $true
        Dir = $MainDataDir; DataDir = $MainDataDir
        Memo = $mi.Memo; Group = ($mi.Group -ne $false)
        HasData = (Test-Path -LiteralPath $MainDataDir)
        Created = $null; LastUsed = (Get-LastUsed $MainDataDir)
    }
    if (-not (Test-Path -LiteralPath $ProfileRoot)) { return }
    # 이름순, 예전 prof_ 폴더는 맨 뒤
    # 목록에 넣었는지 따로 정한 적이 없으면: 직접 만든 프로필과 기본 디스코드는 목록에 있음, prof_ 폴더는 없음
    $items = foreach ($d in @(Get-ChildItem -LiteralPath $ProfileRoot -Directory -ErrorAction SilentlyContinue)) {
        $data = Join-Path $d.FullName 'discord'
        $info = Read-Info (Join-Path $d.FullName $InfoName)
        $isOld = $d.Name -match $OldRule
        $group = -not $isOld
        if ($null -ne $info.Group) { $group = [bool]$info.Group }
        $has = Test-Path -LiteralPath $data
        $last = $null
        if ($has) { $last = Get-LastUsed $data }
        $o = '0'
        if ($isOld) { $o = '1' }
        [pscustomobject]@{
            Key = $d.Name.ToLowerInvariant(); Name = $d.Name; IsMain = $false
            Dir = $d.FullName; DataDir = $data
            Memo = $info.Memo; Group = $group
            HasData = $has
            Created = $d.CreationTime; LastUsed = $last
            SortKey = $o + (Get-NaturalKey $d.Name)
        }
    }
    @($items) | Sort-Object -Property SortKey
}

function Test-OldProfile($P) {
    return (-not $P.IsMain -and $P.Name -match $OldRule)
}

# 화면에 보이는 목록: 처음엔 0번 기본 디스코드 + 일괄 관리 목록, L 을 누르면 전체
function Get-ViewList($All) {
    if ($State.ShowOld) { return @($All) }
    return @($All | Where-Object { $_.IsMain -or $_.Group })
}

# 일괄 켜기(A) 대상 = 일괄 관리 목록에 있는 것
function Get-GroupTargets($Profiles) {
    return @($Profiles | Where-Object { $_.Group })
}

# 'A -2', 'A -2,3', 'A -2 -3' 의 빼는 번호. 잘못되면 $null
function Get-ExcludeIndexes([string]$Text, [int]$Max) {
    if ($Text -notmatch '^-') { return $null }
    return (ConvertTo-Indexes ($Text -replace '-(\d)', ' $1') $Max)
}

function Get-AppDirs {
    if (-not (Test-Path -LiteralPath $DiscordDir)) { return }
    Get-ChildItem -LiteralPath $DiscordDir -Directory -Filter 'app-*' -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName $ExeName) } |
        Sort-Object -Descending -Property @{ Expression = { Get-VersionKey $_.Name } }
}

function Get-VersionKey([string]$Name) {
    $v = $null
    if ($Name.Length -gt 4 -and [version]::TryParse($Name.Substring(4), [ref]$v)) { return $v }
    return [version]'0.0'
}


# ======================= 켜져 있는지 확인하기 ========================
# 디코 프로세스의 명령줄로 어느 프로필인지 알아내요.
#  - 이 실행기로 켠 디코: 본체에 --mdl-profile=이름 표시가 붙어 있어요
#  - 다른 방법으로 켠 디코: 하위 프로세스의 --user-data-dir 경로로 알아내요

function Get-DiscordProcesses {
    $filter = "Name='" + $ExeName + "'"
    $items = $null
    try { $items = @(Get-CimInstance -ClassName Win32_Process -Filter $filter -ErrorAction Stop) } catch { $items = $null }
    if ($null -eq $items) {
        try { $items = @(Get-WmiObject -Class Win32_Process -Filter $filter -ErrorAction Stop) } catch { return $null }
    }
    return ,$items
}

function Resolve-DataKey([string]$Path) {
    try {
        $full = [IO.Path]::GetFullPath($Path.Trim().Trim('"')).TrimEnd('\', '/')
    } catch { return $null }
    if ($full -ieq $MainFull) { return $MainKey }
    $parent = [IO.Path]::GetDirectoryName($full)
    if (-not $parent) { return $null }
    $grand = [IO.Path]::GetDirectoryName($parent)
    if ($grand -and $grand.TrimEnd('\', '/') -ieq $RootFull) { return ([IO.Path]::GetFileName($parent)).ToLowerInvariant() }
    if ($parent.TrimEnd('\', '/') -ieq $RootFull) { return ([IO.Path]::GetFileName($full)).ToLowerInvariant() }
    return $null
}

# 결과: @{ 프로필키 = 본체 PID 목록 }
function ConvertTo-RunningMap($Procs) {
    $byId = @{}
    foreach ($pr in $Procs) { $byId[[int]$pr.ProcessId] = $pr }
    $map = @{}
    foreach ($pr in $Procs) {
        $cmd = [string]$pr.CommandLine
        if ($cmd -eq '') { continue }
        $key = $null
        $mainId = 0
        if ($cmd -notmatch '\s--type=') {
            if ($cmd -match '\s--mdl-profile=([A-Za-z0-9_.\-]+)') {
                $key = $Matches[1].ToLowerInvariant()
                $mainId = [int]$pr.ProcessId
            }
        } elseif ($cmd -match '\s--user-data-dir=(?:"([^"]+)"|(\S+))') {
            $dir = $Matches[1]
            if (-not $dir) { $dir = $Matches[2] }
            $key = Resolve-DataKey $dir
            $parentId = [int]$pr.ParentProcessId
            if ($key -and $byId.ContainsKey($parentId) -and ([string]$byId[$parentId].CommandLine) -notmatch '\s--type=') {
                $mainId = $parentId
            }
        }
        if ($key) {
            if (-not $map.ContainsKey($key)) { $map[$key] = New-Object 'System.Collections.Generic.List[int]' }
            if ($mainId -gt 0 -and -not $map[$key].Contains($mainId)) { $map[$key].Add($mainId) }
        }
    }
    return $map
}

# 프로세스 정보를 못 읽으면 $null
function Get-RunningMap {
    $procs = Get-DiscordProcesses
    if ($null -eq $procs) { return $null }
    return (ConvertTo-RunningMap $procs)
}

# 프로세스 정보를 못 읽었을 때만 쓰는 대체 확인 (로컬 저장소 잠금 파일)
function Test-DataLocked($P) {
    foreach ($base in @($P.DataDir, $P.Dir)) {
        $lock = Join-Path (Join-Path (Join-Path $base 'Local Storage') 'leveldb') 'LOCK'
        if (-not (Test-Path -LiteralPath $lock)) { continue }
        try {
            $fs = [IO.File]::Open($lock, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
            $fs.Close()
        } catch [System.IO.FileNotFoundException] {
        } catch [System.IO.DirectoryNotFoundException] {
        } catch [System.IO.IOException] {
            return $true
        } catch { }
    }
    return $false
}

function Test-Running($P, $Map) {
    if ($null -ne $Map) { return $Map.ContainsKey($P.Key) }
    return (Test-DataLocked $P)
}


# ============================== 켜기 =================================

# 실행기 창을 여러 개 띄워도 켜는 작업은 한 번에 하나씩 (같은 프로필이 두 번 켜지는 것 방지)
function Enter-LaunchLock {
    try {
        $m = New-Object System.Threading.Mutex($false, 'Local\MultiDiscordLauncher')
        $owned = $false
        try { $owned = $m.WaitOne(30000) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
        if ($owned) { $State.Lock = $m } else { $m.Dispose() }
    } catch { $State.Lock = $null }
}

function Exit-LaunchLock {
    if ($null -ne $State.Lock) {
        try { $State.Lock.ReleaseMutex() } catch { }
        try { $State.Lock.Dispose() } catch { }
        $State.Lock = $null
    }
}

function Start-DiscordProcess($P) {
    $inner = ''
    if ($P.IsMain) {
        [Environment]::SetEnvironmentVariable('DISCORD_USER_DATA_DIR', $null, 'Process')
    } else {
        [void][IO.Directory]::CreateDirectory($P.Dir)
        [Environment]::SetEnvironmentVariable('DISCORD_USER_DATA_DIR', $P.Dir, 'Process')
        $inner = '--multi-instance'
        if ($P.Name -match $MarkerRule) { $inner = $inner + ' --mdl-profile=' + $P.Name }
    }
    try {
        if (Test-Path -LiteralPath $UpdateExe) {
            $argLine = '--processStart ' + $ExeName
            if ($inner) { $argLine = $argLine + ' --process-start-args "' + $inner + '"' }
            Start-Process -FilePath $UpdateExe -ArgumentList $argLine -WorkingDirectory $DiscordDir
        } else {
            # Update.exe 가 없으면 가장 최신 app-* 폴더의 Discord.exe 를 직접 실행
            $app = @(Get-AppDirs) | Select-Object -First 1
            if ($null -eq $app) { throw '디스코드 실행 파일을 찾지 못했어요.' }
            $exe = Join-Path $app.FullName $ExeName
            if ($inner) { Start-Process -FilePath $exe -ArgumentList $inner -WorkingDirectory $app.FullName }
            else { Start-Process -FilePath $exe -WorkingDirectory $app.FullName }
        }
    } finally {
        [Environment]::SetEnvironmentVariable('DISCORD_USER_DATA_DIR', $null, 'Process')
    }
}

function Wait-ForStart($P, [int]$Seconds) {
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 500
        $map = Get-RunningMap
        if ($null -eq $map) { Start-Sleep -Seconds 2; return $true }
        if ($map.ContainsKey($P.Key)) { return $true }
    }
    return $false
}

function Invoke-Launch($Targets) {
    $result = @{ Launched = 0; Skipped = 0; Failed = 0 }
    Enter-LaunchLock
    try {
        $count = 0
        foreach ($p in $Targets) {
            Out-Line ''
            $label = Get-Label $p
            if (Test-Running $p (Get-RunningMap)) {
                $result.Skipped++
                Out-Text '  - ' 'DarkGray'
                Out-Text $label 'White'
                Out-Line '  이미 켜져 있어서 건너뛰어요. (작업 표시줄 오른쪽 트레이 확인)' 'DarkGray'
                continue
            }
            if ($count -gt 0) { Start-Sleep -Milliseconds 1000 }
            $count++
            Out-Text '  > ' 'Cyan'
            Out-Text $label 'White'
            Out-Line ' 켜는 중...'
            if (-not $p.IsMain) {
                Out-Line ('    경로: ' + $p.Dir) 'DarkGray'
                if (-not $p.HasData) { Out-Line '    처음 켜는 프로필이에요. 쓸 계정으로 한 번만 로그인하면 다음부터 자동 로그인돼요.' 'Yellow' }
            }
            try {
                Start-DiscordProcess $p
            } catch {
                $result.Failed++
                Out-Line ('    켜지 못했어요: ' + $_.Exception.Message) 'Red'
                continue
            }
            if (Wait-ForStart $p $WaitSeconds) {
                $result.Launched++
                Out-Line '    켜졌어요.' 'Green'
            } else {
                $result.Failed++
                Out-Line ('    ' + $WaitSeconds + '초 동안 디코가 뜨는 걸 확인하지 못했어요. 늦게 뜰 수도 있으니 조금 기다려 보세요.') 'Yellow'
            }
        }
    } finally {
        Exit-LaunchLock
    }
    return $result
}

# 성공하면 몇 초 뒤 창을 닫아요. 그 사이 키를 누르면 메뉴로 ($false)
function Wait-AutoClose([int]$Seconds, [string]$Head) {
    Clear-Keys
    for ($i = $Seconds; $i -gt 0; $i--) {
        Out-Text ("`r  " + $Head + ' ' + $i + '초 뒤 창이 닫혀요. 메뉴로 가려면 아무 키나 누르세요. ') 'Green'
        $end = (Get-Date).AddSeconds(1)
        while ((Get-Date) -lt $end) {
            if (Test-Key) { Clear-Keys; Out-Line ''; return $false }
            Start-Sleep -Milliseconds 50
        }
    }
    Out-Line ''
    return $true
}

function Invoke-LaunchAndFinish($Targets, [bool]$FromArgs = $false) {
    $r = Invoke-Launch $Targets
    Out-Line ''
    if ($r.Failed -gt 0) {
        if ($FromArgs) { Wait-Enter '  Enter를 누르면 메뉴를 열어요 ' } else { Wait-Enter }
        return
    }
    if ($r.Launched -eq 0) {
        if ($FromArgs) {
            if (Wait-AutoClose $CloseSeconds '새로 켠 디코가 없어요.') { exit 0 }
            return
        }
        Out-Line '  새로 켠 디코가 없어요.' 'DarkGray'
        Wait-Enter
        return
    }
    if (Wait-AutoClose $CloseSeconds '완료!') { exit 0 }
}


# ============================== 끄기 =================================

function Stop-DiscordTree([int]$RootId, $Procs) {
    $kids = @{}
    foreach ($pr in $Procs) {
        $pp = [int]$pr.ParentProcessId
        if (-not $kids.ContainsKey($pp)) { $kids[$pp] = New-Object 'System.Collections.Generic.List[int]' }
        $kids[$pp].Add([int]$pr.ProcessId)
    }
    $order = New-Object 'System.Collections.Generic.List[int]'
    $queue = New-Object 'System.Collections.Generic.Queue[int]'
    $queue.Enqueue($RootId)
    while ($queue.Count -gt 0) {
        $id = $queue.Dequeue()
        if ($order.Contains($id)) { continue }
        $order.Add($id)
        if ($kids.ContainsKey($id)) { foreach ($k in $kids[$id]) { $queue.Enqueue($k) } }
    }
    # 본체를 먼저 끄면 하위 프로세스가 다시 살아나지 않아요
    foreach ($id in $order) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }
}

function Invoke-Stop($Targets, [bool]$NoConfirm = $false) {
    $procs = Get-DiscordProcesses
    if ($null -eq $procs) {
        Add-Notice '디코 프로세스 정보를 읽지 못해서 끌 수 없어요. 트레이 아이콘을 우클릭해서 종료해 주세요.' 'Yellow'
        return
    }
    $map = ConvertTo-RunningMap $procs
    $todo = @($Targets | Where-Object { $map.ContainsKey($_.Key) })
    if ($todo.Count -eq 0) { Add-Notice '고른 디코는 이미 꺼져 있어요.' 'DarkGray'; return }
    Out-Line ''
    Out-Line ('  끌 디코: ' + (($todo | ForEach-Object { Get-Label $_ }) -join ', ')) 'White'
    Out-Line '  강제로 종료해요. 방금 바꾼 디코 설정은 저장되지 않을 수도 있어요.' 'DarkGray'
    if (-not $NoConfirm) {
        if (@($todo | Where-Object { $_.IsMain }).Count -gt 0) {
            Out-Line '  기본 디스코드(본계)도 같이 꺼져요.' 'Yellow'
            if (-not (Confirm-Ask '  끌까요? (y/N)' $false)) { return }
        } elseif (-not (Confirm-Ask '  끌까요? (Y/n)' $true)) { return }
    }
    foreach ($p in $todo) {
        $ids = $map[$p.Key]
        if ($ids.Count -eq 0) {
            Add-Notice ((Get-Label $p) + ': 프로세스를 찾지 못했어요. 트레이 아이콘을 우클릭해서 종료해 주세요.') 'Yellow'
            continue
        }
        foreach ($id in $ids) { Stop-DiscordTree $id $procs }
    }
    $deadline = (Get-Date).AddSeconds(10)
    $leftKeys = @()
    do {
        Start-Sleep -Milliseconds 500
        $now = Get-RunningMap
        $leftKeys = @($todo | Where-Object { $null -ne $now -and $now.ContainsKey($_.Key) } | ForEach-Object { $_.Key })
    } while ($leftKeys.Count -gt 0 -and (Get-Date) -lt $deadline)
    foreach ($p in $todo) {
        if ($leftKeys -contains $p.Key) { Add-Notice ((Get-Label $p) + ': 아직 안 꺼졌어요. 잠시 뒤 Enter로 새로고침해 보세요.') 'Yellow' }
        else { Add-Notice ((Get-Label $p) + ': 껐어요.') 'Green' }
    }
}


# ============================ 관리 기능 ==============================

function Get-SuggestedName {
    for ($i = 1; $i -lt 1000; $i++) {
        $n = 'sub' + $i
        if (-not (Test-Path -LiteralPath (Join-Path $ProfileRoot $n))) { return $n }
    }
    return 'sub'
}

function Test-NewName([string]$Name) {
    if ($Name -notmatch $NameRule) { return '이름은 영문으로 시작하고 영문/숫자/-/_ 만 쓸 수 있어요. (최대 32자)' }
    if ($Name -match '^(con|prn|aux|nul|com[1-9]|lpt[1-9])$') { return '윈도우에서 폴더 이름으로 쓸 수 없는 이름이에요.' }
    if (Test-Path -LiteralPath (Join-Path $ProfileRoot $Name)) { return ('[' + $Name + '] 프로필이 이미 있어요.') }
    return ''
}

function New-ProfileInteractive {
    Out-Line ''
    Out-Line '  [새 프로필 만들기]' 'Cyan'
    Out-Line '  이름은 영문으로 시작하고 영문/숫자/-/_ 만 써요. 예) stream, game_alt' 'DarkGray'
    Out-Line '  계정 이름 같은 한글 설명은 다음에 나오는 메모에 쓰면 돼요.' 'DarkGray'
    $suggest = Get-SuggestedName
    while ($true) {
        $name = Read-Input ('  이름 (그냥 Enter = ' + $suggest + ', 0 = 취소)')
        if ($null -eq $name) { return }
        $name = $name.Trim()
        if ($name -eq '0') { return }
        if ($name -eq '') { $name = $suggest }
        $err = Test-NewName $name
        if (-not $err) { break }
        Out-Line ('  ' + $err) 'Yellow'
    }
    $memo = Read-Input '  메모 (예: 방송용 부계. 없으면 그냥 Enter)'
    $dir = Join-Path $ProfileRoot $name
    [void][IO.Directory]::CreateDirectory($dir)
    $memo = Get-CleanMemo $memo
    if ($memo) { Save-Info ([pscustomobject]@{ IsMain = $false; Dir = $dir }) $memo $true }
    Out-Line ('  만들었어요: ' + $dir) 'Green'
    if (Confirm-Ask '  지금 바로 켤까요? (Y/n)' $true) {
        $target = @(Get-Profiles) | Where-Object { $_.Key -eq $name.ToLowerInvariant() } | Select-Object -First 1
        if ($null -ne $target) { Invoke-LaunchAndFinish @($target) }
    } else {
        Add-Notice ('[' + $name + '] 프로필을 만들었어요. 번호를 눌러 켜면 돼요.') 'Green'
    }
}

function Edit-Memo($P) {
    Out-Line ''
    Out-Line ('  [' + (Get-Label $P) + '] 메모') 'Cyan'
    $cur = $P.Memo
    if (-not $cur) { $cur = '(없음)' }
    Out-Line ('  지금 메모: ' + $cur)
    $m = Read-Input '  새 메모 (그냥 Enter = 그대로, - = 지우기)'
    if ($null -eq $m) { return }
    $m = $m.Trim()
    if ($m -eq '') { return }
    if ($m -eq '-') { $m = '' }
    Save-Info $P (Get-CleanMemo $m) $P.Group
    if ($m) { Add-Notice ((Get-Label $P) + ' 메모를 저장했어요.') 'Green' }
    else { Add-Notice ((Get-Label $P) + ' 메모를 지웠어요.') 'Green' }
}

function Switch-Group($Targets, $Profiles) {
    foreach ($p in $Targets) {
        $new = -not $p.Group
        Save-Info $p $p.Memo $new
        if ($new) { Add-Notice ('일괄 관리 목록에 넣었어요: ' + (Get-Label $p) + '  (이제 A 로 같이 켜져요)') 'Green' }
        elseif ($p.IsMain) { Add-Notice ('일괄 관리 목록에서 뺐어요: ' + (Get-Label $p)) 'DarkGray' }
        else { Add-Notice ('일괄 관리 목록에서 뺐어요: ' + (Get-Label $p) + '  (L 전체 목록에서 다시 넣을 수 있어요)') 'DarkGray' }
    }
}

function Open-Folder([string]$Path) {
    Invoke-Item -LiteralPath $Path
}

function New-LauncherShortcut([string]$FileName, [string]$Arguments, [string]$Description) {
    if (-not $SelfPath -or -not (Test-Path -LiteralPath $SelfPath)) { throw '실행기 파일 위치를 알 수 없어서 바로 가기를 만들 수 없어요.' }
    $desktop = [Environment]::GetFolderPath('Desktop')
    $path = Join-Path $desktop ($FileName + '.lnk')
    $existed = Test-Path -LiteralPath $path
    $cmdExe = $env:ComSpec
    if (-not $cmdExe) { $cmdExe = Join-Path $env:SystemRoot 'System32\cmd.exe' }
    $shell = New-Object -ComObject WScript.Shell
    try {
        $lnk = $shell.CreateShortcut($path)
        # cmd.exe 를 거치게 해서 작업 표시줄에도 고정할 수 있어요
        $lnk.TargetPath = $cmdExe
        $lnk.Arguments = '/c ""' + $SelfPath + '" ' + $Arguments + '"'
        $lnk.WorkingDirectory = [IO.Path]::GetDirectoryName($SelfPath)
        $ico = Join-Path $DiscordDir 'app.ico'
        if (Test-Path -LiteralPath $ico) { $lnk.IconLocation = $ico + ',0' }
        elseif (Test-Path -LiteralPath $UpdateExe) { $lnk.IconLocation = $UpdateExe + ',0' }
        $lnk.Description = $Description
        $lnk.Save()
    } finally {
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
    }
    if ($existed) { return ('바로 가기를 새로 고쳤어요: ' + $path) }
    return ('바탕화면에 바로 가기를 만들었어요: ' + $path)
}

function New-ProfileShortcut($P) {
    if ($P.IsMain) {
        $file = '디코 - 기본 디스코드'
        $arg = '0'
    } else {
        $file = '디코 - ' + $P.Name
        $arg = $P.Name
        if ($arg -match '\s') { $arg = '"' + $arg + '"' }
    }
    Add-Notice (New-LauncherShortcut $file $arg ('멀티 디코 실행기: ' + (Get-Label $P))) 'Green'
}

function Get-FolderSize([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return 0 }
    try {
        $sum = [long]0
        $di = New-Object System.IO.DirectoryInfo($Path)
        foreach ($f in $di.EnumerateFiles('*', [IO.SearchOption]::AllDirectories)) { $sum += $f.Length }
        return $sum
    } catch { }
    # 읽을 수 없는 폴더가 섞여 있으면 느린 방법으로 다시 계산
    $sum = (Get-ChildItem -LiteralPath $Path -Recurse -File -Force -ErrorAction SilentlyContinue |
            Measure-Object -Property Length -Sum).Sum
    if ($null -eq $sum) { return 0 }
    return $sum
}

# 목록의 용량 칸: 한 번 계산한 값은 그 프로필이 다시 쓰이기 전까지 (켜져 있으면 1분) 다시 쓰지 않아요
function Get-CachedSize($P) {
    $key = $P.Dir.ToLowerInvariant()
    $now = Get-Date
    $stamp = 0
    if ($null -ne $P.LastUsed) { $stamp = $P.LastUsed.Ticks }
    if ($State.Sizes.ContainsKey($key)) {
        $e = $State.Sizes[$key]
        if ($e.Stamp -eq $stamp -or ($now - $e.Time).TotalSeconds -lt 60) { return $e.Size }
    }
    $size = Get-FolderSize $P.Dir
    $State.Sizes[$key] = @{ Size = $size; Time = $now; Stamp = $stamp }
    return $size
}

function Show-Field([string]$Label, [string]$Value) {
    Out-Text ('    ' + (Format-Cell $Label 13)) 'DarkGray'
    Out-Line $Value
}

function Show-Info($P, $Map) {
    Out-Line ''
    Out-Line ('  [' + (Get-Label $P) + ']') 'Cyan'
    $state = '꺼짐'
    if (Test-Running $P $Map) {
        $state = '켜짐'
        if ($null -ne $Map -and $Map[$P.Key].Count -gt 0) { $state = $state + ' (PID ' + (($Map[$P.Key]) -join ', ') + ')' }
    } elseif (-not $P.IsMain -and -not $P.HasData) {
        $state = '새 프로필 (아직 한 번도 안 켰어요)'
    }
    $memo = $P.Memo
    if (-not $memo) { $memo = '-' }
    $grp = '안 함'
    if ($P.Group) { $grp = '포함 (*)' }
    Show-Field '경로' $P.Dir
    Show-Field '상태' $state
    Show-Field '메모' $memo
    Show-Field '일괄 켜기' $grp
    if (-not $P.IsMain) { Show-Field '만든 날짜' (Format-Full $P.Created) }
    Show-Field '마지막 사용' (Format-Full $P.LastUsed)
    Out-Text ('    ' + (Format-Cell '용량' 13) + '계산 중...') 'DarkGray'
    $size = Get-FolderSize $P.Dir
    Out-Text ("`r    " + (Format-Cell '용량' 13)) 'DarkGray'
    Out-Line (Format-Cell (Format-Size $size) 20)
}

function Get-DiscordVersionText {
    $app = @(Get-AppDirs) | Select-Object -First 1
    if ($null -eq $app) { return '버전 확인 불가' }
    return $app.Name
}

function Show-HelpRow([string]$Key, [string]$Text) {
    Out-Text ('    ' + (Format-Cell $Key 12)) 'Yellow'
    Out-Line $Text
}

function Show-Help {
    Clear-Host
    $pad = ' ' * 16
    Out-Line ''
    Out-Line ('  [도움말]  ' + $AppName + ' ' + $Version + '   made by ' + $Author) 'Cyan'
    Out-Line ''
    Out-Line '    n, m = 목록 왼쪽에 있는 번호예요. 0 = 기본 디스코드' 'Gray'
    Out-Line '    일괄 관리 목록 = 평소에 같이 켜는 디스코드 묶음. 처음 화면에는 이 목록만 보이고 A 로 한 번에 켜져요.' 'Gray'
    Out-Line '    목록에 넣고 뺀 설정은 프로필 폴더 안의 launcher-info.json 에 저장돼요 (기본 디스코드는 Profiles\launcher-main.json).' 'Gray'
    Out-Line ''
    Out-Line '  켜기'
    Show-HelpRow 'A' '일괄 켜기 (일괄 관리 목록에 있는 것 전부)'
    Show-HelpRow 'A -n' 'n번 제외하고 일괄 켜기 (예: A -0 / 여러 개는 A -2,3)'
    Show-HelpRow 'n' 'n번 켜기 (예: 2)'
    Show-HelpRow 'n,m' '여러 개 켜기. 개수 제한 없어요 (예: 1,3,4 / 2,3,8,9)'
    Out-Line ($pad + '이미 켜진 건 건너뛰고, 다 켜지면 ' + $CloseSeconds + '초 뒤 창이 저절로 닫혀요. (아무 키 = 메뉴로)') 'Gray'
    Out-Line ''
    Out-Line '  끄기 (트레이에 숨어 있어도 꺼져요)'
    Show-HelpRow 'X A' '일괄 끄기. 켜져 있는 디스코드를 기본 디스코드까지 전부 바로 꺼요.'
    Show-HelpRow 'X -n' 'n번 제외하고 일괄 끄기 (예: X -0 = 기본 디스코드만 남기고 끄기)'
    Show-HelpRow 'X n' 'n번 끄기 (한 번 물어봐요)'
    Show-HelpRow 'X n,m' '여러 개 끄기'
    Out-Line ''
    Out-Line '  관리'
    Show-HelpRow '!n' 'n번을 일괄 관리 목록에 추가 (이미 있다면 삭제). 0번 기본 디스코드도 돼요.'
    Show-HelpRow 'N' '새 디스코드 프로필 생성 (이름은 영문/숫자/-/_ 만). 만들면 목록에 바로 들어가요.'
    Show-HelpRow 'M n' 'n번 메모 작성 (한글 가능. 계정 이름이나 용도)'
    Show-HelpRow 'S n' 'n번 바탕화면에 바로 가기 생성 (S A = 일괄 켜기 바로 가기)'
    Show-HelpRow 'I n' 'n번 프로필 정보 확인 (경로, 만든 날짜, 마지막 사용, 용량)'
    Show-HelpRow 'O' '프로필 폴더 열기. 이름 바꾸기와 삭제는 열린 탐색기에서 직접 해요.'
    Show-HelpRow 'O n' 'n번 프로필 폴더 열기'
    Show-HelpRow 'L' '디스코드 프로필 전체 목록 보기 (예전 prof_ 폴더 포함). 다시 L = 돌아가기'
    Out-Line ($pad + '번호는 지금 보고 있는 목록 기준이에요. L 목록에서 !n 으로 넣고 빼면 돼요.') 'Gray'
    Show-HelpRow 'Enter' '새로 고침'
    Show-HelpRow 'Q' '닫기'
    Out-Line ''
    Out-Line '  알아 두면 좋은 점'
    Out-Line '    - 한글 자판 상태로 눌러도 돼요. (ㅁ = A, ㅌ = X, ㅜ = N ...)' 'Gray'
    Out-Line '    - 마지막 사용 = 그 프로필 디코가 마지막으로 켜져 있던 때예요.' 'Gray'
    Out-Line '    - 디스코드 설치 폴더와 기본 디코 데이터 폴더는 윈도우 기본 위치에서 자동으로 찾아요.' 'Gray'
    Out-Line '    - 디코가 업데이트되면 app-1.0.xxxx 폴더가 새로 생기고, 모든 프로필이 그 새 버전으로 켜져요.' 'Gray'
    Out-Line '      프로필 폴더에는 로그인과 설정만 들어 있어서 다시 만들 필요가 없어요.' 'Gray'
    Out-Line '      프로필 이름 제한(영문)은 N 으로 새로 만들 때만이고, 탐색기에서 만든 폴더도 쓸 수 있어요.' 'Gray'
    Out-Line '    - 켜져 있는 프로필은 폴더 이름을 바꾸거나 지울 수 없어요. 먼저 X 로 끄세요.' 'Gray'
    Out-Line '    - 폴더 이름을 바꾸거나 이 실행기 파일을 옮기면, 바로 가기는 S 로 다시 만들어야 해요.' 'Gray'
    Out-Line '    - 디코 설정의 "트레이로 최소화"가 켜져 있으면 창을 닫아도 [켜짐]으로 남아요.' 'Gray'
    Out-Line '      완전히 끄려면 여기서 X 번호를 쓰세요.' 'Gray'
    Out-Line ''
    Show-Field '실행기 파일' $SelfPath
    Show-Field '기본 디코' $MainDataDir
    Show-Field '디스코드' ($DiscordDir + '  (' + (Get-DiscordVersionText) + ')')
    Show-Field '프로필 폴더' $ProfileRoot
    Show-Field 'PowerShell' ([string]$PSVersionTable.PSVersion)
    Out-Line ''
    Wait-Enter
}


# ============================== 메뉴 =================================

function Get-ConsoleWidth {
    $w = 0
    try { $w = [int]$Host.UI.RawUI.WindowSize.Width } catch { $w = 0 }
    if ($w -lt 60) { $w = 80 }
    return $w
}

function Show-PathRow([string]$Label, [string]$Value, [string]$Note) {
    Out-Text ('  ' + (Format-Cell $Label 22)) 'DarkGray'
    Out-Text $Value
    if ($Note) { Out-Text ('  ' + $Note) 'DarkGray' }
    Out-Line ''
}

function Write-TableBorder($Widths) {
    $s = '  +'
    foreach ($w in $Widths) { $s += ('-' * $w) + '+' }
    Out-Line $s 'DarkGray'
}

# 명령 안내: 창이 넓으면 표 3칸, 좁으면 위아래로
function Write-KeyTable {
    $heads = @('켜기', '끄기', '관리')
    $cols = @(
        @(@('A', '일괄 켜기'), @('A -n', 'n번 제외하고 일괄 켜기'), @('A -n,m', '여러 개 제외하고 일괄 켜기'), @('n', 'n번 켜기'), @('n,m', '여러 개 켜기 (예: 1,3,4)')),
        @(@('X A', '일괄 끄기 (켜진 것 전부)'), @('X -n', 'n번 제외하고 일괄 끄기'), @('X n', 'n번 끄기'), @('X n,m', '여러 개 끄기')),
        @(@('!n', 'n번 일괄 관리 목록에 추가'), @('', '(이미 있다면 삭제)'), @('N', '새 디스코드 프로필 생성'), @('', '(영문/숫자/-/_ 만)'), @('M n', 'n번 메모 작성 (한글 가능)'), @('S n', 'n번 바탕화면에 바로 가기 생성'), @('I n', 'n번 프로필 정보 확인'), @('O', '프로필 폴더 열기 (삭제, 편집)'), @('O n', 'n번 프로필 폴더 열기'))
    )
    $keyW   = @(8, 7, 5)
    $widths = @(36, 33, 37)
    if ((Get-ConsoleWidth) -ge 114) {
        $rows = 0
        foreach ($c in $cols) { if ($c.Count -gt $rows) { $rows = $c.Count } }
        Write-TableBorder $widths
        Out-Text '  |' 'DarkGray'
        for ($j = 0; $j -lt 3; $j++) {
            Out-Text (' ' + (Format-Cell $heads[$j] ($widths[$j] - 1))) 'Cyan'
            Out-Text '|' 'DarkGray'
        }
        Out-Line ''
        Write-TableBorder $widths
        for ($r = 0; $r -lt $rows; $r++) {
            Out-Text '  |' 'DarkGray'
            for ($j = 0; $j -lt 3; $j++) {
                $k = ''; $d = ''
                if ($r -lt $cols[$j].Count) { $k = $cols[$j][$r][0]; $d = $cols[$j][$r][1] }
                $dc = 'Gray'
                if ($k -eq '') { $dc = 'DarkGray' }
                Out-Text (' ' + (Format-Cell $k $keyW[$j])) 'Yellow'
                Out-Text (Format-Cell $d ($widths[$j] - 1 - $keyW[$j])) $dc
                Out-Text '|' 'DarkGray'
            }
            Out-Line ''
        }
        Write-TableBorder $widths
    } else {
        for ($j = 0; $j -lt 3; $j++) {
            Out-Line ('  [' + $heads[$j] + ']') 'Cyan'
            foreach ($row in $cols[$j]) {
                $dc = 'Gray'
                if ($row[0] -eq '') { $dc = 'DarkGray' }
                Out-Text ('    ' + (Format-Cell $row[0] 8)) 'Yellow'
                Out-Line $row[1] $dc
            }
        }
    }
    $lText = '디스코드 프로필 목록 확인하기'
    if ($State.ShowOld) { $lText = '일괄 관리 목록으로 돌아가기' }
    Write-Keys '   ' @('Enter', '새로 고침', 'L', $lText, '?', '도움말', 'Q', '닫기')
}

function Show-Menu($Profiles, $All, $Map) {
    Clear-Host
    # 칸 너비: 번호 8 + 이름 22 + 상태 11 + 마지막 사용 13 + 용량 10 = 64, 나머지는 메모 (창 너비에 맞춤)
    $memoWidth = [Math]::Max(16, [Math]::Min(40, (Get-ConsoleWidth) - 65))
    $bar = '  ' + ('-' * (62 + $memoWidth))
    Out-Line ''
    Out-Text ('  ' + $AppName + ' ') 'Cyan'
    Out-Text $Version 'DarkCyan'
    Out-Line ('   made by ' + $Author) 'Magenta'
    Out-Line ''
    Show-PathRow '디스코드 경로' $DiscordDir ('(ver : ' + (Get-DiscordVersionText) + ')')
    Show-PathRow '기본 디스코드 데이터' $MainDataDir ''
    Show-PathRow '디스코드 프로필 폴더' $ProfileRoot ''
    if ($null -eq $Map) { Out-Line '  (디코 프로세스 정보를 읽지 못해서 켜짐/꺼짐이 정확하지 않을 수 있어요)' 'DarkYellow' }
    Out-Line ''
    Write-KeyTable
    Out-Line ''
    if ($State.ShowOld) {
        Out-Text '  [전체 디스코드 프로필 목록]' 'Cyan'
        Out-Line '   * = 일괄 관리 목록에 있는 것.  !n 으로 넣고 빼요.  L = 돌아가기' 'DarkGray'
    } else {
        Out-Line '  [일괄 관리 목록]' 'Cyan'
    }
    Out-Line $bar 'DarkGray'
    Out-Line ('  ' + (Format-Cell '번호' 6) + (Format-Cell '이름' 22) + (Format-Cell '상태' 11) + (Format-Cell '마지막 사용' 13) + (Format-Cell '용량' 10) + '메모') 'DarkGray'
    Out-Line $bar 'DarkGray'
    for ($i = 0; $i -lt $Profiles.Count; $i++) {
        $p = $Profiles[$i]
        $mark = ' '
        if ($p.Group) { $mark = '*' }
        Out-Text ('  ' + ([string]$i).PadLeft(3) + ' ' + $mark + ' ') 'Gray'
        $nameColor = 'White'
        if (-not $p.Group) { $nameColor = 'DarkGray' } elseif ($p.IsMain) { $nameColor = 'Cyan' }
        Out-Text ((Format-Cell (Get-Label $p) 20) + '  ') $nameColor
        if (Test-Running $p $Map) { Out-Text ((Format-Cell '켜짐' 9) + '  ') 'Green' }
        elseif (-not $p.IsMain -and -not $p.HasData) { Out-Text ((Format-Cell '새 프로필' 9) + '  ') 'Yellow' }
        else { Out-Text ((Format-Cell '꺼짐' 9) + '  ') 'DarkGray' }
        Out-Text ((Format-Cell (Format-When $p.LastUsed) 11) + '  ') 'Gray'
        $sizeText = '-'
        if ($p.HasData) { $sizeText = Format-Size (Get-CachedSize $p) }
        Out-Text ((Format-Cell $sizeText 8) + '  ') 'DarkCyan'
        $memo = (Format-Cell $p.Memo $memoWidth).TrimEnd()
        Out-Line $memo 'Gray'
    }
    $others = @($All | Where-Object { -not $_.IsMain })
    $named = @($others | Where-Object { -not (Test-OldProfile $_) }).Count
    $outside = @($others | Where-Object { -not $_.Group })
    $outsideOld = @($outside | Where-Object { Test-OldProfile $_ }).Count
    if ($named -eq 0) {
        Out-Line '        아직 직접 만든 프로필이 없어요. N 을 입력해 만들어 보세요.' 'Yellow'
    }
    if (-not $State.ShowOld -and $outside.Count -gt 0) {
        $t = '+ 일괄 관리 목록에 없는 프로필 ' + $outside.Count + '개는 L 로 볼 수 있어요.'
        if ($outsideOld -gt 0) { $t = '+ 예전 실행기가 만든 prof_ 폴더 ' + $outsideOld + '개를 포함해, 일괄 관리 목록에 없는 프로필 ' + $outside.Count + '개는 L 로 볼 수 있어요.' }
        Out-Line ('  ' + $t) 'DarkGray'
    }
    Out-Line $bar 'DarkGray'
    Out-Line '  A 를 입력하면 일괄 관리 목록에 들어 있는 디스코드를 모두 켜요. A -0 처럼 입력하면 그 번호만 빼고 켜요.' 'Gray'
    $g = @(Get-GroupTargets $All)
    $names = '없음'
    if ($g.Count -gt 0) { $names = ($g | ForEach-Object { Get-Label $_ }) -join ', ' }
    Out-Text '    지금 A 로 켜지는 것: ' 'DarkGray'
    Out-Line (Format-Cell $names 60).TrimEnd() 'White'
    if ($outside.Count -gt 0) { Out-Line '  안 쓰는 디스코드 프로필 폴더는 용량을 많이 차지하니까 지우는 걸 추천해요. (O 로 폴더 열기)' 'DarkGray' }
    if ($State.Notice.Count -gt 0) {
        Out-Line ''
        foreach ($n in $State.Notice) { Out-Line ('  ' + $n[0]) $n[1] }
        $State.Notice.Clear()
    }
    Out-Line ''
}

function Invoke-MenuInput([string]$Raw, $Profiles, $All, $Map) {
    $word = $Raw.Trim().ToLowerInvariant()
    if (@('quit', 'exit', '종료', '닫기') -contains $word) { exit 0 }
    if (@('help', '도움말') -contains $word) { Show-Help; return }
    $in = Split-Input $Raw
    # 번호를 받지 않는 명령 뒤에 글자가 더 붙어 있으면 (예: abc) 잘못 누른 것으로 봐요
    if (@('n', 'q', 'r', 'h', '?', 'l') -contains $in.Cmd -and $in.Arg -ne '') {
        Add-Notice ('모르는 명령이에요: ' + $Raw.Trim() + '   (? = 도움말)') 'Yellow'
        return
    }
    switch ($in.Cmd) {
        '' {
            if ($in.Arg -eq '') { return }
            $idx = ConvertTo-Indexes $in.Arg ($Profiles.Count - 1)
            if ($null -eq $idx) { Add-Notice ('없는 번호이거나 잘못 입력했어요: ' + $in.Arg) 'Yellow'; return }
            Invoke-LaunchAndFinish @($idx | ForEach-Object { $Profiles[$_] })
        }
        'r' { return }
        'l' { $State.ShowOld = -not $State.ShowOld }
        'q' { exit 0 }
        'h' { Show-Help }
        '?' { Show-Help }
        'a' {
            $t = @(Get-GroupTargets $Profiles)
            if ($in.Arg -ne '') {
                $ex = Get-ExcludeIndexes $in.Arg ($Profiles.Count - 1)
                if ($null -eq $ex) { Add-Notice ('잘못 입력했어요: ' + $Raw.Trim() + '   (예: A -2 = 2번 빼고 일괄 켜기)') 'Yellow'; return }
                $exKeys = @($ex | ForEach-Object { $Profiles[$_].Key })
                $t = @($t | Where-Object { $exKeys -notcontains $_.Key })
            }
            if ($t.Count -eq 0) { Add-Notice '켤 프로필이 없어요. !n 으로 일괄 관리 목록에 넣거나 N 으로 새로 만들어 주세요.' 'Yellow'; return }
            Invoke-LaunchAndFinish $t
        }
        'n' { New-ProfileInteractive }
        'o' {
            if ($in.Arg -eq '') {
                Open-Folder $ProfileRoot
                Add-Notice ('탐색기로 열었어요: ' + $ProfileRoot) 'DarkGray'
                return
            }
            $t = Select-Targets $in.Arg $Profiles '' $false
            if ($null -eq $t) { return }
            foreach ($p in $t) {
                if (Test-Path -LiteralPath $p.Dir) { Open-Folder $p.Dir; Add-Notice ('탐색기로 열었어요: ' + $p.Dir) 'DarkGray' }
                else { Add-Notice ('폴더가 없어요: ' + $p.Dir) 'Yellow' }
            }
        }
        'x' {
            $a = $in.Arg
            if ($a -eq '') {
                $a = Read-Input '  끌 번호 (예: 2 / 1,3 / A = 켜진 것 전부 / -0 = 기본 디스코드 빼고 전부)'
                if ($null -eq $a) { return }
                $a = $a.Trim()
                if ($a -eq '') { return }
            }
            $k = (Convert-Jamo $a).ToLowerInvariant()
            if ($k -eq 'a') { Invoke-Stop @($All) $true; return }
            if ($a -match '^-') {
                $ex = Get-ExcludeIndexes $a ($Profiles.Count - 1)
                if ($null -eq $ex) { Add-Notice ('잘못 입력했어요: ' + $Raw.Trim() + '   (예: X -0 = 기본 디스코드 빼고 모두 끄기)') 'Yellow'; return }
                $exKeys = @($ex | ForEach-Object { $Profiles[$_].Key })
                Invoke-Stop @($All | Where-Object { $exKeys -notcontains $_.Key }) $true
                return
            }
            if ($k -eq 'm') { Invoke-Stop @($All | Where-Object { -not $_.IsMain }) $true; return }
            $t = Select-Targets $a $Profiles '' $false
            if ($null -ne $t) { Invoke-Stop $t }
        }
        'm' {
            $t = Select-Targets $in.Arg $Profiles '  메모를 쓸 번호' $false
            if ($null -ne $t) { foreach ($p in $t) { Edit-Memo $p } }
        }
        { $_ -eq '!' -or $_ -eq '*' } {
            $t = Select-Targets $in.Arg $Profiles '  일괄 관리 목록에 넣거나 뺄 번호' $false
            if ($null -ne $t) { Switch-Group $t $Profiles }
        }
        's' {
            $a = $in.Arg
            if ($a -eq '') {
                $a = Read-Input '  바로 가기를 만들 번호 (A = 일괄 켜기)'
                if ($null -eq $a) { return }
                $a = $a.Trim()
                if ($a -eq '') { return }
            }
            if ((Convert-Jamo $a) -ieq 'a') {
                Add-Notice (New-LauncherShortcut '디코 - 일괄 켜기' '--group' '멀티 디코 실행기: 일괄 켜기') 'Green'
                return
            }
            $t = Select-Targets $a $Profiles '' $false
            if ($null -ne $t) { foreach ($p in $t) { New-ProfileShortcut $p } }
        }
        'i' {
            $t = Select-Targets $in.Arg $Profiles '  정보를 볼 번호' $false
            if ($null -eq $t) { return }
            foreach ($p in $t) { Show-Info $p $Map }
            Out-Line ''
            Wait-Enter
        }
        default { Add-Notice ('모르는 명령이에요: ' + $Raw.Trim() + '   (? = 도움말)') 'Yellow' }
    }
}

function Start-Menu {
    while ($true) {
        $all = @(Get-Profiles)
        $view = @(Get-ViewList $all)
        $map = Get-RunningMap
        Show-Menu $view $all $map
        $raw = Read-Input '  선택'
        if ($null -eq $raw) { exit 0 }
        try {
            Invoke-MenuInput $raw $view $all $map
        } catch {
            Add-Notice ('오류가 났어요: ' + $_.Exception.Message) 'Red'
        }
    }
}

# 바로 가기 모드: 실행기.bat 이름1 이름2 ... / --group / 0
function Start-FromArgs([string]$Text) {
    $profiles = @(Get-Profiles)
    $targets = New-Object 'System.Collections.Generic.List[object]'
    $keys = New-Object 'System.Collections.Generic.List[string]'
    $unknown = New-Object 'System.Collections.Generic.List[string]'
    foreach ($m in [regex]::Matches($Text, '"([^"]*)"|(\S+)')) {
        $tok = $m.Groups[2].Value
        if ($m.Groups[1].Success) { $tok = $m.Groups[1].Value }
        $tok = $tok.Trim()
        if ($tok -eq '') { continue }
        if ($tok -ieq '--group' -or $tok -ieq '/group') {
            $found = @(Get-GroupTargets $profiles)
        }
        elseif ($tok -eq '0') { $found = @($profiles[0]) }
        else { $found = @($profiles | Where-Object { -not $_.IsMain -and $_.Name -ieq $tok }) }
        if ($found.Count -eq 0) { $unknown.Add($tok); continue }
        foreach ($f in $found) {
            if (-not $keys.Contains($f.Key)) { $keys.Add($f.Key); $targets.Add($f) }
        }
    }
    if ($unknown.Count -gt 0 -or $targets.Count -eq 0) {
        Out-Line ''
        if ($unknown.Count -gt 0) { Out-Line ('  이런 프로필이 없어요: ' + ($unknown -join ', ')) 'Yellow' }
        else { Out-Line '  켤 프로필이 없어요.' 'Yellow' }
        Out-Line ('  프로필 폴더: ' + $ProfileRoot) 'DarkGray'
        Out-Line ''
        Wait-Enter '  Enter를 누르면 메뉴를 열어요 '
        return
    }
    Invoke-LaunchAndFinish $targets.ToArray() $true
}


# ============================== 시작 =================================
try {
    try { $Host.UI.RawUI.WindowTitle = $AppName + ' ' + $Version } catch { }
    if (-not (Test-Path -LiteralPath $UpdateExe) -and @(Get-AppDirs).Count -eq 0) {
        Out-Line ''
        Out-Line '  디스코드를 찾지 못했어요.' 'Red'
        Out-Line ('  찾아본 곳: ' + $DiscordDir)
        Out-Line '  디스코드(일반 버전)가 설치되어 있는지 확인해 주세요.'
        Out-Line '  다른 곳에 설치했다면 이 파일 위쪽 설정의 $DiscordDir 줄을 고쳐 주세요.'
        Out-Line ''
        exit 1
    }
    [void][IO.Directory]::CreateDirectory($ProfileRoot)
    $RootFull = [IO.Path]::GetFullPath($ProfileRoot).TrimEnd('\', '/')
    $MainFull = [IO.Path]::GetFullPath($MainDataDir).TrimEnd('\', '/')
    $argText = ([string]$env:MDL_ARGS).Trim()
    if ($argText -ne '') { Start-FromArgs $argText }
    Start-Menu
    exit 0
} catch {
    Out-Line ''
    Out-Line ('  오류가 났어요: ' + $_.Exception.Message) 'Red'
    Out-Line ('  ' + $_.InvocationInfo.PositionMessage) 'DarkGray'
    Out-Line '  이 화면을 캡처해서 알려 주세요.' 'DarkGray'
    exit 1
}
