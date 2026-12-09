import Foundation
import AppKit
import AVFoundation
import Speech

/// Standalone real-time voice-to-text dictation engine using AVAudioEngine + Speech.framework.
/// Streams recognized text live into the last active text field (ChatGPT, Google Search, YouTube, etc.)
/// using common-prefix diffing + CGEvent Unicode keystrokes.
public final class DictationService: ObservableObject {
    public static let shared = DictationService()

    @Published public private(set) var isListening: Bool = false
    @Published public private(set) var transcribedText: String = ""
    @Published public private(set) var audioLevels: [CGFloat] = Array(repeating: 0.15, count: 11)

    private let audioEngine = AVAudioEngine()
    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var targetApp: NSRunningApplication?

    /// Tracks what has already been typed into the active text field for real-time diffing.
    private var lastTypedText: String = ""
    private var hasAccessibility: Bool = false
    private var didPromptAccessibilityThisSession: Bool = false

    private init() {
        self.speechRecognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    }

    public func toggleDictation(targetApp: NSRunningApplication? = nil) {
        if isListening {
            finishAndInsert()
        } else {
            startDictation(targetApp: targetApp)
        }
    }

    public func startDictation(targetApp: NSRunningApplication? = nil) {
        if let app = targetApp, app.bundleIdentifier != Bundle.main.bundleIdentifier {
            self.targetApp = app
        } else if let prev = LauncherWindowController.shared.previousFrontmostApp,
                  prev.bundleIdentifier != Bundle.main.bundleIdentifier {
            self.targetApp = prev
        } else if let front = NSWorkspace.shared.frontmostApplication,
                  front.bundleIdentifier != Bundle.main.bundleIdentifier {
            self.targetApp = front
        }

        // Check Accessibility without repeatedly popping up System Settings on every dictation
        let shouldPrompt = !didPromptAccessibilityThisSession
        didPromptAccessibilityThisSession = true
        self.hasAccessibility = WindowManagementService.checkAccessibility(prompt: shouldPrompt)

        requestPermissions { [weak self] granted, errorMsg in
            guard let self = self else { return }
            if !granted {
                HUDController.shared.show(message: errorMsg ?? "Microphone / Speech Permission Required", symbol: "mic.slash")
                return
            }
            self.beginRecording()
        }
    }

    private func requestPermissions(completion: @escaping (Bool, String?) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { micGranted in
            guard micGranted else {
                DispatchQueue.main.async {
                    completion(false, "Enable Microphone access for KeyCast in System Settings")
                }
                return
            }
            SFSpeechRecognizer.requestAuthorization { authStatus in
                DispatchQueue.main.async {
                    switch authStatus {
                    case .authorized:
                        completion(true, nil)
                    case .denied, .restricted:
                        completion(false, "Enable Speech Recognition for KeyCast in System Settings")
                    case .notDetermined:
                        completion(false, "Speech Recognition permission not granted")
                    @unknown default:
                        completion(false, "Speech Recognition unavailable")
                    }
                }
            }
        }
    }

    private func beginRecording() {
        stopEngineOnly()
        transcribedText = ""
        lastTypedText = ""
        audioLevels = Array(repeating: 0.15, count: 11)
        hasAccessibility = WindowManagementService.checkAccessibility(prompt: false)

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            HUDController.shared.show(message: "Speech Recognizer Unavailable", symbol: "exclamationmark.triangle")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if #available(macOS 13.0, *) {
            request.addsPunctuation = true
        }
        // Do NOT force requiresOnDeviceRecognition = true, as macOS stalls if the offline pack isn't downloaded
        self.recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0 && format.channelCount > 0 else {
            HUDController.shared.show(message: "No Microphone Input Available", symbol: "mic.slash")
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
            self?.updateMeter(from: buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            HUDController.shared.show(message: "Audio Engine Error", symbol: "mic.slash")
            return
        }

        isListening = true
        DictationBarController.shared.show()

        // Re-activate the target app so the cursor in ChatGPT / Google / YouTube stays focused
        if let app = targetApp {
            app.activate(options: [])
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self = self else { return }
            if let result = result {
                let text = result.bestTranscription.formattedString
                DispatchQueue.main.async {
                    self.transcribedText = text
                    if self.hasAccessibility && self.isListening {
                        self.streamDiffToActiveField(newText: text)
                    }
                }
            } else if let error = error as NSError?, self.isListening {
                // Only surface real recognition errors (ignore normal cancel code 216 / 1110)
                if error.code != 216 && error.code != 1110 && error.code != 203 {
                    DispatchQueue.main.async {
                        HUDController.shared.show(message: "Speech: \(error.localizedDescription)", symbol: "waveform")
                    }
                }
            }
        }
    }

