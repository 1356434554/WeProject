import SwiftUI

/// 时间线视图 - 显示里程碑进度
struct TimelineView: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @State private var showAddMilestone = false
    @State private var newMilestoneTitle = ""
    @State private var newMilestoneDate = Date()
    @State private var newReminderDays: Set<Int> = [3, 2, 1]
    @State private var newReminderTime = Date()

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // 进度概览
                progressHeader

                // 时间线
                if projectVM.milestones.isEmpty {
                    emptyState
                } else {
                    timelineContent
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
        }
        .overlay(alignment: .bottom) {
            addButton
        }
        .sheet(isPresented: $showAddMilestone) {
            addMilestoneSheet
        }
    }

    // MARK: - Progress Header

    private var progressHeader: some View {
        VStack(spacing: 8) {
            HStack {
                Text("版本进度")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(projectVM.overallProgress * 100))%")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.primary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.primary.opacity(0.08))
                        .frame(height: 6)

                    RoundedRectangle(cornerRadius: 3)
                        .fill(
                            LinearGradient(
                                colors: [.blue, .green],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * projectVM.overallProgress, height: 6)
                        .animation(.easeInOut(duration: 0.5), value: projectVM.overallProgress)
                }
            }
            .frame(height: 6)
        }
        .padding(.bottom, 16)
    }

    // MARK: - Timeline Content

    private var timelineContent: some View {
        VStack(spacing: 0) {
            ForEach(Array(projectVM.milestones.enumerated()), id: \.element.id) { index, milestone in
                MilestoneNodeView(
                    milestone: milestone,
                    isLast: index == projectVM.milestones.count - 1
                ) { newStatus in
                    projectVM.updateMilestoneStatus(milestone.id, status: newStatus)
                }
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer().frame(height: 40)
            Image(systemName: "flag.2.crossed")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text("添加你的第一个里程碑")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Add Button

    private var addButton: some View {
        Button {
            showAddMilestone = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus.circle.fill")
                Text("添加里程碑")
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

    // MARK: - Add Milestone Sheet

    private var addMilestoneSheet: some View {
        VStack(spacing: 14) {
            Text("新建里程碑")
                .font(.headline)

            TextField("里程碑名称", text: $newMilestoneTitle)
                .textFieldStyle(.roundedBorder)

            DatePicker("截止日期", selection: $newMilestoneDate, displayedComponents: .date)

            // 提醒设置
            VStack(alignment: .leading, spacing: 8) {
                Text("提前提醒")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    ForEach([1, 2, 3, 5, 7], id: \.self) { day in
                        Toggle(isOn: Binding(
                            get: { newReminderDays.contains(day) },
                            set: { isOn in
                                if isOn { newReminderDays.insert(day) }
                                else { newReminderDays.remove(day) }
                            }
                        )) {
                            Text("\(day)天")
                                .font(.system(size: 11))
                        }
                        .toggleStyle(.button)
                        .controlSize(.small)
                    }
                }

                DatePicker("每天提醒时间", selection: $newReminderTime, displayedComponents: .hourAndMinute)
                    .font(.system(size: 12))
            }
            .padding(.vertical, 4)

            HStack {
                Button("取消") { showAddMilestone = false }
                    .buttonStyle(.bordered)
                Spacer()
                Button("创建") {
                    let calendar = Calendar.current
                    let hour = calendar.component(.hour, from: newReminderTime)
                    let minute = calendar.component(.minute, from: newReminderTime)
                    let timeStr = String(format: "%02d:%02d", hour, minute)

                    projectVM.addMilestone(
                        title: newMilestoneTitle,
                        targetDate: newMilestoneDate,
                        reminderDays: Array(newReminderDays).sorted(by: >),
                        reminderTime: timeStr
                    )
                    newMilestoneTitle = ""
                    newMilestoneDate = Date()
                    newReminderDays = [3, 2, 1]
                    showAddMilestone = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(newMilestoneTitle.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 300)
        .onAppear {
            // 默认提醒时间 16:00
            var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
            components.hour = 16
            components.minute = 0
            newReminderTime = Calendar.current.date(from: components) ?? Date()
        }
    }
}

// MARK: - Milestone Node View

struct MilestoneNodeView: View {
    let milestone: Milestone
    let isLast: Bool
    let onStatusChange: (MilestoneStatus) -> Void

    @EnvironmentObject var projectVM: ProjectViewModel
    @State private var isHovered = false
    @State private var isEditingTitle = false
    @State private var isEditingDate = false
    @State private var editTitle: String = ""
    @State private var editDate: Date = Date()

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // 时间线节点和连线
            VStack(spacing: 0) {
                Image(systemName: milestone.status.icon)
                    .font(.system(size: 14))
                    .foregroundStyle(milestone.status.color)
                    .frame(width: 20, height: 20)

                if !isLast {
                    Rectangle()
                        .fill(Color.primary.opacity(0.15))
                        .frame(width: 1.5)
                        .frame(minHeight: 40)
                }
            }

            // 内容
            VStack(alignment: .leading, spacing: 4) {
                // 标题（双击编辑）
                if isEditingTitle {
                    TextField("里程碑名称", text: $editTitle, onCommit: {
                        if !editTitle.isEmpty {
                            projectVM.updateMilestoneTitle(milestone.id, title: editTitle)
                        }
                        isEditingTitle = false
                    })
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, weight: .medium))
                } else {
                    Text(milestone.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .onTapGesture(count: 2) {
                            editTitle = milestone.title
                            isEditingTitle = true
                        }
                }

                HStack(spacing: 8) {
                    // 日期（双击编辑）
                    if isEditingDate {
                        DatePicker("", selection: $editDate, displayedComponents: .date)
                            .labelsHidden()
                            .datePickerStyle(.field)
                            .frame(width: 100)
                            .onChange(of: editDate) { _, newDate in
                                projectVM.updateMilestoneDate(milestone.id, date: newDate)
                                isEditingDate = false
                            }
                    } else {
                        HStack(spacing: 3) {
                            Image(systemName: "calendar")
                                .font(.system(size: 9))
                            Text(milestone.targetDate.formatted(.dateTime.month().day()))
                                .font(.system(size: 11))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(isHovered ? Color.accentColor.opacity(0.08) : Color.clear)
                        .cornerRadius(4)
                        .onTapGesture(count: 2) {
                            editDate = milestone.targetDate
                            isEditingDate = true
                        }
                        .help("双击修改日期")
                    }

                    // 状态标签
                    Text(milestone.status.label)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(milestone.status.color)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(milestone.status.color.opacity(0.12))
                        .cornerRadius(4)
                }

                // Hover 时显示状态切换按钮
                if isHovered {
                    HStack(spacing: 6) {
                        ForEach(MilestoneStatus.allCases, id: \.self) { status in
                            if status != milestone.status {
                                Button(status.label) {
                                    onStatusChange(status)
                                }
                                .font(.system(size: 10))
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.vertical, 4)
            .padding(.bottom, isLast ? 0 : 8)

            Spacer()
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(Color.primary.opacity(isHovered ? 0.04 : 0))
        .cornerRadius(6)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.2)) {
                isHovered = hovering
            }
        }
    }
}
