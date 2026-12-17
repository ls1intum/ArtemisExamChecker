//
//  ExamView.swift
//  ArtemisExamCheckKit
//
//  Created by Anian Schleyer on 29.09.25.
//

import Common
import DesignLibrary
import SwiftUI

struct ExamView: View {
    @State var viewModel: ExamViewModel
    @State private var supervisionViewModel: ExamSupervisionViewModel

    @State private var unsavedUserAlert = false
    @State private var nextSelectedStudent: ExamUser?

    @Environment(\.scenePhase) private var scenePhase

    init(exam: Exam) {
        self._viewModel = State(initialValue: ExamViewModel(courseId: exam.course.id, examId: exam.id))
        self._supervisionViewModel = State(initialValue: ExamSupervisionViewModel(courseId: exam.course.id, examId: exam.id))
    }

    var widthPercentage: Double {
        if viewModel.useListStyle {
            0.5
        } else {
            0.6
        }
    }

    var body: some View {
        TabView {
            Tab("Attendance", systemImage: "checklist") {
                attendance
            }
            if supervisionViewModel.showsWorkflowTab {
                Tab("Workflow", systemImage: "list.number") {
                    WorkflowView()
                        .navigationTitle(title)
                        .toolbarTitleDisplayMode(.inline)
                }
            }
        }
        // With a single tab there is nothing to switch, so everyone who does not supervise the exam sees no tab bar.
        .toolbarVisibility(supervisionViewModel.showsWorkflowTab ? .automatic : .hidden, for: .tabBar)
        .task {
            await supervisionViewModel.load()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await supervisionViewModel.retryIfFailed()
            }
        }
    }

    private var attendance: some View {
        GeometryReader { proxy in
            NavigationSplitView(columnVisibility: .constant(.doubleColumn)) {
                DataStateView(data: $viewModel.exam) {
                    await viewModel.getExam()
                } content: { _ in
                    Group {
                        if let selectedRoom = viewModel.selectedRoom, !viewModel.useListStyle {
                            ExamRoomView(room: selectedRoom, viewModel: viewModel)
                        } else {
                            sidebar
                        }
                    }
                    .safeAreaInset(edge: .top) {
                        sidebarFilters
                    }
                }
                .toolbarVisibility(.hidden, for: .navigationBar)
                .navigationSplitViewColumnWidth(proxy.size.width * widthPercentage)
            } detail: {
                detail
                    .navigationBarTitleDisplayMode(.inline)
            }
            .animation(.default, value: viewModel.perfersRoomView)
        }
        .blur(radius: viewModel.showSignatureField ? 20 : 0)
        .animation(.default, value: viewModel.showSignatureField)
        .navigationTitle(title)
        .toolbarTitleDisplayMode(.inline)
    }

    private var title: String {
        let examTitle = viewModel.exam.value?.examTitle ?? ""
        let courseTitle = viewModel.exam.value?.courseTitle ?? ""
        return "\(examTitle) – \(courseTitle)"
    }
}

extension ExamView {
    @ViewBuilder var sidebarFilters: some View {
        VStack {
            HStack {
                lectureHallPicker

                Spacer()

                if viewModel.selectedRoom != nil {
                    Picker("View style", selection: $viewModel.perfersRoomView) {
                        Text("List View")
                            .tag(false)
                        Text("Room View")
                            .tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 200)
                }
            }

            if viewModel.useListStyle {
                HStack {
                    Button("Search", systemImage: "magnifyingglass.circle.fill") {
                        withAnimation {
                            viewModel.showSearch.toggle()
                        }
                    }
                    .labelStyle(.iconOnly)
                    .font(.title)
                    Spacer()
                    Text("Progress: \(viewModel.signedStudentsInSelectedRoom) / \(viewModel.totalStudentsInSelectedRoom)")
                    Spacer()
                    Picker("Sorting", selection: $viewModel.sortingDirection) {
                        Text("Bottom to Top")
                            .tag(Sorting.bottomToTop)
                        Text("Top to Bottom")
                            .tag(Sorting.topToBottom)
                    }
                    Spacer()
                    Toggle("Hide Checked-In Students: ", isOn: $viewModel.hideDoneStudents)
                        .frame(maxWidth: 210)
                }
                if viewModel.showSearch {
                    searchField
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
    }

    private var searchField: some View {
        HStack {
            TextField("Search", text: $viewModel.searchText)
                .textFieldStyle(.roundedBorder)
                .onDisappear {
                    viewModel.searchText = ""
                }
            Button("Close", systemImage: "xmark.circle.fill") {
                withAnimation {
                    viewModel.searchText = ""
                    viewModel.showSearch = false
                }
            }
            .labelStyle(.iconOnly)
            .foregroundStyle(.secondary)
            .font(.title)
        }
    }

    private var lectureHallPicker: some View {
        Menu {
            Picker("Room", selection: $viewModel.selectedLectureHall) {
                Text("All Rooms").tag("")
                if viewModel.examRooms.isEmpty {
                    ForEach(viewModel.lectureHalls, id: \.self) { lectureHall in
                        Text(lectureHall)
                            .tag(lectureHall)
                    }
                } else {
                    ForEach(viewModel.examRooms, id: \.roomNumber) { examRoom in
                        Button {
                        } label: {
                            Text(examRoom.name)
                            Text(examRoom.roomNumber)
                        }
                        .tag(examRoom.roomNumber)
                    }
                    // Rooms used, but without layout
                    ForEach(viewModel.lectureHalls.filter({ room in
                        !viewModel.examRooms.map(\.roomNumber).contains(room)
                    }), id: \.self) { lectureHall in
                        Text(lectureHall)
                            .tag(lectureHall)
                    }
                }
            }
        } label: {
            let name = viewModel.selectedRoom?.name ?? viewModel.selectedLectureHall
            HStack {
                Text(name.isEmpty ? "All rooms" : name)
                    .font(.title)
                Image(systemName: "chevron.up.chevron.down")
                    .fontWeight(.medium)
            }
            .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in
                max(200, width - 300)
            }
        }
    }
}
