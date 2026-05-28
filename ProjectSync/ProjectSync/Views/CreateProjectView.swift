import SwiftUI
import AppKit

/// 创建项目视图
struct CreateProjectView: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var projectName = ""
    @State private var generatedCode: String? = nil

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "plus.rectangle.on.folder")
                .font(.system(size: 36))
                .foregroundStyle(.blue)

            Text("创建新项目")
                .font(.title3.weight(.semibold))

            if let code = generatedCode {
                codeDisplayView(code: code)
            } else {
                inputView
            }
        }
        .padding(24)
        .frame(width: 300)
    }

    private var inputView: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("项目名称")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("如：v2.1 迭代", text: $projectName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { createProject() }
            }

            Text("创建后会生成一个项目码，团队成员通过输入项目码加入协作")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack {
                Button("取消") { dismiss() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("创建") { createProject() }
                    .buttonStyle(.borderedProminent)
                    .disabled(projectName.isEmpty)
            }
        }
    }

    private func codeDisplayView(code: String) -> some View {
        VStack(spacing: 16) {
            Text("分享项目码给团队成员")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            Text(CodeGenerator.formatted(code))
                .font(.system(size: 32, weight: .bold, design: .monospaced))
                .foregroundStyle(.primary)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color.accentColor.opacity(0.08))
                .cornerRadius(12)
                .onTapGesture {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                }

            Text("点击可复制")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)

            Button("完成") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
    }

    private func createProject() {
        guard !projectName.isEmpty else { return }
        projectVM.createProject(name: projectName)
        generatedCode = projectVM.currentProject?.code
    }
}
