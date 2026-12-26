# 調査メモ：Apple Foundation Models フレームワーク

Local Summary を作るにあたって調べた内容の整理。調査日：2026-12-26。
出典は Apple 公式ドキュメント／WWDC セッションを優先し、確認できた URL のみを載せている。
本リポジトリのコードは Linux 環境で作成しており、**Mac 上の Xcode でのビルド確認は未実施**。API の細部で実機確認が必要な箇所には「要確認」と明記した。

## 1. 概要と提供形態

- Foundation Models フレームワークは WWDC25（2025年6月）で発表された、Apple Intelligence の中核にある**端末内LLMへ直接アクセスするための Swift フレームワーク**。`import FoundationModels` するだけで使える。
- モデルは約30億パラメータ、2ビット量子化。OS に組み込まれているため**アプリサイズを増やさず**、推論は**無料・オフライン**で動く（WWDC25 セッション286）。
- 対象は要約・抽出・分類といったデバイス規模のタスク向けで、高度な推論や世界知識が必要な用途には向かない、と Apple 自身が位置づけている。
- 対応プラットフォーム：iOS 26 / iPadOS 26 / macOS 26 / visionOS 26 以降。フレームワークを使うには **Xcode 26 の SDK** が必要。

出典：
- https://developer.apple.com/documentation/FoundationModels
- https://developer.apple.com/videos/play/wwdc2025/286/ （Meet the Foundation Models framework）
- https://developer.apple.com/videos/play/wwdc2025/301/ （Deep dive into the Foundation Models framework）

## 2. 対応機種と前提条件

Apple Intelligence が動く機種がそのまま前提になる。

| 機種 | 条件 |
|---|---|
| Mac | Apple Silicon（M1 以降）。Intel Mac は対象外 |
| iPhone | iPhone 15 Pro 以降（iPhone 16 シリーズ以降を含む） |
| iPad | M1 以降の iPad、iPad mini（A17 Pro） |

さらに次が必要：

- 対応 OS（本アプリは macOS 26 以降を対象に設定）
- Apple Intelligence が**有効化**されていること
- 端末の言語・Siri の言語が対応言語に設定されていること
- モデルのダウンロードが完了していること（初回は時間がかかる）

出典：https://support.apple.com/121115 （Apple Intelligence の要件）

## 3. 日本語対応

- 端末モデルは Apple Intelligence の対応言語で読み書きできる。日本語は**初期（OS 26.0）の対応言語に含まれていた**（初期は英語・フランス語・ドイツ語・イタリア語・ポルトガル語（ブラジル）・スペイン語・日本語・韓国語・中国語（簡体字）の9言語）。
- その後の OS アップデートで対応言語は拡大している（26.1 時点で16言語・23ロケールという整理がある）。
- 対応言語は固定リストで決め打ちせず、実行時に `SystemLanguageModel.default.supportedLanguages`（`Set<Locale.Language>`）で確認するのが Apple の推奨するやり方。未対応の言語で生成すると `.unsupportedLanguageOrLocale` エラーになる。
- トークンの目安：英語などは 1 トークン ≒ 3〜4 文字だが、**日本語・中国語・韓国語は 1 トークン ≒ 1 文字**（Apple 公式ドキュメント）。日本語の長文は見た目以上にコンテキストを消費する。

出典：
- https://developer.apple.com/documentation/FoundationModels/generating-content-and-performing-tasks-with-foundation-models

## 4. コンテキストウィンドウと長文対策

