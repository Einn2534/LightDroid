# FGOの一括実行（versionCode 498 / 500 / 501 / 502 / 503 / 504 / 505）

505（2.141.0）は専用カタログ、実機の型情報、APKのフィールド位置を照合しています。2026-11-12にバーサーカーⅦを既存の自動周回方式で連続3周し、全戦1ターンの撃破・報酬処理・ホーム復帰・アプリ終了まで完了しました。リンゴ使用は0個です。4種類の型定義変更、マスターデータの一覧形式変更、64ビットのドロップ個数に対応しています。詳細と検証範囲は [FGO-FLOW.ja.md](./FGO-FLOW.ja.md) を参照してください。

504（2.140.5）は専用カタログと実機の型情報を照合済みです。2026-11-08にバーサーカーⅦ3戦の報酬受け取りまで確認しました。実行記録・停止からの再開経緯は [FGO-FLOW.ja.md](./FGO-FLOW.ja.md) を参照してください。

`assassin7` は山の翁・ダブル光コヤンの最大2ターン設定です。`turnPlans` に2ターン目のスキルを保存し、各ターンの攻撃は `LNP,PriorityNormal,PriorityNormal` と `attackPriorityRules` の指定5段階から決めます。CT短縮後のスキルは、その順番に到達してから使用可否を確認します。前衛の同一性・ターン・入力確認を維持し、未指定ターン・条件外手札は停止します。スキル／攻撃のコマンドライン上書きと `cleanupServantPriority` の併用はできません。2026-11-08に版504で2ターン・1周を報酬処理まで120.638秒で完了しました。連続周回は未検証です。[スキル順・カード優先度・起動方法](./FGO-FLOW.ja.md)を参照してください。

`berserker7` はBuster不足時の `fallbackAttackSelection` と通常攻撃の `cleanupServantPriority` を保存しています。代用は金時宝具→`LNormalOrAnyNormal`→`LNormalOrAnyNormal`。このトークンは金時の通常カードを優先し、その中でBuster→Arts→Quick、金時のカード不足分は他の通常カードから同じ種類順で選びます。既に選んだカードや宝具を通常カードとして再選択しません。主の攻撃順が組める場合はその順を維持します。明示的な `-AttackSelection` 上書き時はプリセットの代用を無効にします。型の不一致・手札読取エラー・不確かな送信では代用せず停止します。

ログインからの全工程は [FGO-FLOW.ja.md](./FGO-FLOW.ja.md) のメモリ方式へ移行しました。戦闘部品の無条件な定期タップは削除し、スクリーンショットは `-CaptureScreenshots` 指定時だけ取得します。

戦闘開始画面から、前回指定したスキル・攻撃・結果画面の操作を1コマンドで実行します。

```powershell
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1
```

既定の順番は [presets/fgo/default.json](./presets/fgo/default.json) に保存しています。`CS1, CS2-L, CS3-L, LS3, LS2, LS1` → 左宝具・左Buster2枚 → 絆の入力待ち → 経験値の入力待ち → 戦利品の「次へ」です。`L` は左、`C` は中央、`R` は右。宝具やBusterは手札の持ち主・種類から選び、通常カードの固定番号を指定しません。

対象は登録済みのFGO端末1台、versionCode 498 / 500 / 501 / 502 / 503 / 504 / 505、1280×720の画面です。500〜505は登録済みAndroid 16・6144 MiBのプロファイルを使用します。スキル確認省略設定を使い、戦闘開始後、スキルを選べる画面で実行してください。サポート選択・クエスト開始・AP回復・再出撃はこのコマンドの対象外です。

500では `BattleServantData` のフィールド追加で戦闘への参照位置が変わっています。バージョンごとの型情報と現在のメモリ上のフィールドを照合し、戦闘の管理オブジェクトから探索するように更新しました。498の位置を500へ流用しません。圧縮したメタデータ名の表はハッシュと実行中の複数の型で検証します。HP・NP・カード・使用可否はその都度読み取ります。

502（2.139.5）ではインストール済みAPKから名前カタログを再生成しました。実機で `BattlePerformance` が1336→1344バイト、200→201フィールドに変わったことを確認し、502専用スキーマへ反映しています。`commonMotionPool`・`commonPigMotionPool` の追加と旧 `CommonMotionPrefab` の削除に伴う位置変更も照合済みです。501のスキーマで502の戦闘クラスを受け入れない回帰テストを追加しました。

