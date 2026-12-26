# Local Summary

テキストファイルを、Apple の **Foundation Models フレームワーク**（Apple Intelligence の端末内LLM）で要約する macOS アプリです。個人用ツールとして作っています。

読み込んだテキストはこの Mac の中だけで処理され、**外部に送信されることはありません**。推論は無料・オフラインで動きます。

## できること

- `.txt` ファイルをファイルピッカーまたはドラッグ＆ドロップで読み込み（LINE のトーク履歴の書き出しや、メモ書きを想定）
- 要約結果を構造化して表示
  - **要点**（箇条書き）
  - **主な話題**
  - **決まったこと・ToDo候補**
- 結果をプレーンテキストでコピー
- 長文対応：モデルのコンテキスト上限（4,096 トークン）に合わせて、テキストを自動で分割 → 部分要約 → 統合要約の2段階で処理
- モデルが使えない環境では、理由（未対応機種／Apple Intelligence 未有効化／モデル準備中）を画面に表示

文字コードは UTF-8 と Shift_JIS に対応しています。

## 前提条件

| 項目 | 条件 |
|---|---|
| Mac | Apple Silicon（M1 以降） |
| OS | macOS 26 以降 |
| 開発環境 | Xcode 26 |
| その他 | Apple Intelligence が有効になっていること（システム設定 > Apple IntelligenceとSiri）。初回はモデルのダウンロードに時間がかかる場合があります |

調査の詳細は [RESEARCH.md](RESEARCH.md) を参照してください。

## ビルド手順（Mac 上）

> **注意：このリポジトリのコードは Linux 環境で作成されており、Mac 上の Xcode でのビルド確認は未実施です。** 初回ビルド時にエラーが出たら、その内容をもとに修正します。

1. App Store から **Xcode 26** をインストールする（初回のみ。容量が大きいので時間に余裕があるときに）
2. リポジトリを取得する
   ```bash
   git clone https://github.com/dhythm/local-summary.git
   cd local-summary
   ```
3. `LocalSummary.xcodeproj` を Xcode で開く
4. 署名の設定（自分用なので無料の Personal Team で OK）
   - Xcode > Settings > Accounts で自分の Apple ID を追加する
   - プロジェクトのターゲット「LocalSummary」> Signing & Capabilities で、Team に自分の Apple ID（Personal Team）を選ぶ
   - Bundle Identifier が他と被る場合は適当に変える（例：`com.dhythm.LocalSummary` → 自分用の文字列）
5. 実行ボタン（▶ / ⌘R）でビルド＆起動する
6. アプリが開いたら、`.txt` ファイルを選んで「要約する」を押す

### うまく動かないとき

- 「Apple Intelligenceが有効になっていません」と出る → システム設定で有効化し、モデルのダウンロード完了を待つ
- 「モデルを準備中です」と出る → ダウンロード中。しばらく待って再試行
- 署名エラーが出る → 手順4の Team 選択を確認。無料の Personal Team では証明書の有効期限が短いため、久しぶりに開くと再署名を求められることがある

## 仕組み

- `SystemLanguageModel.default.availability` でモデルの利用可否を事前にチェック
- 要約は `@Generable` による guided generation で構造化出力（要点／話題／ToDo候補）として受け取るため、自由文のパースが不要
- 長文は `TextChunker` が 1,200 文字単位に分割（日本語は約1文字=1トークン、コンテキスト 4,096 トークンから逆算した保守値）。各チャンクを別セッションで要約し、最後に統合要約する

## ファイル構成

```
LocalSummary.xcodeproj/        Xcode プロジェクト
LocalSummary/
  LocalSummaryApp.swift        アプリのエントリポイント
  ContentView.swift            メイン画面（ファイル選択・プレビュー・結果表示）
  AppViewModel.swift           画面の状態管理、ファイル読み込み、コピー
  Summarizer.swift             Foundation Models 連携（availability 確認・2段階要約・エラー変換）
  SummaryModels.swift          @Generable の要約構造（ChunkSummary / DocumentSummary）
  TextChunker.swift            長文の分割・グルーピング
  LocalSummary.entitlements    App Sandbox（ユーザーが選んだファイルの読み取りのみ）
  Assets.xcassets/             アイコン（未設定）・アクセントカラー
RESEARCH.md                    Foundation Models の調査メモ
```

## プライバシー

- 読み込んだファイルの内容をネットワーク送信するコードはありません
- 推論はすべて端末内のモデルで実行されます（OS の機能であり、アプリ独自の通信は行いません）
