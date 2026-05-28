import SwiftUI

/// 需求列表视图 - 按状态分组显示
struct RequirementListView: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @State private var showAddRequirement = false
    @State private var expandedSections: Set<RequirementStatus> = Set(RequirementStatus.allCases)

    var body: some View {
        VStack(spacing: 0) {
            // 筛选栏
            filterBar

            // 列表
            ScrollView {
                LazyVStack(spacing: 0) {
                    if projectVM.requirementsByStatus.isEmpty {
                        emptyState
                    } else {
                        ForEach(projectVM.requirementsByStatus, id: \.status) { group in
                            sectionView(status: group.status, items: group.items)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .padding(.bottom, 60)
            }
        }
        .overlay(alignment: .bottom) {
            addButton
        }
        .sheet(isPresented: $showAddRequirement) {
            AddRequirementSheet()
                .environmentObject(projectVM)
        }
    }

    // MARK: - Filter Bar

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                // 状态筛选
                FilterChip(
                    label: projectVM.statusFilter?.label ?? "状态",
                    isActive: projectVM.statusFilter != nil
                ) {
                    projectVM.statusFilter = nil
                }
                .contextMenu {
                    ForEach(RequirementStatus.allCases, id: \.self) { status in
                        Button(status.label) {
                            projectVM.statusFilter = status
                        }
                    }
                    Divider()
                    Button("清除筛选") { projectVM.statusFilter = nil }
                }

                // 负责人筛选
                FilterChip(
                    label: projectVM.assigneeFilter ?? "负责人",
                    isActive: projectVM.assigneeFilter != nil
                ) {
                    projectVM.assigneeFilter = nil
                }
                .contextMenu {
                    ForEach(projectVM.allAssignees, id: \.self) { assignee in
                        Button(assignee) {
                            projectVM.assigneeFilter = assignee
                        }
                    }
                    Divider()
                    Button("清除筛选") { projectVM.assigneeFilter = nil }
                }

                // 优先级筛选
                FilterChip(
                    label: projectVM.priorityFilter?.label ?? "优先级",
                    isActive: projectVM.priorityFilter != nil
                ) {
                    projectVM.priorityFilter = nil
                }
                .contextMenu {
                    ForEach(Priority.allCases, id: \.self) { p in
                        Button(p.label) { projectVM.priorityFilter = p }
                    }
                    Divider()
                    Button("清除筛选") { projectVM.priorityFilter = nil }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    // MARK: - Section View

    private func sectionView(status: RequirementStatus, items: [Requirement]) -> some View {
        VStack(spacing: 0) {
            // Section Header
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if expandedSections.contains(status) {
                        expandedSections.remove(status)
                    } else {
                        expandedSections.insert(status)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: expandedSections.contains(status) ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)

                    Circle()
                        .fill(status.color)
                        .frame(width: 8, height: 8)

                    Text(status.label)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)

                    Text("\(items.count)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.06))
                        .cornerRadius(4)

                    Spacer()
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 4)
            }
            .buttonStyle(.plain)

            // Items
            if expandedSections.contains(status) {
                ForEach(items) { requirement in
                    RequirementRowView(requirement: requirement)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer().frame(height: 40)
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text(projectVM.statusFilter != nil || projectVM.assigneeFilter != nil
                 ? "没有匹配的需求"
                 : "还没有需求")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Add Button

    private var addButton: some View {
        Button {
            showAddRequirement = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus.circle.fill")
                Text("添加需求")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.accentColor)
            .cornerRadius(20)
        }
        .buttonStyle(.plain)
        .padding(.bottom, 12)
    }
}

// MARK: - Filter Chip

struct FilterChip: View {
    let label: String
    let isActive: Bool
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11))
            if isActive {
                Button {
                    onClear()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(isActive ? Color.accentColor : .secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(isActive ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.05))
        .cornerRadius(12)
    }
}

// MARK: - Add Requirement Sheet

struct AddRequirementSheet: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var description = ""
    @State private var selectedAssignees: Set<String> = []
    @State private var customAssignee = ""
    @State private var priority: Priority = .p2
    @State private var selectedMilestone: UUID? = nil
    @State private var showCustomInput = false

    /// 团队成员列表
    private var teamMembers: [String] {
        var members = projectVM.allAssignees
        if let myName = UserDefaults.standard.string(forKey: "userDisplayName"),
           !myName.isEmpty, !members.contains(myName) {
            members.insert(myName, at: 0)
        }
        return members
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("新建需求")
                .font(.headline)

            TextField("需求标题", text: $title)
                .textFieldStyle(.roundedBorder)

            TextField("描述 (可选)", text: $description, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3...5)

            // 负责人多选
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("负责人")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    if !selectedAssignees.isEmpty {
                        Text("(\(selectedAssignees.count)人)")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.accentColor)
                    }
                }

                // 已选择的人显示为标签
                if !selectedAssignees.isEmpty {
                    FlowLayout(spacing: 4) {
                        ForEach(Array(selectedAssignees).sorted(), id: \.self) { name in
                            HStack(spacing: 3) {
                                Text(name)
                                    .font(.system(size: 11))
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .foregroundStyle(.white)
                            .background(Color.accentColor)
                            .cornerRadius(10)
                            .onTapGesture {
                                selectedAssignees.remove(name)
                            }
                        }
                    }
                }

                // 团队成员选择（可多选）
                if !showCustomInput {
                    FlowLayout(spacing: 6) {
                        ForEach(teamMembers, id: \.self) { member in
                            memberChip(name: member, isSelected: selectedAssignees.contains(member))
                        }
                        Button {
                            showCustomInput = true
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "plus")
                                    .font(.system(size: 9))
                                Text("其他")
                                    .font(.system(size: 11))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.06))
                            .cornerRadius(12)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    HStack {
                        TextField("输入名字后回车添加", text: $customAssignee)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                let name = customAssignee.trimmingCharacters(in: .whitespaces)
                                if !name.isEmpty {
                                    selectedAssignees.insert(name)
                                    customAssignee = ""
                                }
                            }
                        Button("完成") {
                            let name = customAssignee.trimmingCharacters(in: .whitespaces)
                            if !name.isEmpty { selectedAssignees.insert(name) }
                            customAssignee = ""
                            showCustomInput = false
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }

            HStack {
                Text("优先级")
                    .font(.system(size: 13))
                Spacer()
                Picker("", selection: $priority) {
                    ForEach(Priority.allCases, id: \.self) { p in
                        Text(p.label).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 160)
            }

            if !projectVM.milestones.isEmpty {
                Picker("关联里程碑", selection: $selectedMilestone) {
                    Text("无").tag(nil as UUID?)
                    ForEach(projectVM.milestones) { m in
                        Text(m.title).tag(m.id as UUID?)
                    }
                }
            }

            HStack {
                Button("取消") { dismiss() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("创建") {
                    projectVM.addRequirement(
                        title: title,
                        description: description,
                        assignees: Array(selectedAssignees),
                        priority: priority,
                        milestoneId: selectedMilestone
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 320)
        .onAppear {
            if let myName = UserDefaults.standard.string(forKey: "userDisplayName"), !myName.isEmpty {
                selectedAssignees.insert(myName)
            }
        }
    }

    // MARK: - Member Chip (多选模式)

    private func memberChip(name: String, isSelected: Bool) -> some View {
        Button {
            if isSelected {
                selectedAssignees.remove(name)
            } else {
                selectedAssignees.insert(name)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "person.fill")
                    .font(.system(size: 9))
                Text(name)
                    .font(.system(size: 11))
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .foregroundStyle(isSelected ? .white : .primary)
            .background(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Flow Layout (简易版)

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y), proposal: .unspecified)
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxX = max(maxX, x)
        }

        return (CGSize(width: maxX, height: y + rowHeight), positions)
    }
}
