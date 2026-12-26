import AppKit
import Foundation
import Observation

/// 画面の状態と、ファイル読み込み・要約実行・コピーを担うビューモデル
@MainActor
@Observable
final class AppViewModel {

    /// 読み込んだファイル名
    private(set) var fileName: String?

    /// 読み込んだテキスト（プレビュー表示用）
    var sourceText: String = ""

    /// 要約結果
    private(set) var summary: DocumentSummary?

    /// 要約の実行中フラグ
    private(set) var isRunning = false

    /// 進捗メッセージ
    private(set) var statusMessage = ""

    /// ユーザー向けエラーメッセージ
    var errorMessage: String?

    /// オンデバイスモデルの利用可否（起動時に確認）
    let availability: ModelAvailability

    init() {
        availability = ModelAvailability.check()
    }

    var characterCount: Int {
        sourceText.count
    }

    var canSummarize: Bool {
        !isRunning
            && !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && availability.isAvailable
    }

    // MARK: - ファイル読み込み

    /// テキストファイルを読み込む。UTF-8 → Shift_JIS の順にデコードを試す
    /// （LINEの書き出しは通常 UTF-8。Windows 由来のファイルは Shift_JIS のことがある）。
    func load(url: URL) {
        errorMessage = nil
        summary = nil

        let ext = url.pathExtension.lowercased()
        guard ["txt", "text", "md", "log"].contains(ext) || ext.isEmpty else {
            errorMessage = "対応していない形式のファイルです（.txt などのテキストファイルを選んでください）。"
            return
        }

        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped { url.stopAccessingSecurityScopedResource() }
        }

        guard let data = try? Data(contentsOf: url) else {
            errorMessage = "ファイルを読み込めませんでした。"
            return
        }

        var loaded: String?
        for encoding in [String.Encoding.utf8, .shiftJIS] {
            if let decoded = String(data: data, encoding: encoding) {
                loaded = decoded
                break
            }
        }

        guard let text = loaded else {
            errorMessage = "ファイルをテキストとして読み込めませんでした。UTF-8 または Shift_JIS のテキストファイルをお試しください。"
            return
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "ファイルが空です。"
            return
        }

        fileName = url.lastPathComponent
        sourceText = text
    }

    // MARK: - 要約

    func summarize() {
        guard canSummarize else { return }
        isRunning = true
        errorMessage = nil
        summary = nil
        statusMessage = "準備しています…"

        let text = sourceText
        Task {
            do {
                let result = try await Summarizer().summarize(text: text) { [weak self] message in
                    Task { @MainActor in
                        self?.statusMessage = message
                    }
                }
                summary = result
                statusMessage = ""
            } catch let error as SummarizerError {
                errorMessage = error.errorDescription ?? "要約に失敗しました。"
                statusMessage = ""
            } catch {
                errorMessage = "要約に失敗しました（\(error.localizedDescription)）"
                statusMessage = ""
            }
            isRunning = false
        }
    }

    // MARK: - コピー

    func copySummary() {
        guard let summary else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(Self.plainText(for: summary), forType: .string)
    }

    /// 要約結果をプレーンテキストに整形する（コピー用）
    static func plainText(for summary: DocumentSummary) -> String {
        var sections: [String] = []
        if !summary.keyPoints.isEmpty {
            sections.append("【要点】\n" + summary.keyPoints.map { "・\($0)" }.joined(separator: "\n"))
        }
        if !summary.topics.isEmpty {
            sections.append("【主な話題】\n" + summary.topics.joined(separator: "、"))
        }
        if !summary.actionItems.isEmpty {
            sections.append("【決まったこと・ToDo候補】\n" + summary.actionItems.map { "・\($0)" }.joined(separator: "\n"))
        }
        return sections.joined(separator: "\n\n")
    }
}
