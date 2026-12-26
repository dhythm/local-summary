import Foundation

/// テキストを、オンデバイスモデルのコンテキストウィンドウに収まる大きさへ分割する。
///
/// 端末モデルのコンテキストは 1 セッションあたり 4,096 トークンで、
/// instructions・プロンプト・出力もすべてこの枠を消費する。
/// 日本語はおよそ 1 文字 = 1 トークン（Apple 公式ドキュメント）なので、
/// 本文は 1 チャンク 1,200 文字を上限に、保守的に見積もっている。
enum TextChunker {

    /// 1 チャンクの最大文字数
    static let maxCharactersPerChunk = 1200

    /// テキストを maxCharacters 以下のチャンク列に分割する。
    /// 段落 → 行 → 文 → 文字数の順に細かくし、できるだけ意味の切れ目で割る。
    static func chunk(_ text: String, maxCharacters: Int = maxCharactersPerChunk) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        guard trimmed.count > maxCharacters else { return [trimmed] }

        let pieces = splitIntoPieces(trimmed, maxCharacters: maxCharacters)
        return packPieces(pieces, maxCharacters: maxCharacters)
    }

    /// 既に短いテキスト群（部分要約など）を、結合後の長さが上限以下になるようグループ化する。
    /// 統合要約の第2段階で使う。
    static func groupTexts(_ texts: [String], maxCharacters: Int = maxCharactersPerChunk) -> [[String]] {
        var groups: [[String]] = []
        var current: [String] = []
        var currentLength = 0
        for text in texts {
            let additional = text.count + (current.isEmpty ? 0 : 2) // 区切り "\n\n" の分
            if !current.isEmpty && currentLength + additional > maxCharacters {
                groups.append(current)
                current = [text]
                currentLength = text.count
            } else {
                current.append(text)
                currentLength += additional
            }
        }
        if !current.isEmpty {
            groups.append(current)
        }
        return groups
    }

    // MARK: - 分割の実装

    private static func splitIntoPieces(_ text: String, maxCharacters: Int) -> [String] {
        var pieces: [String] = []
        let paragraphs = text
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        for paragraph in paragraphs {
            if paragraph.count <= maxCharacters {
                pieces.append(paragraph)
                continue
            }
            for line in paragraph.components(separatedBy: "\n") {
                let line = line.trimmingCharacters(in: .whitespaces)
                if line.isEmpty { continue }
                if line.count <= maxCharacters {
                    pieces.append(line)
                } else {
                    pieces.append(contentsOf: splitSentences(line, maxCharacters: maxCharacters))
                }
            }
        }
        return pieces
    }

    private static func splitSentences(_ text: String, maxCharacters: Int) -> [String] {
        var sentences: [String] = []
        var current = ""
        for character in text {
            current.append(character)
            if "。！？".contains(character) {
                sentences.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            sentences.append(current)
        }

        // それでも上限を超える文は文字数で強制分割する
        return sentences.flatMap { sentence -> [String] in
            guard sentence.count > maxCharacters else { return [sentence] }
            var parts: [String] = []
            var rest = sentence
            while rest.count > maxCharacters {
                let index = rest.index(rest.startIndex, offsetBy: maxCharacters)
                parts.append(String(rest[..<index]))
                rest = String(rest[index...])
            }
            if !rest.isEmpty {
                parts.append(rest)
            }
            return parts
        }
    }

    private static func packPieces(_ pieces: [String], maxCharacters: Int) -> [String] {
        var chunks: [String] = []
        var current = ""
        for piece in pieces {
            if current.isEmpty {
                current = piece
            } else if current.count + 1 + piece.count <= maxCharacters {
                current += "\n" + piece
            } else {
                chunks.append(current)
                current = piece
            }
        }
        if !current.isEmpty {
            chunks.append(current)
        }
        return chunks
    }
}
