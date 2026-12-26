import FoundationModels

/// チャンク（分割したテキストの一部）の要約結果。
/// 長文を分割したときの第1段階で使う。
@Generable(description: "テキストの一部分の要約")
struct ChunkSummary {
    @Guide(description: "この部分の要点を表す短い要約文。1〜3文で簡潔に")
    var digest: String

    @Guide(description: "この部分で扱われている主な話題", .maximumCount(5))
    var topics: [String]

    @Guide(description: "この部分で決まったこと、合意事項、ToDoや宿題として読み取れる項目。なければ空にする", .maximumCount(8))
    var actionItems: [String]
}

/// テキスト全体の統合要約。画面表示とコピーの対象。
@Generable(description: "テキスト全体の要約")
struct DocumentSummary {
    @Guide(description: "全体の要点。各要素は1文で簡潔に", .maximumCount(7))
    var keyPoints: [String]

    @Guide(description: "主な話題", .maximumCount(5))
    var topics: [String]

    @Guide(description: "決まったこと、合意事項、ToDoや宿題として読み取れる項目。なければ空にする", .maximumCount(10))
    var actionItems: [String]
}
