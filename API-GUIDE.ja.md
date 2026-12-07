# LightDroid API 操作手順

FGOの一括実行CLIは [FGO-FAST.ja.md](./FGO-FAST.ja.md) を参照してください。スキル6回・攻撃・結果画面の操作を1プロセスで実行し、今回の編成では終了まで79.1秒でした。

スキル操作のCLIは [FGO-SKILLS.ja.md](./FGO-SKILLS.ja.md) を参照してください。既存のタップAPIとメモリによる使用確認を組み合わせています。サーヴァントスキルの味方1体の自動選択は `-Target left|center|right` で指定できます。

手札・宝具の情報取得と、3枚の順番を指定する攻撃CLIは [FGO-ATTACK.ja.md](./FGO-ATTACK.ja.md) を参照してください。カード専用HTTPエンドポイントは未追加です。

クリア後の絆・EXP・QP・ドロップ取得と、入力待ち・「次へ」の画面遷移コマンドは [FGO-RESULT.ja.md](./FGO-RESULT.ja.md) を参照してください。

2026-09-11、現在のソース実装に基づく手順です。

FGOのHP・NP・出撃順を画像認識なしで取得するCLIは [FGO-MEMORY.ja.md](./FGO-MEMORY.ja.md) を参照してください。数値の手入力なしで戦闘を再探索します。HP・NP専用のHTTPエンドポイントは未追加です。

## 対象と接続先

- HTTP API: `http://127.0.0.1:5077`（HTTP/1）
- gRPC: `127.0.0.1:5078`（平文HTTP/2）
- 同じWindows PCのプログラムから利用します。別PCからの直接接続には対応していません。
- 操作対象は `GET /api/devices` に登録されている端末です。操作時には `Running` が必要です。
- **FGO用Android 16・4GB端末を管理対象に登録済みです。** IDは `7ff1727df7b64fe5bf50979236450db0`。既存AVDをそのまま使用します。
- 下記はこのFGO端末1台を操作する例です。座標操作のサンプルは画面を確認して必要なものだけ実行してください。

## 1. APIサーバーの起動

管理画面がすでに動いている場合は重複起動せず、次の端末一覧で対象を確認してください。

停止中の場合、PowerShell 7で実行します。管理サーバーだけをバックグラウンド起動し、端末の起動は次の手順で行います。

```powershell
& 'C:\Users\einn\Documents\ChatGPT\エミュレータ\scripts\Start-FgoManaged.ps1' -ApiOnly
```

FGOも開く場合は `-ApiOnly` を省略するか、フォルダ内の `FGO起動（Android16）.lnk` をダブルクリックします。既存の別データルートの管理サーバーが5077を使っている場合は、対象不一致として停止するので、先にその管理サーバーを終了してください。

## 2. 接続・対象確認

以下の例は同じPowerShellウィンドウで上から実行してください。HTTP要求例はPowerShell 5.1 / 7向けです（起動・トークン取得スクリプトは7が必要）。

```powershell
$base = 'http://127.0.0.1:5077'
$deviceId = '7ff1727df7b64fe5bf50979236450db0'

function Send-LdPost {
    param([string]$Path, [object]$Body, [int]$TimeoutSeconds = 60)
    $json = $Body | ConvertTo-Json -Depth 10 -Compress
    Invoke-RestMethod -Uri "$base$Path" -Method Post `
        -ContentType 'application/json; charset=utf-8' `
        -Body ([Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec $TimeoutSeconds
}

Invoke-RestMethod "$base/api/health"
Invoke-RestMethod "$base/api/toolchain"
$devices = Invoke-RestMethod "$base/api/devices"
foreach ($device in $devices) {
    $device | Select-Object id, displayName, status, effectiveMemoryMb, serial
}
$selected = @($devices | ForEach-Object { $_ } | Where-Object { $_.id -eq $deviceId })
if ($selected.Count -ne 1) {
    throw 'FGO端末がありません。Start-FgoManaged.ps1で起動したサーバーか確認してください。'
}
$target = @{ deviceIds = @($deviceId) }
```

`/api/health` の `status=responsive` は管理サーバーの応答を示します。Android起動済みの意味ではありません。`/api/toolchain` の `ready` と端末の `status` も確認します。

## 3. 1台だけ起動

```powershell
$start = Send-LdPost "/api/devices/$deviceId/start" @{
    mode = 'Gui'
    queueIfInsufficientMemory = $false
} -TimeoutSeconds 900
$start
if (-not $start.success -or $start.device.status -ne 'Running') {
    throw '端末がRunningになっていません。messageを確認してください。'
}
```

