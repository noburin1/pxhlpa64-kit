# ============================================================
#  PxHlpaRename.ps1
#  古いドライバー「PxHlpa64.sys」を「止める／元に戻す」道具です。
#
#  やることは、ファイルの名前を変えるだけです。
#    止める　: PxHlpa64.sys     → PxHlpa64.sys.old
#    戻す　　: PxHlpa64.sys.old → PxHlpa64.sys   （-Restore を付けたとき）
#  ファイルは消しません。いつでも元に戻せます。
#
#  安全の決まり:
#   ・管理者権限が無ければ、何もせずに終わります。
#   ・実行の前に、何をするかを画面に出し、「はい」と打ったときだけ進みます。
#   ・止める前には、復元ポイントを先に作ります。
#     復元ポイントが作れなければ、そこで止まります（先へ進みません）。
#   ・PxHlpa64.sys.old がすでにあるときは、上書きせずに止まります。
#   ・やったことは、このファイルと同じ場所のログに時刻つきで残します。
# ============================================================

param(
    [switch]$Restore
)

$driverName = 'PxHlpa64.sys'
$oldName = 'PxHlpa64.sys.old'
$driverDir = Join-Path (Join-Path $env:SystemRoot 'System32') 'drivers'
$targetPath = Join-Path $driverDir $driverName
$oldPath = Join-Path $driverDir $oldName
$logPath = Join-Path $PSScriptRoot 'PxHlpaRename-log.txt'

function Write-Log {
    param([string]$Text)
    $line = ('{0}  {1}' -f (Get-Date -Format 'yyyy/MM/dd HH:mm:ss'), $Text)
    try {
        $enc = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::AppendAllText($logPath, $line + "`r`n", $enc)
    } catch {
        # ログが書けなくても、本体の処理は止めません（画面には出します）。
        Write-Host "（ログに書けませんでした: $Text）"
    }
}

function Pause-End {
    # 入力が画面からでない場合（自動実行など）は、キーを待たずに終わります。
    if ([Console]::IsInputRedirected) { return }
    Write-Host ''
    Read-Host '終わるには Enter キーを押してください'
}

Write-Host ''
if ($Restore) {
    Write-Host '=================================================='
    Write-Host ' PxHlpa64.sys を元に戻します'
    Write-Host '=================================================='
} else {
    Write-Host '=================================================='
    Write-Host ' PxHlpa64.sys を止めます（名前を変えるだけです）'
    Write-Host '=================================================='
}
Write-Host ''

# ------------------------------------------------------------
# 管理者権限の確認（無ければ何もしない）
# ------------------------------------------------------------
$isAdmin = $false
try {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
} catch {
    $isAdmin = $false
}

if (-not $isAdmin) {
    Write-Host '管理者権限がありません。この道具は管理者として実行する必要があります。'
    Write-Host '同梱の「ドライバーを止める.bat」から起動すると、管理者の確認画面が出ます。'
    Write-Host '何も変更していません。'
    Write-Log '管理者権限が無いため、何もせずに終了しました。'
    Pause-End
    exit 1
}

