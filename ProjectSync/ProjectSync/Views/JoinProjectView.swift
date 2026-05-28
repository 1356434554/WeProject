import SwiftUI

/// 加入项目视图
struct JoinProjectView: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var inputCode = ""
    @State private var searchState: SearchState = .idle
    @FocusState private var codeFocused: Bool

    enum SearchState: Equatable {
        case idle
        case searching
        case found(hostName: String)
        case notFound
        case error(String)
    }

    var body: some View {
        VStack(spacing: 16) {
            // Header
            Image(systemName: "person.badge.plus")
                .font(.system(size: 36))
                .foregroundStyle(.green)

            Text("加入项目")
                .font(.title3.weight(.semibold))

            // 项目码输入
            VStack(alignment: .leading, spacing: 4) {
                Text("项目码")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                codeInput
            }

            // 状态显示
            statusView

            // 按钮
            HStack {
                Button("取消") { dismiss() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("加入") { joinProject() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canJoin)
            }
        }
        .padding(24)
        .frame(width: 300)
        .onAppear {
            codeFocused = true
        }
    }

    private var canJoin: Bool {
        CodeGenerator.isValid(inputCode.uppercased())
    }

    // MARK: - Code Input

    private var codeInput: some View {
        HStack(spacing: 4) {
            ForEach(0..<6, id: \.self) { index in
                let char = index < inputCode.count
                    ? String(inputCode[inputCode.index(inputCode.startIndex, offsetBy: index)])
                    : ""

                Text(char.isEmpty ? " " : char)
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .frame(width: 36, height: 44)
                    .background(Color.primary.opacity(0.06))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(
                                index == inputCode.count && codeFocused
                                    ? Color.accentColor
                                    : Color.clear,
                                lineWidth: 2
                            )
                    )

                if index == 2 {
                    Text("-")
                        .font(.system(size: 20))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { codeFocused = true }
        .overlay {
            TextField("", text: $inputCode)
                .textFieldStyle(.plain)
                .font(.system(size: 1))
                .foregroundStyle(.clear)
                .focused($codeFocused)
                .onChange(of: inputCode) { _, newValue in
                    let filtered = String(newValue.uppercased().filter {
                        Constants.ProjectCode.charset.contains($0)
                    }.prefix(6))
                    if filtered != inputCode {
                        inputCode = filtered
                    }
                    // 输入完成后自动搜索
                    if inputCode.count == 6 {
                        searchProject()
                    } else {
                        searchState = .idle
                    }
                }
        }
    }

    // MARK: - Status View

    @ViewBuilder
    private var statusView: some View {
        switch searchState {
        case .idle:
            EmptyView()
        case .searching:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text("正在局域网内搜索...")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        case .found(let hostName):
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("已发现项目 (来自: \(hostName))")
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
            }
        case .notFound:
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.orange)
                    Text("未找到，请确认：")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("• 项目码是否正确")
                    Text("• 对方是否已创建该项目")
                }
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            }
        case .error(let msg):
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
                Text(msg)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Actions

    /// 从服务器搜索项目
    private func searchProject() {
        let code = inputCode.uppercased()
        guard CodeGenerator.isValid(code) else { return }

        searchState = .searching

        projectVM.searchForProject(code: code) { found, name in
            if found {
                searchState = .found(hostName: name)
            } else {
                searchState = .notFound
            }
        }
    }

    private func joinProject() {
        searchState = .searching
        projectVM.joinProject(code: inputCode.uppercased())

        Task {
            try? await Task.sleep(for: .seconds(1))
            dismiss()
        }
    }
}
