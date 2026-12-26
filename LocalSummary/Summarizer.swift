import Foundation
import FoundationModels

/// オンデバイスモデルの利用可否
enum ModelAvailability: Equatable {
    case available
    case unavailable(reason: String)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    var message: String? {
        if case .unavailable(let reason) = self { return reason }
        return nil
    }

    /// SystemLanguageModel の availability を確認し、使えない場合は理由を返す。
    static func check() -> ModelAvailability {
        switch SystemLanguageModel.default.availability {
        case .available:
            return .available
        case .unavailable(.deviceNotEligible):
            return .unavailable(reason: "このMacはApple Intelligenceに対応していません。Apple Silicon（M1以降）を搭載したMacが必要です。")
        case .unavailable(.appleIntelligenceNotEnabled):
            return .unavailable(reason: "Apple Intelligenceが有効になっていません。「システム設定 > Apple IntelligenceとSiri」から有効にしてください。")
        case .unavailable(.modelNotReady):
            return .unavailable(reason: "モデルを準備中です（ダウンロード中など）。しばらく待ってから、もう一度お試しください。")
        case .unavailable(let other):
            return .unavailable(reason: "オンデバイスモデルを利用できません（理由: \(other)）。")
        }
    }
}

/// 要約処理で発生する、ユーザー向け文言を持つエラー
enum SummarizerError: LocalizedError {
    case emptyText
    case modelUnavailable(String)
    case generationFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyText:
            return "要約できるテキストがありません。"
        case .modelUnavailable(let reason):
            return reason
        case .generationFailed(let message):
            return message
        }
    }
}

/// Foundation Models を使った2段階要約サービス。
///
/// 端末モデルのコンテキストウィンドウは 4,096 トークンしかないため、
/// 長文は「チャンク分割 → チャンクごとの要約 → 統合要約」の2段階で処理する。
/// 各生成は必ず新しい LanguageModelSession で行い、履歴で枠を圧迫しない。
struct Summarizer {

    /// モデルへの指示。アプリ側で固定し、ユーザー入力は含めない
    /// （instructions は prompt より優先されるため、信頼できる内容だけを書く）。
    private static let instructions = """
        あなたは日本語のテキストを要約するアシスタントです。
        与えられたテキストに書かれている内容だけに基づいて、要点を正確に抽出してください。
        テキストに書かれていないことを推測で補わないでください。
        出力はすべて日本語で書いてください。
        """

    /// テキスト全体を要約する。
    /// - Parameter progress: 進捗メッセージを受け取るコールバック（任意のスレッドから呼ばれる）
    func summarize(text: String, progress: @escaping (String) -> Void) async throws -> DocumentSummary {
        if case .unavailable(let reason) = ModelAvailability.check() {
            throw SummarizerError.modelUnavailable(reason)
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw SummarizerError.emptyText }

        let chunks = TextChunker.chunk(trimmed)
        guard let firstChunk = chunks.first else { throw SummarizerError.emptyText }

        // 短文は1回の生成で直接要約する
        if chunks.count == 1 {
            progress("要約を生成しています…")
            return try await generateDocumentSummary(from: firstChunk)
        }

        // 第1段階: チャンクごとの部分要約
        var digests: [String] = []
        for (index, chunk) in chunks.enumerated() {
            progress("分割して要約しています（\(index + 1) / \(chunks.count)）")
            let part = try await generateChunkSummary(for: chunk)
            digests.append(Self.digestText(for: part, index: index))
        }

        // 第2段階: 部分要約をまとめ、必要なら再要約を繰り返して1本に収束させる
        var current = digests
        var round = 0
        while current.count > 1 {
            let joined = current.joined(separator: "\n\n")
            if joined.count <= TextChunker.maxCharactersPerChunk { break }
            round += 1
            guard round <= 6 else { break }
            let groups = TextChunker.groupTexts(current)
            guard groups.count < current.count else { break }
            var next: [String] = []
            for (groupIndex, group) in groups.enumerated() {
                progress("部分要約を統合しています（\(round)回目: \(groupIndex + 1) / \(groups.count)）")
                let part = try await generateChunkSummary(for: group.joined(separator: "\n\n"))
                next.append(Self.digestText(for: part, index: groupIndex))
            }
            current = next
        }

        progress("最終要約を生成しています…")
        return try await generateDocumentSummary(from: current.joined(separator: "\n\n"))
    }

    // MARK: - 生成

    private func generateChunkSummary(for text: String) async throws -> ChunkSummary {
        let session = LanguageModelSession(instructions: Self.instructions)
        let prompt = """
            次のテキストを要約してください。

            -----
            \(text)
            -----
            """
        do {
            let response = try await session.respond(to: prompt, generating: ChunkSummary.self)
            return response.content
        } catch {
            throw SummarizerError.generationFailed(Self.userMessage(for: error))
        }
    }

    private func generateDocumentSummary(from text: String) async throws -> DocumentSummary {
        let session = LanguageModelSession(instructions: Self.instructions)
        let prompt = """
            次のテキスト全体の要約を作ってください。

            -----
            \(text)
            -----
            """
        do {
            let response = try await session.respond(to: prompt, generating: DocumentSummary.self)
            return response.content
        } catch {
            throw SummarizerError.generationFailed(Self.userMessage(for: error))
        }
    }

    /// 部分要約を、次の段階の入力にするためのプレーンテキストに整形する
    private static func digestText(for part: ChunkSummary, index: Int) -> String {
        var lines = ["【部分 \(index + 1)】", "要約: \(part.digest)"]
        if !part.topics.isEmpty {
            lines.append("話題: " + part.topics.joined(separator: "、"))
        }
        if !part.actionItems.isEmpty {
            lines.append("決まったこと・ToDo: " + part.actionItems.joined(separator: " / "))
        }
        return lines.joined(separator: "\n")
    }

    /// フレームワークのエラーをユーザー向け文言に変換する
    private static func userMessage(for error: Error) -> String {
        if let generationError = error as? LanguageModelSession.GenerationError {
            switch generationError {
            case .exceededContextWindowSize:
                return "テキストが長すぎて、モデルの上限（コンテキストウィンドウ）を超えました。ファイルを分割するなど、短くしてお試しください。"
            case .guardrailViolation:
                return "内容が安全ガードレールに触れたため、要約できませんでした。"
            case .unsupportedLanguageOrLocale:
                return "このテキストの言語は、オンデバイスモデルの対応言語ではないため要約できませんでした。"
            default:
                return "生成に失敗しました（\(error.localizedDescription)）"
            }
        }
        return "生成に失敗しました（\(error.localizedDescription)）"
    }
}
