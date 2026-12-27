<# : batch part (ASCII only) - do not edit this part
@echo off
setlocal
title Discord Multi Launcher
set "MDL_SELF=%~f0"
set "MDL_ARGS=%*"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command "& ([ScriptBlock]::Create([IO.File]::ReadAllText($env:MDL_SELF, [Text.Encoding]::UTF8)))"
if errorlevel 1 pause
exit /b
#>
# =====================================================================
#  Discord Multi Launcher v1.2.1   made by 히나냥
#
#  - 원래 디스코드(Electron)와 새 디스코드 Phoenix 를 둘 다 지원해요.
#      목록의 '클라이언트' 칸에 프로필마다 어느 쪽인지 보여 주고, E 번호 로 프로필마다 고를 수 있어요.
#      고르지 않은 프로필(자동)과 기본 디스코드는 디스코드 설정('Phoenix로 전환')을 따라가요. (설정의 $Engine)
#      Electron 데이터는 프로필\discord, Phoenix 데이터는 프로필\phoenix 에 따로 있어서 바꿔도 안 지워져요.
#      Phoenix 는 프로필마다 phoenix\data, phoenix\roaming 폴더에 따로 저장하고,
#      로그인 정보도 Windows 공용 저장소 대신 프로필 폴더 안에 (이 PC 사용자만 풀 수 있게 암호화해서) 따로 둬요.
#
#  - 프로필 = 프로필 폴더 안의 폴더 하나. 개수 제한 없음.
#  - 프로필마다 로그인과 디코 설정이 따로 저장돼요. 웹 디코 로그인은 필요 없어요.
#  - 디스코드 파일은 고치지 않고, 로그인 정보는 읽지도 보내지도 않아요. 인터넷에도 연결하지 않아요.
#  - 화면 공유 안정성:
#      안정 모드 = 창이 최소화되거나 가려져도 디코가 스스로 느려지지 않게 하는 크로미움 옵션을 붙여 켜요.
#      여러 개를 켤 때는 앞의 디코가 업데이트 확인까지 다 뜬 뒤에 다음 걸 켜요. (같은 설치 폴더를 같이 써서)
#      디스코드가 업데이트됐는데 옛 버전으로 켜져 있는 디코는 목록에 [옛 버전]으로 보여 줘요.
#  - 메뉴 없이 바로 켜기 (메뉴의 S 로 바탕화면 바로 가기를 자동으로 만들 수 있어요)
#      "...\Discord_Multi_Launcher.bat" stream sub1    프로필 이름 (여러 개 가능)
#      "...\Discord_Multi_Launcher.bat" --group        즐겨찾기 전부 켜기
#      "...\Discord_Multi_Launcher.bat" 0              기본 디스코드
#  - 고칠 때는 UTF-8(BOM 없음) + CRLF 줄바꿈으로 저장하고, 맨 위 batch 부분은 그대로 두세요.
# =====================================================================

# ------------------------------- 설정 --------------------------------
$DiscordDir   = Join-Path $env:LOCALAPPDATA 'Discord'           # 디스코드 설치 폴더
$ProfileRoot  = Join-Path $DiscordDir 'Profiles'                # 프로필 폴더 (다른 곳에 두려면 예: 'D:\DiscordProfiles')
$CloseSeconds = 3     # 다 켜진 뒤 창이 닫히기까지 기다리는 시간(초)
$WaitSeconds  = 25    # 디코가 떴는지 확인하며 기다리는 최대 시간(초)
$StableMode   = $true # 화면 공유 안정 모드 ($false = 끄기). 메모리와 CPU를 조금 더 쓰는 대신 가려진 창도 느려지지 않아요
$ReadySeconds = 60    # 여러 개를 켤 때, 앞의 디코가 다 뜨기(업데이트 확인 포함)를 기다리는 최대 시간(초)
$LaunchGap    = 3     # 앞의 디코가 다 뜬 뒤, 다음 디코를 켜기 전에 쉬는 시간(초)
$Engine       = 'auto' # 기본 클라이언트: 'auto' = 디스코드 설정을 따라요, 'phoenix' = Phoenix, 'electron' = Electron
                       # (E 번호 로 따로 고른 프로필은 고른 걸로 켜요)
# ---------------------------------------------------------------------

$ErrorActionPreference = 'Stop'
$AppName     = 'Discord Multi Launcher'
$Version     = 'v1.2.1'
$Author      = '히나냥'
$ExeName     = 'Discord.exe'
$UpdateExe   = Join-Path $DiscordDir 'Update.exe'
$MainDataDir = Join-Path $env:APPDATA 'discord'
$InfoName    = 'launcher-info.json'                    # 프로필마다 메모와 즐겨찾기 설정을 저장하는 파일
$MainInfo    = Join-Path $ProfileRoot 'launcher-main.json'
$MainKey     = '*main*'
$NameRule    = '^[A-Za-z][A-Za-z0-9_-]{0,31}$'
$MarkerRule  = '^[A-Za-z0-9_.-]+$'
$Inv         = [Globalization.CultureInfo]::InvariantCulture
$SelfPath    = [string]$env:MDL_SELF
$RootFull    = ''
$MainFull    = ''
$State       = @{ Notice = (New-Object 'System.Collections.Generic.List[object]'); Lock = $null; ShowOld = $false; Sizes = @{}; SizesDirty = $false; InTemp = $false
                  Run = @{ Stale = @{}; Plain = @{}; Phoenix = @{} }; Phoenix = $false; HasPhoenix = $false; HasElectron = $true }
# Phoenix (Rust로 새로 만든 디스코드)
#  - 설치: 디스코드 폴더의 phoenix-버전 폴더. 'Phoenix로 전환' 여부는 launcher_settings.toml 에 남아요
#  - 기본 디스코드 데이터: %LOCALAPPDATA%\Discord\phoenix (구버전은 %LOCALAPPDATA%\Discord-PhoenixData), 계정 목록과 설정: %APPDATA%\discord\phoenix
#  - 프로필은 디스코드가 원래 지원하는 환경 변수로 폴더만 바꿔서 켜요
#      LIBDISCORD_DATA_DIR    = 프로필\phoenix\data     (캐시, 로그, 메시지 저장소)
#      LIBDISCORD_ROAMING_DIR = 프로필\phoenix\roaming  (마지막 로그인 계정, 설정)
#      DISCORD_USER_DATA_DIR  = 프로필\phoenix          (빈 곳으로 막아 둬요. 아래 설명)
#        Phoenix 는 클래식 디코 데이터(기본은 %APPDATA%\discord = 본계정)와 로그인 상태를 양쪽으로 맞춰요.
#        클래식 쪽이 로그아웃돼 있으면 Phoenix 세션까지 로그아웃시키고, 안 막으면 본계정 데이터를 가져와요.
#        그래서 부계정 Phoenix 는 클래식 데이터와 연결하지 않아요. (처음 한 번은 다시 로그인)
#      --multi-instance        이미 켜진 디코에 넘기지 않고 따로 켜기
#      --secrets file          로그인 정보를 Windows 공용 저장소(계정 ID별로 모든 디코가 같이 씀) 대신
#                              프로필 폴더에 암호화해서 저장. 한 프로필에서 로그아웃해도 다른 디코가 영향을 안 받아요
$PhxMainDataNew = Join-Path $DiscordDir 'phoenix'
$PhxMainDataOld = Join-Path $env:LOCALAPPDATA 'Discord-PhoenixData'
$PhxMainRoam = Join-Path $MainDataDir 'phoenix'
$PhxSettings = Join-Path $DiscordDir 'launcher_settings.toml'
$PhxState    = Join-Path (Join-Path $DiscordDir 'install-state') 'phoenix.toml'
$PhxLockRel  = 'logs\discord-desktop.lock'                # Phoenix 가 켜져 있는 동안 잠그는 파일
$PhxCacheNames = @('media', 'crashes')                    # Phoenix 의 지워도 되는 캐시 폴더
# 안정 모드 옵션 (크로미움 기본 기능을 끄는 것뿐이라 디스코드 파일은 건드리지 않아요)
#  --disable-renderer-backgrounding          창이 뒤로 가도 화면 처리 우선순위를 낮추지 않기
#  --disable-backgrounding-occluded-windows  다른 창에 완전히 가려져도 '안 보이는 창'으로 취급하지 않기
#  --disable-background-timer-throttling     뒤에 있는 창의 타이머를 늦추지 않기 (통화/방송 신호 유지)
# --disable-features 는 일부러 안 써요. 디스코드가 스스로 같은 옵션을 쓰는데, 크로미움은 둘 중 하나만 남겨서
# 디스코드 쪽 설정을 덮어쓰거나 이쪽 설정이 무시될 수 있어요. 위의 세 가지로 가려진 창 문제는 충분히 막혀요.
$StableFlags = '--disable-renderer-backgrounding --disable-backgrounding-occluded-windows --disable-background-timer-throttling'
$StableMark  = '--disable-renderer-backgrounding'      # 켜져 있는 디코에 안정 모드가 붙었는지 확인할 때 보는 옵션
$OldRule     = '^prof_\d{8}_\d{6}$'                    # 예전 실행기가 실행할 때마다 만든 폴더 이름
$LinkPrefix  = '디코 - '                               # 바탕화면 바로 가기 이름 앞부분
# 지워도 되는 캐시 폴더 (로그인과 설정은 여기에 없어요. 디코가 다음에 켤 때 다시 만들어요)
$CacheNames  = @('Cache', 'Code Cache', 'GPUCache', 'DawnCache', 'DawnGraphiteCache', 'DawnWebGPUCache')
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

