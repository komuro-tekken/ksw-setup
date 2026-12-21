# 小室鉄建Claude 初期設定（社員のWindowsパソコン用）
#
# 使い方：スタートボタンから「PowerShell」（管理者ではない普通の方）を開き、次の1行を貼って Enter。
#   irm https://raw.githubusercontent.com/komuro-tekken/ksw-setup/main/setup.ps1 | iex
#
# - Git・GitHub CLI・Python・Claude Code・Orca と、見積・図面の道具の部品を入れる。
# - Claude と GitHub のログインは、本人がブラウザで行う（このスクリプトはパスワードを扱わない）。
# - 会社のルールの置き場（非公開）を取ってきて組み込み、「業務フロー」のアイコンを作り、
#   Orca に「小室鉄建Claude」を登録して開く。続きは Orca の中の Claude が進める。
# - 何度実行しても安全。終わった所は飛ばして続きから進む。
# - 進み具合は %USERPROFILE%\.komuro-claude\setup-state.json、記録は同じ場所の setup.log。
# - このファイルは公開される。鍵・会社のルール・個人の情報は入れない。

& {
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

# ---------- 決まった値 ----------
$Org          = 'komuro-tekken'
$RulesRepo    = 'ksw-claude'
$KeysRepo     = 'ksw-keys'
$KeyInRepo    = 'gchat/client_secret.json'
$FlowUrl      = 'https://ksw-gyomu-flow.vercel.app'
$OneLine      = 'irm https://raw.githubusercontent.com/komuro-tekken/ksw-setup/main/setup.ps1 | iex'
$UserDir      = $env:USERPROFILE
$RepoDir      = Join-Path $UserDir '小室鉄建Claude'
$StateDir     = Join-Path $UserDir '.komuro-claude'
$StateFile    = Join-Path $StateDir 'setup-state.json'
$LogFile      = Join-Path $StateDir 'setup.log'
$LocalBin     = Join-Path $UserDir '.local\bin'
$KeyFile      = Join-Path $RepoDir 'tools\gchat\client_secret.json'
$TotalSteps   = 12
$Again        = '同じ1行をもう一度PowerShellに貼って、Enterを押してください。'
$AskKomuro    = '小室さんに連絡してください。'

$script:State = @{ steps = @{} }
$script:Git = $null; $script:Gh = $null; $script:Py = $null; $script:Claude = $null
$script:OrcaExe = $null; $script:OrcaCli = $null; $script:KeyLater = $false

# ---------- 表示と記録 ----------
function Write-Log([string]$Text) {
    try {
        if (-not (Test-Path -LiteralPath $StateDir)) { New-Item -ItemType Directory -Path $StateDir -Force | Out-Null }
        Add-Content -LiteralPath $LogFile -Encoding UTF8 -Value ('[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Text)
    } catch { }
}

function Write-Step([int]$No, [string]$Text) {
    Write-Host ''
    Write-Host ('■ {0}/{1}  {2}' -f $No, $TotalSteps, $Text) -ForegroundColor Cyan
    Write-Log ('段 {0}: {1}' -f $No, $Text)
}

function Write-Info([string]$Text) {
    Write-Host ('   {0}' -f $Text)
    Write-Log ('  {0}' -f $Text)
}

function Write-Note([string]$Text) {
    Write-Host ('   {0}' -f $Text) -ForegroundColor Yellow
    Write-Log ('  注意: {0}' -f $Text)
}

function Stop-Setup([string]$What, [string]$Fix) {
    Write-Host ''
    Write-Host '■ ここで止まりました' -ForegroundColor Red
    Write-Host ('   何が起きたか　{0}' -f $What) -ForegroundColor Red
    Write-Host ('   どうすれば直るか　{0}' -f $Fix) -ForegroundColor Yellow
    Write-Host ('   （記録の場所　{0}）' -f $LogFile) -ForegroundColor DarkGray
    Write-Log ('止まった: {0} / 直し方: {1}' -f $What, $Fix)
    throw 'KSW_STOP'
}

# ---------- 進み具合 ----------
function Read-State {
    try {
        if (Test-Path -LiteralPath $StateFile) {
            $obj = Get-Content -LiteralPath $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($obj -and $obj.steps) {
                foreach ($p in $obj.steps.PSObject.Properties) { $script:State.steps[$p.Name] = $p.Value }
            }
        }
    } catch { Write-Log '進み具合のファイルが読めなかったので、最初から確かめます' }
}

function Save-Step([string]$Name) {
    $script:State.steps[$Name] = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
    try {
        $out = @{ updated = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); steps = $script:State.steps }
        $out | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $StateFile -Encoding UTF8
    } catch { Write-Log '進み具合を保存できませんでした' }
}

# ---------- 道具の呼び出し ----------
# 外の道具を動かし、終わりの番号と出力をまとめて返す。出力は失敗したときだけ記録に残す（鍵の中身を残さないため）。
function Invoke-Native([string]$Exe, [string[]]$Arguments, [switch]$NoLogOutput) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $out = @()
    $code = 1
    try {
        $out = @(& $Exe @Arguments 2>&1 | ForEach-Object { "$_" })
        $code = $LASTEXITCODE
        if ($null -eq $code) { $code = 0 }
    } catch {
        $out = @("$_")
        $code = 1
    } finally {
        $ErrorActionPreference = $old
    }
    Write-Log ('実行: {0} {1}（終わりの番号 {2}）' -f (Split-Path -Leaf $Exe), ($Arguments -join ' '), $code)
    if ($code -ne 0 -and -not $NoLogOutput) {
        foreach ($l in ($out | Select-Object -Last 15)) { Write-Log ('    | {0}' -f $l) }
    }
    return [pscustomobject]@{ Code = $code; Text = ($out -join "`n") }
}

