# FGOのカード取得と攻撃コマンド

カード画面の通常カード5枚と宝具3枚を、ゲームのメモリからJSONで取得します。カードの種類、持ち主、選択可否、選択順、通常カードのクリティカル率を読み取れます。操作には既存の端末タップAPIを使います。カード専用のHTTPエンドポイントは未追加です。

管理サーバーと登録済みFGO端末を起動し、このフォルダでPowerShell 7から実行します。

## カード画面を開いて情報を取得

```powershell
# Attackを開く。カード選択・攻撃はしない
pwsh -NoProfile -File .\scripts\Start-FgoAttack.ps1 -OpenOnly

# 現在の戦闘情報とカード情報をJSONで取得（操作なし）
pwsh -NoProfile -File .\scripts\Read-FgoBattle.ps1 -Cards
```

`cardsStatus: matched` のとき、`cards` に手札、`selectedCards` に選択済みのキーが順番どおりに入ります。カード画面以外では `cardsStatus: not-card-selection` と空の配列を返します。前の手札を現在のものとして返しません。`-Cards` を省略した通常の戦闘取得では `not-requested` になります。

| フィールド | 意味 |
|---|---|
| `key` | 通常カードは画面左から `1`〜`5`。宝具は `np-left` / `np-center` / `np-right` |
| `kind`, `type` | `normal` / `np` と、`Arts` / `Buster` / `Quick` |
| `ownerPosition` | 持ち主の出撃位置 `left` / `center` / `right` |
| `ownerUniqueId`, `servantId` | 戦闘内の個体IDとサーヴァントID。同じキャラが複数いても区別する |
| `treasureDeviceId` | 内部の宝具ID。通常カードでは宝具として使わない |
| `criticalPercent` | 通常カードの表示カウンターから読んだクリティカル率。宝具は `null` |
| `canSelect`, `selected` | 読み取り時の選択可否と選択状態 |

キャラクター名は、`ownerUniqueId` と戦闘情報の `members[].uniqueId` を対応させて取得できます。クリティカル率は表示カウンターの現在値と遷移先が一致するまで確定しません。実機との照合は現時点で0%のみです。

## 3枚を順番指定して攻撃

```powershell
# カード画面で実行予定を確認（操作なし）
pwsh -NoProfile -File .\scripts\Start-FgoAttack.ps1 -Order "np-right,np-left,np-center" -Preview

# 右宝具 → 左宝具 → 中央宝具
pwsh -NoProfile -File .\scripts\Start-FgoAttack.ps1 -Order "np-right,np-left,np-center"

# 通常カードを左から1番目 → 2番目 → 5番目
pwsh -NoProfile -File .\scripts\Start-FgoAttack.ps1 -Order "1,2,5"

# 持ち主と種類で指定：左の宝具 → 左のBusterを2枚
pwsh -NoProfile -File .\scripts\Start-FgoAttack.ps1 -Selection "Lほうぐ,LBuster,LBuster"
```

`-Order` は異なるキーを3つ、カンマ区切りの文字列で指定します。通常カードと宝具を混ぜることもできます。実行時は必要ならAttackを開き、3枚すべての使用可否を確認します。選択のたびに内部の選択順を読み直し、指定と一致した場合だけ次へ進みます。

`-Selection` は `L`（左）/ `C`（中央）/ `R`（右）と、`ほうぐ` / `宝具` / `NP` / `Buster` / `Arts` / `Quick` を組み合わせて3つ指定します。同じ指定が2つある場合は、条件に合う未選択のカードを画面左から別々に選びます。指定の枚数が手札にない場合は、カードを選ぶ前に停止します。`-Order` との併用はできません。

実機で `Lほうぐ,LBuster,LBuster` を `np-left,2,3` に解決し、3枚の選択順を確認済みです。対応するカードの種類・持ち主は選択ごとに照合します。操作条件テスト18件に成功しています。

成功時は終了コード0・`status: attack-submitted`。これは指定した3枚の選択を内部データで確認した意味で、戦闘勝利の判定ではありません。記録とスクリーンショットは `artifacts/runtime/fgo-attack-actions/<実行ID>/` に保存します。

`-Preview` はカード画面が開いている必要があります。`-OpenOnly` はカード画面を開くところまでで、`-Order` / `-Preview` と併用できません。

## 現在の対応範囲

- Android 16・x86_64・4GiB、FGO 2.138.3（versionCode 498）の登録済み端末。画面は1280×720、通常カード5枚と宝具3枚の配置に限定しています。
- すでにカードが選ばれている場合、選択不能なカードが含まれる場合、戦闘・手札・選択順が変わった場合は停止します。スキルコマンドとは同時実行できません。
- 宝具の対象選択や確認ダイアログには自動回答しません。選択を確認できない場合は `unconfirmed`・終了コード2で停止し、タップを自動再送しません。呼び出し側も無条件に再実行せず、記録と画面を確認してください。
- 読み取りは画像認識を使いません。操作位置は実測した固定座標で、スクリーンショットは画面サイズの検査と記録に使用します。手動操作や別プログラムの操作との同時実行は避けてください。

HP・NP・敵チャージの取得は [FGO-MEMORY.ja.md](./FGO-MEMORY.ja.md)、スキル発動は [FGO-SKILLS.ja.md](./FGO-SKILLS.ja.md) を参照してください。
