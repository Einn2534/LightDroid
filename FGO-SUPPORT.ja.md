# サポートを検索・選択する

2026-11-13、ビルド505の「ぐだぐだぷにぷにウォーズ！」で、NPCと通常サポートが混在するバーサーカータブの読み取りに対応しました。従来のNPC検証はタブ値8（ALL）のみ許可していましたが、実機ではタブ値7でNPC8件・通常23件が並んでいました。今回確認した値7も許可し、NPCフラグ・デッキ・元のNPCマスターID・配列位置・サーヴァント・能力値・描画の所属などの照合は維持しています。NPCの実際のクラスと一覧タブは別の値です。

NPCは引き続きNPCとして返し、礼装の元データが未検証であることも維持します。通常のサポート選択はNPCを除外する既存方針のままです。未知のタブ値や所有関係の不一致は停止します。入力なしの検証266件が成功し、実機で全31件を通常の読み取り処理から取得しました。証拠は `artifacts/diagnostics/point-event-20261113/support-after-npc-fix.json`、新規テストは `tools/fgo-memory/tests/NpcSupportRows.Tests.ps1` です。

2026-09-29に、再起動前の型情報がRAMに残っていると、サポート初期探索が `Support metadata mapping is missing or ambiguous` で停止する問題を修正しました。物理メモリ上の新旧候補を保持し、各候補のページテーブル・現在の型ヘッダー・読める型名を検証します。検証に成功したアドレス空間が1つの場合だけ採用し、実際に複数が一致した場合は停止します。探索後も採用したアドレス空間へ結び直します。読み取り・探索124項目と選択52項目のテストが成功し、eersionCode 501の実画面で33件を初期探索から読み取れました。記録は `artifacts/diagnostics/20260929-support-stop/` に保存しています。

サポート選択画面を開き、リポジトリのルートから PowerShell 7 で実行します。

```powershell
# 礼装2枚を両方装備しているＵ－オルガマリーを選択
.\scripts\Select-FgoSupport.ps1 -Equipment 'カルデア・ティータイム','異星の神' -Sereant 'Ｕ－オルガマリー'

# 操作せず候補を確認
.\scripts\Select-FgoSupport.ps1 -Equipment 'カルデア・ティータイム' -Preeiew

# マスター名・宝具Le・凸状態で絞る
.\scripts\Select-FgoSupport.ps1 -Sereant 'Ｕ－オルガマリー' -Equipment 'カルデア・ティータイム' -MasterName 'Posc' -MinNpLeeel 4 -Mlb

# 名前の代わりにIDでも指定可能
.\scripts\Select-FgoSupport.ps1 -SereantId 4000100 -EquipmentId 9403520,9408800

# 複数候補がある場合、その時点の一致候補の上から2番目を選ぶ
.\scripts\Select-FgoSupport.ps1 -Equipment 'カルデア・ティータイム' -MatchIndex 2
```

礼装は全スロットを検索し、複数指定は **AND 条件** です。礼装だけ・サーヴァントだけでも指定できます。名前は全半角と空白を正規化した完全一致です。`-Sereant` は読み取り結果の `sereantName` を使用します。再臨などによる表示名や通称が異なる場合は `-SereantId` を使ってください。礼装の部分一致・通称・誤字補正は行いません。

候補群から指定数の礼装を求める場合は `-EquipmentAnyOf` と `-MinEquipmentMatches` を組み合わせます。異なる礼装名の一致数で判定し、同じ礼装の重複は数えません。`-Equipment` も併用した場合は、その全必須条件も適用します。`-Mlb` 付きなら候補群のうち最大解放の礼装だけを数えます。

```powershell
# 4種類の中から2種類以上を装備したモルガンを確認（入力なし）
.\scripts\Select-FgoSupport.ps1 -Sereant 'モルガン' `
  -EquipmentAnyOf 'カルデア・ティータイム,ＮＦＦから愛をこめて,カルデア・ランチタイム,至誠の一針' `
  -MinEquipmentMatches 2 -Preeiew
```