function Update-PathFromSystem {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $seen = New-Object System.Collections.Generic.List[string]
    foreach ($p in (($machine, $user, $env:Path) -join ';') -split ';') {
        $t = $p.Trim()
        if ($t -and -not ($seen -contains $t)) { $seen.Add($t) }
    }
    $env:Path = $seen -join ';'
}

function Send-EnvironmentChanged {
    try {
        if (-not ('Ksw.EnvNotify' -as [type])) {
            Add-Type -Namespace Ksw -Name EnvNotify -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
        }
        $r = [UIntPtr]::Zero
        [void][Ksw.EnvNotify]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero, 'Environment', 2, 5000, [ref]$r)
    } catch { Write-Log 'PATHの変更の知らせを送れませんでした（次にサインインし直すと効きます）' }
}

function Add-UserPath([string]$Dir) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try {
        $raw = [string]$key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        $parts = @($raw -split ';' | Where-Object { $_ })
        $has = $false
        foreach ($p in $parts) {
            if ([Environment]::ExpandEnvironmentVariables($p).TrimEnd('\') -ieq $Dir.TrimEnd('\')) { $has = $true }
        }
        if (-not $has) {
            $new = (@($parts) + $Dir) -join ';'
            $key.SetValue('Path', $new, [Microsoft.Win32.RegistryValueKind]::ExpandString)
            Write-Log ('PATHに足しました: {0}' -f $Dir)
            Send-EnvironmentChanged
        }
    } finally { $key.Close() }
    if (-not (($env:Path -split ';') -contains $Dir)) { $env:Path = $env:Path + ';' + $Dir }
}

function First-Existing([string[]]$Paths) {
    foreach ($p in $Paths) { if ($p -and (Test-Path -LiteralPath $p -PathType Leaf)) { return $p } }
    return $null
}

function Find-Git {
    $cands = @()
    $c = Get-Command git.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { $cands += $c.Source }
    $cands += (Join-Path $env:ProgramFiles 'Git\cmd\git.exe')
    $cands += (Join-Path $env:LOCALAPPDATA 'Programs\Git\cmd\git.exe')
    foreach ($g in $cands) {
        if ($g -and (Test-Path -LiteralPath $g)) {
            # Claude は Git に付いてくる Git Bash でコマンドを動かすので、それも揃っているものだけを使う
            $root = Split-Path -Parent (Split-Path -Parent $g)
            if (Test-Path -LiteralPath (Join-Path $root 'bin\bash.exe')) { return $g }
        }
    }
    return $null
}

function Find-Gh {
    $c = Get-Command gh.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    $list = @()
    if ($c) { $list += $c.Source }
    $list += (Join-Path $env:ProgramFiles 'GitHub CLI\gh.exe')
    if (${env:ProgramFiles(x86)}) { $list += (Join-Path ${env:ProgramFiles(x86)} 'GitHub CLI\gh.exe') }
    $list += (Join-Path $env:LOCALAPPDATA 'Programs\GitHub CLI\gh.exe')
    return First-Existing $list
}

function Test-PythonOk([string]$Exe) {
    if (-not $Exe -or -not (Test-Path -LiteralPath $Exe)) { return $false }
    if ($Exe -like '*\WindowsApps\*') { return $false }   # ストアを開くだけの入口は使わない
    $r = Invoke-Native $Exe @('-c', 'import sys; print(sys.version_info[:2] >= (3, 10))')
    return ($r.Code -eq 0 -and $r.Text.Trim() -eq 'True')
}

function Find-Python {
    $cands = New-Object System.Collections.Generic.List[string]
    $py = Get-Command py.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($py) {
        $r = Invoke-Native $py.Source @('-3', '-c', 'import sys; print(sys.executable)')
        if ($r.Code -eq 0) { $cands.Add((($r.Text -split "`n")[-1]).Trim()) }
    }
    foreach ($base in @($env:ProgramFiles, (Join-Path $env:LOCALAPPDATA 'Programs\Python'))) {
        if ($base -and (Test-Path -LiteralPath $base)) {
            Get-ChildItem -LiteralPath $base -Directory -Filter 'Python3*' -ErrorAction SilentlyContinue |
                Sort-Object Name -Descending |
                ForEach-Object { $cands.Add((Join-Path $_.FullName 'python.exe')) }
        }
    }
    $c = Get-Command python.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { $cands.Add($c.Source) }
    foreach ($x in $cands) { if (Test-PythonOk $x) { return $x } }
    return $null
}

function Find-Claude {
    $c = Get-Command claude.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    $list = @((Join-Path $LocalBin 'claude.exe'))
    if ($c) { $list += $c.Source }
    return First-Existing $list
}

function Find-OrcaApp {
    $dirs = New-Object System.Collections.Generic.List[string]
    $dirs.Add((Join-Path $env:LOCALAPPDATA 'Programs\Orca'))
    $dirs.Add((Join-Path $env:LOCALAPPDATA 'Programs\orca'))
    $dirs.Add((Join-Path $env:ProgramFiles 'Orca'))
    $keys = @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
              'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
              'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*')
    foreach ($k in $keys) {
        Get-ItemProperty -Path $k -ErrorAction SilentlyContinue |
            Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -like 'Orca*' } |
            ForEach-Object {
                if ($_.PSObject.Properties['InstallLocation'] -and $_.InstallLocation) { $dirs.Add($_.InstallLocation.Trim('"')) }
            }
    }
    foreach ($d in $dirs) {
        if ($d -and (Test-Path -LiteralPath $d)) {
            $exe = Get-ChildItem -LiteralPath $d -File -Filter '*.exe' -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'Orca*.exe' } | Select-Object -First 1
            if ($exe) { return $exe.FullName }
        }
    }
    return $null
}

function Find-OrcaCli {
    $list = @()
    if ($script:OrcaExe) {
        $bin = Join-Path (Split-Path -Parent $script:OrcaExe) 'resources\bin'
        $list += (Join-Path $bin 'orca.exe')
        $list += (Join-Path $bin 'orca.cmd')
    }
    $c = Get-Command orca.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { $list += $c.Source }
    return First-Existing $list
}