503（2.140.0）も専用カタログを使用します。実機で `BattleResultBondsComponent` のサイズは328バイトのまま、47→48フィールドへ変化し、`beforeQuestClearId`（280）が追加、`isWarboard` / `isMultiDeck` が284 / 285へ移動したことを照合しました。502の同サイズの定義でもこの変更を拒否するテストを追加しています。カード入力には、現在のコマンド所有者とFSMの `SelectCard` 待ちを使用します。詳細と実行記録は [冠位戦の手順](./FGO-FLOW.ja.md) を参照してください。

版更新時のカタログ生成は `tools/fgo-memory/Build-FgoVersionCatalog.py` を使います。生成した型定義は、実行中のゲームから読み取った構造と照合してください。生成直後のクラス構造は旧版からの候補です。照合差分を修正するまではゲーム操作に使用できません。未知の版・型情報不一致・古いプロセスのキャッシュは引き続き停止します。

2026-09-17の500では、アクアマリー戦を **76.614秒・15タップ** で一括実行し、スキル6回、左宝具→左Buster2枚、絆・経験値・戦利品の「次へ」まで完了しました。左Ｕ－オルガマリー・中央オベロン・右サポートＵ－オルガマリーの編成です。通常カードは今回の手札では3番・5番を選択しました。記録は `artifacts/runtime/fgo-fast-runs/d4e3900b22e54baebff2eae27cc9322e/`。続けて別操作で「連続出撃」を押し、次のサポート選択画面への遷移も確認しました。AP回復アイテムは使っていません。以下の79秒の実測は498での結果です。

## 実測

2026-09-12の498での一括実行は、子PowerShellの起動から終了まで **79.125秒**。左U-オルガマリー・中央オベロン・右徐福のステラマリー戦で、初期化、15回のタップ、スキルと攻撃の演出、結果画面、「次へ」、証跡保存を含みます。実行中にエージェントが個別の操作を挟むことはありません。

| 到達点 | スクリプト開始から |
|---|---:|
| 中央S1の発動確認 | 5.1秒 |
| 6スキルすべての発動確認 | 23.1秒 |
| 左宝具→左Buster2枚の選択確認 | 28.5秒 |
| 絆画面のタップ後 | 74.8秒 |
| 経験値画面のタップ後 | 76.7秒 |
| 「次へ」の反応確認 | 77.3秒 |
| プロセス終了までの外部計測 | **79.1秒** |

この手札では左Buster2枚が通常カード3番・4番でした。中央S2とS3の対象IDが左の個体と一致すること、3枚の選択順、結果画面の遷移をメモリで確認しています。最終スクリーンショットは連続出撃の確認画面です。連続出撃には回答しません。

記録：`artifacts/runtime/fgo-fast-runs/a79badef280c43ccacbff5d8a61333a0/`。外部計測：`artifacts/diagnostics/20260912-fast-run/live-wall.json`。別のステージ・長い演出・通信待ちがある場合の2分以内は未検証です。

## 確認・変更

```powershell
# 設定だけを表示。ゲームへの接続もタップもなし
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 -ShowPlan

# 使用可能なスキルと対象を確認する。タップなし
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 -Preview

# 500の読み取り環境と、戦闘開始待ちかどうかを確認する。タップなし
# AP回復画面など、戦闘がない状態でも実行できる
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 -CheckRuntime

# 順番を明示して同じ処理を実行する
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 `
  -Skills 'CS1,CS2-L,CS3-L,LS3,LS2,LS1' `
  -AttackSelection 'LNP,LBuster,LBuster'

# 読み取りの速度だけを計測する。タップなし
pwsh -NoProfile -File .\scripts\Measure-FgoAutomation.ps1
```

`-Skills` は発動者を毎回指定します。`S2-L` のような発動者の省略はできません。`MS1-L` はマスタースキル1を左の味方に使います。マスターのメニューを開き、現在の戦闘に属するスキルと対象、使用後の実行記録を照合します。`-AttackSelection` は `L/C/R` と `NP`・`ほうぐ`・`宝具`・`Buster`・`Arts`・`Quick` を組み合わせて3枚指定します。対応するカードが足りなければ選択前に停止します。

`-CheckRuntime` の `status: runtime-verified` は読み取り環境の検証成功、`battleReady: true` はスキル入力待ちを表します。全スキルや手札の実行可否まで保証するものではありません。500用キャッシュは `artifacts/runtime/fgo-memory/battle-runtime-500.json` に保存し、端末・ゲームのバージョン・両プロセスの開始時刻・型情報のハッシュが変わると再探索します。`Read-FgoBattle.ps1` も500の同じ読み取り経路を使用します。

## 別ファイルのプリセット