- 端末モデルのコンテキストウィンドウは **1 セッションあたり 4,096 トークン**。
- この枠は **instructions・すべてのプロンプト・ツール定義・`@Generable` のスキーマと `@Guide` の説明文・すべての応答** の合計で消費される（TN3193）。
- 超過するとエラーが投げられ、そのセッションではそれ以上応答できなくなる。
- Apple 公式ドキュメント自身が、大きなデータの扱いとして「**データを小さなチャンクに分け、チャンクごとに別セッションで処理し、結果を組み合わせる**」方法を案内している。本アプリの2段階要約（分割 → 部分要約 → 統合要約）はこの方針に沿ったもの。
- 本アプリでは日本語 ≒ 1文字1トークンとして、instructions＋プロンプト定型文＋スキーマ＋出力の分を差し引き、本文は **1チャンク 1,200 文字** を上限にしている（`TextChunker.maxCharactersPerChunk`）。
- トークン数の実測には TN3193 が `tokenCount(for:)` に言及しているが、正確なシグネチャと対応 OS は**要確認**（本アプリでは文字数ベースの見積もりで代替した）。

出典：
- https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window
- https://developer.apple.com/documentation/FoundationModels/generating-content-and-performing-tasks-with-foundation-models

## 5. API の基本形

### 5.1 利用可否の確認（SystemLanguageModel）

```swift
import FoundationModels

let model = SystemLanguageModel.default

switch model.availability {
case .available:
    // 利用可能
case .unavailable(.deviceNotEligible):
    // Apple Intelligence 非対応機種
case .unavailable(.appleIntelligenceNotEnabled):
    // Apple Intelligence が未有効化
case .unavailable(.modelNotReady):
    // モデルのダウンロード中など、準備ができていない
case .unavailable(let other):
    // その他の理由
}
```

生成前に必ず確認し、使えない場合は代替表示を出すのが Apple の推奨パターン。

### 5.2 セッションと生成（LanguageModelSession）

```swift
let session = LanguageModelSession(instructions: "あなたは要約アシスタントです。")
let response = try await session.respond(to: "次の文章を要約してください: …")
print(response.content) // String
```

- `Instructions` はモデルへの指示で、プロンプトより優先される。信頼できる内容だけを入れ、ユーザー入力を混ぜないのが原則。
- 単発の処理ではリクエストごとに新しいセッションを作る。同じセッションを使い回すと会話履歴（Transcript）が蓄積し、コンテキストを圧迫する。
- `GenerationOptions` で temperature や sampling、`maximumResponseTokens`（応答トークンの上限）をリクエストごとに調整できる。

### 5.3 Guided generation（@Generable / @Guide）

```swift
@Generable(description: "テキスト全体の要約")
struct DocumentSummary {
    @Guide(description: "全体の要点", .maximumCount(7))
    var keyPoints: [String]
}

let response = try await session.respond(to: prompt, generating: DocumentSummary.self)
let summary = response.content // DocumentSummary 型で受け取れる
```

- Swift の型を `@Generable` で宣言すると、フレームワークが constrained decoding（スキーマに従うことだけを許す生成）で出力を保証するため、JSON パースのような後処理が不要になる。
- `@Guide` で各プロパティに説明文や制約（`.range()`、`.count()`、`.maximumCount()`、文字列の `.anyOf` や正規表現パターンなど）を付けられる。説明文もコンテキストを消費するので短く保つ。
- ストリーミング版（`streamResponse`）では、生成途中のスナップショットが `PartiallyGenerated` 型（全プロパティが Optional の鏡像型）で届く。本アプリでは使っていない。

出典：
- https://developer.apple.com/documentation/FoundationModels/generating-swift-data-structures-with-guided-generation

### 5.4 Transcript の概念

- セッション内のやり取りは `Transcript` に記録される（instructions、prompt、toolCalls、toolOutput、response のエントリ列）。
- デバッグ表示や、コンテキスト超過時に「instructions＋直近の応答だけを新しいセッションへ引き継ぐ」といった復旧に使える。
- `LanguageModelSession(transcript:)` のように、エントリ列からセッションを再構築することもできる（細部のシグネチャは**要確認**）。

### 5.5 エラー

- OS 26 世代の SDK では、生成時のエラーは `LanguageModelSession.GenerationError` として投げられる。主なケース：
  - `.exceededContextWindowSize`：コンテキスト超過
  - `.guardrailViolation`：安全ガードレール抵触
  - `.unsupportedLanguageOrLocale`：未対応言語