function ConvertFrom-JsonSafe([string]$Text) {
    try {
        $start = $Text.IndexOf('{')
        if ($start -lt 0) { return $null }
        return ($Text.Substring($start) | ConvertFrom-Json)
    } catch { return $null }
}

# ---------- 1. 準備を確かめる ----------
function Step-Check {
    Write-Step 1 'パソコンの準備を確かめます'
    try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }
    $env:PYTHONIOENCODING = 'utf-8'
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } catch { }
    Write-Log ('PowerShell {0} / Windows {1} / {2}' -f $PSVersionTable.PSVersion, [Environment]::OSVersion.Version, $env:PROCESSOR_ARCHITECTURE)

    $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if ($me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Stop-Setup '「管理者」として開いたPowerShellで動かしています。このままだと、あとで使うときに困ることがあります。' `
            ('このPowerShellを閉じ、スタートボタンから「PowerShell」を普通に開き直して（右クリックの「管理者として実行」は使わない）、' + $Again)
    }

    $wg = Get-Command winget.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    $ok = $false
    if ($wg) {
        $v = Invoke-Native $wg.Source @('--version')
        if ($v.Code -eq 0 -and $v.Text -match 'v?(\d+)\.(\d+)') {
            $ok = ([int]$Matches[1] -gt 1) -or ([int]$Matches[1] -eq 1 -and [int]$Matches[2] -ge 6)
        }
    }
    if (-not $ok) {
        try { Start-Process 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1' } catch { }
        Stop-Setup 'パソコンに「アプリ インストーラー」が無いか古いため、道具を入れられません。' `
            ('いま開いた Microsoft Store の画面で「アプリ インストーラー」の「更新」か「入手」を押してください。画面が開かなければ、Microsoft Store を開いて「アプリ インストーラー」を探してください。終わったら、' + $Again)
    }
    Save-Step 'check'
}

# ---------- 2. 機械全体に入れる道具（1回の許可でまとめて） ----------
$ElevatedScript = @'
param([string]$Ids, [string]$LogPath)
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }
try { $Host.UI.RawUI.WindowTitle = '小室鉄建Claude の準備' } catch { }
Write-Host ''
Write-Host '小室鉄建Claude の準備で、道具を入れています。' -ForegroundColor Cyan
Write-Host '終わると、この画面は自動で閉じます。10分ほどかかることがあります。' -ForegroundColor Cyan
foreach ($id in ($Ids -split ',')) {
    if (-not $id) { continue }
    Write-Host ''
    Write-Host ('・{0} を入れています...' -f $id)
    $out = @(& winget install --id $id --exact --source winget --scope machine --silent --accept-package-agreements --accept-source-agreements --disable-interactivity 2>&1 | ForEach-Object { "$_" })
    $code = $LASTEXITCODE
    $tail = @($out | Where-Object { $_ -match '[A-Za-z0-9]' } | Select-Object -Last 8)
    $head = '[{0}] 管理者の画面で {1} を入れました（終わりの番号 {2}）' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $id, $code
    try { Add-Content -LiteralPath $LogPath -Encoding UTF8 -Value (@($head) + $tail) } catch { }
}
'@