```powershell
# 今の手順をプリセット名で実行
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 -Preset default

# 別ファイルを作って編集する
Copy-Item .\presets\fgo\default.json .\presets\fgo\my-run.json

# 編集した設定を確認してから実行
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 -Preset my-run -ShowPlan
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 -Preset my-run

# ファイルパスで指定することもできる
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 -Preset '.\presets\fgo\my-run.json'
```

プリセットの中身は次のJSONです。スキルとカードの配列を編集すれば、実行スクリプトを変更せずに順番を変えられます。

```json
{
  "schemaVersion": 1,
  "name": "オベロン → U-オルガマリー",
  "skills": ["CS1", "CS2-L", "CS3-L", "LS3", "LS2", "LS1"],
  "attackSelection": ["LNP", "LBuster", "LBuster"],
  "maxSeconds": 120
}
```

`schemaVersion`・`skills`・`attackSelection` は必須です。`name` は任意の表示名、`maxSeconds` は30～300の整数で、省略時120秒です。`skills: []` ならスキル操作を省略できます。同じスキル枠の重複、同じ宝具の重複、カードが3枚でない設定、綴り間違いはゲームに接続する前に拒否します。Busterなどの通常カードは同じ条件を複数指定できます。

`AnyBuster` は持ち主を問わない未選択の通常Busterを指定します。例えば `LNP,LBuster,AnyBuster` は左の宝具→左のBuster→残りのBusterです。宝具を通常Busterとして選ぶことはなく、指定カードが足りない場合は停止します。

任意の `expectedActors` は `left`・`center`・`right` のサーヴァントID、`expectedTurn` は開始ターンの正整数です。指定した場合、スキル入力前に生存中の前衛とターン数を照合します。`right` を `"any"` にすると、右は生存中の前衛1騎であればサーヴァントIDを問いません。[berserker7.json](./presets/fgo/berserker7.json) は左の金時と中央のモルガンを指定し、右を `"any"` にしています。`LBusterOrAnyBuster` は未選択の左Busterを優先し、なければ他の通常Busterを選びます。

`LBusterOrAnyBusterOrCNP` と `LBusterOrAnyBusterOrRNP` は、選択時点で未選択かつ選択可能な通常Busterが1枚なら、それぞれ中央と右の宝具を選びます。それ以外では左の通常Busterを優先します。`LBusterOrCBusterOrAnyBusterOrCNP` は通常Busterを左、中央、その他の順で優先し、選択できる通常Busterが尽きたときに中央の宝具を選びます。指定の宝具が使用できず、代用の攻撃順が設定されている場合は、その攻撃順を使います。

任意の `cleanupServantPriority` は、初手で倒し切れなかった場合に通常攻撃を続けるサーヴァントIDの優先順です。`expectedActors` と `expectedTurn: 1` が必要です。[ex1-earth7.json](./presets/fgo/ex1-earth7.json) は `[2300900, 2300500, 800100]`（シエル→アルク→マシュ）を指定し、同じサーヴァント内はBuster→Arts→Quickで3枚を選びます。`right` が `"any"` の場合、右枠の通常カードは指定した優先順の後に選びます。撃破または既存の時間上限まで毎ターン追撃し、初手のスキル・宝具は再実行しません。2ターン目以降で停止した同じ戦闘から再実行した場合も追撃から開始します。右の `"any"` を含む許可条件の範囲外に生存前衛がいる場合、戦闘所有者やカードが変わった場合、未対応の読み取り、入力送信が不確かな場合は停止します。省略したプリセットは従来通り、初手で倒し切れなければ停止します。追撃内容は `cleanup-*` イベントと結果の `cleanupTurns` に保存します。

名前指定はリポジトリの `presets/fgo/<名前>.json`、パス指定はコマンドを実行したフォルダからの相対パス、または絶対パスです。ファイルがない場合に別のプリセットへ切り替えることはありません。設定は起動時に1回読み、実行中のファイル編集は次回から反映します。

同梱の [np-chain.json](./presets/fgo/np-chain.json) は、スキルなしで右宝具→左宝具→中央宝具を選ぶサンプルです。実行時には3人の宝具が使用可能である必要があります。

```powershell
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 -Preset np-chain -ShowPlan
```

## 変数と一時的な上書き

PowerShell 7から、配列変数をそのまま渡せます。

```powershell
$skills = @('CS1', 'CS2-L', 'CS3-L', 'LS3', 'LS2', 'LS1')
$cards = @('LNP', 'LBuster', 'LBuster')

# 最初は設定だけを確認。実行するときは -ShowPlan を外す
& .\scripts\Invoke-FgoFastRun.ps1 -Skills $skills -AttackSelection $cards -ShowPlan
```

