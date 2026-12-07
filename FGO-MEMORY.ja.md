# FGOのHP・NPを自動取得する

ログイン・ショップ・クエスト選択を含むメモリ方式の周回は [FGO-FLOW.ja.md](./FGO-FLOW.ja.md) を参照してください。

サポート選択画面の候補取得は [FGO-SUPPORT.ja.md](./FGO-SUPPORT.ja.md) の `Read-FgoSupport.ps1` を使用します。

スキルの状態取得・発動は [FGO-SKILLS.ja.md](./FGO-SKILLS.ja.md) を参照してください。

カード画面では `-Cards` を付けると、手札・宝具・選択順も取得できます。各フィールドと攻撃コマンドは [FGO-ATTACK.ja.md](./FGO-ATTACK.ja.md) を参照してください。

絆獲得画面の取得は [FGO-RESULT.ja.md](./FGO-RESULT.ja.md) の `Read-FgoResult.ps1` を使用します。

管理サーバーと登録済みのFGO端末を起動し、戦闘画面を開いてから、PowerShell 7で実行します。

```powershell
pwsh -NoProfile -File 'C:\Users\einn\Documents\ChatGPT\エミュレータ\scripts\Read-FgoBattle.ps1'
```

HP・NP・名前・アドレスを入力する必要はありません。標準出力はJSONです。初回はメモリを走査し、次回以降は検証済みキャッシュを利用します。古い戦闘を指すキャッシュは自動で再探索します。強制的に最初から探索する場合は `-NoCache` を付けます。

## 外部プログラムから使う

これはホスト上で呼び出すCLIです。HP・NP専用のHTTPエンドポイントはまだありません。既存の端末操作HTTP APIと組み合わせて使えます。

```python
import json
import subprocess

result = subprocess.run(
    ["pwsh", "-NoProfile", "-File",
     r"C:\Users\einn\Documents\ChatGPT\エミュレータ\scripts\Read-FgoBattle.ps1"],
    capture_output=True, text=True, encoding="utf-8", timeout=120,
)
if result.returncode != 0:
    raise RuntimeError(result.stderr or result.stdout)
battle = json.loads(result.stdout)
for member in battle["members"]:
    print(member["position"], member["name"], member["hp"], member["npPercent"])
for enemy in battle["enemies"]:
    print(enemy["slot"], enemy["name"], enemy["hp"], enemy["maxHp"])
    print("チャージ", enemy["charge"], "/", enemy["maxCharge"])
```

成功時は終了コード0・`status: auto-discovered`。戦闘未検出・候補を一意に選べない場合は終了コード2・空の `members`。対象端末の不一致や読み取り中の状態変化などは非0で終了します。呼び出し側は終了コードを先に確認し、失敗時に前の結果を現在値として扱わないでください。高頻度の並列呼び出しは避け、前の呼び出しが終わってから次を実行します。

| フィールド | 意味 |
|---|---|
| `members` | 味方の現在の出撃枠。控え・敵は含まない |
| `enemies` | 現在出撃中の敵。`slot`・`uniqueId`・`servantId`・`name`・`hp`・`maxHp`を返す |
| `position` / `slot` | 左・中央・右と0起点の枠番号。空き枠は省略 |
| `servantId` / `name` | メモリから復号したIDと静的辞書の名前。未登録名はnull |
| `hp` / `maxHp` | 現在HP / バフ適用前の最大HP（`maxHpKind: base-before-buffs`） |
| `npRaw` / `npPercent` | 内部整数 / 100で割ったNP％ |
| `npDisplayPercent` | 画面相当の整数NP％（切り捨て） |
| `playerCount` | 控えを含む味方リストの件数 |
| `turn` / `wave` | 内部ターン番号 / 0起点のwave番号 |
| `rediscovered` | 今回キャッシュで完結せず再探索したか |

敵の `slot` はゲーム内部の敵出撃枠（0起点）です。配列はこの枠順で、空き枠は省略します。画面の左右位置を示すラベルではありません。敵名はゲーム内の文字列を直接取得し、名前が設定されていない敵はnullです。最大HPは現在の敵データの `maxhp` で、未出現の敵や将来のブレイクゲージのHPを合算した値ではありません。