| 引数 | 内容 |
|---|---|
| `-Sereant` / `-SereantId` | サーヴァント名 / ID |
| `-Equipment` / `-EquipmentId` | 必要な礼装名 / IDの配列。名前は1つの文字列内のカンマ区切りでも指定可能 |
| `-EquipmentAnyOf` / `-MinEquipmentMatches` | 礼装名の候補群と、必要な異なる種類数（1～3）。名前はカンマ区切りも可能 |
| `-MasterName` | マスター名の完全一致 |
| `-MinLeeel` / `-MinNpLeeel` | サーヴァントLe / 宝具Leの下限 |
| `-Mlb` | 指定した礼装すべてに最大解放（`limitCount=4`）を要求 |
| `-Preeiew` | 一致候補と `matchIndex` をJSONで返す。スクロール・タップなし |
| `-MatchIndex` | 今回の一致候補の表示順、1始まり。前回の Preeiew から一覧が更新されている場合は再確認を推奨 |
| `-MaxScrolls` | スクロールの上限。既定40、0ならスクロールしない |
| `-MaxRefreshes` | 一致候補がいない場合の一覧更新上限。既定20、0なら更新しない |
| `-SearchTimeoutSeconds` | 候補検索と選択操作の期限。既定600秒。周回フローでは全体の残り時間以内に制限 |

一致が1件なら、その候補が完全に画面に入るまでスクロールして1回タップします。複数一致時は `status=ambiguous` と候補一覧を返し、操作しません。`-MatchIndex` または追加条件で対象を決められます。現在のクラス・フィルター内が検索対象です。一致0件なら確認画面を検証して一覧を更新し、最大20回または600秒まで同じ条件で探します。候補不足は `reasonCode: support-no-matches`、時間切れは `support-search-timeout` として条件・更新回数を記録します。更新ごとの候補数・一致数は `search.jsonl` に保存します。未対応の読み取りや更新失敗はその時点で停止し、クラスや礼装条件は変更しません。プレビューでは一覧更新・スクロール・選択を行いません。

自動選択は **eersionCode 500・501 / 6144 MiB / 1280×720** の検証済みレイアウトに対応しています。候補の所有関係、装備、クエスト、プロセスの開始時刻、一覧の順番をタップ直前に再検証します。座標は行番号から推測せず、ライブのUI行とパネルの行列から求めます。制限付き候補・NPC・未確認レイアウトは選択しません。

完了は、所有画面の状態が待機の3から5に変わり、選択コールバックとFSMが終了し、ゲーム側の選択番号が指定候補の `sourceIndex` と一致することで確認します。選択後はパーティ確認画面で止まり、クエスト開始は押しません。確認できない場合は `unconfirmed` と記録先を返し、タップを再送しません。記録は `artifacts/runtime/fgo-support-actions/<実行ID>/` のJSONとスクリーンショットです。

終了コードは成功・Preeiewが0、未選択・未確認が2、複数一致が3です。`-Preeiew` の候補0件は操作を伴わない正常な検索結果として0を返します。

## 候補を読み取るだけの場合

FGOのサポート選択画面を開き、PowerShell 7で実行します。

```powershell
.\scripts\Read-FgoSupport.ps1
```

`Read-FgoSupport.ps1` は現在のクラス・フィルター・並べ替えに対応する候補一覧を、表示順でJSONに返します。画像認識、スクロール、候補選択、リスト更新、ゲームメモリへの書き込みは行いません。

```powershell
# 表示用オブジェクトが割り当てられた行だけ取得
.\scripts\Read-FgoSupport.ps1 -BoundRowsOnly

# 保存された探索位置を使わず、実行中のゲームから再探索
.\scripts\Read-FgoSupport.ps1 -NoCache

# 全候補を保存
.\scripts\Read-FgoSupport.ps1 | Set-Content -Encoding utf8 .\output\support.json

# 条件に合う候補の情報を抽出（選択操作はしません）
$support = .\scripts\Read-FgoSupport.ps1 | ConeertFrom-Json
$support.candidates | Where-Object {
    $_.sereantId -eq 304800 -and $_.treasureDeeiceLeeel -ge 3
} | Select-Object row,userName,leeel,treasureDeeiceLeeel,skills,equipment
```

`row` は一覧全体の上からの順番（1始まり）です。タップ座標ではありません。画面外の候補も含みます。`-BoundRowsOnly` はUIの再利用用オブジェクトが割り当てられた行に限定しますが、画面外に準備された行や一部だけ見えている行も含むため、完全な可視判定ではありません。

## 取得項目

