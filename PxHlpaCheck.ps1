# ============================================================
# PxHlpaCheck.ps1
# 古いドライバー「PxHlpa64.sys」が入っているか、版はいくつか、
# VBS（仮想化ベースのセキュリティ）が有効かを調べる検査です。
#
# これは「読み取り専用」です。ファイルや設定は一切変更しません。
# 管理者権限は不要です。
#
# 対象の問題: Windows 11 の更新（KB5132061 など）のあと、
# パソコンが起動しなくなる問題（Microsoft 公式の既知の問題）。
# ============================================================

$driverName = 'PxHlpa64.sys'
$driverPath = Join-Path (Join-Path $env:SystemRoot 'System32\drivers') $driverName

# 版が「3.1.16 以下」かどうかを、数字の組で比べます。
# （文字列のまま比べると "3.1.9" と "3.1.16" を取り違えるため）
function Test-OldVersion {
param([int]$Major, [int]$Minor, [int]$Build)
if ($Major -ne 3) { return ($Major -lt 3)}
if ($Minor -ne 1) { return ($Minor -lt 1)}
return ($Build -le 16)
}

Write-Host ''
Write-Host '=================================================='
Write-Host ' PxHlpa64.sys 検査（読み取り専用・何も変更しません）'
Write-Host '=================================================='
Write-Host ''

# ------------------------------------------------------------
# 1) ファイルがあるか、版はいくつか
# ------------------------------------------------------------
$fileExists = Test-Path -LiteralPath $driverPath
$versionText = $null
$isOldVersion = $null

if ($fileExists) {
try {
$vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($driverPath)
if ($vi -and $vi.FileVersion) {
if ($vi.FileMajorPart -eq 0 -and $vi.FileMinorPart -eq 0 -and $vi.FileBuildPart -eq 0) {
$versionText = $null
$isOldVersion = $null
} else {
$versionText = $vi.FileVersion
$isOldVersion = Test-OldVersion -Major $vi.FileMajorPart -Minor $vi.FileMinorPart -Build $vi.FileBuildPart
}
}
} catch {
$versionText = $null
$isOldVersion = $null
}
}

# ------------------------------------------------------------
# 2) ドライバーのサービスが登録されているか
# ------------------------------------------------------------
$serviceRegistered = Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\PxHlpa64'

# ------------------------------------------------------------
# 3) VBS（仮想化ベースのセキュリティ）の状態
# レジストリで分からなければ、Windows の管理情報（CIM）で確認します。
# どちらでも分からなければ「不明」と正直に表示します。
# ------------------------------------------------------------
$vbsState = '不明'
$vbsHow = ''

$regVbs = $null
try {
$dg = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard' -Name 'EnableVirtualizationBasedSecurity' -ErrorAction Stop
$regVbs = $dg.EnableVirtualizationBasedSecurity
} catch {
$regVbs = $null
}

if ($null -ne $regVbs) {
if ($regVbs -eq 1) { $vbsState = '有効'} else { $vbsState = '無効'}
$vbsHow = "レジストリ EnableVirtualizationBasedSecurity = $regVbs"
} else {
try {
# 管理情報（CIM）の読み取りは、環境によっては応答が返らないことがあるため、
# 別作業として実行し、15秒で見切ります（検査が固まらないための対策）。
$ci = $null
$cimJob = Start-Job -ScriptBlock {
Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName 'Win32_DeviceGuard' -ErrorAction Stop
}
if (Wait-Job $cimJob -Timeout 15) {
$ci = Receive-Job $cimJob -ErrorAction SilentlyContinue
}
Remove-Job $cimJob -Force -ErrorAction SilentlyContinue
if ($null -eq $ci) { throw 'CIM did not answer' }
if ($null -ne $ci) {
switch ($ci.VirtualizationBasedSecurityStatus) {
0 { $vbsState = '無効'; $vbsHow = 'Windows の管理情報では「無効」でした'}
1 { $vbsState = '有効'; $vbsHow = 'Windows の管理情報では「有効（起動時に働きます）」でした'}
2 { $vbsState = '有効'; $vbsHow = 'Windows の管理情報では「有効（動作中）」でした'}
default { $vbsState = '不明'; $vbsHow = 'Windows の管理情報から判定できませんでした'}
}
}
} catch {
$vbsState = '不明'
$vbsHow = 'レジストリにも管理情報にも手がかりがありませんでした'
}
}