function Step-MachineTools {
    Write-Step 2 '道具（Git・GitHub・Python）を入れます'
    Update-PathFromSystem
    $script:Git = Find-Git
    $script:Gh = Find-Gh
    $script:Py = Find-Python
    $need = @()
    if (-not $script:Git) { $need += 'Git.Git' }
    if (-not $script:Gh) { $need += 'GitHub.cli' }
    if (-not $script:Py) { $need += 'Python.Python.3.13' }
    if ($need.Count -eq 0) {
        Write-Info '入っています。次へ進みます。'
        Save-Step 'machine-tools'
        return
    }
    Write-Info ('入れるもの：{0}' -f ($need -join '、'))
    Write-Host ''
    Write-Host '   このあと「このアプリがデバイスに変更を加えることを許可しますか？」と出ます。' -ForegroundColor Yellow
    Write-Host '   「はい」を押してください（1回だけです）。別の黒い画面が開き、終わると自動で閉じます。' -ForegroundColor Yellow
    Write-Host '   パスワードを聞かれたときは、いいえを押して小室さんに連絡してください。' -ForegroundColor Yellow

    $tmp = Join-Path $env:TEMP ('ksw-setup-admin-{0}.ps1' -f (Get-Random))
    [IO.File]::WriteAllText($tmp, $ElevatedScript, (New-Object System.Text.UTF8Encoding $true))
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Ids {1} -LogPath "{2}"' -f $tmp, ($need -join ','), $LogFile
    try {
        $p = Start-Process -FilePath 'powershell.exe' -ArgumentList $argLine -Verb RunAs -PassThru -ErrorAction Stop
        $p.WaitForExit()
    } catch {
        Write-Log ('管理者の画面を開けませんでした: {0}' -f $_)
        Stop-Setup '「はい」が押されなかったため、道具を入れられませんでした。' $Again
    } finally {
        Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
    }

    Update-PathFromSystem
    $script:Git = Find-Git
    $script:Gh = Find-Gh
    $script:Py = Find-Python
    $miss = @()
    if (-not $script:Git) { $miss += 'Git' }
    if (-not $script:Gh) { $miss += 'GitHub' }
    if (-not $script:Py) { $miss += 'Python' }
    if ($miss.Count -gt 0) {
        Stop-Setup ('{0} が入りませんでした（インターネットが途切れたか、入れる途中で止まりました）。' -f ($miss -join '・')) `
            ('Wi-Fiを確かめて、' + $Again + '直らなければ' + $AskKomuro)
    }
    Write-Info '入れました。'
    Save-Step 'machine-tools'
}

# ---------- 3. Claude Code ----------
function Step-Claude {
    Write-Step 3 'Claude（AIの本体）を入れます'
    $script:Claude = Find-Claude
    if (-not $script:Claude) {
        Write-Info '1〜3分かかります。そのままお待ちください。'
        $cmd = 'irm https://claude.ai/install.ps1 | iex'
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
        $r = Invoke-Native 'powershell.exe' @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $enc)
        $script:Claude = Find-Claude
        if (-not $script:Claude) {
            Stop-Setup 'Claude を入れられませんでした。' ('Wi-Fiを確かめて、' + $Again + '直らなければ' + $AskKomuro)
        }
    }
    Add-UserPath (Split-Path -Parent $script:Claude)
    $v = Invoke-Native $script:Claude @('--version')
    if ($v.Code -ne 0) {
        Stop-Setup 'Claude を入れましたが、動きませんでした。' ('パソコンを再起動してから、' + $Again + '直らなければ' + $AskKomuro)
    }
    Write-Info ('入っています（{0}）。' -f $v.Text.Trim())
    Save-Step 'claude'
}

# ---------- 4. Orca ----------
function Step-Orca {
    Write-Step 4 'Orca（Claudeを使うアプリ）を入れます'
    $script:OrcaExe = Find-OrcaApp
    if (-not $script:OrcaExe) {
        Write-Info '1〜3分かかります。そのままお待ちください。'
        $arm = ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') -or ($env:PROCESSOR_ARCHITEW6432 -eq 'ARM64')
        $name = 'orca-windows-setup.exe'
        if ($arm) { $name = 'orca-windows-setup-arm64.exe' }
        $url = 'https://github.com/stablyai/orca/releases/latest/download/' + $name
        $dl = Join-Path $env:TEMP $name
        try {
            Invoke-WebRequest -Uri $url -OutFile $dl -UseBasicParsing -ErrorAction Stop
        } catch {
            Write-Log ('Orca を取ってこられませんでした: {0}' -f $_)
            Stop-Setup 'Orca を取ってこられませんでした。' ('Wi-Fiを確かめて、' + $Again)
        }
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $dl
            Write-Log ('Orca の入れ物の署名: {0} {1}' -f $sig.Status, $(if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { '' }))
        } catch { }
        try {
            # -Wait は入れたあとに開いたアプリの終わりまで待つことがあるので、入れる道具だけを待つ
            $p = Start-Process -FilePath $dl -ArgumentList '/S' -PassThru -ErrorAction Stop
            $p.WaitForExit()
            Write-Log ('Orca を入れる道具の終わりの番号 {0}' -f $p.ExitCode)
        } catch {
            Write-Log ('Orca を入れる道具を動かせませんでした: {0}' -f $_)
        }
        Remove-Item -LiteralPath $dl -ErrorAction SilentlyContinue
        for ($i = 0; $i -lt 15 -and -not $script:OrcaExe; $i++) {
            Start-Sleep -Seconds 2
            $script:OrcaExe = Find-OrcaApp
        }
        if (-not $script:OrcaExe) {
            Stop-Setup 'Orca を入れられませんでした。' ($Again + '直らなければ' + $AskKomuro)
        }
    }
    Update-PathFromSystem
    $script:OrcaCli = Find-OrcaCli
    if (-not $script:OrcaCli) { Write-Note 'Orca の操作の入口が見つかりませんでした。Orca への登録は、あとで Claude が案内します。' }
    Write-Info '入っています。'
    Save-Step 'orca'
}

# ---------- 5. 見積・図面の道具の部品 ----------
function Step-PythonParts {
    Write-Step 5 '見積の表や図面の画像を扱う部品を入れます'
    $chk = Invoke-Native $script:Py @('-c', 'import openpyxl, PIL, fitz')
    if ($chk.Code -ne 0) {
        Write-Info '1〜2分かかります。'
        $r = Invoke-Native $script:Py @('-m', 'pip', 'install', '--user', '--disable-pip-version-check', '--no-warn-script-location', 'openpyxl', 'pillow', 'pymupdf')
        $chk = Invoke-Native $script:Py @('-c', 'import openpyxl, PIL, fitz')
        if ($chk.Code -ne 0) {
            Write-Note '部品を入れられませんでした。見積の道具を使うときに、Claude が入れ直します。先へ進みます。'
            return
        }
    }
    Write-Info '入っています。'
    Save-Step 'python-parts'
}

# ---------- 6. Claude のログイン ----------
# ログインの状態（claude auth status の JSON）から、会社のチーム（Team）の席で入っているかを見る。
# 返す値：'team'＝会社のチーム／'other'＝個人など別の契約／'unknown'＝確かめられない
function Get-ClaudePlan([string]$Text) {
    $j = ConvertFrom-JsonSafe $Text
    if (-not $j -or -not $j.PSObject.Properties['subscriptionType']) { return 'unknown' }
    $t = [string]$j.subscriptionType
    Write-Log ('Claude の契約の種類: {0}' -f $(if ($t) { $t } else { '（空）' }))
    if (-not $t) { return 'unknown' }
    if ($t -eq 'team' -or $t -eq 'enterprise') { return 'team' }
    return 'other'
}

function Get-ClaudeOrgName([string]$Text) {
    $j = ConvertFrom-JsonSafe $Text
    if ($j -and $j.PSObject.Properties['orgName'] -and $j.orgName) { return [string]$j.orgName }
    return ''
}

function Step-ClaudeLogin {
    Write-Step 6 'Claude にログインします'
    $st = Invoke-Native $script:Claude @('auth', 'status')
    if ($st.Code -eq 0) {
        $plan = Get-ClaudePlan $st.Text
        if ($plan -ne 'other') {
            if ($plan -eq 'team') { Write-Info 'ログインしています（会社のチーム）。次へ進みます。' }
            else { Write-Info 'ログインしています。次へ進みます。' }
            Save-Step 'claude-login'
            return
        }
        $org = Get-ClaudeOrgName $st.Text
        Write-Host ''
        Write-Host '   いまのClaudeは、会社のチームではない契約（個人など）でログインしています。' -ForegroundColor Yellow
        if ($org) { Write-Host ('   いま入っている所：{0}' -f $org) -ForegroundColor Yellow }
        Write-Host '   いったんログアウトして、会社のチームでログインし直します。' -ForegroundColor Yellow
        $ans = Read-Host '   ログインし直してよければ Y、やめるなら N を押して Enter'
        if ($ans -notmatch '^\s*[YyＹｙ]') {
            Stop-Setup 'Claude が、会社のチームではない契約でログインしています。' `
                ('会社のチームでログインし直すため、' + $Again + 'Y を押してください。')
        }
        [void](Invoke-Native $script:Claude @('auth', 'logout'))
        Write-Info 'ログアウトしました。会社のチームでログインし直します。'
    }

    # 会社のチームに入っていないと、ログインの画面が進まない
    Write-Host ''
    Write-Host '   先に、会社のメールに届いた「Claude のチームへの招待」を承認して、チームに入っておく必要があります。' -ForegroundColor Yellow
    $ans = Read-Host '   チームに入っていれば Y、まだなら N を押して Enter'
    if ($ans -notmatch '^\s*[YyＹｙ]') {
        Stop-Setup 'Claude の会社のチームに、まだ入っていません。' `
            ('会社のメールで、Claude（Anthropic）から届いた招待のメールを探してください（迷惑メールの中も見てください）。メールのボタンを押し、会社のメールアドレスでログインしてチームに入ってから、' + $Again + '招待のメールが見つからなければ、小室さんに「Claudeのチームの招待を送って」と連絡してください。')
    }

    Write-Host ''
    Write-Host '   ブラウザでClaudeのログイン画面が開きます。' -ForegroundColor Yellow
    Write-Host '   会社のメールアドレスでログインし、「承認する」（Authorize）を押してください。' -ForegroundColor Yellow
    Write-Host '   組織を選ぶ画面が出たら、会社のチームを選んでください（「○○''s Organization」ではない方）。' -ForegroundColor Yellow
    Write-Host '   ブラウザにコードが出たら、コピーして、この黒い画面に貼り付けて Enter を押してください。' -ForegroundColor Yellow
    Write-Host '   （貼り付けは、Ctrl キーを押しながら V。だめなら画面の上で右クリック）' -ForegroundColor Yellow
    Write-Host '   ブラウザに何も出ないまま進まないときは、Ctrl キーを押しながら C を押して止め、小室さんに連絡してください。' -ForegroundColor Yellow
    Write-Host '   終わったら、この画面に戻ってきてください。' -ForegroundColor Yellow
    Write-Log 'Claude のログインを始めます'
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & $script:Claude auth login } catch { Write-Log ('Claude のログインでエラー: {0}' -f $_) }
    $ErrorActionPreference = $old
    $st = Invoke-Native $script:Claude @('auth', 'status')
    if ($st.Code -ne 0) {
        Stop-Setup 'Claude のログインが終わりませんでした。' `
            ('会社のチームに入っているか、会社のメールアドレスでログインできるかを確かめて、' + $Again + '直らなければ' + $AskKomuro)
    }
    $plan = Get-ClaudePlan $st.Text
    if ($plan -eq 'other') {
        Stop-Setup 'Claude に、会社のチームではない契約（個人など）でログインしました。' `
            ('組織を選ぶ画面で会社のチームを選ぶため、' + $Again + '「ログインし直してよければ Y」と出たら Y を押してください。会社のチームが選べなければ、' + $AskKomuro)
    }
    if ($plan -eq 'team') {
        Write-Info 'ログインできました（会社のチーム）。'
    } else {
        Write-Info 'ログインできました。'
        Write-Note '会社のチームで入ったかは、ここでは確かめられませんでした。続きの中で Claude が確かめます。'
    }
    Save-Step 'claude-login'
}

# ---------- 7. GitHub のログインと会社への参加 ----------
function Get-OrgState {
    $r = Invoke-Native $script:Gh @('api', ('user/memberships/orgs/{0}' -f $Org), '--jq', '.state')
    if ($r.Code -eq 0) { return $r.Text.Trim() }
    if ($r.Text -match '404|Not Found') { return 'none' }
    return 'error'
}

function Step-GitHub {
    Write-Step 7 '会社の資料置き場（GitHub）にログインします'
    $st = Invoke-Native $script:Gh @('auth', 'status', '--hostname', 'github.com')
    if ($st.Code -ne 0) {
        $errFile = Join-Path $env:TEMP ('ksw-gh-{0}.txt' -f (Get-Random))
        $outFile = Join-Path $env:TEMP ('ksw-gh-out-{0}.txt' -f (Get-Random))
        $inFile = Join-Path $env:TEMP ('ksw-gh-in-{0}.txt' -f (Get-Random))
        Set-Content -LiteralPath $inFile -Value '' -Encoding ASCII
        $ghArgs = @('auth', 'login', '--web', '--git-protocol', 'https', '--hostname', 'github.com')
        $p = Start-Process -FilePath $script:Gh -ArgumentList $ghArgs -NoNewWindow -PassThru `
            -RedirectStandardError $errFile -RedirectStandardOutput $outFile -RedirectStandardInput $inFile
        $null = $p.Handle
        $shown = $false
        $deadline = (Get-Date).AddMinutes(15)
        while (-not $p.HasExited -and (Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 700
            if (-not $shown -and (Test-Path -LiteralPath $errFile)) {
                $t = ''
                try { $t = [IO.File]::ReadAllText($errFile) } catch { }
                if ($t -cmatch '\b([A-Z0-9]{4}-[A-Z0-9]{4})\b') {
                    $code = $Matches[1]
                    $spaced = ($code.ToCharArray() -join ' ')
                    try { Set-Clipboard -Value $code } catch { }
                    Write-Host ''
                    Write-Host '   ブラウザでGitHubの画面を開きます。次のコードを入れてください。' -ForegroundColor Yellow
                    Write-Host '   （コードはコピー済みです。入れる欄をクリックして Ctrl キーを押しながら V を押すと貼り付けられます）' -ForegroundColor Yellow
                    Write-Host ''
                    Write-Host ('          {0}          ' -f $spaced) -ForegroundColor Black -BackgroundColor Yellow
                    Write-Host ''
                    Write-Host '   「Continue」→「Authorize」の順に押してください。GitHubのアカウントが無ければ、' -ForegroundColor Yellow
                    Write-Host '   会社のメールに届いた招待から先にアカウントを作ってください。終わったら、この画面に戻ってきてください。' -ForegroundColor Yellow
                    Write-Log 'GitHub のログイン用のコードを表示しました'
                    try { Start-Process 'https://github.com/login/device' } catch { }
                    $shown = $true
                }
            }
        }
        if (-not $p.HasExited) {
            try { $p.Kill() } catch { }
        }
        $p.WaitForExit()
        if (-not $shown) {
            try { Write-Log ('GitHub のログインの表示: {0}' -f [IO.File]::ReadAllText($errFile)) } catch { }
        }
        Remove-Item -LiteralPath $errFile, $outFile, $inFile -ErrorAction SilentlyContinue
        $st = Invoke-Native $script:Gh @('auth', 'status', '--hostname', 'github.com')
        if ($st.Code -ne 0) {
            Stop-Setup 'GitHub のログインが終わりませんでした（15分たったか、途中で止まりました）。' $Again
        }
        Write-Info 'ログインできました。'
    } else {
        Write-Info 'ログインしています。'
    }
    $r = Invoke-Native $script:Gh @('auth', 'setup-git', '--hostname', 'github.com')
    if ($r.Code -ne 0) { Write-Note 'Git の設定の一部ができませんでした。先へ進みます。' }

    Write-Info '会社（komuro-tekken）に入っているか確かめます。'
    $state = Get-OrgState
    if ($state -eq 'pending') {
        Write-Host ''
        Write-Host '   会社からの招待が届いています。ブラウザで招待の画面を開きます。' -ForegroundColor Yellow
        Write-Host '   緑の「Join komuro-tekken」を押してください。押すと、ここは自動で先へ進みます。' -ForegroundColor Yellow
        try { Start-Process ('https://github.com/orgs/{0}/invitation' -f $Org) } catch { }
        $deadline = (Get-Date).AddMinutes(15)
        while ($state -eq 'pending' -and (Get-Date) -lt $deadline) {
            Start-Sleep -Seconds 10
            $state = Get-OrgState
        }
        if ($state -eq 'pending') {
            Stop-Setup '招待の「Join」が押されないまま15分たちました。' ('ブラウザで招待を承諾してから、' + $Again)
        }
    }
    if ($state -eq 'none') {
        Stop-Setup '会社からの招待が見つかりません（まだ送られていないか、7日たって切れました）。' `
            '小室さんに「招待を送り直して」と連絡してください。招待のメールが届いたら、そのメールからGitHubに参加し、同じ1行をもう一度貼ってください。'
    }
    if ($state -ne 'active') {
        Stop-Setup '会社に入っているかを確かめられませんでした（インターネットか、GitHubのログインの問題です）。' `
            ('Wi-Fiを確かめて、' + $Again + '直らなければ' + $AskKomuro)
    }
    Write-Info '会社に入っています。'
    Save-Step 'github'
}