    /// Computes common prefix with `lastTypedText`, deletes revised trailing chars, and types new chars live.
    private func streamDiffToActiveField(newText: String) {
        guard newText != lastTypedText else { return }

        let oldChars = Array(lastTypedText)
        let newChars = Array(newText)
        var common = 0
        while common < oldChars.count && common < newChars.count && oldChars[common] == newChars[common] {
            common += 1
        }

        let backspaces = oldChars.count - common
        let addition = String(newChars[common...])

        if backspaces > 0 {
            sendBackspaces(count: backspaces)
        }
        if !addition.isEmpty {
            typeUnicodeString(addition)
        }
        lastTypedText = newText
    }

    private func sendBackspaces(count: Int) {
        let src = CGEventSource(stateID: .hidSystemState)
        let deleteKey: CGKeyCode = 51
        for _ in 0..<count {
            let down = CGEvent(keyboardEventSource: src, virtualKey: deleteKey, keyDown: true)
            let up = CGEvent(keyboardEventSource: src, virtualKey: deleteKey, keyDown: false)
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
        }
    }

    private func typeUnicodeString(_ text: String) {
        let src = CGEventSource(stateID: .hidSystemState)
        // Post in small chunks (<= 16 UTF-16 code units per CGEvent) for reliable browser/Electron input
        let utf16 = Array(text.utf16)
        var idx = 0
        while idx < utf16.count {
            let end = min(utf16.count, idx + 16)
            var chunk = Array(utf16[idx..<end])
            if let down = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: true),
               let up = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: false) {
                down.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                up.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                down.post(tap: .cghidEventTap)
                up.post(tap: .cghidEventTap)
            }
            idx = end
        }
    }

    private func updateMeter(from buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData?[0] else { return }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return }

        var sum: Float = 0
        for i in 0..<frameLength {
            let s = channelData[i]
            sum += s * s
        }
        let rms = sqrt(sum / Float(frameLength))
        let normalized = min(1.0, max(0.08, CGFloat(rms * 14.0)))

        DispatchQueue.main.async {
            var next = self.audioLevels
            next.removeFirst()
            next.append(normalized)
            self.audioLevels = next
        }
    }

    public func cancel() {
        stopEngineOnly()
        // If we already streamed text into the field, remove it on Cancel
        if hasAccessibility && !lastTypedText.isEmpty {
            sendBackspaces(count: lastTypedText.count)
        }
        transcribedText = ""
        lastTypedText = ""
        isListening = false
        DictationBarController.shared.hide()
    }

    public func finishAndInsert() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self = self else { return }
            let finalText = self.transcribedText.trimmingCharacters(in: .whitespacesAndNewlines)

            if self.hasAccessibility && !finalText.isEmpty {
                self.streamDiffToActiveField(newText: finalText)
            }

            self.recognitionTask?.cancel()
            self.recognitionTask = nil
            self.recognitionRequest = nil
            self.isListening = false
            DictationBarController.shared.hide()

            if finalText.isEmpty {
                HUDController.shared.show(message: "No Speech Detected", symbol: "waveform")
            } else if !self.hasAccessibility {
                // Fallback if Accessibility permission was not granted
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(finalText, forType: .string)
                HUDController.shared.show(message: "Grant Accessibility for Live Typing (Copied)", symbol: "hand.raised")
            }
            self.lastTypedText = ""
        }
    }

    private func stopEngineOnly() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
    }
}
