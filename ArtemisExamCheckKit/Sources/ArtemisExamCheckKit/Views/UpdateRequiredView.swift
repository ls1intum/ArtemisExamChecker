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

            Text(.updateAvailable)
                .font(.title.bold())

            Text(.updateAvailableMessage)
                .multilineTextAlignment(.center)

            if case let .requiresUpdate(current, min) = updateRequirement {
                Text(.versionNoLongerSupported(current, min))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            if updateRequirement == .recommendsUpdate {
                Button(.notNow, action: dismiss)
            }
        }
        .padding(40)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
