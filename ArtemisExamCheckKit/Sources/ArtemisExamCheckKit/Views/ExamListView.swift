//
//  ExamOverviewList.swift
//  Artemis Exam Check
//
//  Created by Sven Andabaka on 16.01.23.
//

import Account
import Common
import DesignLibrary
import SwiftUI

struct ExamListView: View {

    @State private var viewModel = ExamListViewModel()

    var body: some View {
        NavigationStack {
            DataStateView(data: $viewModel.exams) {
                await viewModel.getExams()
            } content: { exams in
                if exams.isEmpty {
                    ContentUnavailableView {
                        Label(.noExams, systemImage: "graduationcap")
                    } description: {
                        Text(.noActiveExams)
                    } actions: {
                        Button(.refresh) {
                            Task {
                                await viewModel.getExams()
                            }
                        }
                    }
                } else {
                    list(exams: exams)
                }
            }
            .navigationDestination(for: Exam.self) { exam in
                ExamView(exam: exam)
            }
            .navigationTitle(.exams)
            .toolbarBackground(Color.blue, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .accountMenu(error: $viewModel.error)
            .safeAreaInset(edge: .bottom, alignment: .center) {
                if #unavailable(iOS 26.0) {
                    ArtemisHintBox(text: String(localized: .iOS18Hint), hintType: .info)
                        .containerRelativeFrame(.horizontal) { width, _ in
                            width * 0.5
                        }
                        .padding()
                }
            }
        }
    }
}

private extension ExamListView {
    func label(for examMode: ExamMode?) -> LocalizedStringResource {
        switch examMode {
        case .practice, .practiceSupervisedSession:
            .practiceExam
        case .real, .unknown, nil:
            .exam
        }
    }

    func color(for examMode: ExamMode?) -> Color {
        switch examMode {
        case .practice, .practiceSupervisedSession:
            .blue
        case .real, .unknown, nil:
            .green
        }
    }

    func list(exams: [Exam]) -> some View {
        List(exams) { exam in
            NavigationLink(value: exam) {
                VStack(alignment: .leading) {
                    HStack(spacing: 16) {
                        Text(.courseTitlePrefix(exam.course.title))
                            .font(.subheadline)
                            .bold()
                        Text(exam.title)
                            .font(.headline)
                            .bold()
                    }
                    HStack(spacing: 16) {
                        Text(label(for: exam.examMode))
                            .padding(.vertical, 2)
                            .padding(.horizontal, 4)
                            .background(color(for: exam.examMode))
                            .foregroundColor(.white)
                            .cornerRadius(4)
                        HStack(spacing: 0) {
                            Text(exam.startDate, formatter: DateFormatter.shortDateAndTime)
                            Text(.dateRangeSeparator)
                            Text(exam.endDate, formatter: DateFormatter.shortDateAndTime)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .refreshable {
            await viewModel.getExams(showLoadingIndicator: false)
        }
    }
}
