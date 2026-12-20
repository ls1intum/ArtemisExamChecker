//
//  ExamDetailsView.swift
//  ArtemisExamCheckKit
//
//  Created by Anian Schleyer on 22.10.25.
//

import Common
import DesignLibrary
import SwiftUI

struct ExamDetailsView: View {
    @Bindable var viewModel: ExamViewModel

    var body: some View {
        List {
            Section(.progressInSelectedRooms) {
                rowCounter(number: viewModel.totalStudentsInSelectedRoom,
                           label: .studentsAssigned)
                rowCounter(number: viewModel.signedStudentsInSelectedRoom,
                           label: .signaturesCollected)
                rowCounter(number: viewModel.checkedInStudentsInSelectedRoom,
                           label: .correctCheckIns)
                rowCounter(number: viewModel.signedStudentsInSelectedRoom - viewModel.checkedInStudentsInSelectedRoom,
                           label: .checkInsWithIncorrectDetails)
            }

            if !images.isEmpty {
                Section {
                    ShareLink(String(localized: .exportSignatures), items: images)
                }
            }

            Section(.tips) {
                HintsView(isListView: viewModel.useListStyle)
            }
        }
        .refreshable {
            await viewModel.getExam(showLoadingIndicator: false)
        }
        .navigationTitle(viewModel.exam.value?.examTitle ?? "")
        .toolbarTitleDisplayMode(.inline)
        .sheet(item: $viewModel.selectedSearch) { search in
            SearchStudentView(viewModel: viewModel, search: search)
        }
    }

    var images: [URL] {
        guard let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return []
        }

        return viewModel.exam.value?.examUsersWithExamRoomAndSeat.compactMap { examUser in
            // format for name <examId>-<examUserId>-<examUserName>-<registrationNumber>.png
            let imageName = "\(viewModel.examId)-\(examUser.id)-\(examUser.displayName)-\(examUser.registrationNumber ?? "missing").png"
            let fileURL = documentsDirectory
                .appendingPathComponent("ExamAttendaceChecker")
                .appendingPathComponent(imageName)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                return fileURL
            }
            return nil
        } ?? []
    }

    func rowCounter(number: Int, label: LocalizedStringResource) -> some View {
        HStack {
            Text(verbatim: "\(number)")
                .bold()
                .frame(minWidth: .xl)
                // The end-to-end tests read the counters by the key of their label.
                .accessibilityIdentifier("counter-\(label.key)")
            Text(label)
        }
    }
}

private struct HintsView: View {
    let isListView: Bool

    var body: some View {
        if !isListView {
            hintRow(title: .legend) {
                Group {
                    let circle = Text(Image(systemName: "circle.fill"))
                    legendRow(circle.foregroundStyle(.green), .legendCompleteCheckIn)
                    legendRow(circle.foregroundStyle(.orange), .legendIncompleteCheckIn)
                    legendRow(circle.foregroundStyle(.blue), .legendOccupiedSeat)
                    legendRow(circle.foregroundStyle(.gray), .legendEmptySeat)
                }
            }
        }
        hintRow(title: .correctCheckIns) {
            Text(.correctCheckInsHint)
        }
        hintRow(title: .checkInsWithIncorrectDetails) {
            Text(.incorrectCheckInsHint)
        }
        if isListView {
            hintRow(title: .movingStudentsTitle) {
                Text(.movingStudentsListHint)
            }
        } else {
            hintRow(title: .movingStudentsTitle) {
                Text(.movingStudentsRoomHint)
            }
        }
    }

    func legendRow(_ circle: Text, _ description: LocalizedStringResource) -> some View {
        // The symbol and the description stay in one Text, so a long description wraps below the symbol like before.
        Text("\(circle) \(Text(description))")
    }

    func hintRow<T: View>(title: LocalizedStringResource, body: () -> T) -> some View {
        VStack(alignment: .leading) {
            Text(title)
                .bold()
            body()
                .padding(.leading)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
