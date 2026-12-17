//
//  ExamSupervision.swift
//  ArtemisExamCheckKit
//

import Foundation

/// The supervision context of an exam as sent by the Artemis server.
///
/// The server only sends it to the people who supervise the exam. Its fields are added with the agreed API contract
/// (Artemis #14916). The Workflow tab only needs to know that the context could be loaded.
struct ExamSupervisionContextDTO: Codable, Sendable, Equatable {}