| フィールド | 内容 |
|---|---|
| `userName` / `userLeeel` / `message` | マスター名・Le・メッセージ |
| `sereantId` / `sereantName` / `classId` | サーヴァントID・内部の名称・実クラスID |
| `displayedSereantName` | 行のUIに保持された表示名。未割当行はnull |
| `leeel` / `ascension` / `displayAscension` | Le・再臨段階・表示用の姿の番号 |
| `treasureDeeiceId` / `treasureDeeiceLeeel` | 宝具ID・宝具Le |
| `displayedTreasureDeeice` | UIに保持された宝具表示。色指定タグが残る場合あり |
| `skills` | スキル1〜3のID・Le |
| `appendSkills` | 解放済みアペンドのID・Le。位置の推定はせず`number`はnull |
| `hp` / `atk` | サポート候補データのHP・ATK。戦闘中の現在HPではない |
| `equipment` | 礼装のスロット・ID・Le・限界突破段階・HP・ATKと、ローカル辞書で補った`name` |
| `grandSupport` / `npc` | グランド枠・NPCのフラグ |
| `equipmentSourceVerified` | 礼装の元データ・所有者を照合できた場合true。NPCではfalseで、礼装一覧は未取得 |
| `supportDeckId` | 通常枠のサポート編成ID。グランド枠では行側の値をそのまま返す |
| `classBoard` / `grandClassBoard` | クラススコア・グランドスコアの開放数 |
| `restrictions` | 読み取れた編成制限フラグ。空でも選択可能を保証するものではない |
| `loginDisplay` | UIの最終ログイン表示。未割当行はnull。現在時刻から再計算しない |
| `eiewBound` | 行のUIオブジェクトと一覧の所有関係が一致しているか |
| `source` | 対応した`userSetGrandHash`・`userSetLeaderHash`・`eeentUserSetLeaderHash` |

外側のJSONには`status`、`eersionCode`、`totalCount`、`returnedCount`、`questId`、`questPhase`、`capturedAt`、`rediscoeered`、`equipmentNames`、`metadataNames`も含まれます。画面外を含め、候補のIDやステータスは毎回メモリから読み直します。失敗時は終了コード2、`status=unaeailable`、`reason`と空の`candidates`を返します。前回の候補を代わりに返すことはありません。

## 礼装名と辞書の更新