画面不要なら `mode='Headless'`。起動APIは起動確認が終わるまで待ちます。通常のブート制限は360秒で、永続端末では失敗時に同じ端末のコールドブートへ一度フォールバックする場合があるため、例ではHTTP側を900秒にしています。

`queueIfInsufficientMemory=true` の場合、資源不足でも `success=true, outcome=queued` が返ります。これは起動成功ではありません。`GET /api/devices` で `Running` を待ってから操作してください。

## 4. 最初の操作確認（読み取り）

```powershell
$result = Send-LdPost '/api/automation' @{
    target = $target
    action = @{
        kind = 'shell'
        arguments = @('getprop', 'sys.boot_completed')
        timeoutSeconds = 10
    }
}
$result | ConvertTo-Json -Depth 5
```

正常なら結果要素に `outcome='success'`, `exitCode=0`, `standardOutput` に `1` が入ります。

**HTTP 200だけで成功判定しないでください。** このAPIは1台でもJSON配列を返します。各要素の `outcome` は `success` / `failure` / `timeout` です。停止端末では200でも `failure` になります。

主な結果フィールド: `deviceId`, `serial`, `outcome`, `exitCode`, `durationMs`, `standardOutput`, `standardError`。

## 5. 画面取得・操作

スクリーンショットはJSONではなくPNGです。

```powershell
$png = Join-Path $env:TEMP ('lightdroid-' + [guid]::NewGuid().ToString('N') + '.png')
Invoke-WebRequest "$base/api/devices/$deviceId/screenshot" -UseBasicParsing -OutFile $png
Write-Output $png
```

画面を確認したうえで、必要な操作だけ実行します。座標はAndroid画面のピクセル座標（左上が0,0）です。PC上のウィンドウ座標ではありません。下記の座標は例なので、取得画像に合わせて変更してください。

```powershell
# ホームへ戻る
Send-LdPost '/api/automation' @{ target=$target; action=@{kind='keyevent'; value='KEYCODE_HOME'} }

# タップ
Send-LdPost '/api/automation' @{ target=$target; action=@{kind='tap'; x=360; y=800} }

# スワイプ（500ミリ秒）
Send-LdPost '/api/automation' @{ target=$target; action=@{kind='swipe'; x=360; y=1000; x2=360; y2=400; durationMs=500} }

# 戻る
Send-LdPost '/api/automation' @{ target=$target; action=@{kind='keyevent'; value='KEYCODE_BACK'} }

# フォーカス中の入力欄に文字を入力
Send-LdPost '/api/automation' @{ target=$target; action=@{kind='text'; value='hello 123'} }
```

文字入力は最大512文字で、現在許可されているのは英数字・半角空白・`_ . , @ : + -` のみです。日本語、改行、パスワード任意文字列には対応していません。

スワイプ時間は1～10000ms、操作の `timeoutSeconds` は1～300秒に補正されます。省略時は現在の設定で30秒です。

## 6. OCR

画像認識を使わないUI取得は、次の「UI構造取得」を参照してください。

```powershell
Send-LdPost '/api/ocr' @{ target=$target; timeoutSeconds=30 } -TimeoutSeconds 45
```

結果は配列で `deviceId`, `outcome`, `durationMs`, `language`, `text`, `error` が返ります。OCRは文字列を返す機能です。ボタンの座標や要素ツリーは返しません。要求時間は1～120秒に補正され、キュー満杯は `failure`、時間切れは `timeout` です。

## 7. 停止

```powershell
$stop = Send-LdPost "/api/devices/$deviceId/stop" @{}
$stop
```

これでFGO用Android 16端末を停止します。管理サーバーは次回のAPI要求のため稼働を続けます。もう使わない場合、端末が停止していることを確認してからタスクマネージャーでLightDroidを終了できます。

## UI構造取得（画像認識なし）

```powershell
$ui = Invoke-RestMethod "$base/api/devices/$deviceId/ui" -TimeoutSec 40
$ui.limitation
$ui.elements | Select-Object nodeId,parentId,text,resourceId,className,contentDescription,clickable,enabled,bounds
```

`source=android-uiautomator`。Androidのアクセシビリティ階層から取得し、OCRや画像認識は使いません。`bounds` は画面ピクセルの `left/top/right/bottom/centerX/centerY`、`rotation` はAndroidの回転値（0～3）。親子関係は `nodeId` / `parentId` で表します。パスワード要素の文字・説明は空文字にします。

**2026-09-10のFGO画面では7要素、クリック可能要素0件でした。** `unitySurfaceView` / `Game view` は画面全体の描画領域であり、ゲーム内の個々のボタン・文字・HPを表しません。この場合 `limitation` に `custom-rendered-surface` が返ります。公開されていないHPやボタンを推測して返す機能はありません。Android標準のダイアログなど、アプリがUI情報を公開している画面で利用します。

