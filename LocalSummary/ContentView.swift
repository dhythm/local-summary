import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var viewModel = AppViewModel()
    @State private var isImporterPresented = false
    @State private var isDropTargeted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                availabilityBanner
                filePickerSection

                if !viewModel.sourceText.isEmpty {
                    previewSection
                }

                actionSection

                if let errorMessage = viewModel.errorMessage {
                    errorBanner(errorMessage)
                }

                if let summary = viewModel.summary {
                    resultSection(summary)
                }

                Spacer(minLength: 0)
                footer
            }
            .padding(20)
        }
        .frame(minWidth: 760, minHeight: 600)
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.plainText, .text, .utf8PlainText],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    viewModel.load(url: url)
                }
            case .failure(let error):
                viewModel.errorMessage = "ファイルを開けませんでした（\(error.localizedDescription)）"
            }
        }
    }

    // MARK: - 部品

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Local Summary")
                .font(.largeTitle.bold())
            Text("テキストファイルを、端末内のAI（Apple Foundation Models）で要約します。テキストが外部に送信されることはありません。")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var availabilityBanner: some View {
        if viewModel.availability.isAvailable {
            Label("オンデバイスモデルを利用できます", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else if let message = viewModel.availability.message {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var filePickerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button {
                    isImporterPresented = true
                } label: {
                    Label("ファイルを開く", systemImage: "folder")
                }
                if let fileName = viewModel.fileName {
                    Text(fileName)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(
                    isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.4),
                    style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                )
                .frame(height: 72)
                .overlay {
                    Text("ここに .txt ファイルをドラッグ＆ドロップ")
                        .foregroundStyle(.secondary)
                }
                .dropDestination(for: URL.self) { items, _ in
                    guard let url = items.first else { return false }
                    viewModel.load(url: url)
                    return true
                } isTargeted: { targeted in
                    isDropTargeted = targeted
                }
        }
    }

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("読み込んだテキスト（\(viewModel.characterCount) 文字）")
                .font(.headline)
            ScrollView {
                Text(viewModel.sourceText)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(height: 160)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.secondary.opacity(0.3))
            )
        }
    }

    private var actionSection: some View {
        HStack(spacing: 12) {
            Button {
                viewModel.summarize()
            } label: {
                Label("要約する", systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent)
            .disabled(!viewModel.canSummarize)

            if viewModel.isRunning {
                ProgressView()
                    .controlSize(.small)
                Text(viewModel.statusMessage)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.octagon.fill")
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                viewModel.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.red)
        .padding(10)
        .background(Color.red.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func resultSection(_ summary: DocumentSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("要約結果")
                    .font(.title3.bold())
                Spacer()
                Button {
                    viewModel.copySummary()
                } label: {
                    Label("コピー", systemImage: "doc.on.doc")
                }
            }

            if !summary.keyPoints.isEmpty {
                bulletBlock(title: "要点", items: summary.keyPoints)
            }

            if !summary.topics.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("主な話題")
                        .font(.headline)
                    Text(summary.topics.joined(separator: "、"))
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("決まったこと・ToDo候補")
                    .font(.headline)
                if summary.actionItems.isEmpty {
                    Text("（読み取れる項目はありませんでした）")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(summary.actionItems, id: \.self) { item in
                        Text("・\(item)")
                    }
                }
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.secondary.opacity(0.3))
        )
    }

    private func bulletBlock(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
            ForEach(items, id: \.self) { item in
                Text("・\(item)")
            }
        }
    }

    private var footer: some View {
        Text("要約はこのMacの中だけで処理されます。ファイルの内容がネットワークに送信されることはありません。")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}