敵HPの実機検証では、ヘラクレス・イーコールの現在HP・最大HPとも3,600,806を取得し、現在HPは画面と一致しました。敵出撃リストとIDで選別し、味方や未出撃の敵を混ぜません。複数敵・空き枠・途中のHP変化などは合成テストで確認しています。別ステージの敵3体でも実機照合済みです。HP577,061・570,635・2,383,588、チャージは全員0／4で画面と一致しました。内部slotは0・2・4で、画面上の左→右はslot2・4・0でした。この並びが他のステージでも共通とは断定していません。ブレイク前後の実機照合は未実施です。

敵チャージは `enemies[].charge`（現在）・`maxCharge`（最大）・`chargeRemaining`（内部の残りカウント）を追加しています。`maxtpturn - nexttpturn` を現在チャージとする解釈で、味方NP％とは別に読みます。読み取り中にカウントが変化した場合は失敗します。実機ではヘラクレス・イーコールの0／5から、次ターンの1／5への増加を確認し、どちらも画面と一致しました（内部の残りカウントは5→4）。満タン・宝具使用後のリセット・チャージ増減スキルの実機照合は未実施です。合成テストでは空・途中・満タン・不正値・途中変化を確認しています。

## 読み取り方法と対応範囲

WindowsのReadProcessMemoryを読み取り権限だけで使い、登録端末のQEMUメモリからゲストのページテーブルを復元します。IL2CPPのクラス・フィールド情報を読み、現在生存しているBattleDataとBattleLogicの接続、味方リスト、出撃IDを照合します。前の戦闘の数値がメモリに残っていても、破棄済みの制御オブジェクトは除外します。画像認識、ゲームメモリの書き換え、root化、コード注入は使いません。

キャッシュは `artifacts/runtime/fgo-memory/reader-cache.json`。ホスト・ゲーム双方のPIDと開始時刻、変換情報、候補ポインターだけを保存します。HP・NP・編成の正解値は保存しません。名前は[Atlas AcademyのJP静的辞書](https://api.atlasacademy.io/export/JP/basic_servant.json)を同梱しており、読み取り時のネット接続は不要です。

現在のAndroid 16・x86_64・4GiB、FGO 2.138.3（versionCode 498）の登録済み端末で検証しています。インストール済みのバージョンが異なる場合は停止します。再起動直後にフィールド名のページが未配置の場合は、同梱の `runtime-schema-498.json` とクラスサイズ・全フィールドの位置・読み取れるフィールド名を照合し、一致した場合のみ未配置の名前を補います。この辞書は前回実測した構造情報で、HP・NP・キャラや戦闘のアドレスは含みません。

探索開始点やページ変換に現在の構造を使うため、FGO・エミュレータ更新後の動作は保証していません。複数回の逐次読み取りなので完全な同時刻スナップショットではありません。HPの演出処理中や編成変更中は失敗して再試行が必要になることがあります。

## 検証記録（2026-09-11）

- ユーザーが別の戦闘へ移動した後、数値・キャラ名の追加入力なしで坂田金時18744/NP30、バニヤン12373/NP20、モルガン23717/NP80を取得。確認用スクリーンショットと一致。
- 味方リスト6体から出撃中3体を抽出。前の戦闘2件は破棄済みとして除外。
- 古い戦闘だけをキャッシュに残した実機試験で、現在の戦闘を自動再発見。
- ゲーム開始時刻が一致しないキャッシュを破棄し、ページテーブルから再探索する実機試験に成功。
- FGOアプリを実際に停止・再起動（PID 1803→6929）。タイトルでは戦闘なしと判定し、元の戦闘を再開した後、新しいアドレスの3体を手入力なしで再発見。エミュレータ自体の再起動後の自動探索は未検証。

実機の証跡は `artifacts/diagnostics/20260911-auto-discovery`。

旧 `-ProfileDirectory` 指定は手入力時代の診断用に残しています。通常は指定せず、自動取得を使ってください。


