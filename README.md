# LightDroid v1.0

フレポガチャの連続実行: [FGO-FRIEND-SUMMON.ja.md](./FGO-FRIEND-SUMMON.ja.md)。専用の開始・停止・確認ファイルを追加しました。ビルド505のフレポ召喚を100回ずつ繰り返し、残高不足・所持枠不足・未対応状態で停止します。実機では読取のみを確認し、召喚を伴う通し動作は未検証です。

FGO周回中はPCで別アプリを使い、エミュレータを最小化できます。Android内ではFGOを開いたままにしてください。最小化状態での入力前チェック・メモリ読取を確認済みです（周回全体の通し検証は未実施）。[手順と検証範囲](./FGO-FLOW.ja.md#pcで別アプリを使うエミュレータを最小化する)。

FGOのイベント・メインクエスト攻略: [FGO-EVENT.ja.md](./FGO-EVENT.ja.md)（周回とは別の開始・停止プログラム、ポイント解放待ち中の未クリア攻略、会話スキップ、NPチャージ・攻撃強化の自動使用、複数ターンの戦闘・進行記録）。

「復刻版:盈月剣風帖」専用設定: [eigetsu-revival.json](./presets/fgo-event/eigetsu-revival.json)。従来の一覧型を残し、別のマップ型を追加しました。503で序幕・第一幕をクリアし、第二幕の解放まで確認しています。地点選択・報酬説明と周回側から共通化した案内処理に対応。達成済みミッション受取と結果・説明の終了処理を追加し、No.1完了と第二幕の初回出撃まで確認しました。特殊なマップ操作とイベント全体の攻略は未対応・未完了です。

別イベントで使う設定・手順と今回の終了記録: [presets/fgo-event/README.md](./presets/fgo-event/README.md)。

FGOのAP回復通知で自動周回: [FGO-NOTIFICATION.ja.md](./FGO-NOTIFICATION.ja.md)（Codex不要の常駐プログラム、開始・停止ファイル、FGO起動時の自動再開）。

FGOのスキルからクリア後まで一括実行: [FGO-FAST.ja.md](./FGO-FAST.ja.md)（指定の6スキル・攻撃・結果画面を実機で79.1秒）。

アサシンⅦの設定: `FGOアサシン7周回.bat`（山の翁・ダブル光コヤン、指定2ターンとチェイン優先度。マスターS2→山の翁を1ターン目末尾、両コヤンS1と山の翁S2を2ターン目に設定。同配置で通算23周・金リンゴ6個使用、再開分20戦目の中央交代を検出して停止、残り77周）。設定・検証範囲は [FGO-FLOW.ja.md](./FGO-FLOW.ja.md)。

FGOの自動HP・NP取得: [FGO-MEMORY.ja.md](./FGO-MEMORY.ja.md)（手入力不要のホストメモリ読み取りCLI、検証範囲と制限）。

FGOのサポート検索・選択: [FGO-SUPPORT.ja.md](./FGO-SUPPORT.ja.md)（候補をメモリから取得し、礼装名・サーヴァント名を引数に指定して選択）。

FGOのカード情報取得・攻撃: [FGO-ATTACK.ja.md](./FGO-ATTACK.ja.md)（手札・宝具・クリティカル率の取得、3枚の順番指定）。スキル発動は [FGO-SKILLS.ja.md](./FGO-SKILLS.ja.md)。

FGOのクリア後の絆・EXP・QP・ドロップ取得: [FGO-RESULT.ja.md](./FGO-RESULT.ja.md)（現在の絆獲得画面向け、操作なしのJSON取得）。

日本語のAPI操作手順: [API-GUIDE.ja.md](./API-GUIDE.ja.md)（FGO用Android 16端末1台の起動・画面取得・操作・OCR・停止、認証、エラー判定）。

LightDroid is a Windows-local control plane for multiple independent Android Virtual Devices created and run by the official Android Emulator. The current implementation provides fresh Google Play AVD creation, GUI/headless start and stop, persistent and read-only disposable lifecycles, device/group/all-device automation, serial-pinned ADB execution, bounded memory admission and queueing, per-device recovery, DPAPI-protected per-device agent tokens, screenshots, and a bounded Windows OCR queue.

The repository does **not** contain or clone an AVD, Google account, password, or Android SDK. Every AVD is created fresh through `avdmanager`; Google sign-in, when required, must be completed manually on each persistent AVD. Never clone a signed-in AVD.

## Current status

FGO version 505 (2.141.0) completed three consecutive Berserker VII battles and reward collection on the saved Android 16 device on November 12, 2026, using no apples. All three battles ended in one turn; the flow returned home and stopped FGO. The dedicated 505 catalogs include four changed class layouts checked against APK native offsets and live metadata, and the master-data reader supports the new direct List storage. Drop counts support the new 64-bit representation. Version/schema/cache, drop-decoder and collection checks passed 236 checks. An initial login attempt stopped before any sortie until the collection change was implemented. Build-503-only event-map profiles remain pinned to 503. Card fallback and follow-up attacks were not needed in these three battles. See [FGO-FLOW.ja.md](./FGO-FLOW.ja.md) and `artifacts/diagnostics/fgo-505-catalog/validation-status.json` for evidence.

## Prerequisites

- Windows 11 x64 with firmware virtualization enabled.
- Windows Hypervisor Platform (recommended by Android) enabled by an administrator, followed by a reboot when Windows requests one.
- .NET 10 SDK to build this repository.
- The official Android SDK command-line tools, Emulator, platform tools, and `system-images;android-35;google_apis_playstore;x86_64`.

LightDroid never enables Windows features, reboots Windows, accepts a software license, or changes a Google account on the user's behalf. After reviewing the [Android SDK license](https://developer.android.com/studio/terms), the user can explicitly install the pinned official tools and image with:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-AndroidSdk.ps1 -AcceptAndroidSdkLicense
```

To use a separately supplied official Platform-Tools archive instead of downloading that package through `sdkmanager`:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-AndroidSdk.ps1 `
  -AcceptAndroidSdkLicense `
  -PlatformToolsArchive 'D:\mirror\platform-tools-latest-windows.zip'
```

The installer verifies the official command-line tools SHA-256 before extraction, refuses to overwrite an unknown partial installation, and writes its receipt under `%LOCALAPPDATA%\LightDroid\android-sdk`.

SDK files and Emulator acceleration are reported separately. A complete SDK permits creation of a fresh signed-out AVD; start, recovery, and automation remain disabled with the official `emulator -accel-check` reason until acceleration is usable.

To inspect this host without changing it:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Check-Host.ps1
```

After the SDK is installed, verify acceleration before starting AVDs:

```powershell
& "$env:LOCALAPPDATA\LightDroid\android-sdk\emulator\emulator.exe" -accel-check
```

## Build and run

### FGO: use the saved Android 16 device

For FGO, double-click `FGO起動（Android16）.lnk` in this repository, or run `scripts/Start-FgoManaged.ps1` with PowerShell 7. This starts the management server over the saved Android 16 data root, opens the existing API 36 / 6144 MiB AVD (`7ff1727df7b64fe5bf50979236450db0`) through its API and launches the existing FGO installation. The RAM increase addresses guest memory pressure seen after extended play; multi-hour improvement still needs a live run. Ports are allocated by the manager; read the current serial from `/api/devices` instead of assuming 5660. The original standalone script now forwards to this managed entry point. `-ApiOnly` starts the management server without issuing a device-start request. `scripts/Get-FgoApiToken.ps1` retrieves the per-device token for the current Windows user when explicitly invoked.

The FGO launcher uses the SDK root saved in `provision.json` and checks `/api/toolchain` before starting the device. If an existing manager reports the Android 16 image missing while every reported file exists locally, it can restart that manager once, provided its executable, PID/start time, launch receipt, both API ports, and single stopped FGO device all match. It records the previous failure under the FGO data root's `manager-runs/sdk-recovery-*.json`. A running emulator, an unrelated manager, actual missing files, or acceleration failure prevents automatic restart.

The first managed launch registers the exact saved FGO AVD in place: it does not clone, recreate or clear its data. Existing profiles retain their defaults; FGO requires API 36 and keeps its cold-boot preference. The guard checks its Android API level before actions. PowerShell source and runtime manifests are retained alongside the existing AVD; this is a specific migration of the user's saved device, not a generic signed-in AVD import feature.

The saved device's data disk and Android filesystem were expanded from 10 GiB to 32 GiB on October 5, 2026. A normal cold boot confirmed approximately 22 GiB free, with both FGO and デレステ package identities retained and FGO's saved-data hash unchanged. The pre-expansion recovery backup is at `D:\CodexData\LightDroid\storage-backup-20261005`; verification receipts are under `artifacts/diagnostics/event-live/storage-*-20261005.*`.

### Management dashboard

```powershell
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
dotnet build .\LightDroid.slnx --configuration Release
& .\src\LightDroid\bin\Release\net10.0-windows\LightDroid.exe
```

Open [http://127.0.0.1:5077](http://127.0.0.1:5077). The dashboard/API binds to loopback HTTP/1 on port 5077; the Agent gRPC service binds separately to loopback-only HTTP/2 on port 5078. There is no supported remote-listen setting.

The one-time token returned after AVD creation belongs only to that device's localhost agent route. LightDroid stores only DPAPI ciphertext using current-user scope and device-specific entropy. Automation text may be sent to Android but is never included in LightDroid's audit records. There is no password field or password store.

The installed API 35 Google Play image enforces at least 2560 MiB of guest RAM. The dashboard distinguishes the requested and effective values; admission and emulator launch use the effective value. “ウィンドウ整列” matches each exact AVD/port title and puts its official emulator window in the topmost band on the primary monitor.

## Safety invariants

- Every ADB process invocation is produced by `AdbCommandFactory.ForSerial`; missing, non-emulator, odd, or out-of-range serials are rejected.
- Before any mutable ADB action, LightDroid requires the exact recorded emulator executable/PID/start time and verifies the registered AVD name through the serial-pinned official emulator console. A stale PID causes zero ADB calls; an AVD-name mismatch permits only the non-mutating identity query.
- Emulator console/ADB port pairs are even and selected from the official 5554–5682 range after state and OS listener checks.
- Agent HTTP and gRPC access is localhost-only and requires the matching device token. A token for one device is rejected for every other device.
- AVD creation is fresh. The dedicated FGO launcher can register the exact saved user-owned AVD in place; it never copies or clones an AVD.
- Disposable devices always receive `-read-only -no-snapshot`; persistent devices never receive those flags during normal start.
- Snapshot recovery moves only the affected device's snapshot directory to an app-owned quarantine location; it does not wipe user data.
- The visible dashboard disables Android actions when the real toolchain is unavailable and shows the exact reason.