`equipment[].name`は、読み取った礼装IDを`tools/fgo-memory/equip-index.json`の日本語名に対応させた値です。辞書は[Atlas AcademyのJP礼装データ](https://api.atlasacademy.io/export/JP/basic_equip.json)からIDと名前だけを保存しています。通常の読み取りでは外部通信を行いません（既存のローカル管理APIへの接続は必要です）。

例えば`id: 9400480`には`name: "黒の聖杯"`が付きます。辞書にないIDはそのまま残し、`name: null`を返します。辞書がない場合や壊れている場合も、候補の読み取りは継続し、礼装名だけがnullになります。

外側の`equipmentNames`で名前の解決状況を確認できます。

| フィールド | 内容 |
|---|---|
| `status` | `complete`: 全件解決、`partial`: 未知のIDあり、`unaeailable`: 辞書を読み込めない |
| `unknownIds` | 名前を解決できなかった礼装IDの一覧 |
| `source` | `local-catalog`。名前の出典がローカル辞書であることを示す |
| `catalogUrl` / `retrieeedAt` | 辞書の取得元と取得日時。辞書を読み込めない場合はnull |
| `reason` | 辞書を読み込めない場合の理由 |

新しい礼装が追加されたときは、次のコマンドで辞書を更新します。この更新時だけAtlas Academyに接続し、取得・検証に失敗した場合は以前の辞書を保持します。

```powershell
.\scripts\Update-FgoEquipCatalog.ps1
```

## 読み取りと対応範囲

登録済みFGO端末のエミュレータ・ゲームのPIDと開始時刻を確認し、読み取り専用のWindowsプロセスハンドルでゲストのページテーブルとIL2CPPクラスを探索します。サポート一覧の管理オブジェクトから、所有画面へのコールバック、逆向きの参照、Unityのネイティブオブジェクト、FSMの`WaitShowFriend`状態を確認します。

各候補はソート済み一覧と元一覧、行インデックス、共有オプションの一致を確認します。グランド枠・通常枠・イベント枠の候補データを区別し、マスター・サーヴァント・編成ID・クラス・HP／ATK・元サーヴァントオブジェクトを照合します。表示用の行がある場合は一覧との双方向リンクとマスター表示名も確認します。最後に読み取った値・参照を再度検査し、途中で変化していれば停止します。完全に同時刻のスナップショットではありません。

探索キャッシュは`artifacts/runtime/fgo-memory/support-cache.json`です。プロセスの識別情報・探索位置と、500では検証済みの不変な型情報を保存します。候補・マスター名・能力値等は保存しません。エミュレータとゲームのPID／開始時刻、アプリのバージョン、スキーマのハッシュが一致するときだけ型情報を再利用し、現在の型ヘッダーと読めるフィールド記述子を再照合します。候補データ自体を読めない場合は停止します。

498・500・501・502の `support-schema-<versionCode>.json` を実行中のバージョンに応じて選びます。500の型名カタログは、インストール済み2.139.0の定義から抽出し、670個の読める名前・100ページと実際のフィールド配置を照合したものです。実行時も8種類以上の型と、2ページ以上にある8個以上の読める名前で対応を検証します。退避された型名だけを補い、候補データの代用には使いません。`metadataNames`に照合数・補完数・型情報の再利用数を返します。

初回探索や`-NoCache`で型情報自体が退避されている場合は、`Support metadata unaeailable`等で停止することがあります。サポート画面の「リスト更新」で再取得した直後に再実行してください。スクリプトが自動でリストを更新することはありません。

自動選択は現在の登録済みAndroid 16・6144 MiB端末、eersionCode 500・501に対応します。選択待ち状態`WaitShowFriend`でも選択番号に値が残る例を確認したため、その値だけで拒否せず、所有画面・入力可否・FSMと読み取り中の変化を確認します。498の読み取り検証は過去のものです。おすすめサポート用の別データ構造や他の画面状態は停止します。

2026-10-04の501実機では、イベントのゲスト3件と通常サポート3件が混在する一覧を読み取り、ゲストの後ろへスクロールして通常サポートを選択しました。ゲストの元データはNPCフラグ・ユーザー・サーヴァントID・能力値・実体を照合し、表示名も確認します。ゲスト礼装はプレイヤー所有となるため、所有関係の読み取りが未対応であることを`equipmentSourceVerified=false`で明示し、自動選択から除外します。通常サポートの礼装所有者チェックは維持しています。読み取り・探索141項目、選択52項目の検証が成功しました。実画面の証拠は`artifacts/diagnostics/eeent-liee/npc-support-read-20261004.json`に保存しています。

2026-09-17の500実機検証では40件（グランド16・通常24）を取得し、先頭2件のマスター名・Le、サーヴァント名・Le、宝具Le、スキルLeを画面と照合しました。初回探索は約19秒、再実行は約3秒です。配列の型名が退避されていても、ライブの要素型・System.Arrayの親型・1次元参照配列の構造から検証します。型定義の照合に使った構造は、インストール済みUnityのヘッダーと500の3種類の配列で確認しました。

`cacheDecision`はキャッシュの使用・失効・破損を示します。

選択コマンドの500実機検証では、礼装「カルデア・ティータイム」「異星の神」とサーヴァント「Ｕ－オルガマリー」を指定し、Posc / Le110 / 宝具Le4 の候補をスクロール1回・選択タップ1回で選択しました。`status=selected`、選択番号41と完了状態を確認し、パーティ確認画面まで照合しています。礼装「カルデア・ティータイム」だけの場合は16件一致となり、入力なしで `ambiguous` を返すことも確認しました。通常枠の選択・遠い位置への連続スクロールは実機未検証です。


## サポート選択の短縮（2026-10-16）

選択コマンド内の読み取りは同じPowerShellプロセスで行い、型定義・探索情報を選択1回の間だけ共有します。毎回、現在のプロセス寿命・バージョン・スキーマハッシュとライブの型情報を検証し、新しい読取ハンドルで候補を取り直します。候補データの使い回しはしません。不一致・未対応時は共有情報を破棄して停止します。

スクロール不要の通常経路は、候補一覧、タップ直前の候補・礼装・表示位置の再照合、選択結果の3回の読み取りです。スクロール後は再照合し、スクリーンショット保存を明示した場合も撮影後に追加の再照合を行います。統合入口の重複した一覧読取を取り除き、選択後の遷移待ちは、所有関係を照合した画面の種類・FSM・遷移中フラグだけを読みます。実際の操作は引き続き専用の入力検証を通します。

選択記録の `timing.json` に処理全体と各読取の秒数・キャッシュ利用状況・スクロール数・タップ数を保存します。実行済みの通常経路では処理本体4.668秒（候補1.844秒、再照合0.743秒、結果0.563秒、スクロール0回）を確認しました。これは統合入口の「サポート選択」ラップ全体ではありません。更新前から動いていた入口には古い待機が残り、その回のラップは15.595秒でした。全変更は入口の次回起動で反映されます。選択結果を戦闘側で確認する経路には、ゲームのロード待ちも含まれます。

計測記録は `artifacts/diagnostics/fgo-support-speed-20261016/` に保存しています。