取得結果に目的の有効なクリック可能要素があれば、要素IDと取得時の `snapshotId` でタップできます。次のresourceIdは例なので実際の結果に置き換えます。

```powershell
$matches = @($ui.elements | Where-Object {
    $_.resourceId -eq '対象アプリ:id/対象ボタン' -and $_.clickable -and $_.enabled
})
if ($matches.Count -ne 1) { throw '目的のクリック可能要素が1件に決まりません。' }
Send-LdPost "/api/devices/$deviceId/ui/tap" @{
    snapshotId=$ui.snapshotId
    nodeId=$matches[0].nodeId
} -TimeoutSeconds 60
```

タップ直前に階層を再取得し、変更があれば409で拒否します。無効・非クリック可能・不正範囲の要素も拒否します。実際の入力は要素の範囲中央への座標タップであり、Android内部のクリックイベントを直接呼ぶ方式ではありません。再取得と入力は完全に同時ではないので、アニメーションや別クライアントの操作による変化を完全には防げません。`nodeId` は画面ごとの番号で、永続的な要素IDではありません。

UI取得失敗は502、時間切れは504、停止端末や本人性確認失敗は409です。新しい2つの経路は通常の管理HTTP APIと同じ認証方式（ループバック、Bearer不要）です。Agent/gRPC側に専用のUI取得RPCは追加していません。

