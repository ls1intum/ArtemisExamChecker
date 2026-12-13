//
//  ContentView.swift
//  Artemis Exam Check
//
//  Created by Sven Andabaka on 16.01.23.
//

import SwiftUI
import Login

public struct ContentView: View {

    @State private var viewModel = ContentViewModel()
    @Environment(\.scenePhase)
    private var scenePhase

    public init() {}

    public var body: some View {
        Group {
            if viewModel.isLoggedIn {
                ExamListView()
            } else {
                LoginView()
            }
        }
        .task {
            await viewModel.observeLogin()
        }
        .sheet(isPresented: presentUpdateSheet) {
            UpdateRequiredView(updateRequirement: viewModel.updateRequirement) {
                viewModel.dismissRecommendation()
            }
            .interactiveDismissDisabled()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task {
                    await viewModel.checkForUpdate()
                }
            }
        }
    }

    private var presentUpdateSheet: Binding<Bool> {
        Binding(
            get: { viewModel.updateRequirement != .upToDate },
            set: { isPresented in
                if !isPresented {
                    viewModel.dismissRecommendation()
                }
            }
        )
    }
}
