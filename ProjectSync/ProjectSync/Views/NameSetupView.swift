import SwiftUI

/// 首次启动名字设置 — 必须填写才能继续
struct NameSetupView: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "person.circle")
                .font(.system(size: 48))
                .foregroundStyle(.blue)

            Text("欢迎使用 ProjectSync")
                .font(.title3.weight(.semibold))

            Text("请先设置你的名字，团队成员将通过名字识别你")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            TextField("输入你的名字（如：张三）", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit { saveName() }

            Button {
                saveName()
            } label: {
                Text("开始使用")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(canSave ? Color.accentColor : Color.gray)
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .disabled(!canSave)
        }
        .padding(24)
        .frame(width: 280)
        .onAppear { isFocused = true }
        .interactiveDismissDisabled() // 不允许拖拽关闭，必须填名字
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func saveName() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        projectVM.userDisplayName = trimmed
        dismiss()
    }
}
