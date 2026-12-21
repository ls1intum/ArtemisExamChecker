//
//  WorkflowView.swift
//  ArtemisExamCheckKit
//

import SwiftUI

/// The conduction workflow of an exam. Only shown to supervisors, see `ExamSupervisionViewModel`.
struct WorkflowView: View {
    var body: some View {
        ContentUnavailableView(
            "Workflow",
            systemImage: "list.number",
            description: Text("The conduction workflow of this exam will appear here.")
        )
    }
}

#Preview {
    WorkflowView()
}
