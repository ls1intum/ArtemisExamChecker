//
//  UpdateRequiredView.swift
//  Artemis Exam Check
//

import SwiftUI

struct UpdateRequiredView: View {
    let updateRequirement: UpdateRequirement
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "app.badge.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 100, height: 100)
                .foregroundStyle(.blue)

            Text("Update Available")
                .font(.title.bold())

            Text("A new version of the Exam Checker is available. Please install it, otherwise exams may not be displayed correctly.")
                .multilineTextAlignment(.center)

            if case let .requiresUpdate(current, min) = updateRequirement {
                Text("Your version \(current) is no longer supported by this server. The oldest supported version is \(min).")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            if updateRequirement == .recommendsUpdate {
                Button("Not Now", action: dismiss)
            }
        }
        .padding(40)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