# 参考: メモリ整合性（HVCI）の設定値
$hvciText = '不明'
try {
$hv = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -Name 'Enabled' -ErrorAction Stop
if ($hv.Enabled -eq 1) { $hvciText = '有効（設定値 1）'} else { $hvciText = '無効（設定値 0）'}
} catch {
$hvciText = '不明（設定値なし）'
}

# ------------------------------------------------------------
# 測った値をそのまま表示
# ------------------------------------------------------------
Write-Host '--- 測った値 ---'
if ($fileExists) {
Write-Host "ドライバーの場所: $driverPath"
Write-Host 'ドライバーの有無: あり'
if ($versionText) {
Write-Host "ドライバーの版　: $versionText"
} else {
Write-Host 'ドライバーの版　: 読み取れませんでした'
}
} else {
Write-Host "ドライバーの場所: $driverPath"
Write-Host 'ドライバーの有無: なし'
}
if ($serviceRegistered) {
Write-Host 'サービスの登録　: あり（PxHlpa64）'
} else {
Write-Host 'サービスの登録　: なし'
}
Write-Host "VBS（仮想化ベースのセキュリティ）: $vbsState"
Write-Host "　（根拠: $vbsHow）"
Write-Host "メモリ整合性（参考）: $hvciText"
Write-Host ''

# ------------------------------------------------------------
# 判定
# ------------------------------------------------------------
Write-Host '--- 判定 ---'
if (-not $fileExists) {
Write-Host '「入っていません（対象外）」'
Write-Host 'このパソコンに PxHlpa64.sys はありません。'
Write-Host '今回の問題の対象ではありません。そのまま Windows Update を進めて大丈夫です。'
} elseif ($null -eq $isOldVersion) {
Write-Host '「一部が分かりませんでした」'
Write-Host 'ドライバーは入っていますが、版を読み取れませんでした。'
Write-Host '安全のため、Microsoft の案内どおり手で確認してください:'
Write-Host ' C:\Windows\System32\drivers の PxHlpa64.sys を右クリック'
Write-Host ' →「プロパティ」→「詳細」タブで「ファイルのバージョン」を見る。'
Write-Host ' 3.1.16 以下なら、更新の前に手当てが要ります。'
} elseif (-not $isOldVersion) {
Write-Host '「版は新しく、対象ではありません」'
Write-Host "版は $versionText で、問題になる 3.1.16 以下ではありません。"
Write-Host 'そのまま Windows Update を進めて大丈夫です。'
} elseif ($vbsState -eq '有効') {
Write-Host '「対象です（更新の前に手当てが要ります）」'
Write-Host "版は $versionText（3.1.16 以下）で、VBS も有効です。"
Write-Host 'このまま対象の更新を入れると、再起動のあと Windows が起動しなくなる'
Write-Host 'おそれがあります。更新の前に、次のどちらかをしてください:'
Write-Host ' 1) このドライバーを入れたソフト（Photoshop Elements 9 / CS6 時代の'
Write-Host ' Adobe 製品、古い Roxio / Corel / Sonic の書き込みソフト）を'
Write-Host ' 最新版にする。もう使っていないなら、アンインストールして再起動する。'
Write-Host ' （Microsoft の案内はこの方法です）'
Write-Host ' 2) このキットの「ドライバーを止める」で、ドライバーだけを止める。'
Write-Host ' （名前を変えるだけなので、元に戻せます）'
Write-Host '手当てが済んでから、Windows Update を進めてください。'
} elseif ($vbsState -eq '無効') {
Write-Host '「入っていますがVBSが無効のため、今回の条件には当たっていません」'
Write-Host "版は $versionText（3.1.16 以下）ですが、VBS が無効なので、"
Write-Host '今回の問題の条件（古いドライバー ＋ VBS 有効）には当たっていません。'
Write-Host 'ただし、後で VBS や「メモリ整合性」を有効にすると当たるようになります。'
Write-Host 'このドライバーを入れたソフトをもう使っていないなら、アンインストール'
Write-Host 'しておくと安心です。'
} else {
Write-Host '「一部が分かりませんでした」'
Write-Host "ドライバーは入っていて、版は $versionText（3.1.16 以下）ですが、"
Write-Host 'VBS が有効かどうかを判定できませんでした。'
Write-Host '当たっている可能性があるものとして扱ってください。更新の前に、'
Write-Host 'ドライバーを入れたソフトを最新版にするか、アンインストールするか、'
Write-Host 'このキットの「ドライバーを止める」でドライバーだけを止めてください。'
}
Write-Host ''
Write-Host '※ この検査では、ファイルや設定を一切変更していません。'
Write-Host ''
if (-not [Console]::IsInputRedirected) {
Read-Host '終わるには Enter キーを押してください'
}
