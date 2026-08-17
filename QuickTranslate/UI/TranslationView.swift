import SwiftUI

/// 翻译窗口内容。
///
/// 出现即聚焦输入框（PRODUCT.md §2「输入无需点击」）；
/// 输入带 debounce 自动翻译（PERFORMANCE.md §7），Esc 关闭由面板处理。
struct TranslationView: View {
    @StateObject private var viewModel = TranslationViewModel()
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("输入要翻译的文本…", text: $viewModel.inputText)
                .textFieldStyle(.plain)
                .font(.system(size: 22))
                .focused($inputFocused)

            Divider()

            resultArea
        }
        .padding(20)
        .frame(width: 640, height: 240)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .onAppear {
            inputFocused = true
        }
    }

    @ViewBuilder
    private var resultArea: some View {
        if viewModel.isLoading {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("翻译中…")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        } else if let error = viewModel.errorMessage {
            Text(error)
                .font(.title3)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
        } else {
            Text(viewModel.resultText.isEmpty ? "输入后自动翻译" : viewModel.resultText)
                .font(.title3)
                .foregroundStyle(viewModel.resultText.isEmpty ? .tertiary : .primary)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
        }
    }
}