# {중괄호} 안의 글자만 강조색으로 찍어요. 예: '{N} 을 입력해요' -> N 만 노란색
function Out-Rich([string]$Text, [string]$Color = 'Gray', [string]$KeyColor = 'Yellow') {
    foreach ($part in [regex]::Split($Text, '(\{[^}]*\})')) {
        if ($part -match '^\{(.*)\}$') { Out-Text $Matches[1] $KeyColor }
        elseif ($part) { Out-Text $part $Color }
    }
    Out-Line ''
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

function Get-FullPath([string]$Path) {
    try { return [IO.Path]::GetFullPath($Path).TrimEnd('\', '/') } catch { return $Path }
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
    Clear-Keys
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

# client = 'phoenix' / 'electron' (프로필마다 고른 클라이언트). 없으면 자동 (디스코드 설정을 따라가요)
function Read-Info([string]$Path) {
    $info = @{ Memo = ''; Group = $null; Client = '' }
    if (Test-Path -LiteralPath $Path) {
        try {
            $j = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json
            if ($null -ne $j.memo)  { $info.Memo  = [string]$j.memo }
            if ($null -ne $j.group) { $info.Group = ($j.group -eq $true) }
            if (@('phoenix', 'electron') -contains [string]$j.client) { $info.Client = ([string]$j.client).ToLowerInvariant() }
        } catch { }
    }
    return $info
}

# 파일 이름의 group 은 v1.0 호환을 위해 그대로 써요 (화면에서는 '즐겨찾기')
# $Client 를 안 주면 원래 고른 클라이언트를 그대로 둬요
function Save-Info($P, [string]$Memo, [bool]$Group, $Client = $null) {
    $path = Get-InfoPath $P
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    if ($null -eq $Client) { $Client = [string]$P.Client }
    $o = [ordered]@{ memo = $Memo; group = $Group }
    if ($Client) { $o.client = $Client }
    $json = [pscustomobject]$o | ConvertTo-Json -Compress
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

# 클래식 데이터와 Phoenix 데이터 중 더 늦게 쓴 시각
function Get-LastUsedAny([string]$DataDir, [string]$PhxData) {
    $a = $null
    $b = $null
    if ($DataDir -and (Test-Path -LiteralPath $DataDir)) { $a = Get-LastUsed $DataDir }
    if ($PhxData -and (Test-Path -LiteralPath $PhxData)) { $b = Get-LastUsed $PhxData }
    if ($null -eq $a) { return $b }
    if ($null -ne $b -and $b -gt $a) { return $b }
    return $a
}

function Get-NaturalKey([string]$Name) {
    return [regex]::Replace($Name.ToLowerInvariant(), '\d+', { param($m) $m.Value.PadLeft(12, '0') })
}

# 기본 디스코드의 Phoenix 데이터 폴더: 새 위치(%LOCALAPPDATA%\Discord\phoenix)가 우선, 아직 이전 전이면 옛 위치
function Get-PhoenixMainData {
    if (Test-Path -LiteralPath $PhxMainDataNew) { return $PhxMainDataNew }
    if (Test-Path -LiteralPath $PhxMainDataOld) { return $PhxMainDataOld }
    return $PhxMainDataNew
}

# 0번 = 기본 디스코드, 1번부터 = 프로필 폴더 안의 폴더들 (이름순, sub2 < sub10)
#  Dir     = 프로필 폴더 (용량, 폴더 열기 기준. 기본 디스코드는 지금 쓰는 클라이언트의 데이터 폴더)
#  DataDir = 클래식(Electron) 디코 데이터,  PhxData / PhxRoam = Phoenix 데이터 / 계정 목록과 설정
#  Client  = 프로필마다 고른 클라이언트 ('' = 자동),  UsePhoenix = 실제로 Phoenix 로 켤지
#  기본 디스코드는 디스코드 자체 설정(디코 설정 > Phoenix)을 따라가요
function Get-Profiles {
    $mi = Read-Info $MainInfo
    $phxMain = Get-PhoenixMainData
    $mainDir = $MainDataDir
    if ($State.Phoenix) { $mainDir = $phxMain }
    [pscustomobject]@{
        Key = $MainKey; Name = '기본 디스코드'; IsMain = $true
        Dir = $mainDir; DataDir = $MainDataDir
        PhxData = $phxMain; PhxRoam = $PhxMainRoam
        Client = ''; UsePhoenix = [bool]$State.Phoenix
        Memo = $mi.Memo; Group = ($mi.Group -ne $false)
        HasData = ((Test-Path -LiteralPath $MainDataDir) -or (Test-Path -LiteralPath $phxMain))
        PhxNew = -not (Test-Path -LiteralPath $phxMain); ElNew = -not (Test-Path -LiteralPath $MainDataDir)
        Created = $null; LastUsed = (Get-LastUsedAny $MainDataDir $phxMain)
    }
    if (-not (Test-Path -LiteralPath $ProfileRoot)) { return }
    # 이름순, 예전 prof_ 폴더는 맨 뒤
    # 즐겨찾기에 넣었는지 따로 정한 적이 없으면: 직접 만든 프로필과 기본 디스코드는 즐겨찾기에 있음, prof_ 폴더는 없음
    $items = foreach ($d in @(Get-ChildItem -LiteralPath $ProfileRoot -Directory -ErrorAction SilentlyContinue)) {
        $data = Join-Path $d.FullName 'discord'
        $info = Read-Info (Join-Path $d.FullName $InfoName)
        $isOld = $d.Name -match $OldRule
        $group = -not $isOld
        if ($null -ne $info.Group) { $group = [bool]$info.Group }
        $phx = Join-Path $d.FullName 'phoenix'
        $phxData = Join-Path $phx 'data'
        $phxHas = Test-Path -LiteralPath $phxData
        $has = (Test-Path -LiteralPath $data) -or $phxHas
        $last = $null
        if ($has) { $last = Get-LastUsedAny $data $phxData }
        $o = '0'
        if ($isOld) { $o = '1' }
        [pscustomobject]@{
            Key = $d.Name.ToLowerInvariant(); Name = $d.Name; IsMain = $false
            Dir = $d.FullName; DataDir = $data
            PhxData = $phxData; PhxRoam = (Join-Path $phx 'roaming')
            Client = $info.Client; UsePhoenix = (Resolve-UsePhoenix $info.Client)
            Memo = $info.Memo; Group = $group
            HasData = $has; PhxNew = -not $phxHas; ElNew = -not (Test-Path -LiteralPath $data)
            Created = $d.CreationTime; LastUsed = $last
            SortKey = $o + (Get-NaturalKey $d.Name)
        }
    }
    @($items) | Sort-Object -Property SortKey
}

function Test-OldProfile($P) {
    return (-not $P.IsMain -and $P.Name -match $OldRule)
}

# 화면에 보이는 목록: 처음엔 0번 기본 디스코드 + 즐겨찾기, L 을 누르면 전체
function Get-ViewList($All) {
    if ($State.ShowOld) { return @($All) }
    return @($All | Where-Object { $_.IsMain -or $_.Group })
}

# 한 번에 켜기(A) 대상 = 즐겨찾기에 있는 것
function Get-GroupTargets($Profiles) {
    return @($Profiles | Where-Object { $_.Group })
}

# 'A -2', 'A -2,3', 'A -2 -3', 'A -1-3' 의 빼는 번호. 잘못되면 $null
# 번호 앞의 '-' 만 지우고, 1-3 같은 범위의 '-' 는 그대로 둬요
function Get-ExcludeIndexes([string]$Text, [int]$Max) {
    if ($Text -notmatch '^-') { return $null }
    return (ConvertTo-Indexes ($Text -replace '(^|[,\s])-', '$1') $Max)
}

function Get-AppDirs {
    if (-not (Test-Path -LiteralPath $DiscordDir)) { return }
    Get-ChildItem -LiteralPath $DiscordDir -Directory -Filter 'app-*' -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName $ExeName) } |
        Sort-Object -Descending -Property @{ Expression = { Get-VersionKey $_.Name } }
}

# 'app-1.0.9274', 'phoenix-2.0.101652' -> 버전
function Get-VersionKey([string]$Name) {
    $v = $null
    $i = $Name.IndexOf('-')
    if ($i -ge 0 -and $i -lt $Name.Length - 1 -and [version]::TryParse($Name.Substring($i + 1), [ref]$v)) { return $v }
    return [version]'0.0'
}

function Get-PhoenixDirs {
    if (-not (Test-Path -LiteralPath $DiscordDir)) { return }
    Get-ChildItem -LiteralPath $DiscordDir -Directory -Filter 'phoenix-*' -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName $ExeName) } |
        Sort-Object -Descending -Property @{ Expression = { Get-VersionKey $_.Name } }
}

# 디스코드 자체 설정: 'Phoenix로 전환'을 켜면 launcher_settings.toml 에 distribution = "phoenix" 가 남아요
function Test-DiscordSetPhoenix {
    try {
        if (Test-Path -LiteralPath $PhxSettings) {
            return ([IO.File]::ReadAllText($PhxSettings) -match '(?m)^\s*distribution\s*=\s*"phoenix"')
        }
    } catch { }
    return $false
}

# 기본 클라이언트 (기본 디스코드와 '자동'으로 둔 프로필): 설정의 $Engine, 'auto' 면 디스코드 설정을 따라가요
function Test-PhoenixSelected {
    if ($Engine -ieq 'classic' -or $Engine -ieq 'electron') { return $false }
    if (@(Get-PhoenixDirs).Count -eq 0) { return $false }
    if ($Engine -ieq 'phoenix') { return $true }
    return (Test-DiscordSetPhoenix)
}

# 화면을 새로 그릴 때마다 한 번: 설치된 클라이언트와 기본 클라이언트 확인
function Update-ClientState {
    $State.HasPhoenix  = (@(Get-PhoenixDirs).Count -gt 0)
    $State.HasElectron = (Test-Path -LiteralPath $UpdateExe) -or (@(Get-AppDirs).Count -gt 0)
    $State.Phoenix     = Test-PhoenixSelected
}

# 프로필마다 고른 클라이언트 -> 실제로 Phoenix 로 켤지 (고른 쪽이 설치돼 있지 않으면 다른 쪽으로)
function Resolve-UsePhoenix([string]$Client) {
    if ($Client -eq 'phoenix')  { return [bool]$State.HasPhoenix }
    if ($Client -eq 'electron') { return (-not $State.HasElectron -and [bool]$State.HasPhoenix) }
    return [bool]$State.Phoenix
}

function Get-ClientName([bool]$IsPhoenix) {
    if ($IsPhoenix) { return 'Phoenix' }
    return 'Electron'
}

# 조사까지 붙여서: 'Phoenix 로' / 'Electron 으로' (피닉스 / 일렉트론 받침에 맞춰요)
function Get-ClientRo([bool]$IsPhoenix) {
    if ($IsPhoenix) { return 'Phoenix 로' }
    return 'Electron 으로'
}

# 켤 Phoenix 폴더: 디스코드 업데이터가 고른 버전(install-state)이 먼저, 없으면 가장 새 버전
function Get-PhoenixApp {
    $dirs = @(Get-PhoenixDirs)
    if ($dirs.Count -eq 0) { return $null }
    try {
        if (Test-Path -LiteralPath $PhxState) {
            $m = [regex]::Match([IO.File]::ReadAllText($PhxState), '(?m)^\s*next\s*=\s*"([^"]+)"')
            if ($m.Success) {
                $want = @($dirs | Where-Object { $_.Name -ieq ('phoenix-' + $m.Groups[1].Value) }) | Select-Object -First 1
                if ($null -ne $want) { return $want }
            }
        }
    } catch { }
    return $dirs[0]
}

# 클라이언트(Electron / Phoenix)의 지금 켤 설치 폴더. 인자를 안 주면 기본 클라이언트
function Get-CurrentApp($IsPhoenix = $null) {
    if ($null -eq $IsPhoenix) { $IsPhoenix = $State.Phoenix }
    if ($IsPhoenix) { return (Get-PhoenixApp) }
    return (@(Get-AppDirs) | Select-Object -First 1)
}

function Test-PhoenixProcess($Proc) {
    $exe = [string]$Proc.ExecutablePath
    if (-not $exe) { $exe = [string]$Proc.CommandLine }
    return ($exe -match '\\phoenix-[^\\]+\\Discord\.exe')
}


# ======================= 켜져 있는지 확인하기 ========================
# 디코 프로세스의 명령줄로 어느 프로필인지 알아내요.
#  - 이 실행기로 켠 디코: 본체에 --mdl-profile=이름 표시가 붙어 있어요
#  - 다른 방법으로 켠 클래식 디코: 하위 프로세스의 --user-data-dir 경로로 알아내요
#  - 표시 없이 켜진 Phoenix 디코: 기본 디스코드예요 (Phoenix 는 하위 프로세스로 알아낼 수 없어요)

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
            } elseif (Test-PhoenixProcess $pr) {
                $key = $MainKey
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

# Windows PowerShell 5.1 은 함수가 약 50회 이상 호출되어 JIT 컴파일되면
# 상위 예외(IOException) 앞에 하위 예외(FileNotFoundException 등) catch 를 여러 개 둘 때
# IOException 이 잘못된 catch 로 분기하는 버그가 있어요. 그래서 단일 catch 안에서 직접 판별해요.
function Test-FileLocked([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    try {
        $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
        $fs.Close()
    } catch {
        $ex = $_.Exception
        if ($ex -is [System.Management.Automation.MethodInvocationException] -and $null -ne $ex.InnerException) {
            $ex = $ex.InnerException
        }
        if ($ex -is [System.IO.FileNotFoundException] -or $ex -is [System.IO.DirectoryNotFoundException]) { return $false }
        if ($ex -is [System.IO.IOException]) { return $true }
    }
    return $false
}

# 프로세스 정보를 못 읽었을 때 쓰는 대체 확인 + '다 떴는지' 확인 (잠금 파일)
#  클래식 = 로컬 저장소(Local Storage) 잠금,  Phoenix = logs\discord-desktop.lock
function Test-DataLocked($P) {
    if ($P.PhxData) {
        # 고른 클라이언트와 다른 쪽으로 켜져 있을 수도 있어서 둘 다 봐요
        if (Test-FileLocked (Join-Path $P.PhxData $PhxLockRel)) { return $true }
    }
    if ($P.IsMain) {
        foreach ($d in @($PhxMainDataNew, $PhxMainDataOld)) {
            if ($d -ne $P.PhxData -and (Test-FileLocked (Join-Path $d $PhxLockRel))) { return $true }
        }
    }
    foreach ($base in @($P.DataDir, $P.Dir)) {
        if (Test-FileLocked (Join-Path (Join-Path (Join-Path $base 'Local Storage') 'leveldb') 'LOCK')) { return $true }
    }
    return $false
}

function Test-Running($P, $Map) {
    if ($null -ne $Map) { return $Map.ContainsKey($P.Key) }
    return (Test-DataLocked $P)
}

# 켜져 있는 디코 상태 살피기
#  Phoenix = 켜져 있는 디코가 Phoenix 인지 ($true) Electron 인지 ($false). 목록의 '클라이언트' 칸에 보여 줘요
#  Stale = 디스코드가 업데이트돼서 더 새 app-* / phoenix-* 폴더가 있는데, 옛 폴더의 Discord.exe 로 돌고 있는 것
#          (모듈 폴더가 버전마다 따로라서, 버전이 섞이면 화면 공유/음성이 불안정해질 수 있어요)
#  Plain = 안정 모드 옵션 없이 켜진 Electron (윈도우 시작 때 자동 실행된 기본 디스코드, 예전 실행기로 켠 것 등)
#          Phoenix 는 크로미움이 아니라서 안정 모드 옵션이 필요 없어요
function Get-RunInfo($Procs, $Map) {
    $info = @{ Stale = @{}; Plain = @{}; Phoenix = @{} }
    if ($null -eq $Procs -or $null -eq $Map) { return $info }
    $latestDir = @{}
    foreach ($isPhx in @($true, $false)) {
        $app = Get-CurrentApp $isPhx
        $latestDir[$isPhx] = ''
        if ($null -ne $app) { $latestDir[$isPhx] = Get-FullPath $app.FullName }
    }
    $byId = @{}
    foreach ($pr in $Procs) { $byId[[int]$pr.ProcessId] = $pr }
    foreach ($k in @($Map.Keys)) {
        foreach ($id in $Map[$k]) {
            $pr = $byId[[int]$id]
            if ($null -eq $pr) { continue }
            $isPhx = [bool](Test-PhoenixProcess $pr)
            $info.Phoenix[$k] = $isPhx
            $exe = [string]$pr.ExecutablePath
            $want = $latestDir[$isPhx]
            if ($want -and $exe -and ((Get-FullPath ([IO.Path]::GetDirectoryName($exe))) -ine $want)) { $info.Stale[$k] = $true }
            if ($StableMode -and -not $isPhx -and
                ([string]$pr.CommandLine).IndexOf($StableMark, [StringComparison]::OrdinalIgnoreCase) -lt 0) { $info.Plain[$k] = $true }
        }
    }
    return $info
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

# Phoenix 는 켜다가 꺼지는 일이 3번 이어지면 (boot-state 파일에 횟수를 세요) 고장 난 걸로 보고
# 디스코드 전체를 클래식으로 되돌려요 (launcher_settings.toml). 그런데 실행기로 켜자마자 X 로 끈 것도 같이 세져서,
# 부계정 하나 때문에 본계정까지 클래식으로 바뀔 수 있어요. 그래서 실행기가 끈 뒤와 부계정을 켜기 전에 횟수를 지워요.
function Reset-PhoenixBootState($P) {
    if (-not $P.PhxData) { return }
    $f = Join-Path $P.PhxData 'boot-state'
    if (Test-Path -LiteralPath $f) { try { [IO.File]::Delete($f) } catch { } }
}

function Start-PhoenixProcess($P) {
    $app = Get-PhoenixApp
    if ($null -eq $app) { throw 'Phoenix 실행 파일을 찾지 못했어요.' }
    $exe = Join-Path $app.FullName $ExeName
    $vars = @('LIBDISCORD_DATA_DIR', 'LIBDISCORD_ROAMING_DIR', 'DISCORD_USER_DATA_DIR')
    $argLine = ''
    if (-not $P.IsMain) {
        # Phoenix 는 하위 프로세스로 프로필을 알아낼 수 없어서, 표시를 붙일 수 없는 이름이면 켜지 않아요
        if ($P.Name -notmatch $MarkerRule) { throw '이 프로필 이름은 Phoenix 에서 쓸 수 없어요. R 번호 로 영문 이름으로 바꿔 주세요.' }
        $argLine = '--multi-instance --secrets file --mdl-profile=' + $P.Name
    }
    try {
        foreach ($v in $vars) { [Environment]::SetEnvironmentVariable($v, $null, 'Process') }
        if (-not $P.IsMain) {
            [void][IO.Directory]::CreateDirectory($P.PhxData)
            [void][IO.Directory]::CreateDirectory($P.PhxRoam)
            Reset-PhoenixBootState $P
            [Environment]::SetEnvironmentVariable('LIBDISCORD_DATA_DIR', $P.PhxData, 'Process')
            [Environment]::SetEnvironmentVariable('LIBDISCORD_ROAMING_DIR', $P.PhxRoam, 'Process')
            [Environment]::SetEnvironmentVariable('DISCORD_USER_DATA_DIR', (Split-Path -Parent $P.PhxData), 'Process')
        }
        if ($argLine) { Start-Process -FilePath $exe -ArgumentList $argLine -WorkingDirectory $app.FullName }
        else { Start-Process -FilePath $exe -WorkingDirectory $app.FullName }
    } finally {
        foreach ($v in $vars) { [Environment]::SetEnvironmentVariable($v, $null, 'Process') }
    }
}

function Start-DiscordProcess($P) {
    if ($P.UsePhoenix) { Start-PhoenixProcess $P; return }
    # Electron: 디스코드가 Phoenix 로 설정돼 있어도 Update.exe 로 켜면 Electron 으로 떠요 (설정 파일도 안 바뀌어요)
    $inner = ''
    if ($P.IsMain) {
        [Environment]::SetEnvironmentVariable('DISCORD_USER_DATA_DIR', $null, 'Process')
    } else {
        [void][IO.Directory]::CreateDirectory($P.Dir)
        [Environment]::SetEnvironmentVariable('DISCORD_USER_DATA_DIR', $P.Dir, 'Process')
        $inner = '--multi-instance'
        if ($P.Name -match $MarkerRule) { $inner = $inner + ' --mdl-profile=' + $P.Name }
    }
    if ($StableMode) { $inner = ($inner + ' ' + $StableFlags).Trim() }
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

# 디스코드 본체 업데이트(Update.exe)가 돌고 있으면 끝날 때까지 기다려요. 업데이트 도중에 켜면 꼬일 수 있어요
function Get-UpdaterCount {
    try {
        return @(Get-Process -Name 'Update' -ErrorAction SilentlyContinue | Where-Object {
            $path = $null
            try { $path = $_.Path } catch { }
            $path -and ($path -ieq $UpdateExe)
        }).Count
    } catch { return 0 }
}

function Wait-UpdaterIdle([int]$Seconds = 90) {
    if ((Get-UpdaterCount) -eq 0) { return }
    Out-Text '    디스코드 업데이트가 끝나기를 기다리는 중' 'DarkGray'
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 1
        Out-Text '.' 'DarkGray'
        if ((Get-UpdaterCount) -eq 0) { Out-Line ' 끝났어요.' 'DarkGray'; return }
    }
    Out-Line ' 너무 오래 걸려서 그냥 켤게요.' 'DarkGray'
}

# 앞의 디코가 '다 떴는지' 확인: 업데이트 확인 창이 끝나고 본 화면이 열리면 로컬 저장소(Local Storage)를 잠가요.
# 트레이로 바로 숨는 설정이어도 잠그기 때문에 창 제목보다 확실해요. 아무 키나 누르면 기다리지 않아요
function Wait-ForReady($P, [int]$Seconds) {
    Out-Text '    다 뜰 때까지 기다리는 중 (업데이트 확인 포함, 아무 키 = 건너뛰기)' 'DarkGray'
    Clear-Keys
    $deadline = (Get-Date).AddSeconds($Seconds)
    $tick = 0
    $miss = 0
    while ((Get-Date) -lt $deadline) {
        if (Test-DataLocked $P) { Out-Line ' 다 떴어요.' 'DarkGray'; return $true }
        if (Test-Key) { Clear-Keys; Out-Line ' 건너뛰었어요.' 'DarkGray'; return $false }
        Start-Sleep -Milliseconds 250
        $tick++
        if ($tick % 4 -eq 0) { Out-Text '.' 'DarkGray' }
        if ($tick % 8 -eq 0) {
            if ((Get-UpdaterCount) -eq 0) {
                $m = Get-RunningMap
                if ($null -ne $m -and -not $m.ContainsKey($P.Key)) {
                    $miss++
                    if ($miss -ge 3) { Out-Line ' 디코가 닫힌 것 같아서 다음으로 넘어가요.' 'Yellow'; return $false }
                } else { $miss = 0 }
            } else { $miss = 0 }
        }
    }
    Out-Line (' ' + $Seconds + '초가 지나서 다음 걸 켤게요.') 'DarkGray'
    return $false
}

function Invoke-Launch($Targets) {
    $result = @{ Launched = 0; Skipped = 0; Failed = 0 }
    $list = @($Targets)
    Enter-LaunchLock
    try {
        for ($n = 0; $n -lt $list.Count; $n++) {
            $p = $list[$n]
            Out-Line ''
            $label = Get-Label $p
            $map = Get-RunningMap
            if (Test-Running $p $map) {
                $result.Skipped++
                Out-Text '  - ' 'DarkGray'
                Out-Text $label 'White'
                Out-Line '  이미 켜져 있어서 건너뛰어요. (작업 표시줄 오른쪽 아래 트레이 확인)' 'DarkGray'
                continue
            }
            # 이 뒤에 새로 켤 디코가 남아 있는지 (남아 있으면 이번 디코가 다 뜰 때까지 기다렸다가 켜요)
            $more = $false
            for ($j = $n + 1; $j -lt $list.Count; $j++) { if (-not (Test-Running $list[$j] $map)) { $more = $true; break } }
            Out-Text '  > ' 'Cyan'
            Out-Text $label 'White'
            Out-Text ' 켜는 중... '
            if ($p.UsePhoenix) { Out-Line '(Phoenix)' 'Magenta' } else { Out-Line '(Electron)' 'Cyan' }
            if (-not $p.IsMain -and $p.UsePhoenix -and $p.PhxNew) {
                if ($p.HasData) { Out-Line '    Phoenix 로 처음 켜는 프로필이에요. Electron 의 로그인은 안 이어져서, 쓸 계정으로 한 번만 다시 로그인해 주세요.' 'Yellow' }
                else { Out-Line '    처음 켜는 프로필이에요. 쓸 계정으로 한 번만 로그인하면 다음부터 자동 로그인돼요.' 'Yellow' }
                Out-Line '    Phoenix 는 브라우저(웹 디코)에 로그인된 계정으로 자동 로그인할 수 있어요.' 'Yellow'
                Out-Line '    다른 계정으로 들어가졌다면 그 창에서 로그아웃하고 쓸 계정으로 다시 로그인하세요. (다른 디코는 그대로예요)' 'DarkGray'
            } elseif (-not $p.IsMain -and -not $p.UsePhoenix -and $p.ElNew) {
                if ($p.HasData) { Out-Line '    Electron 으로 처음 켜는 프로필이에요. Phoenix 의 로그인은 안 이어져서, 쓸 계정으로 한 번만 다시 로그인해 주세요.' 'Yellow' }
                else { Out-Line '    처음 켜는 프로필이에요. 쓸 계정으로 한 번만 로그인하면 다음부터 자동 로그인돼요.' 'Yellow' }
            }
            Wait-UpdaterIdle
            $setPhx = $p.UsePhoenix -and (Test-DiscordSetPhoenix)
            try {
                Start-DiscordProcess $p
            } catch {
                $result.Failed++
                Out-Line ('    켜지 못했어요: ' + $_.Exception.Message) 'Red'
                continue
            }
            $started = Wait-ForStart $p $WaitSeconds
            if ($setPhx -and -not (Test-DiscordSetPhoenix)) {
                # Phoenix 가 스스로 디스코드 설정을 Electron 으로 되돌린 경우 (위의 Reset-PhoenixBootState 설명 참고)
                Update-ClientState
                Out-Line '    ! Phoenix 가 제대로 켜지지 못해서 디스코드 설정이 Electron 으로 바뀌었어요.' 'Yellow'
                Out-Line '      다시 쓰려면 디코 설정 > Phoenix 에서 다시 전환해 주세요.' 'Yellow'
            }
            if ($started) {
                $result.Launched++
                Out-Line '    켜졌어요.' 'Green'
                if ($more) {
                    [void](Wait-ForReady $p $ReadySeconds)
                    Start-Sleep -Seconds ([Math]::Max(1, $LaunchGap))
                }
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
            Out-Line '  기본 디스코드(본계정)도 같이 꺼져요.' 'Yellow'
            if (-not (Confirm-Ask '  끌까요? (y/N)' $false)) { return }
        } elseif (-not (Confirm-Ask '  끌까요? (Y/n)' $true)) { return }
    }
    foreach ($p in $todo) {
        $ids = $map[$p.Key]
        if ($ids.Count -eq 0) {
            # 본체는 이미 죽고 하위 프로세스(좀비)만 남아 파일을 잠그고 있는 경우 정리
            $orphans = @($procs | Where-Object {
                $c = [string]$_.CommandLine
                if ($c -match '\s--user-data-dir=(?:"([^"]+)"|(\S+))') {
                    $d = $Matches[1]
                    if (-not $d) { $d = $Matches[2] }
                    (Resolve-DataKey $d) -eq $p.Key
                }
            })
            if ($orphans.Count -eq 0) {
                Add-Notice ((Get-Label $p) + ': 프로세스를 찾지 못했어요. 트레이 아이콘을 우클릭해서 종료해 주세요.') 'Yellow'
                continue
            }
            foreach ($o in $orphans) { Stop-Process -Id ([int]$o.ProcessId) -Force -ErrorAction SilentlyContinue }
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
    # 강제로 끈 건 고장이 아니라서 Phoenix 의 '켜다가 꺼짐' 횟수에 안 들어가게 해요
    foreach ($p in $todo) { if ($leftKeys -notcontains $p.Key) { Reset-PhoenixBootState $p } }
    foreach ($p in $todo) {
        if ($leftKeys -contains $p.Key) { Add-Notice ((Get-Label $p) + ': 아직 안 꺼졌어요. 잠시 뒤 Enter로 새로 고침해 보세요.') 'Yellow' }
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
    Out-Line '  이름은 영문으로 시작하고 영문/숫자/-/_ 만 써요. 예) sub1, stream, game_alt' 'DarkGray'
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
    Out-Line ('  [' + $name + '] 프로필을 만들고 즐겨찾기에 넣었어요.') 'Green'
    Out-Line '  켜지면 이 프로필에서 쓸 계정으로 로그인하세요. 처음 한 번만 하면 돼요.' 'DarkGray'
    if (Confirm-Ask '  지금 바로 켤까요? (Y/n)' $true) {
        $target = @(Get-Profiles) | Where-Object { $_.Key -eq $name.ToLowerInvariant() } | Select-Object -First 1
        if ($null -ne $target) { Invoke-LaunchAndFinish @($target) }
    } else {
        Add-Notice ('[' + $name + '] 프로필을 만들었어요. 번호를 입력하면 켜져요.') 'Green'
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
        if ($new) { Add-Notice ('즐겨찾기에 넣었어요: ' + (Get-Label $p) + '  (이제 A 로 같이 켜져요)') 'Green' }
        elseif ($p.IsMain) { Add-Notice ('즐겨찾기에서 뺐어요: ' + (Get-Label $p) + '  (A 로 켤 때 빠져요)') 'DarkGray' }
        else { Add-Notice ('즐겨찾기에서 뺐어요: ' + (Get-Label $p) + '  (L 전체 목록에서 다시 넣을 수 있어요)') 'DarkGray' }
    }
}

# 클라이언트 고르는 글자: P = Phoenix, E = Electron, A = 자동. 모르면 $null
function ConvertTo-ClientChoice([string]$Text) {
    $t = (Convert-Jamo $Text.Trim()).ToLowerInvariant()
    if (@('p', 'phoenix', '피닉스') -contains $t) { return 'phoenix' }
    if (@('e', 'electron', '일렉트론', 'c', 'classic', '클래식') -contains $t) { return 'electron' }
    if (@('a', 'auto', '자동') -contains $t) { return '' }
    return $null
}

# E 번호 [P/E/A]: 프로필마다 클라이언트 고르기. 다음에 켤 때부터 바뀌어요
function Set-ProfileClient($Targets, $Choice, $Map) {
    foreach ($p in $Targets) {
        $label = Get-Label $p
        if ($p.IsMain) {
            Add-Notice ('기본 디스코드는 디스코드 설정을 따라가요 (지금 ' + (Get-ClientName $p.UsePhoenix) + '). 바꾸려면 디코 설정 > Phoenix 에서 전환하세요.') 'Yellow'
            continue
        }
        if ($Choice -eq 'phoenix' -and -not $State.HasPhoenix) {
            Add-Notice ($label + ': 이 PC 에 Phoenix 가 설치돼 있지 않아요. 디코 설정에서 Phoenix 로 한 번 전환하면 설치돼요.') 'Yellow'
            continue
        }
        Save-Info $p $p.Memo $p.Group $Choice
        $newPhx = Resolve-UsePhoenix $Choice
        $ro = Get-ClientRo $newPhx
        if ($Choice -eq '') { Add-Notice ($label + ': 자동으로 바꿨어요. 디스코드 설정을 따라 ' + $ro + ' 켜요.') 'Green' }
        else { Add-Notice ($label + ': ' + $ro + ' 켜도록 바꿨어요.') 'Green' }
        if ($null -ne $Map -and $Map.ContainsKey($p.Key) -and $State.Run.Phoenix.ContainsKey($p.Key) -and $State.Run.Phoenix[$p.Key] -ne $newPhx) {
            Add-Notice ('  지금은 ' + (Get-ClientRo $State.Run.Phoenix[$p.Key]) + ' 켜져 있어요. X 번호 로 끄고 다시 켜면 바뀌어요.') 'DarkGray'
        } elseif (($newPhx -and $p.PhxNew) -or (-not $newPhx -and $p.ElNew)) {
            Add-Notice ('  ' + $ro + '는 처음이라 켤 때 한 번 로그인해야 해요. 다른 쪽 로그인은 그대로 남아 있어요.') 'DarkGray'
        }
    }
}

function Open-Folder([string]$Path) {
    Invoke-Item -LiteralPath $Path
}

function Get-ShortcutPath([string]$Name) {
    return (Join-Path ([Environment]::GetFolderPath('Desktop')) ($LinkPrefix + $Name + '.lnk'))
}

# 윈도우 시작 때 즐겨찾기 켜기: 시작 프로그램 폴더의 바로 가기
function Get-BootLinkPath {
    return (Join-Path ([Environment]::GetFolderPath('Startup')) ($LinkPrefix + '부팅 때 켜기.lnk'))
}

# 디스코드 자체의 '윈도우 시작 시 실행'이 켜져 있는지 (켜져 있으면 기본 디스코드가 안정 모드 없이 먼저 떠요)
function Test-DiscordAutoStart {
    try {
        $v = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Discord' -ErrorAction Stop
        return [bool]$v.Discord
    } catch { return $false }
}

function New-LauncherShortcut([string]$FileName, [string]$Arguments, [string]$Description, [string]$Folder = '', [bool]$Minimized = $false) {
    if (-not $SelfPath -or -not (Test-Path -LiteralPath $SelfPath)) { throw '실행기 파일 위치를 알 수 없어서 바로 가기를 만들 수 없어요.' }
    if ($State.InTemp) { throw '압축 파일 안에서 실행 중이라 바로 가기를 만들 수 없어요. 압축을 푼 다음 실행해 주세요.' }
    if (-not $Folder) { $Folder = [Environment]::GetFolderPath('Desktop') }
    $path = Join-Path $Folder ($FileName + '.lnk')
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
        if ($Minimized) { $lnk.WindowStyle = 7 }   # 7 = 최소화된 창으로 실행 (작업 표시줄에만 보여요)
        $lnk.Save()
    } finally {
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
    }
    if ($existed) { return ('바로 가기를 새로 고쳤어요: ' + $path) }
    return ('바로 가기를 만들었어요: ' + $path)
}

# S B: 부팅 때 켜기 바로 가기를 넣거나 빼요 (토글)
function Switch-BootLaunch {
    $path = Get-BootLinkPath
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path -Force
        Add-Notice '부팅 때 켜기를 껐어요. (시작 프로그램 폴더에서 바로 가기를 지웠어요)' 'DarkGray'
        return
    }
    [void](New-LauncherShortcut ($LinkPrefix + '부팅 때 켜기') '--group --boot' '멀티 디코 실행기: 윈도우 시작 때 즐겨찾기 켜기' ([Environment]::GetFolderPath('Startup')) $true)
    Add-Notice '부팅 때 켜기를 켰어요. 윈도우가 시작되면 즐겨찾기 디코가 안정 모드로 차례차례 켜져요.' 'Green'
    if (Test-DiscordAutoStart) {
        Add-Notice '디스코드 자체 자동 시작도 켜져 있어요. 기본 디스코드가 안정 모드 없이 먼저 뜰 수 있으니' 'Yellow'
        Add-Notice '  기본 디스코드 설정 > Windows 설정 > "Discord 열기"를 꺼 주세요.' 'Yellow'
    }
}

function New-ProfileShortcut($P) {
    if ($P.IsMain) {
        $file = $LinkPrefix + '기본 디스코드'
        $arg = '0'
    } else {
        $file = $LinkPrefix + $P.Name
        $arg = $P.Name
        if ($arg -match '\s') { $arg = '"' + $arg + '"' }
    }
    Add-Notice (New-LauncherShortcut $file $arg ('멀티 디코 실행기: ' + (Get-Label $P))) 'Green'
}

function Rename-ProfileInteractive($P) {
    if ($P.IsMain) { Add-Notice '기본 디스코드는 이름을 바꿀 수 없어요. 구분이 필요하면 M 0 으로 메모를 쓰세요.' 'Yellow'; return }
    if (Test-Running $P (Get-RunningMap)) { Add-Notice ($P.Name + ': 켜져 있어서 이름을 못 바꿔요. X 로 먼저 끄세요.') 'Yellow'; return }
    Out-Line ''
    Out-Line ('  [' + $P.Name + '] 이름 바꾸기') 'Cyan'
    Out-Line '  이름은 영문으로 시작하고 영문/숫자/-/_ 만 써요. 한글 설명은 M 메모에 쓰세요.' 'DarkGray'
    while ($true) {
        $name = Read-Input '  새 이름 (그냥 Enter = 취소)'
        if ($null -eq $name) { return }
        $name = $name.Trim()
        if ($name -eq '') { return }
        $err = Test-NewName $name
        if (-not $err) { break }
        Out-Line ('  ' + $err) 'Yellow'
    }
    try {
        [IO.Directory]::Move($P.Dir, (Join-Path $ProfileRoot $name))
    } catch {
        Add-Notice ($P.Name + ': 이름을 못 바꿨어요. 디코가 켜져 있거나 폴더가 열려 있는지 확인해 주세요.') 'Yellow'
        return
    }
    [void]$State.Sizes.Remove($P.Dir.ToLowerInvariant())
    $State.SizesDirty = $true
    Add-Notice ('이름을 바꿨어요: ' + $P.Name + ' -> ' + $name) 'Green'
    # 예전 이름으로 만든 바로 가기가 있으면 새 이름으로 다시 만들어요
    $oldLink = Get-ShortcutPath $P.Name
    if (Test-Path -LiteralPath $oldLink) {
        try {
            Remove-Item -LiteralPath $oldLink -Force
            New-ProfileShortcut ([pscustomobject]@{ IsMain = $false; Name = $name })
        } catch {
            Add-Notice '바탕화면 바로 가기는 S 번호 로 다시 만들어 주세요.' 'Yellow'
        }
    }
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
# 계산한 값은 프로필 폴더의 launcher-sizes.json 에 남겨서, 실행기를 다시 켤 때도 꺼져 있던 프로필은 바로 보여 줘요
function Get-CachedSize($P) {
    $key = $P.Dir.ToLowerInvariant()
    $now = Get-Date
    $stamp = [long]0
    if ($null -ne $P.LastUsed) { $stamp = $P.LastUsed.Ticks }
    if ($State.Sizes.ContainsKey($key)) {
        $e = $State.Sizes[$key]
        if ($e.Stamp -eq $stamp -or ($now - $e.Time).TotalSeconds -lt 60) { return $e.Size }
    }
    $size = Get-FolderSize $P.Dir
    $State.Sizes[$key] = @{ Size = $size; Time = $now; Stamp = $stamp }
    $State.SizesDirty = $true
    return $size
}

function Get-SizeFile { return (Join-Path $ProfileRoot 'launcher-sizes.json') }

function Import-SizeCache {
    $path = Get-SizeFile
    if (-not (Test-Path -LiteralPath $path)) { return }
    try {
        $j = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json
        foreach ($prop in $j.PSObject.Properties) {
            # Time 을 아주 옛날로 둬서, 마지막 사용 시각(Stamp)이 같을 때만 저장된 값을 써요
            $State.Sizes[$prop.Name] = @{ Size = [double]$prop.Value.size; Stamp = [long]$prop.Value.stamp; Time = [datetime]::MinValue }
        }
    } catch { }
}

function Export-SizeCache {
    if (-not $State.SizesDirty) { return }
    $State.SizesDirty = $false
    try {
        $o = [ordered]@{}
        foreach ($k in @($State.Sizes.Keys)) {
            if (-not (Test-Path -LiteralPath $k)) { continue }   # 지워진 프로필은 빼요
            $o[$k] = [ordered]@{ size = [long]$State.Sizes[$k].Size; stamp = [long]$State.Sizes[$k].Stamp }
        }
        $json = [pscustomobject]$o | ConvertTo-Json -Compress -Depth 3
        [IO.File]::WriteAllText((Get-SizeFile), $json, (New-Object System.Text.UTF8Encoding($false)))
    } catch { }
}

# 부계정은 프로필 폴더 안의 클래식 + Phoenix 캐시 전부,
# 기본 디스코드는 클래식과 Phoenix 데이터가 서로 다른 곳이라 지금 쓰는 쪽만 (용량 칸과 맞춰요)
function Get-CachePaths($P) {
    if (-not $P.IsMain -or -not $State.Phoenix) {
        foreach ($n in $CacheNames) {
            $x = Join-Path $P.DataDir $n
            if (Test-Path -LiteralPath $x) { $x }
        }
    }
    if ($P.PhxData -and (-not $P.IsMain -or $State.Phoenix)) {
        foreach ($n in $PhxCacheNames) {
            $x = Join-Path $P.PhxData $n
            if (Test-Path -LiteralPath $x) { $x }
        }
    }
}

function Get-CacheSize($P) {
    $sum = [double]0
    foreach ($x in @(Get-CachePaths $P)) { $sum += Get-FolderSize $x }
    return $sum
}

# 캐시 정리: 로그인과 설정은 건드리지 않고, 디코가 다시 만들 수 있는 임시 파일만 지워요
function Clear-ProfileCache($Targets) {
    $map = Get-RunningMap
    $todo = New-Object 'System.Collections.Generic.List[object]'
    $sizes = @{}
    $total = [double]0
    Out-Line ''
    Out-Line '  [캐시 정리]' 'Cyan'
    foreach ($p in $Targets) {
        $label = Format-Cell (Get-Label $p) 22
        if (Test-Running $p $map) { Out-Line ('    ' + $label + '켜져 있어서 건너뛰어요. (X 로 끈 다음 다시)') 'DarkGray'; continue }
        Out-Text ('    ' + $label + '계산 중...') 'DarkGray'
        $s = Get-CacheSize $p
        Out-Text ("`r    " + $label) 'White'
        if ($s -le 0) { Out-Line '정리할 캐시가 없어요.' 'DarkGray'; continue }
        Out-Line ((Format-Size $s) + '          ') 'DarkCyan'
        $sizes[$p.Key] = $s
        $total += $s
        $todo.Add($p)
    }
    Out-Line ''
    if ($todo.Count -eq 0) { Wait-Enter; return }
    Out-Line ('  모두 ' + (Format-Size $total) + ' 를 비울 수 있어요. 로그인과 설정은 그대로예요.') 'White'
    Out-Line '  다음에 켤 때 처음 몇 초는 조금 느릴 수 있어요.' 'DarkGray'
    if (-not (Confirm-Ask '  정리할까요? (Y/n)' $true)) { return }
    $freed = [double]0
    foreach ($p in $todo) {
        $failed = $false
        foreach ($x in @(Get-CachePaths $p)) {
            try { [IO.Directory]::Delete($x, $true) } catch { $failed = $true }
        }
        [void]$State.Sizes.Remove($p.Dir.ToLowerInvariant())
        $freed += [Math]::Max(0, $sizes[$p.Key] - (Get-CacheSize $p))
        if ($failed) { Add-Notice ((Get-Label $p) + ': 일부 캐시는 사용 중이라 남았어요.') 'Yellow' }
    }
    Add-Notice ('캐시를 정리했어요. ' + (Format-Size $freed) + ' 비웠어요.') 'Green'
}

# 프로필 삭제: 기본 디스코드와 켜져 있는 프로필은 지우지 않고, 휴지통으로 보내요
function Remove-Profiles($Targets) {
    $map = Get-RunningMap
    if ($null -eq $map) { Add-Notice '디코 프로세스 정보를 읽지 못해서, 안전을 위해 지우지 않았어요.' 'Yellow'; return }
    $todo = New-Object 'System.Collections.Generic.List[object]'
    foreach ($p in $Targets) {
        if ($p.IsMain) { Add-Notice '기본 디스코드(0번)는 지울 수 없어요.' 'Yellow'; continue }
        if (Test-Running $p $map) { Add-Notice ($p.Name + ': 켜져 있어서 못 지워요. X 로 먼저 끄세요.') 'Yellow'; continue }
        $todo.Add($p)
    }
    if ($todo.Count -eq 0) { return }
    Out-Line ''
    Out-Line '  [프로필 삭제]' 'Cyan'
    Out-Text '  용량 계산 중...' 'DarkGray'
    $sizes = @{}
    $total = [double]0
    foreach ($p in $todo) { $sizes[$p.Key] = Get-CachedSize $p; $total += $sizes[$p.Key] }
    Out-Text "`r                    `r"
    $shown = 0
    foreach ($p in $todo) {
        if ($shown -ge 10) { Out-Line ('    ... 외 ' + ($todo.Count - $shown) + '개') 'DarkGray'; break }
        Out-Text ('    ' + (Format-Cell $p.Name 22)) 'White'
        Out-Text (Format-Cell (Format-Size $sizes[$p.Key]) 10) 'DarkCyan'
        Out-Line $p.Memo 'Gray'
        $shown++
    }
    Out-Line ('  모두 ' + $todo.Count + '개, ' + (Format-Size $total)) 'White'
    Out-Line ''
    Out-Line '  지우면 그 프로필의 로그인과 설정이 사라져요. (다시 쓰려면 새로 만들고 로그인)' 'Yellow'
    Out-Line '  휴지통으로 보내요. 단, 휴지통 크기보다 크면 바로 지워질 수 있어요.' 'DarkGray'
    if (-not (Confirm-Ask '  정말 지울까요? (y/N)' $false)) { Add-Notice '지우지 않았어요.' 'DarkGray'; return }
    Add-Type -AssemblyName Microsoft.VisualBasic
    $ok = 0
    foreach ($p in $todo) {
        $full = Get-FullPath $p.Dir
        # 프로필 폴더 바로 아래에 있는 폴더가 아니면 절대 건드리지 않아요
        if ([IO.Path]::GetDirectoryName($full) -ine $RootFull) { Add-Notice ($p.Name + ': 프로필 폴더 밖이라 지우지 않았어요.') 'Yellow'; continue }
        Out-Line ('  지우는 중: ' + $p.Name) 'DarkGray'
        try {
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($full,
                [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs,
                [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin)
            [void]$State.Sizes.Remove($p.Dir.ToLowerInvariant())
            $State.SizesDirty = $true
            $ok++
        } catch {
            Add-Notice ($p.Name + ': 지우지 못했어요. ' + $_.Exception.Message) 'Yellow'
        }
    }
    if ($ok -gt 0) { Add-Notice ('프로필 ' + $ok + '개를 휴지통으로 보냈어요. 실수였다면 휴지통에서 되살릴 수 있어요.') 'Green' }
}

function Show-Field([string]$Label, [string]$Value) {
    Out-Text ('    ' + (Format-Cell $Label 13)) 'DarkGray'
    Out-Line $Value
}

function Show-Info($P, $Map) {
    Out-Line ''
    Out-Line ('  [' + (Get-Label $P) + ']') 'Cyan'
    # 주의: PowerShell 변수는 대소문자를 안 가려요. $state 라고 쓰면 전역 $State 를 가려 버려서 $status 를 써요
    $status = '꺼짐'
    if (Test-Running $P $Map) {
        $status = '켜짐'
        if ($null -ne $Map -and $Map[$P.Key].Count -gt 0) { $status = $status + ' (PID ' + (($Map[$P.Key]) -join ', ') + ')' }
    } elseif (-not $P.IsMain -and -not $P.HasData) {
        $status = '새 프로필 (아직 한 번도 안 켰어요)'
    }
    $memo = $P.Memo
    if (-not $memo) { $memo = '-' }
    $grp = '아니요'
    if ($P.Group) { $grp = '예 (* 표시, A 로 같이 켜져요)' }
    Show-Field '경로' $P.Dir
    Show-Field '클라이언트' (Get-ClientText $P)
    if (-not $P.IsMain) {
        $saved = @()
        if (-not $P.ElNew) { $saved += 'Electron' }
        if (-not $P.PhxNew) { $saved += 'Phoenix' }
        if ($saved.Count -gt 0) { Show-Field '데이터' (($saved -join ', ') + '  (따로 저장돼요. 클라이언트를 바꿔도 지워지지 않아요)') }
    }
    Show-Field '상태' $status
    if (Test-Running $P $Map) {
        if ($State.Run.Phoenix.ContainsKey($P.Key)) {
            $runPhx = $State.Run.Phoenix[$P.Key]
            $txt = Get-ClientName $runPhx
            if ($runPhx -ne $P.UsePhoenix) { $txt = (Get-ClientRo $runPhx) + ' 켜져 있어요. 고른 건 ' + (Get-ClientName $P.UsePhoenix) + ' 이라서, X 로 끄고 다시 켜면 바뀌어요.' }
            Show-Field '켜진 것' $txt
        }
        if ($State.Run.Stale.ContainsKey($P.Key)) { Show-Field '버전' '옛 버전으로 켜져 있어요. X 로 끄고 다시 켜면 새 버전으로 켜져요.' }
        if ($StableMode -and $State.Run.Phoenix.ContainsKey($P.Key) -and -not $State.Run.Phoenix[$P.Key]) {
            if ($State.Run.Plain.ContainsKey($P.Key)) { Show-Field '안정 모드' '빠져 있어요. 화면 공유를 한다면 X 로 끄고 여기서 다시 켜 주세요.' }
            else { Show-Field '안정 모드' '켜져 있어요.' }
        }
    }
    Show-Field '메모' $memo
    Show-Field '즐겨찾기' $grp
    if (-not $P.IsMain) { Show-Field '만든 날짜' (Format-Full $P.Created) }
    Show-Field '마지막 사용' (Format-Full $P.LastUsed)
    Out-Text ('    ' + (Format-Cell '용량' 13) + '계산 중...') 'DarkGray'
    $size = Get-FolderSize $P.Dir
    $cache = Get-CacheSize $P
    $txt = Format-Size $size
    if ($cache -gt 0) { $txt = $txt + '  (그중 캐시 ' + (Format-Size $cache) + ', C 로 정리할 수 있어요)' }
    Out-Text ("`r    " + (Format-Cell '용량' 13)) 'DarkGray'
    Out-Line ($txt + (' ' * [Math]::Max(0, 12 - (Get-Width $txt))))
}

function Get-DiscordVersionText {
    $app = Get-CurrentApp
    if ($null -eq $app) { return '버전 확인 불가' }
    return $app.Name
}

function Get-EngineText {
    return (Get-ClientName $State.Phoenix)
}

# 정보(I)에 보여 줄 클라이언트 설명
function Get-ClientText($P) {
    $name = Get-ClientName $P.UsePhoenix
    if ($P.IsMain) { return ($name + '  (디스코드 설정을 따라가요. 바꾸려면 디코 설정 > Phoenix)') }
    if ($P.Client -eq '') { return ($name + '  (자동: 디스코드 설정을 따라가요. E 번호 로 고정할 수 있어요)') }
    if ((Get-ClientName $P.UsePhoenix).ToLowerInvariant() -ne $P.Client) {
        return ($name + '  (' + (Get-ClientName ($P.Client -eq 'phoenix')) + ' 를 골랐는데 설치돼 있지 않아서 대신 써요)')
    }
    return ($name + '  (직접 골랐어요. E 번호 로 바꿀 수 있어요)')
}


# ============================== 도움말 ===============================
# 4쪽으로 나눠서 한 화면에 다 보이게 했어요: 1 처음 쓰는 법 / 2 명령어 모음 / 3 자주 묻는 질문 / 4 화면 공유 안정성

function Write-HelpHead([int]$Page) {
    $titles = @('처음 쓰는 법', '명령어 모음', '자주 묻는 질문', '화면 공유 안정성')
    Out-Line ''
    Out-Line ('  ' + $AppName + ' ' + $Version + ' 도움말') 'Cyan'
    Out-Text '  '
    for ($i = 0; $i -lt $titles.Count; $i++) {
        $t = [string]($i + 1) + ' ' + $titles[$i]
        if ($i + 1 -eq $Page) { Out-Text ('[' + $t + ']') 'Yellow' } else { Out-Text (' ' + $t + ' ') 'DarkGray' }
        Out-Text ' '
    }
    Out-Line ''
    Out-Line ('  ' + ('-' * 76)) 'DarkGray'
}

function Write-HelpTitle([string]$Text) {
    Out-Line ''
    Out-Line ('  ' + $Text) 'Cyan'
}

function Write-HelpRow([string]$Key, [string]$Text, [string]$Example = '') {
    Out-Text ('    ' + (Format-Cell $Key 12)) 'Yellow'
    if (-not $Example) { Out-Line $Text; return }
    if ((Get-Width $Text) -lt 34) { Out-Text (Format-Cell $Text 34) } else { Out-Text ($Text + '   ') }
    Out-Line $Example 'DarkGray'
}

function Write-HelpQ([string]$Question) {
    Out-Line ''
    Out-Text '  Q. ' 'Cyan'
    Out-Line $Question 'White'
}

function Show-HelpStart {
    Write-HelpHead 1
    Write-HelpTitle '프로필이 뭔가요?'
    Out-Rich '    디스코드 하나 = 프로필 하나예요. 프로필마다 로그인과 설정이 따로 저장돼요.'
    Out-Rich '    {0}번 기본 디스코드는 원래 쓰던 디스코드(본계정)예요.'
    Write-HelpTitle '1. 부계정 디스코드 만들기'
    Out-Rich '    {N} 을 입력하고 이름을 정해요. 이름은 영문으로 써요. (예: sub1, stream)'
    Out-Rich '    이어서 나오는 메모에 한글 설명을 적어 두면 구분하기 쉬워요. (예: 방송용 부계)'
    Write-HelpTitle '2. 처음 한 번만 로그인'
    Out-Rich '    새 디스코드 창이 뜨면 그 프로필에서 쓸 계정으로 로그인해요.'
    Out-Rich '    다음부터는 로그인된 채로 바로 켜져요.'
    Write-HelpTitle '3. 켜기'
    Out-Rich '    목록 왼쪽의 번호를 입력하고 Enter.   예) {1}     여러 개: {1,3}  또는  {1-3}'
    Out-Rich '    {A} 를 입력하면 즐겨찾기(* 표시)에 있는 디스코드가 한 번에 켜져요.'
    Out-Rich '    새로 만든 프로필은 즐겨찾기에 자동으로 들어가요. 넣고 빼기는 {!번호}  예) {!2}'
    Write-HelpTitle '4. 끄기'
    Out-Rich '    {X 번호}  예) {X 1}        {X A} = 켜져 있는 디스코드 전부 끄기'
    Out-Rich '    창을 닫아도 트레이(작업 표시줄 오른쪽 아래)에 남아 있을 수 있어요.'
    Out-Rich '    그럴 때도 X 로 끄면 완전히 꺼져요.'
    Write-HelpTitle '5. 바탕화면 바로 가기 (선택)'
    Out-Rich '    {S 번호}  예) {S 1}    더블클릭하면 메뉴 없이 그 디스코드가 바로 켜져요.'
    Out-Rich '    {S A}     즐겨찾기 전부 켜기 바로 가기'
    Out-Rich '    {S B}     윈도우가 켜질 때 즐겨찾기 디코 자동으로 켜기 (다시 S B = 끄기)'
}

function Show-HelpCommands {
    Write-HelpHead 2
    Write-HelpTitle '켜기'
    Write-HelpRow '번호' '그 번호 디스코드 켜기' '예) 2     1,3     1-3'
    Write-HelpRow 'A' '즐겨찾기(*) 전부 켜기'
    Write-HelpRow 'A -번호' '그 번호만 빼고 즐겨찾기 켜기' '예) A -0     A -2,3'
    Write-HelpTitle '끄기  (트레이에 숨어 있어도 꺼져요)'
    Write-HelpRow 'X 번호' '그 번호 끄기' '예) X 2     X 1,3'
    Write-HelpRow 'X A' '켜져 있는 디스코드 전부 끄기 (기본 디스코드 포함)'
    Write-HelpRow 'X -번호' '그 번호만 빼고 전부 끄기' '예) X -0 = 본계정만 남기기'
    Write-HelpTitle '프로필 관리'
    Write-HelpRow 'N' '새 프로필 만들기'
    Write-HelpRow '!번호' '즐겨찾기에 넣기 / 빼기' '예) !2'
    Write-HelpRow 'M 번호' '메모 쓰기 (한글 가능)' '예) M 1'
    Write-HelpRow 'R 번호' '이름 바꾸기 (바로 가기도 같이)' '예) R 1'
    Write-HelpRow 'S 번호' '바탕화면 바로 가기 만들기' 'S A = 즐겨찾기 전부 켜기'
    Write-HelpRow 'S B' '윈도우 시작 때 즐겨찾기 켜기 (켜고 끄기)'
    Write-HelpRow 'I 번호' '자세한 정보 (경로, 클라이언트, 용량)'
    Write-HelpRow 'E 번호' 'Phoenix / Electron 바꾸기' '예) E 2 P   E 1,3 E   E 2 A = 자동'
    Write-HelpRow 'C 번호' '캐시 정리 (로그인은 그대로, 용량만 줄어요)'
    Write-HelpRow 'D 번호' '프로필 삭제 (휴지통으로)' 'D P = 예전 prof_ 폴더 전부'
    Write-HelpRow 'O' '프로필 폴더 열기' 'O 번호 = 그 프로필 폴더'
    Write-HelpTitle '화면'
    Write-HelpRow 'L' '전체 프로필 보기 / 즐겨찾기로 돌아가기'
    Write-HelpRow 'Enter' '새로 고침 (아무것도 안 쓰고 Enter)'
    Write-HelpRow 'Q' '닫기'
    Out-Line ''
    Out-Line '  - 번호는 지금 화면에 보이는 목록 기준이에요.' 'DarkGray'
    Out-Line '  - 여러 개 고르기: 1,3 = 1번과 3번   1-3 = 1번부터 3번까지' 'DarkGray'
    Out-Line '  - 한글 자판 상태로 눌러도 돼요. (ㅁ = A, ㅌ = X, ㅜ = N ...)' 'DarkGray'
}

function Show-HelpFaq {
    Write-HelpHead 3
    Write-HelpQ '창을 닫았는데 계속 [켜짐]으로 나와요.'
    Out-Rich '     트레이(작업 표시줄 오른쪽 아래)로 숨은 거예요. {X 번호} 로 끄면 완전히 꺼져요.'
    Write-HelpQ '화면 공유가 끊기거나 검은 화면이에요.'
    Out-Rich '     다음 쪽 {4 화면 공유 안정성} 을 봐 주세요.'
    Write-HelpQ '디스코드가 업데이트되면 다시 설정해야 하나요?'
    Out-Rich '     아니요. 모든 프로필이 새 버전으로 켜지고, 로그인과 설정도 그대로예요.'
    Write-HelpQ '새 디스코드 Phoenix 도 되나요? 프로필마다 다르게 쓸 수 있나요?'
    Out-Rich '     네. 목록의 {클라이언트} 칸에 보여요. {E 번호} 로 프로필마다 Phoenix / Electron 을 골라요.'
    Out-Rich '     둘은 데이터가 따로라서 처음 한 번씩 로그인해요. Phoenix 가 브라우저 계정으로 자동'
    Out-Rich '     로그인되면, 그 창에서 로그아웃하고 쓸 계정으로 로그인하세요. (다른 디코는 그대로)'
    Write-HelpQ '용량이 너무 커요.'
    Out-Rich '     {C 번호} 로 캐시를 정리하거나, 안 쓰는 프로필은 {D 번호} 로 지우세요.'
    Out-Rich '     예전 실행기가 만든 prof_ 폴더는 {D P} 로 한 번에 지울 수 있어요.'
    Write-HelpQ '안전한가요?'
    Out-Rich '     디스코드 파일을 고치지 않고, 로그인 정보를 읽거나 보내지 않고, 인터넷에도'
    Out-Rich '     연결하지 않아요. 이 파일을 메모장으로 열면 코드를 전부 볼 수 있어요.'
    Out-Rich '     단, 프로필 폴더에는 로그인 정보가 들어 있어요. 남에게 주면 계정을 뺏길 수 있어요.' 'Yellow'
    Write-HelpQ '바로 가기가 안 켜져요.'
    Out-Rich '     이 실행기 파일을 다른 곳으로 옮겼다면 {S 번호} 로 다시 만들어 주세요.'
    Write-HelpQ '디스코드를 다른 곳에 설치했어요.'
    Out-Rich '     이 파일을 메모장으로 열고, 위쪽 [설정]의 $DiscordDir 줄을 고쳐 주세요.'
    Write-HelpTitle '경로 정보'
    Show-Field '실행기 파일' $SelfPath
    Show-Field '디스코드' ($DiscordDir + '  (' + (Get-EngineText) + ', ' + (Get-DiscordVersionText) + ')')
    if ($State.Phoenix) { Show-Field '기본 디코' (Get-PhoenixMainData) } else { Show-Field '기본 디코' $MainDataDir }
    Show-Field '프로필 폴더' $ProfileRoot
    Show-Field 'PowerShell' ([string]$PSVersionTable.PSVersion)
}

function Show-HelpStream {
    Write-HelpHead 4
    Write-HelpTitle '이 실행기가 알아서 해 주는 것'
    $mode = '켜짐'
    if (-not $StableMode) { $mode = '꺼짐 (파일 위쪽 설정의 $StableMode)' }
    Out-Rich ('    - 안정 모드 [' + $mode + ']')
    Out-Rich '      Electron 디코 창을 최소화하거나 가려도 화면 공유와 영상이 느려지지 않게 켜요.'
    Out-Rich '      (Phoenix 는 크로미움이 아니라서 이 옵션이 없어도 돼요)'
    Out-Rich '    - 여러 개를 켤 때 하나씩 차례로'
    Out-Rich '      디코들은 같은 설치 폴더를 같이 써서, 동시에 켜면 업데이트끼리 꼬일 수 있어요.'
    Out-Rich '      그래서 앞의 디코가 업데이트 확인까지 끝내고 다 뜬 뒤에 다음 걸 켜요.'
    Out-Rich '    - 디스코드가 업데이트됐는데 옛 버전으로 켜져 있는 디코는 목록에 {옛 버전} 으로 보여 줘요.' 'Gray' 'Yellow'
    Write-HelpTitle '직접 해 두면 좋은 것'
    Out-Rich '    - 업데이트 뒤에는 {X A} 로 모두 끄고 {A} 로 다시 켜기. 버전이 섞이면 화면 공유가 끊길 수 있어요.'
    Out-Rich '    - 부계정 디코는 {게임 오버레이 끄기} (디코 설정). 여러 디코가 한 게임에 겹쳐 들어가면' 'Gray' 'White'
    Out-Rich '      게임이나 방송이 멈출 수 있어요.'
    Out-Rich '    - 소리까지 공유할 때는 {전체 화면 대신 창(앱)을 골라} 공유하기.' 'Gray' 'White'
    Out-Rich '      전체 화면은 다른 디코에서 들리는 통화 소리까지 같이 나가요.'
    Out-Rich '    - 눌러서 말하기 같은 {단축키는 디코마다 다르게}. 같으면 한 디코만 반응해요.' 'Gray' 'White'
    Out-Rich '    - 여러 디코로 동시에 방송하면 그래픽카드의 영상 인코더를 나눠 써요.'
    Out-Rich '      끊기거나 검은 화면이 되면 그 디코의 설정 > 음성 및 비디오 에서'
    Out-Rich '      {하드웨어 가속(H.264) 옵션을 꺼} 보세요. 인코딩을 CPU가 대신해요.' 'Gray' 'White'
    Out-Rich '    - 기본 디스코드가 윈도우 시작 때 자동으로 켜지면 안정 모드가 빠져요.'
    Out-Rich '      디코 설정 > Windows 설정 에서 자동 시작을 끄고, 여기서 {S B} 를 입력하면'
    Out-Rich '      윈도우가 켜질 때 즐겨찾기 디코가 안정 모드로 하나씩 차례로 켜져요. (다시 {S B} = 끄기)'
}

function Show-Help {
    $page = 1
    while ($true) {
        Clear-Host
        switch ($page) {
            1 { Show-HelpStart }
            2 { Show-HelpCommands }
            3 { Show-HelpFaq }
            default { Show-HelpStream }
        }
        Out-Line ''
        if ($page -lt 4) { Write-KeyRow '' @('Enter', '다음 쪽', '1~4', '쪽 고르기', 'Q', '메뉴로') }
        else { Write-KeyRow '' @('Enter', '메뉴로', '1~4', '쪽 고르기') }
        $a = Read-Input '  입력'
        if ($null -eq $a) { return }
        $a = (Convert-Jamo $a.Trim()).ToLowerInvariant()
        if ($a -eq '') { if ($page -ge 4) { return }; $page++; continue }
        if ($a -match '^[1-4]$') { $page = [int]$a; continue }
        return
    }
}


# ============================== 메뉴 =================================

function Get-ConsoleWidth {
    $w = 0
    try { $w = [int]$Host.UI.RawUI.WindowSize.Width } catch { $w = 0 }
    if ($w -lt 60) { $w = 80 }
    return $w
}

# 명령 안내 한 줄 (도움말 하단, 표 하단 등): [제목] 키 설명   키 설명 ...
function Write-KeyRow([string]$Head, $Pairs) {
    $limit = (Get-ConsoleWidth) - 4
    $indent = 2
    if ($Head) { Out-Text ('  ' + (Format-Cell $Head 6)) 'Cyan'; $indent = 8 } else { Out-Text '  ' }
    $x = $indent
    for ($i = 0; $i -lt $Pairs.Count; $i += 2) {
        $k = [string]$Pairs[$i]
        $d = [string]$Pairs[$i + 1]
        $w = (Get-Width $k) + 1 + (Get-Width $d)
        if ($x -gt $indent) {
            if ($x + 3 + $w -gt $limit) { Out-Line ''; Out-Text (' ' * $indent); $x = $indent }
            else { Out-Text '   '; $x += 3 }
        }
        Out-Text $k 'Yellow'
        Out-Text (' ' + $d) 'Gray'
        $x += $w
    }
    Out-Line ''
}

function Show-PathRow([string]$Label, [string]$Value, [string]$Note) {
    Out-Text ('  ' + (Format-Cell $Label 15)) 'DarkGray'
    Out-Text $Value 'Gray'
    if ($Note) { Out-Text ('  ' + $Note) 'DarkGray' }
    Out-Line ''
}

function Write-TableBorder($Widths) {
    $s = '  +'
    foreach ($w in $Widths) { $s += ('-' * $w) + '+' }
    Out-Line $s 'DarkGray'
}

# 명령 안내: 창이 104칸 이상이면 3칸 표 (총 100칸), 좁으면 세로 3블록
function Write-KeyTable([int]$ConsoleW) {
    $heads = @('켜기 / 끄기', '프로필 관리', '정리 / 바로 가기')
    $cols = @(
        @(
            @('n',    'n번 켜기 (1,3 / 1-3)'),
            @('A',    '즐겨찾기(*) 전부 켜기'),
            @('A -n', 'n번 빼고 전부 켜기'),
            @('X n',  'n번 끄기 (X 1,3)'),
            @('X A',  '켜진 디코 전부 끄기'),
            @('X -n', 'n번 빼고 전부 끄기')
        ),
        @(
            @('N',   '새 프로필 만들기'),
            @('!n',  '즐겨찾기 넣기 / 빼기'),
            @('M n', '메모 쓰기 (한글 가능)'),
            @('R n', '프로필 이름 바꾸기'),
            @('I n', '프로필 정보 확인'),
            @('O',   '폴더 열기 (O n = n번)'),
            @('E n', 'Phoenix/Electron 바꾸기')
        ),
        @(
            @('S n', '바탕화면 바로 가기'),
            @('S A', '즐겨찾기 켜기 바로 가기'),
            @('S B', '부팅 때 자동 켜기 (토글)'),
            @('C n', '캐시 정리 (로그인 유지)'),
            @('D n', '프로필 삭제 (휴지통)'),
            @('D P', '예전 prof_ 폴더 정리')
        )
    )
    $keyW   = @(7, 6, 6)
    $widths = @(31, 31, 34)
    if ($ConsoleW -ge 104) {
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
                Out-Text (' ' + (Format-Cell $k $keyW[$j])) 'Yellow'
                Out-Text (Format-Cell $d ($widths[$j] - 1 - $keyW[$j])) 'Gray'
                Out-Text '|' 'DarkGray'
            }
            Out-Line ''
        }
        Write-TableBorder $widths
    } else {
        for ($j = 0; $j -lt 3; $j++) {
            Out-Line ('  [' + $heads[$j] + ']') 'Cyan'
            foreach ($row in $cols[$j]) {
                Out-Text ('    ' + (Format-Cell $row[0] 7)) 'Yellow'
                Out-Line $row[1] 'Gray'
            }
        }
    }
    $lText = '전체 프로필 보기'
    if ($State.ShowOld) { $lText = '즐겨찾기로 돌아가기' }
    Write-KeyRow '' @('Enter', '새로 고침', 'L', $lText, '?', '도움말 (4쪽)', 'Q', '닫기')
}

function Show-Menu($Profiles, $All, $Map) {
    Clear-Host
    $cw = Get-ConsoleWidth
    # 3칸 표 폭(100칸)에 맞춰 상단/목록 구분선을 칼같이 정렬해요
    $lineW = 100
    if ($cw -lt 104) { $lineW = [Math]::Max(76, $cw - 4) }
    # 목록 칸: 번호 6 / 이름 / 클라이언트 12 / 상태 11 / 마지막 사용 13 / 용량 10 / 메모 (좁은 창에서는 이름 칸을 줄여요)
    $nameW = 22
    if ($lineW -lt 96) { $nameW = 16 }
    $fixedW = 52 + $nameW
    $memoWidth = [Math]::Max(10, $lineW - $fixedW)
    $bar = '  ' + ('-' * ($fixedW + $memoWidth))
    Out-Line ''
    Out-Text ('  ' + $AppName + ' ') 'Cyan'
    Out-Text $Version 'DarkCyan'
    Out-Text ('   made by ' + $Author) 'Magenta'
    Out-Text '      기본 클라이언트: ' 'DarkGray'
    if ($State.Phoenix) { Out-Text 'Phoenix' 'Magenta' } else { Out-Text 'Electron' 'Cyan' }
    Out-Text '   안정 모드: ' 'DarkGray'
    if ($StableMode) { Out-Text '켜짐' 'Green' } else { Out-Text '꺼짐' 'DarkGray' }
    if (Test-Path -LiteralPath (Get-BootLinkPath)) {
        Out-Text '   부팅 켜기: ' 'DarkGray'
        Out-Text '켜짐' 'Green'
    }
    Out-Line ''
    Out-Line ('  ' + ('=' * ($fixedW + $memoWidth))) 'DarkGray'
    Show-PathRow '디스코드 경로' $DiscordDir ('(' + (Get-DiscordVersionText) + ')')
    Show-PathRow '프로필 폴더' $ProfileRoot ''
    if ($State.Phoenix) { Show-PathRow '기본 데이터' (Get-PhoenixMainData) '' } else { Show-PathRow '기본 데이터' $MainDataDir '' }
    if ($null -eq $Map) { Out-Line '  (디코 프로세스 정보를 읽지 못해서 켜짐/꺼짐이 정확하지 않을 수 있어요)' 'DarkYellow' }
    if ($State.InTemp) { Out-Line '  압축 파일 안에서 바로 실행했어요. 압축을 풀고 실행해야 바로 가기를 만들 수 있어요.' 'Yellow' }
    Out-Line ''
    Write-KeyTable $cw
    Out-Line ''
    $runCount = @($Profiles | Where-Object { Test-Running $_ $Map }).Count
    if ($State.ShowOld) {
        Out-Text '  [전체 프로필]' 'Cyan'
        Out-Text ('  (켜짐 ' + $runCount + ' / 전체 ' + $Profiles.Count + ')') 'DarkCyan'
        Out-Line '   * = 즐겨찾기.  !n 으로 넣고 빼요.' 'DarkGray'
    } else {
        Out-Text '  [즐겨찾기]' 'Cyan'
        Out-Text ('  (켜짐 ' + $runCount + ' / 전체 ' + $Profiles.Count + ')') 'DarkCyan'
        Out-Line '   A = 전부 켜기,  A -n = 빼고 켜기' 'DarkGray'
    }
    Out-Line $bar 'DarkGray'
    Out-Line ('  ' + (Format-Cell '번호' 6) + (Format-Cell '이름' $nameW) + (Format-Cell '클라이언트' 12) + (Format-Cell '상태' 11) + (Format-Cell '마지막 사용' 13) + (Format-Cell '용량' 10) + '메모') 'DarkGray'
    Out-Line $bar 'DarkGray'
    for ($i = 0; $i -lt $Profiles.Count; $i++) {
        $p = $Profiles[$i]
        $mark = ' '
        if ($p.Group) { $mark = '*' }
        Out-Text ('  ' + ([string]$i).PadLeft(3) + ' ' + $mark + ' ') 'Gray'
        $nameColor = 'White'
        if (-not $p.Group) { $nameColor = 'DarkGray' } elseif ($p.IsMain) { $nameColor = 'Cyan' }
        Out-Text ((Format-Cell (Get-Label $p) ($nameW - 2)) + '  ') $nameColor
        # 클라이언트 칸: 켜져 있으면 실제로 켜진 것, 꺼져 있으면 다음에 켤 것. 고른 것과 다르게 켜져 있으면 노란색 + !
        $cPhx = $p.UsePhoenix
        $cMark = ''
        $cColor = 'Cyan'
        if ($State.Run.Phoenix.ContainsKey($p.Key) -and (Test-Running $p $Map)) {
            $cPhx = $State.Run.Phoenix[$p.Key]
            if ($cPhx -ne $p.UsePhoenix) { $cMark = '!' }
        }
        if ($cPhx) { $cColor = 'Magenta' }
        if ($cMark) { $cColor = 'Yellow' }
        Out-Text ((Format-Cell ((Get-ClientName $cPhx) + $cMark) 10) + '  ') $cColor
        if (Test-Running $p $Map) {
            if ($State.Run.Stale.ContainsKey($p.Key)) { Out-Text ((Format-Cell '옛 버전' 9) + '  ') 'Yellow' }
            else { Out-Text ((Format-Cell '켜짐' 9) + '  ') 'Green' }
        }
        elseif (-not $p.IsMain -and -not $p.HasData) { Out-Text ((Format-Cell '새 프로필' 9) + '  ') 'Yellow' }
        else { Out-Text ((Format-Cell '꺼짐' 9) + '  ') 'DarkGray' }
        Out-Text ((Format-Cell (Format-When $p.LastUsed) 11) + '  ') 'Gray'
        $sizeText = '-'
        if ($p.HasData) { $sizeText = Format-Size (Get-CachedSize $p) }
        Out-Text ((Format-Cell $sizeText 8) + '  ') 'DarkCyan'
        $memo = (Format-Cell $p.Memo $memoWidth).TrimEnd()
        Out-Line $memo 'Gray'
    }
    Out-Line $bar 'DarkGray'
    $others = @($All | Where-Object { -not $_.IsMain })
    $named = @($others | Where-Object { -not (Test-OldProfile $_) }).Count
    $oldCount = @($others | Where-Object { Test-OldProfile $_ }).Count
    $outside = @($others | Where-Object { -not $_.Group })
    $outsideOld = @($outside | Where-Object { Test-OldProfile $_ }).Count
    if ($named -eq 0) {
        Out-Rich '  처음이라면 {N} 을 입력해서 부계정용 프로필을 만들어 보세요. 쉬운 사용법은 {?}' 'Yellow' 'White'
    }
    if (-not $State.ShowOld -and $outside.Count -gt 0) {
        $t = '  + 즐겨찾기에 없는 프로필 ' + $outside.Count + '개는 {L} 로 볼 수 있어요.'
        if ($outsideOld -gt 0) { $t = $t + ' (예전 실행기가 만든 prof_ 폴더 ' + $outsideOld + '개 포함)' }
        Out-Rich $t 'DarkGray'
    }
    if ($oldCount -gt 0) {
        Out-Rich ('  + prof_ 폴더는 이제 안 써요. {D P} 를 입력하면 ' + $oldCount + '개를 한 번에 휴지통으로 보내요.') 'DarkGray'
    }
    # 화면 공유 안정성 알림
    $stale = @($All | Where-Object { $State.Run.Stale.ContainsKey($_.Key) } | ForEach-Object { Get-Label $_ })
    if ($stale.Count -gt 0) {
        Out-Rich ('  ! 디스코드가 업데이트됐는데 옛 버전으로 켜져 있어요: ' + ($stale -join ', ')) 'Yellow'
        Out-Rich '    버전이 섞이면 화면 공유가 끊길 수 있어요. {X A} 로 모두 끄고 {A} 로 다시 켜 주세요.' 'Yellow' 'White'
    }
    $diff = @($All | Where-Object { $State.Run.Phoenix.ContainsKey($_.Key) -and $State.Run.Phoenix[$_.Key] -ne $_.UsePhoenix } |
              ForEach-Object { (Get-Label $_) + ' (' + (Get-ClientName $State.Run.Phoenix[$_.Key]) + ' -> ' + (Get-ClientName $_.UsePhoenix) + ')' })
    if ($diff.Count -gt 0) {
        Out-Rich ('  ! 고른 것과 다른 클라이언트로 켜져 있어요: ' + ($diff -join ', ')) 'Yellow'
        Out-Rich '    {X 번호} 로 끄고 다시 켜면 고른 클라이언트로 켜져요.' 'Yellow' 'White'
    }
    $plain = @($All | Where-Object { $State.Run.Plain.ContainsKey($_.Key) -and -not $State.Run.Stale.ContainsKey($_.Key) } | ForEach-Object { Get-Label $_ })
    if ($plain.Count -gt 0) {
        Out-Rich ('  + 안정 모드 없이 켜져 있어요: ' + ($plain -join ', ') + '   화면 공유를 한다면 {X 번호} 로 끄고 다시 켜 주세요.') 'DarkGray'
    }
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
    if (@('n', 'q', 'h', '?', 'l') -contains $in.Cmd -and $in.Arg -ne '') {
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
        'l' { $State.ShowOld = -not $State.ShowOld }
        'q' { exit 0 }
        'h' { Show-Help }
        '?' { Show-Help }
        'a' {
            $t = @(Get-GroupTargets $Profiles)
            if ($in.Arg -ne '') {
                $ex = Get-ExcludeIndexes $in.Arg ($Profiles.Count - 1)
                if ($null -eq $ex) { Add-Notice ('잘못 입력했어요: ' + $Raw.Trim() + '   (예: A -2 = 2번 빼고 즐겨찾기 켜기)') 'Yellow'; return }
                $exKeys = @($ex | ForEach-Object { $Profiles[$_].Key })
                $t = @($t | Where-Object { $exKeys -notcontains $_.Key })
            }
            if ($t.Count -eq 0) { Add-Notice '켤 프로필이 없어요. N 으로 새로 만들거나, L 전체 목록에서 !번호 로 즐겨찾기에 넣어 주세요.' 'Yellow'; return }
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
                $a = Read-Input '  끌 번호 (예: 2 / 1,3 / A = 전부 / -0 = 0번만 남기고 전부)'
                if ($null -eq $a) { return }
                $a = $a.Trim()
                if ($a -eq '') { return }
            }
            $k = (Convert-Jamo $a).ToLowerInvariant()
            if ($k -eq 'a') { Invoke-Stop @($All) $true; return }
            if ($a -match '^-') {
                $ex = Get-ExcludeIndexes $a ($Profiles.Count - 1)
                if ($null -eq $ex) { Add-Notice ('잘못 입력했어요: ' + $Raw.Trim() + '   (예: X -0 = 기본 디스코드만 남기고 끄기)') 'Yellow'; return }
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
            $t = Select-Targets $in.Arg $Profiles '  즐겨찾기에 넣거나 뺄 번호' $false
            if ($null -ne $t) { Switch-Group $t $Profiles }
        }
        's' {
            $a = $in.Arg
            if ($a -eq '') {
                $a = Read-Input '  바로 가기를 만들 번호 (A = 즐겨찾기 전부 켜기, B = 부팅 때 켜기 켜고 끄기)'
                if ($null -eq $a) { return }
                $a = $a.Trim()
                if ($a -eq '') { return }
            }
            if ((Convert-Jamo $a) -ieq 'a') {
                # 파일 이름은 v1.0 과 같게 둬서, 다시 만들면 바로 가기가 두 개 생기지 않아요
                Add-Notice (New-LauncherShortcut ($LinkPrefix + '일괄 켜기') '--group' '멀티 디코 실행기: 즐겨찾기 전부 켜기') 'Green'
                return
            }
            if ((Convert-Jamo $a) -ieq 'b') { Switch-BootLaunch; return }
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
        'e' {
            # E 2 / E 2 P / E 1,3 E / E A P (A = 기본 디스코드를 뺀 전부)
            $a = $in.Arg
            $choice = $null
            if ($a -match '^(.*\S)\s+(\S+)$') {
                $c = ConvertTo-ClientChoice $Matches[2]
                if ($null -ne $c) { $a = $Matches[1]; $choice = $c }
            }
            $t = Select-Targets $a $Profiles '  클라이언트를 바꿀 번호 (A = 기본 디스코드 빼고 전부)' $true
            if ($null -eq $t -or @($t).Count -eq 0) { return }
            if ($null -eq $choice) {
                Out-Line ''
                Out-Line ('  ' + ((@($t) | ForEach-Object { (Get-Label $_) + ' = ' + (Get-ClientName $_.UsePhoenix) }) -join ',  ')) 'White'
                Out-Line '  P = Phoenix (Rust 로 새로 만든 디스코드)' 'Magenta'
                Out-Line '  E = Electron (원래 디스코드, 크로미움 기반. 안정 모드 적용)' 'Cyan'
                Out-Line '  A = 자동 (디스코드 설정을 따라가요)' 'Gray'
                $r = Read-Input '  어느 걸로 켤까요? (P / E / A, 그냥 Enter = 취소)'
                if ($null -eq $r -or $r.Trim() -eq '') { return }
                $choice = ConvertTo-ClientChoice $r
                if ($null -eq $choice) { Add-Notice ('P, E, A 중에서 골라 주세요: ' + $r.Trim()) 'Yellow'; return }
            }
            Set-ProfileClient $t $choice $Map
        }
        'r' {
            $t = Select-Targets $in.Arg $Profiles '  이름을 바꿀 번호' $false
            if ($null -ne $t) { foreach ($p in $t) { Rename-ProfileInteractive $p } }
        }
        'c' {
            $t = Select-Targets $in.Arg $Profiles '  캐시를 정리할 번호 (예: 1 / 1,3 / 0-5)' $false
            if ($null -ne $t) { Clear-ProfileCache $t }
        }
        'd' {
            $a = $in.Arg
            if ($a -eq '') {
                $a = Read-Input '  지울 번호 (예: 2 / 1,3 / P = 예전 prof_ 폴더 전부)'
                if ($null -eq $a) { return }
                $a = $a.Trim()
                if ($a -eq '') { return }
            }
            if ((Convert-Jamo $a) -ieq 'p') {
                $t = @($All | Where-Object { Test-OldProfile $_ })
                if ($t.Count -eq 0) { Add-Notice '예전 prof_ 폴더가 없어요.' 'DarkGray'; return }
                Remove-Profiles $t
                return
            }
            $t = Select-Targets $a $Profiles '' $false
            if ($null -ne $t) { Remove-Profiles $t }
        }
        default { Add-Notice ('모르는 명령이에요: ' + $Raw.Trim() + '   (? = 도움말)') 'Yellow' }
    }
}

function Start-Menu {
    while ($true) {
        Update-ClientState      # 실행기를 켜 둔 채 디코에서 전환해도 따라가요
        $all = @(Get-Profiles)
        $view = @(Get-ViewList $all)
        $procs = Get-DiscordProcesses
        $map = $null
        if ($null -ne $procs) { $map = ConvertTo-RunningMap $procs }
        $State.Run = Get-RunInfo $procs $map
        Show-Menu $view $all $map
        Export-SizeCache
        $raw = Read-Input '  선택 (? = 도움말)'
        if ($null -eq $raw) { exit 0 }
        try {
            Invoke-MenuInput $raw $view $all $map
        } catch {
            Add-Notice ('오류가 났어요: ' + $_.Exception.Message) 'Red'
        }
    }
}

# 바로 가기 모드: 실행기.bat 이름1 이름2 ... / --group / 0 / --boot (윈도우 시작 때)
function Start-FromArgs([string]$Text) {
    $profiles = @(Get-Profiles)
    $targets = New-Object 'System.Collections.Generic.List[object]'
    $keys = New-Object 'System.Collections.Generic.List[string]'
    $unknown = New-Object 'System.Collections.Generic.List[string]'
    $boot = $false
    foreach ($m in [regex]::Matches($Text, '"([^"]*)"|(\S+)')) {
        $tok = $m.Groups[2].Value
        if ($m.Groups[1].Success) { $tok = $m.Groups[1].Value }
        $tok = $tok.Trim()
        if ($tok -eq '') { continue }
        if ($tok -ieq '--boot') { $boot = $true; continue }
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
        Out-Line '  프로필 이름을 바꿨다면 메뉴에서 S 번호 로 바로 가기를 다시 만들어 주세요.' 'DarkGray'
        Out-Line ''
        Wait-Enter '  Enter를 누르면 메뉴를 열어요 '
        return
    }
    if ($boot) {
        # 윈도우가 막 켜졌을 때는 디스크와 네트워크가 바빠서, 조금 기다렸다가 넉넉한 시간으로 켜요
        Out-Line ''
        Out-Line '  윈도우 시작 때 켜기: 10초 뒤에 시작해요. (지금 아무 키 = 바로 시작)' 'DarkGray'
        Clear-Keys
        $end = (Get-Date).AddSeconds(10)
        while ((Get-Date) -lt $end -and -not (Test-Key)) { Start-Sleep -Milliseconds 200 }
        Clear-Keys
        $WaitSeconds = [Math]::Max($WaitSeconds, 60)
        $ReadySeconds = [Math]::Max($ReadySeconds, 120)
    }
    Invoke-LaunchAndFinish $targets.ToArray() $true
}


# ========================== 시작할 때 확인 ===========================

# 압축 파일을 풀지 않고 탐색기에서 바로 실행하면 임시 폴더에서 돌아가요 (바로 가기가 금방 깨져요)
function Test-InTemp {
    if (-not $SelfPath) { return $false }
    $tmp = Get-FullPath ([IO.Path]::GetTempPath())
    return (Get-FullPath $SelfPath).StartsWith($tmp + '\', [StringComparison]::OrdinalIgnoreCase)
}


# ============================== 시작 =================================
try {
    try { $Host.UI.RawUI.WindowTitle = $AppName + ' ' + $Version } catch { }
    Update-ClientState
    if (-not (Test-Path -LiteralPath $UpdateExe) -and @(Get-AppDirs).Count -eq 0 -and @(Get-PhoenixDirs).Count -eq 0) {
        Out-Line ''
        Out-Line '  디스코드를 찾지 못했어요.' 'Red'
        Out-Line ('  찾아본 곳: ' + $DiscordDir)
        Out-Line '  디스코드(일반 버전)가 설치되어 있는지 확인해 주세요.'
        Out-Line '  다른 곳에 설치했다면 이 파일을 메모장으로 열고, 위쪽 설정의 $DiscordDir 줄을 고쳐 주세요.'
        Out-Line ''
        exit 1
    }
    $MainFull = Get-FullPath $MainDataDir
    $State.InTemp = Test-InTemp
    $argText = ([string]$env:MDL_ARGS).Trim()
    [void][IO.Directory]::CreateDirectory($ProfileRoot)
    $RootFull = Get-FullPath $ProfileRoot
    Import-SizeCache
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
