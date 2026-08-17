import SwiftUI

/// 翻译窗口内容。
///
/// Phase 1：输入框 + 占位结果区，出现即聚焦（PRODUCT.md §2「输入无需点击」）。
/// Phase 2 接入翻译后替换占位区。
struct TranslationView: View {
    @State private var input = ""
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("输入要翻译的文本…", text: $input)
                .textFieldStyle(.plain)
                .font(.system(size: 22))
                .focused($inputFocused)

            Divider()

            Text("翻译结果将显示在这里")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
        }
        .padding(20)
        .frame(width: 640, height: 220)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .onAppear {
            inputFocused = true
        }
    }
}