if (-not $Restore) {
    # ============================================================
    #  止める
    # ============================================================
    $targetExists = Test-Path -LiteralPath $targetPath
    $oldExists = Test-Path -LiteralPath $oldPath

    if (-not $targetExists) {
        if ($oldExists) {
            Write-Host 'PxHlpa64.sys はすでに止めてあります（PxHlpa64.sys.old になっています）。'
            Write-Host '新たにすることはありません。'
            Write-Log 'すでに止めてあるため、何もしませんでした。'
        } else {
            Write-Host 'PxHlpa64.sys がありません。このパソコンは対象ではありません。'
            Write-Host '何も変更していません。'
            Write-Log 'ファイルが無いため、何もしませんでした。'
        }
        Pause-End
        exit 0
    }

    if ($oldExists) {
        Write-Host 'PxHlpa64.sys.old がすでにあります。上書きはしません。'
        Write-Host '前の作業の残りの可能性があります。何も変更していません。'
        Write-Host "場所: $driverDir"
        Write-Log 'PxHlpa64.sys.old がすでにあるため、止まりました（上書きなし）。'
        Pause-End
        exit 1
    }

    Write-Host 'これから行うこと:'
    Write-Host "  $targetPath"
    Write-Host '  の名前を'
    Write-Host "  $oldPath"
    Write-Host '  に変えます。ファイルは消しません。'
    Write-Host ''
    Write-Host '名前が変わると、Windows は起動時にこのドライバーを読み込まなくなります。'
    Write-Host 'そのため、このドライバーを使う古い書き込みソフト（Roxio / Corel など）の'
    Write-Host 'ディスク書き込み機能は使えなくなります。'
    Write-Host '元に戻すときは、同じ道具を「戻す」側で実行してください。'
    Write-Host ''
    $ans = Read-Host '実行する場合は「はい」と入力してください（それ以外は中止します）'
    if ($ans -ne 'はい') {
        Write-Host '中止しました。何も変更していません。'
        Write-Log '確認で「はい」以外が入力されたため、中止しました。'
        Pause-End
        exit 0
    }

    # 復元ポイントを先に作る。作れなければ、ここで止まる。
    Write-Host ''
    Write-Host '先に復元ポイントを作ります…'
    try {
        Checkpoint-Computer -Description 'PxHlpa kit: PxHlpa64.sys を止める前' -ErrorAction Stop
        Write-Host '復元ポイントを作りました。'
        Write-Log '復元ポイントを作成しました。'
    } catch {
        Write-Host '復元ポイントを作れませんでした。そのため、ここで止まります。'
        Write-Host '（システムの保護が無効な場合や、24時間以内に別の復元ポイントを'
        Write-Host '　作ったばかりの場合に、作れないことがあります）'
        Write-Host "理由: $($_.Exception.Message)"
        Write-Host '何も変更していません。'
        Write-Log "復元ポイントを作成できず、止まりました。理由: $($_.Exception.Message)"
        Pause-End
        exit 1
    }

    # 名前を変える
    try {
        Rename-Item -LiteralPath $targetPath -NewName $oldName -ErrorAction Stop
    } catch {
        Write-Host '名前を変えられませんでした。'
        Write-Host "理由: $($_.Exception.Message)"
        Write-Host 'ファイルが使用中の場合は、パソコンを再起動してから、もう一度試してください。'
        Write-Host 'それでも変えられない場合は、同梱の「WinRE手順.md」の方法が使えます。'
        Write-Log "名前の変更に失敗しました。理由: $($_.Exception.Message)"
        Pause-End
        exit 1
    }

    # 結果の確認
    $afterOld = Test-Path -LiteralPath $oldPath
    $afterTarget = Test-Path -LiteralPath $targetPath
    if ($afterOld -and (-not $afterTarget)) {
        Write-Host ''
        Write-Host 'できました。PxHlpa64.sys を止めました。'
        Write-Host "  いまの名前: $oldPath"
        Write-Host '次にパソコンを起動するときから、このドライバーは読み込まれません。'
        Write-Host 'このあと Windows Update を進めて大丈夫です。'
        Write-Log "PxHlpa64.sys を PxHlpa64.sys.old に変えました: $targetPath"
    } else {
        Write-Host ''
        Write-Host '名前は変えたはずですが、結果を確認できませんでした。'
        Write-Host "  PxHlpa64.sys    : $(if ($afterTarget) { 'あり' } else { 'なし' })"
        Write-Host "  PxHlpa64.sys.old: $(if ($afterOld) { 'あり' } else { 'なし' })"
        Write-Host "場所: $driverDir を確認してください。"
        Write-Log '名前変更後の確認で、想定と違う状態でした。'
        Pause-End
        exit 1
    }
} else {
    # ============================================================
    #  元に戻す（-Restore）
    # ============================================================
    $targetExists = Test-Path -LiteralPath $targetPath
    $oldExists = Test-Path -LiteralPath $oldPath

    if (-not $oldExists) {
        Write-Host 'PxHlpa64.sys.old がありません。戻すものがありません。'
        Write-Host '何も変更していません。'
        Write-Log '戻すファイルが無いため、何もしませんでした。'
        Pause-End
        exit 0
    }

    if ($targetExists) {
        Write-Host 'PxHlpa64.sys がすでにあります。上書きはしません。'
        Write-Host '何も変更していません。'
        Write-Host "場所: $driverDir"
        Write-Log 'PxHlpa64.sys がすでにあるため、戻す処理を止めました（上書きなし）。'
        Pause-End
        exit 1
    }

    Write-Host 'これから行うこと:'
    Write-Host "  $oldPath"
    Write-Host '  の名前を'
    Write-Host "  $targetPath"
    Write-Host '  に戻します。ファイルは消しません。'
    Write-Host ''
    Write-Host '注意: 版が 3.1.16 以下のままだと、VBS が有効なパソコンでは'
    Write-Host '再び起動できなくなるおそれがあります。関連ソフトを最新版にした'
    Write-Host 'あとに戻すか、戻したあとは対象の更新を入れないでください。'
    Write-Host ''
    $ans = Read-Host '元に戻す場合は「はい」と入力してください（それ以外は中止します）'
    if ($ans -ne 'はい') {
        Write-Host '中止しました。何も変更していません。'
        Write-Log '戻す確認で「はい」以外が入力されたため、中止しました。'
        Pause-End
        exit 0
    }

    try {
        Rename-Item -LiteralPath $oldPath -NewName $driverName -ErrorAction Stop
    } catch {
        Write-Host '名前を戻せませんでした。'
        Write-Host "理由: $($_.Exception.Message)"
        Write-Log "名前を戻すのに失敗しました。理由: $($_.Exception.Message)"
        Pause-End
        exit 1
    }

    $afterOld = Test-Path -LiteralPath $oldPath
    $afterTarget = Test-Path -LiteralPath $targetPath
    if ($afterTarget -and (-not $afterOld)) {
        Write-Host ''
        Write-Host 'できました。PxHlpa64.sys を元に戻しました。'
        Write-Host "  いまの名前: $targetPath"
        Write-Log "PxHlpa64.sys.old を PxHlpa64.sys に戻しました: $targetPath"
    } else {
        Write-Host ''
        Write-Host '名前は戻したはずですが、結果を確認できませんでした。'
        Write-Host "  PxHlpa64.sys    : $(if ($afterTarget) { 'あり' } else { 'なし' })"
        Write-Host "  PxHlpa64.sys.old: $(if ($afterOld) { 'あり' } else { 'なし' })"
        Write-Host "場所: $driverDir を確認してください。"
        Write-Log '戻した後の確認で、想定と違う状態でした。'
        Pause-End
        exit 1
    }
}

Pause-End
exit 0