外部から `pwsh -File` で呼ぶ場合は、従来のカンマ区切り文字列も使えます。指定した引数だけがプリセットを上書きし、ファイル自体は変更しません。

```powershell
# スキル順はdefaultのまま、カードだけを上書きして設定確認
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 -Preset default `
  -AttackSelection 'LNP,LArts,LBuster' -ShowPlan

# 配列を外部プロセスへ渡すときはカンマで結合
pwsh -NoProfile -File .\scripts\Invoke-FgoFastRun.ps1 `
  -Skills ($skills -join ',') -AttackSelection ($cards -join ',') -ShowPlan
```

優先順位は「明示した `-Skills` / `-AttackSelection` / `-MaxSeconds` → プリセット」です。`-ShowPlan` は設定だけを確認し、実際のスキル使用可否や手札は調べません。既存の `-Preview` はゲームに接続してスキルの使用可否まで確認します。カードの実在確認はAttack画面を開いた後です。

実行記録には、読み込んだファイルの絶対パスと名前に加え、上書き後の設定を `configuration.json` に保存します。通常の結果画面の操作順は従来どおりです。

## 高速化した部分と確認

1回の実行中は読み取り用コード、プロセスハンドル、バージョンに対応するメタデータを保持します。毎回PowerShellを起動し直しません。画面の待機確認は平均約0.49ミリ秒、戦闘全体の読み直しは約4.83ミリ秒でした。ページテーブルとゲームの値は毎回読み直し、過去のHPや対象を流用しません。

タップ前にはゲームプロセスのPID・開始時刻と対象端末を確認します。スキルの使用可否・対象ID・クールタイム、カードの持ち主・種類・選択順、結果ウィンドウの所属も確認します。画面保存は開始・終了・停止時に絞り、各操作は時刻付きJSONに記録します。既存の個別コマンドとは同じミューテックスで排他制御します。

各スキルの発動と対象の確認後、通常のスキル選択へ戻るまで最大20秒監視します。使用直後の一度だけの判定で、遅れて始まる演出を取り逃さないようにしています。`playSkill` 中で、現在の演出・発動者・スキル番号/ID・入力待ちが直前の使用スキルと一致するときだけ、画面上部中央（640,120）を1回タップします。入力直前に同じ戦闘・ターン・対象選択画面の閉鎖・同じ演出オブジェクトを再確認します。送信が不確かなタップは再送せず、使用済みスキルも再実行しません。

`skipSkillAnimations: true` を設定したセイバーⅦでは、`wait_end` に移っても直前に発動したスキルの演出が短縮入力を受け付けている場合に、同じ1回のタップを送れます。終了通知だけを待っている場合は観測を続けます。停止は使用したスキルの `*-animation` として記録し、`wait-timeout` に最後の制御状態・演出状態・読み取りエラーを残します。2026-10-18のEX1停止では、演出短縮入力を1回受け付けても `wait_end` から進まないことを確認しました。その後、許可を得た再起動で同じ中断戦闘に復帰し、残り3スキルと指定攻撃から報酬の「次へ」まで63.855秒で完了しました（`artifacts/runtime/fgo-fast-runs/dd3bd312854c4c55b7fec825cd23a63a/`）。再開検証での短縮タップ・新規出撃・リンゴ使用は各0です。停止の根本原因、連続周回での再発防止、短縮時間は未検証です。

操作期限は既定120秒（`-MaxSeconds`）。確認できない操作のタップは再送しません。途中で止まった場合は `status: stopped` と終了コード2を返すため、使用済みスキルを含む処理を最初から再実行しないでください。成功時は `status: completed`。`elapsedSeconds` は「次へ」の反応確認までの時間、`evidence` は全記録の保存先です。終了時の保存には別途少し時間がかかります。

結果画面は標準の絆・経験値・戦利品に加え、絆レベルアップ通知、表示インデックスが進む複数の絆通知、マスターと魔術礼装のレベルアップの入力待ちに対応します。操作回数は固定せず、現在の画面を読み取って選びます。各入力前に同じ戦闘・結果・通知であることを再確認し、操作後の変化が確認できなければ再送せず停止します。未対応の特殊な報酬画面、指定攻撃で戦闘が終わらない場合は自動で先へ進めません。手動操作や別プログラムの操作と並行して実行しないでください。

`events.jsonl` の `result-observed` に、画面状態と現在の読み取り理由を記録します。以前の読み取りエラーをタイムアウト理由として残さず、停止直前の状態を確認できます。結果画面からの再開専用コマンドは [FGO-RESULT.ja.md](./FGO-RESULT.ja.md) を参照してください。