# ---------- 8. 会社のルールを取ってくる ----------
function Invoke-GitQuiet([string[]]$Arguments) {
    $env:GIT_TERMINAL_PROMPT = '0'
    $env:GCM_INTERACTIVE = 'never'
    return (Invoke-Native $script:Git $Arguments)
}

function Clone-Rules([string]$Dest) {
    $url = 'https://github.com/{0}/{1}.git' -f $Org, $RulesRepo
    $r = Invoke-GitQuiet @('clone', '-c', 'core.autocrlf=false', '--quiet', $url, $Dest)
    if ($r.Code -ne 0) {
        Stop-Setup '会社のルールを取ってこられませんでした。' ('Wi-Fiを確かめて、' + $Again + '直らなければ' + $AskKomuro)
    }
}

function Step-Fetch {
    Write-Step 8 '会社のルールを取ってきます'
    if (Test-Path -LiteralPath (Join-Path $RepoDir '.git')) {
        $remote = Invoke-GitQuiet @('-C', $RepoDir, 'remote', 'get-url', 'origin')
        if ($remote.Code -ne 0 -or $remote.Text -notmatch [regex]::Escape(('{0}/{1}' -f $Org, $RulesRepo))) {
            Stop-Setup ('{0} が、会社のルールとは別のものになっています。' -f $RepoDir) $AskKomuro
        }
        $branch = Invoke-GitQuiet @('-C', $RepoDir, 'symbolic-ref', '--short', '-q', 'HEAD')
        if ($branch.Text.Trim() -eq 'main') {
            $r = Invoke-GitQuiet @('-C', $RepoDir, 'pull', '--ff-only', '--quiet', 'origin', 'main')
            if ($r.Code -eq 0) { Write-Info '最新にしました。' }
            else { Write-Note '最新にできませんでした。手元の版のまま進みます（あとで Claude が直します）。' }
        } else {
            Write-Note '提案の作業中のため、最新にするのは飛ばします。'
        }
    } elseif (Test-Path -LiteralPath $RepoDir) {
        Write-Info '前に入れたものを、自動で新しくなる形に入れ替えます。プロフィール（me）は残します。'
        $newDir = $RepoDir + '.new'
        if (Test-Path -LiteralPath $newDir) { Remove-Item -LiteralPath $newDir -Recurse -Force -ErrorAction SilentlyContinue }
        Clone-Rules $newDir
        $oldMe = Join-Path $RepoDir 'me'
        if (Test-Path -LiteralPath $oldMe) { Copy-Item -LiteralPath $oldMe -Destination (Join-Path $newDir 'me') -Recurse -Force }
        $oldKey = Join-Path $RepoDir 'tools\gchat\client_secret.json'
        if ((Test-Path -LiteralPath $oldKey) -and -not (Test-Path -LiteralPath (Join-Path $newDir 'tools\gchat\client_secret.json'))) {
            Copy-Item -LiteralPath $oldKey -Destination (Join-Path $newDir 'tools\gchat\client_secret.json') -Force
        }
        $backup = '{0}.old-{1}' -f $RepoDir, (Get-Date -Format 'yyMMdd-HHmmss')
        try {
            Move-Item -LiteralPath $RepoDir -Destination $backup -ErrorAction Stop
            Move-Item -LiteralPath $newDir -Destination $RepoDir -ErrorAction Stop
        } catch {
            Write-Log ('入れ替えに失敗: {0}' -f $_)
            Stop-Setup '前に入れたフォルダを入れ替えられませんでした（どこかで開いたままの可能性があります）。' `
                ('Orca とエクスプローラーの「小室鉄建Claude」の画面を閉じてから、' + $Again)
        }
        Write-Info ('前のものは {0} に残しました。動くのを確かめたら消してかまいません。' -f $backup)
    } else {
        Clone-Rules $RepoDir
        Write-Info '取ってきました。'
    }

    # 提案を出すときの名前（GitHubが用意する、公開されないメールアドレスを使う）
    $u = ConvertFrom-JsonSafe (Invoke-Native $script:Gh @('api', 'user')).Text
    if ($u -and $u.login) {
        $name = $u.login
        if ($u.name) { $name = $u.name }
        [void](Invoke-GitQuiet @('-C', $RepoDir, 'config', 'user.name', $name))
        [void](Invoke-GitQuiet @('-C', $RepoDir, 'config', 'user.email', ('{0}+{1}@users.noreply.github.com' -f $u.id, $u.login)))
    } else {
        Write-Note '提案のときの名前を設定できませんでした。あとで Claude が設定します。'
    }

    foreach ($f in @('最初に読んで_SETUP.md', 'company\AGENTS.md', 'tools\setup\install_company.py', 'tools\gchat\chat.py')) {
        if (-not (Test-Path -LiteralPath (Join-Path $RepoDir $f))) {
            Stop-Setup ('取ってきた中に {0} がありません。' -f $f) ($Again + '直らなければ' + $AskKomuro)
        }
    }
    Save-Step 'fetch'
}

# ---------- 9. Googleチャットの鍵 ----------
function Step-Key {
    Write-Step 9 'Googleチャットを使うための鍵を置きます'
    $r = Invoke-Native $script:Gh @('api', ('repos/{0}/{1}/contents/{2}' -f $Org, $KeysRepo, $KeyInRepo)) -NoLogOutput
    $ok = $false
    if ($r.Code -eq 0) {
        try {
            $obj = $r.Text | ConvertFrom-Json
            $bytes = [Convert]::FromBase64String(($obj.content -replace '\s', ''))
            [IO.File]::WriteAllBytes($KeyFile, $bytes)
            $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $acl = Invoke-Native 'icacls.exe' @($KeyFile, '/inheritance:r', '/grant:r', ('*{0}:(F)' -f $sid))
            if ($acl.Code -ne 0) { Write-Log '鍵の権限を本人だけにできませんでした（本人のフォルダの権限のまま）' }
            $ok = $true
        } catch {
            Write-Log '鍵を書き込めませんでした'
        }
        $r = $null
    }
    if ($ok) {
        Write-Info '置きました。'
        Save-Step 'key'
    } elseif (Test-Path -LiteralPath $KeyFile) {
        Write-Note '新しい鍵は取れませんでしたが、前の鍵があるのでそれを使います。'
        Save-Step 'key'
    } else {
        $script:KeyLater = $true
        Write-Note '鍵を取れませんでした。Googleチャットだけ「あとで」にして先へ進みます。'
    }
}

# ---------- 10. 会社のルールを組み込む ----------
function Step-Install {
    Write-Step 10 '会社のルールとスキルを Claude に組み込みます'
    $r = Invoke-Native $script:Py @((Join-Path $RepoDir 'tools\setup\install_company.py'))
    foreach ($l in ($r.Text -split "`n")) { Write-Log ('    | {0}' -f $l) }
    if ($r.Code -ne 0) {
        Stop-Setup '会社のルールを組み込めませんでした。' ($Again + '直らなければ' + $AskKomuro)
    }
    Write-Info '組み込みました。次からは、会話を始めるたびに最新のルールが自動で入ります。'
    Save-Step 'install'
}

# ---------- 11. 業務フローのアイコン ----------
function Step-FlowIcon {
    Write-Step 11 'デスクトップに「業務フロー」のアイコンを作ります'
    $edgeList = @((Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'))
    if (${env:ProgramFiles(x86)}) { $edgeList = @((Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe')) + $edgeList }
    $edge = First-Existing $edgeList
    $places = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))
    try {
        $ws = New-Object -ComObject WScript.Shell
        foreach ($dir in $places) {
            if (-not $dir) { continue }
            if ($edge) {
                $lnk = $ws.CreateShortcut((Join-Path $dir '業務フロー.lnk'))
                $lnk.TargetPath = $edge
                $lnk.Arguments = '--app=' + $FlowUrl
                $lnk.WorkingDirectory = Split-Path -Parent $edge
                $lnk.IconLocation = $edge + ',0'
                $lnk.Description = '小室鉄建 業務フロー'
                $lnk.Save()
            } else {
                Set-Content -LiteralPath (Join-Path $dir '業務フロー.url') -Encoding ASCII -Value @('[InternetShortcut]', ('URL=' + $FlowUrl))
            }
        }
        Write-Info '作りました（スタートメニューにも入れました）。'
        Save-Step 'flow-icon'
    } catch {
        Write-Log ('アイコンを作れませんでした: {0}' -f $_)
        Write-Note 'アイコンを作れませんでした。あとで Claude が案内します。先へ進みます。'
    }
}

# ---------- 12. Orca に登録して開く ----------
function Step-OrcaRegister {
    Write-Step 12 'Orca に「小室鉄建Claude」を登録して開きます'
    if (-not $script:OrcaCli) { $script:OrcaCli = Find-OrcaCli }
    if (-not $script:OrcaCli) {
        try { Start-Process -FilePath $script:OrcaExe } catch { }
        Write-Note 'Orca を開きました。登録は Orca の中の Claude に頼みます。'
        return $false
    }
    Write-Info 'Orca を開いています。初めてのときは1分ほどかかります。'
    $o = Invoke-Native $script:OrcaCli @('open', '--json')
    $ready = $false
    for ($i = 0; $i -lt 40 -and -not $ready; $i++) {
        $s = ConvertFrom-JsonSafe (Invoke-Native $script:OrcaCli @('status', '--json')).Text
        if ($s -and $s.result -and $s.result.runtime -and $s.result.runtime.reachable) { $ready = $true; break }
        if ($i -eq 3) { try { Start-Process -FilePath $script:OrcaExe } catch { } }
        Start-Sleep -Seconds 3
    }
    if (-not $ready) {
        Write-Note 'Orca の準備が終わるのを待ちきれませんでした。登録は Orca の中の Claude に頼みます。'
        return $false
    }

    $want = ([IO.Path]::GetFullPath($RepoDir)).TrimEnd('\').ToLowerInvariant()
    $found = $false
    $l = ConvertFrom-JsonSafe (Invoke-Native $script:OrcaCli @('repo', 'list', '--json')).Text
    if ($l -and $l.result -and $l.result.repos) {
        foreach ($repo in $l.result.repos) {
            if ($repo.path -and (($repo.path -replace '/', '\').TrimEnd('\').ToLowerInvariant() -eq $want)) { $found = $true }
        }
    }
    if (-not $found) {
        $a = Invoke-Native $script:OrcaCli @('repo', 'add', '--path', $RepoDir, '--kind', 'git', '--json')
        if ($a.Code -ne 0) {
            Write-Note 'Orca の一覧に載せられませんでした。登録は Orca の中の Claude に頼みます。'
            return $false
        }
        Write-Info '左の一覧に「小室鉄建Claude」を載せました。'
    } else {
        Write-Info '左の一覧に「小室鉄建Claude」が載っています。'
    }
    Save-Step 'orca-register'

    # セットアップがもう終わっている人には、チャットを勝手に始めない
    $profileMd = Join-Path $RepoDir 'me\profile.md'
    if ((Test-Path -LiteralPath $profileMd) -and ((Get-Content -LiteralPath $profileMd -Raw -Encoding UTF8) -match '段目まで（完了）')) {
        return $false
    }
    $c = Invoke-Native $script:OrcaCli @('agent', 'launch', '--agent', 'claude', '--worktree', ('path:' + $RepoDir),
        '--prompt', 'セットアップの続きをして', '--surface', 'chat', '--focus', '--json')
    if ($c.Code -eq 0) {
        Save-Step 'chat-started'
        return $true
    }
    return $false
}

# ---------- 本体 ----------
Write-Host ''
Write-Host '小室鉄建Claude の準備を始めます。全部で20〜30分ほどです。' -ForegroundColor Green
Write-Host '途中でブラウザが開いたら、画面の案内どおりに進めてください。この画面は最後まで閉じないでください。' -ForegroundColor Green
Write-Log '===== 開始 ====='
Read-State

try {
    Step-Check
    Step-MachineTools
    Step-Claude
    Step-Orca
    Step-PythonParts
    Step-ClaudeLogin
    Step-GitHub
    Step-Fetch
    Step-Key
    Step-Install
    Step-FlowIcon
    $chat = [bool](Step-OrcaRegister | Select-Object -Last 1)
    Save-Step 'done'
    Write-Log '===== 完了 ====='

    Write-Host ''
    Write-Host '■ 完了しました' -ForegroundColor Green
    if ($chat) {
        Write-Host '   Orca の画面で、セットアップの続きのチャットが始まっています。' -ForegroundColor Green
        Write-Host '   Orca の画面に切り替えて、Claude の質問に答えてください。' -ForegroundColor Green
        Write-Host '   チャットが見当たらなければ、Orca の左の「小室鉄建Claude」で新しいチャットを開き、' -ForegroundColor Green
        Write-Host '   「セットアップの続きをして」と送ってください。' -ForegroundColor Green
    } else {
        Write-Host '   Orca の左の「小室鉄建Claude」で新しいチャットを開き、' -ForegroundColor Green
        Write-Host '   「セットアップの続きをして」と送ってください。' -ForegroundColor Green
        Write-Host '   左の一覧に「小室鉄建Claude」が無ければ、どのチャットでもよいので同じように送ってください。' -ForegroundColor Green
    }
    if ($script:KeyLater) {
        Write-Host '   Googleチャットの鍵だけ取れませんでした。続きの中で Claude が案内します。' -ForegroundColor Yellow
    }
    Write-Host '   この画面は閉じてかまいません。' -ForegroundColor Green
} catch {
    if ("$_" -ne 'KSW_STOP') {
        Write-Log ('思わぬエラー: {0}' -f $_)
        Write-Host ''
        Write-Host '■ ここで止まりました' -ForegroundColor Red
        Write-Host ('   何が起きたか　思わぬエラーが出ました（{0}）' -f $_) -ForegroundColor Red
        Write-Host ('   どうすれば直るか　{0}直らなければ{1}' -f $Again, $AskKomuro) -ForegroundColor Yellow
        Write-Host ('   （記録の場所　{0}）' -f $LogFile) -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host ('   もう一度貼る1行　{0}' -f $OneLine) -ForegroundColor DarkGray
}
}
