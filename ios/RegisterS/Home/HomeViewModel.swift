import SwiftUI
import ReplayKit
import AVFoundation
import Combine

@MainActor
final class HomeViewModel: ObservableObject {
    let broadcast = BroadcastController()
    let store = RecordingStore()
    let camera = CameraPiPController()
    @Published var picker: RPSystemBroadcastPickerView?
    @Published var micDenied = false
    @Published var cameraDenied = false
    @Published var freeSpaceAlert = false
    @Published var compressFile: RecordingFile?
    private var bag = Set<AnyCancellable>()

    init() {
        broadcast.onRecordingFinished = { [weak self] in self?.store.reload() }
        for o in [broadcast.objectWillChange.eraseToAnyPublisher(), store.objectWillChange.eraseToAnyPublisher(), camera.objectWillChange.eraseToAnyPublisher()] {
            o.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        }
        // While recording the camera floats right away; once it ends it goes back inline.
        broadcast.$isRecording.removeDuplicates().sink { [weak self] recording in
            if recording { self?.camera.showFloating() } else { self?.camera.hideFloating() }
        }.store(in: &bag)
        store.reload()
    }

    var isRecording: Bool { broadcast.isRecording }

    func toggleRecord() {
        if broadcast.isRecording { broadcast.stopRecording(); return }
        guard freeSpaceMB() > 500 else { freeSpaceAlert = true; return }
        guard let picker else { return }
        broadcast.startRecording(using: picker)
    }

    func setMic(_ on: Bool) {
        guard on else { broadcast.micEnabled = false; return }
        Task {
            if await broadcast.requestMicPermission() { broadcast.micEnabled = true }
            else { micDenied = true; broadcast.micEnabled = false }
        }
    }

    func setCamera(_ on: Bool) {
        guard on else { camera.stop(); return }
        Task {
            guard await AVCaptureDevice.requestAccess(for: .video) else { cameraDenied = true; return }
            do { try camera.start(); if broadcast.isRecording { camera.showFloating() } }
            catch { broadcast.lastError = error.localizedDescription }
        }
    }

    private func freeSpaceMB() -> Int {
        let v = try? AppGroup.recordingsURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return Int((v?.volumeAvailableCapacityForImportantUsage ?? .max) / 1_000_000)
    }
}