参考: [Android公式 UI Automator資料](https://developer.android.com/training/testing/other-components/ui-automator-legacy)。UI階層はアプリが公開するアクセシビリティ情報に依存します。

## HTTP API一覧

| メソッド | パス | 用途・ボディ |
|---|---|---|
| GET | `/api/health` | 管理サーバー・物理/コミットメモリ情報 |
| GET | `/api/toolchain` | SDK・仮想化の状態 |
| GET | `/api/devices` | 登録端末一覧 |
| POST | `/api/devices` | 新規AVD作成。下記参照 |
| POST | `/api/devices/{id}/start` | `{mode:"Gui", queueIfInsufficientMemory:false}` |
| POST | `/api/devices/{id}/stop` | `{}` |
| POST | `/api/devices/{id}/recover` | `{}`。指定端末を復旧、再起動が発生する場合あり |
| POST | `/api/automation` | `{target, action}`。結果は配列 |
| GET | `/api/devices/{id}/screenshot` | PNG |
| GET | `/api/devices/{id}/ui` | UI構造JSON、取得時点ID、公開情報の制約 |
| POST | `/api/devices/{id}/ui/tap` | `{snapshotId, nodeId}`。再取得後に範囲中央をタップ |
| POST | `/api/ocr` | `{target, timeoutSeconds:30}`。結果は配列 |
| POST | `/api/devices/{id}/agent/actions` | `action`を直接送る。Bearer認証。結果は単一オブジェクト |
| POST | `/api/fleet/start` | `{target, mode:"Headless", queueIfInsufficientMemory:false}` |
| POST | `/api/fleet/stop` | `{target}` |
| POST | `/api/windows/tile` | `{}`。管理対象のGUIウィンドウ整列 |

表のボディは構造の略記です。JSONとして送る場合はプロパティ名もダブルクォートで囲みます。

`target` は次のいずれか1種類だけ指定します。今回のテストでは `deviceIds` を使います。

```json
{"deviceIds":["対象の端末ID"]}
```

グループ選択なら `{"group":"グループ名"}`、全登録端末なら `{"all":true}`。組み合わせは不可です。

## 認証付き操作（任意）

通常の管理HTTP API（`/api/automation`など）には現在Bearer認証がありません。端末別トークンが必須なのは `/agent/actions` とgRPCです。すべてループバック接続限定の構成です。

新規端末のトークンは `POST /api/devices` の作成応答 `agentToken` で一度だけ返ります。トークン再表示・再発行HTTP APIはありません。FGO端末のトークンは登録時にDPAPIで保護して保存しています。同じWindowsユーザーのPowerShell 7で次を実行すると、画面に表示せず変数に取得できます。認証テストのために端末を新規作成する必要はありません。

```powershell
$token = & 'C:\Users\einn\Documents\ChatGPT\エミュレータ\scripts\Get-FgoApiToken.ps1'
$fgoAction = @{kind='shell'; arguments=@('getprop','ro.build.version.sdk'); timeoutSeconds=10}
Invoke-RestMethod "$base/api/devices/$deviceId/agent/actions" -Method Post `
    -Headers @{Authorization="Bearer $token"} -ContentType 'application/json' `
    -Body ($fgoAction | ConvertTo-Json) -TimeoutSec 30
# standardOutput が36ならAndroid 16端末への認証付き操作に成功。
```

認証経路を試すため新しい端末を作る場合だけ実行します（追加のディスク容量を消費）。

```powershell
$created = Send-LdPost '/api/devices' @{
    displayName='API認証テスト'
    kind='Persistent'
    memoryMb=2560
    groups=@('api-test')
} -TimeoutSeconds 600
$newId = $created.device.id
$token = $created.agentToken
# 作成直後はStopped。操作前に /api/devices/$newId/start で起動します。
# 停止は /api/devices/$newId/stop を使います。前の $deviceId と取り違えないでください。
```

`kind` は `Persistent` または `Disposable`。作成は新しいAVDを用意する機能で、既存FGO端末の登録・取り込みではありません。

起動後の認証付き要求:

```powershell
$action = @{kind='shell'; arguments=@('getprop','sys.boot_completed'); timeoutSeconds=10}
Invoke-RestMethod "$base/api/devices/$newId/agent/actions" -Method Post `
    -Headers @{Authorization="Bearer $token"} `
    -ContentType 'application/json; charset=utf-8' `
    -Body ([Text.Encoding]::UTF8.GetBytes(($action | ConvertTo-Json))) -TimeoutSec 30
```

トークンは該当端末専用です。他端末のトークンは401になります。共有するログやスクリーンショットにトークンを含めないでください。

## gRPC

定義: `src/LightDroid/Protos/device_agent.proto`。サービス名は `lightdroid.agent.v1.DeviceAgent` です。

- `Health`: `device_id`を指定。端末状態・serial・時刻を返します。
- `Execute`: `device_id`, `kind`と操作フィールドを指定。HTTPのような`target`/`action`の入れ子ではありません。
- metadataに `authorization: Bearer <その端末のトークン>` を付けます。
- TLSなしHTTP/2に対応するクライアントが必要です。HTTP API用5077とは別ポートです。
- サーバーリフレクションは登録していません。クライアント生成・grpcurlなどではprotoを指定してください。

## その他の操作と制約

サポート選択画面の候補情報は `scripts/Read-FgoSupport.ps1` でメモリから取得できます。`scripts/Select-FgoSupport.ps1` は礼装名・サーヴァント名などの引数で検索し、既存の automation API でスクロール・選択します。`-Preview` は検索のみです。専用HTTPルートはなく、CLIが現在の管理対象を確認します。引数・返却フィールドと対応範囲は [FGO-SUPPORT.ja.md](./FGO-SUPPORT.ja.md) を参照してください。

- APKインストール: `action={kind:"install", value:"C:\\absolute\\path\\app.apk", timeoutSeconds:120}`。LightDroidが動くWindows側に存在するAPKを指定します。ファイルアップロードAPIではありません。
- `shell`の先頭コマンドは `am`, `cmd`, `content`, `dumpsys`, `getprop`, `input`, `pm`, `run-as`, `settings`, `sleep` のみ。引数は配列で渡します。パイプ、リダイレクト、自由なシェルスクリプトは不可です。
- UI階層に公開された要素は、上記UI APIで要素を選んでタップできます。シナリオ保存、予約実行、画像一致の待機条件は未実装です。外部プログラムが取得→判断→単発操作を順に呼びます。

## エラーの見方

| 結果 | 主な意味 |
|---|---|
| 接続拒否 | サーバー停止中、またはポート違い |
| HTTP 400 | 操作フィールドやtargetが不正など |
| HTTP 401 | HTTP Agentトークンが未指定・不一致 |
| HTTP 404 | 対象が未登録、または画面取得対象が非稼働/本人性確認不可など |
| HTTP 409 | 単体起動の拒否・失敗。`message`を読む |
| HTTP 503 | 必要なSDK・実行環境が未準備 |
| HTTP 507 | 永続端末の作成先が10 GiB未満、または容量取得不可 |
| HTTP 200 + `outcome=failure/timeout` | 命令の実行失敗。`standardError`等を読む |
| HTTP 200 + `outcome=queued` | 起動待機中。まだ操作しない |

エラーのJSON形式は統一されていません。`detail`（ProblemDetails）、`message`（起動/停止結果）、`standardError`（自動操作）、`error`（OCR）を経路に応じて確認します。予期しない例外は500になることがあります。

起動時はゲストRAMと推定オーバーヘッド768 MiBを見込んだ後、Windows用に物理メモリとコミット容量をそれぞれ2 GiB残します。FGO端末は6 GiBのゲストRAMを使用します。API接続の成功とゲームプレイの安定性は別の検証です。