- **要確認**：現在の Apple ドキュメント（最新 SDK 向け）では `LanguageModelError.contextSizeExceeded(_:)` という名称が使われている箇所がある。SDK の世代によってエラー型の名前・ケース名が変わっている可能性があるため、ビルド時にエラーが出たら Xcode の補完で正しい名前を確認すること。本アプリは OS 26 世代の名称で実装している。

### 5.6 その他の API（本アプリでは未使用）

- Tool calling：`Tool` プロトコルに準拠した型をセッション初期化時に渡すと、モデルが自律的にアプリのコードを呼べる。
- Content tagging 用途の専用モデル：`SystemLanguageModel(useCase: .contentTagging)`。
- `SystemLanguageModel.default.contextSize`（コンテキスト上限の取得）や `supportsLocale(_:)` など、OS の世代で追加されている API がある。本アプリは 4,096 固定前提で実装しており、これらの利用は**要確認**。

## 6. 個人利用時の署名・配布の注意

- 自分用に Xcode からビルドして**自分の Mac で動かすだけなら、無料の Personal Team で可能**。Xcode の Settings > Accounts に Apple ID を追加し、ターゲットの Signing & Capabilities で Team に選ぶ。
- 無料プロビジョニングには制限がある（プロビジョニングプロファイルや証明書の有効期限が短い、登録できる App ID 数に上限がある等）。iOS 実機向けでは「7日で期限切れになり再インストールが必要」という制約がよく知られている。
- Mac アプリは、自分の Mac 上で動かす分には iOS 実機より制約が緩い。他人へ配布したり App Store に出す場合は、Apple Developer Program（有料、年 $99）への登録と、公証（notarization）などの手続きが別途必要になる。
- 無料プロビジョニングの制限の細部（有効期限の日数など）は Apple のポリシー変更で変わりうるため、**最新の条件は Xcode／Apple Developer の表示で要確認**。

## 7. 参考リンク（実在を確認したもの）

- Foundation Models フレームワーク（ドキュメントトップ）
  https://developer.apple.com/documentation/FoundationModels
- Generating content and performing tasks with Foundation Models
  https://developer.apple.com/documentation/FoundationModels/generating-content-and-performing-tasks-with-foundation-models
- Generating Swift data structures with guided generation
  https://developer.apple.com/documentation/FoundationModels/generating-swift-data-structures-with-guided-generation
- TN3193: Managing the on-device foundation model's context window
  https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window
- WWDC25 セッション286「Meet the Foundation Models framework」
  https://developer.apple.com/videos/play/wwdc2025/286/
- WWDC25 セッション301「Deep dive into the Foundation Models framework」
  https://developer.apple.com/videos/play/wwdc2025/301/
- Apple Intelligence の要件（Apple サポート）
  https://support.apple.com/121115

## 8. 本アプリの設計判断メモ

- **2段階要約**：4,096 トークンという上限に対し、Apple 公式が案内する「分割して別セッションで処理し、組み合わせる」方式を採用。統合側も長くなりすぎる場合は再要約を繰り返す。
- **文字数ベースの分割**：日本語は約1文字=1トークンなので、トークン計測 API に依存せず文字数で管理できる。1,200 文字/チャンクは、instructions・スキーマ・出力分を差し引いた保守値。
- **構造化出力**：要点・話題・ToDo候補は `@Generable` で型として受け取り、画面表示とコピーをそのまま行う。自由文＋パースにしないことで、出力形式の崩れに強くした。
- **availability の事前表示**：使えない環境では理由を画面に出し、「要約する」ボタンを無効化する。生成エラー時もケースごとにユーザー向け文言へ変換する。
- **対象テキスト**：まずは汎用テキスト（`.txt`）。LINE 書き出し専用の整形は入れていないが、そのまま読み込んで要約できる。
