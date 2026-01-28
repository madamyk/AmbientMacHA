import Foundation

final class EngineController {
    private var process: Process?
    private var stdinPipe: Pipe?
    private var stdoutPipe: Pipe?
    private var debounceTimer: Timer?
    private var outputBuffer = ""
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    var isRunning: Bool {
        process?.isRunning == true
    }

    var onStatus: ((EngineStatus) -> Void)?
    var onStopped: (() -> Void)?
    var onWarning: ((String) -> Void)?

    func start(with config: EngineConfig) {
        guard !isRunning else { return }

        guard let paths = resolveEnginePaths() else {
            onWarning?("Engine not found. Set the Xcode scheme working directory to the repo root or set AMBIENTMAC_ROOT to the repo path.")
            return
        }
        let pythonPath = paths.python
        let scriptPath = paths.script

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: pythonPath)

        let token = KeychainHelper.loadToken() ?? ""
        let hasHAConfig = !config.haURL.isEmpty && !config.entityId.isEmpty
        let canSendHA = config.sendHA && hasHAConfig && !token.isEmpty
        if config.sendHA && !canSendHA {
            onWarning?("Send to Home Assistant is enabled but URL/entity/token is missing. Starting in preview-only mode.")
        }

        proc.arguments = [
            scriptPath,
            "--display", "\(config.displayIndex)",
            "--fps", String(format: "%.2f", config.fps),
            "--mode", config.mode,
            "--edge", String(format: "%.3f", config.edgeThickness),
            "--smoothing", String(format: "%.3f", config.smoothing),
            "--transition", String(format: "%.2f", config.transition),
            "--ha-url", config.haURL,
            "--entity-id", config.entityId,
        ] + (canSendHA ? ["--send-ha"] : [])

        var env = ProcessInfo.processInfo.environment
        if !token.isEmpty { env["HA_TOKEN"] = token }
        proc.environment = env

        let stdin = Pipe()
        let stdout = Pipe()
        proc.standardInput = stdin
        proc.standardOutput = stdout
        proc.standardError = stdout

        proc.terminationHandler = { [weak self] p in
            DispatchQueue.main.async {
                let code = p.terminationStatus
                if code != 0 {
                    self?.onWarning?("Engine exited with code \(code). Check permissions and HA connectivity.")
                }
                self?.onStopped?()
            }
        }

        do {
            try proc.run()
        } catch {
            onWarning?("Failed to start engine: \(error.localizedDescription)")
            return
        }

        process = proc
        stdinPipe = stdin
        stdoutPipe = stdout
        readOutput()
    }

    func stop() {
        guard isRunning else { return }
        send(message: ["type": "stop"])
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            if self?.isRunning == true {
                self?.process?.terminate()
            }
        }
    }

    func sendConfig(_ config: EngineConfig) {
        debounceTimer?.invalidate()
        debounceTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { [weak self] _ in
            self?.send(message: [
                "type": "set",
                "config": [
                    "mode": config.mode,
                    "display_index": config.displayIndex,
                    "fps": config.fps,
                    "edge_thickness": config.edgeThickness,
                    "smoothing": config.smoothing,
                    "transition": config.transition,
                    "send_ha": config.sendHA,
                    "ha_url": config.haURL,
                    "entity_id": config.entityId,
                ]
            ])
        }
    }

    private func send(message: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message, options: []),
              var line = String(data: data, encoding: .utf8) else { return }
        line.append("\n")
        if let dataLine = line.data(using: .utf8) {
            stdinPipe?.fileHandleForWriting.write(dataLine)
        }
    }

    private func readOutput() {
        guard let handle = stdoutPipe?.fileHandleForReading else { return }
        handle.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard !data.isEmpty else { return }
            guard let text = String(data: data, encoding: .utf8) else { return }
            guard let self = self else { return }
            self.outputBuffer.append(text)
            let parts = self.outputBuffer.split(separator: "\n", omittingEmptySubsequences: false)
            self.outputBuffer = parts.last.map(String.init) ?? ""
            for part in parts.dropLast() {
                let line = String(part)
                if line.isEmpty { continue }
                if let status = self.decodeStatus(line) {
                    DispatchQueue.main.async {
                        self.onStatus?(status)
                    }
                }
            }
        }
    }

    private func resolveEnginePaths() -> (python: String, script: String)? {
        let fm = FileManager.default
        var roots: [URL] = []

        if let customRoot = ProcessInfo.processInfo.environment["AMBIENTMAC_ROOT"] {
            roots.append(URL(fileURLWithPath: customRoot))
        }
        if let srcRoot = ProcessInfo.processInfo.environment["SRCROOT"] {
            roots.append(URL(fileURLWithPath: srcRoot))
        }

        roots.append(URL(fileURLWithPath: fm.currentDirectoryPath))
        roots.append(Bundle.main.bundleURL.deletingLastPathComponent())
        roots.append(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Projects/AmbientMac"))

        for root in roots {
            var dir = root
            for _ in 0..<8 {
                let script = dir.appendingPathComponent("engine/ambient_engine.py").path
                let python = dir.appendingPathComponent("engine/venv/bin/python").path
                if fm.fileExists(atPath: script) && fm.fileExists(atPath: python) {
                    return (python, script)
                }
                dir.deleteLastPathComponent()
            }
        }
        return nil
    }

    private func decodeStatus(_ line: String) -> EngineStatus? {
        guard let data = line.data(using: .utf8) else { return nil }
        if let status = try? decoder.decode(EngineStatus.self, from: data) {
            if status.type == "warn", let message = status.message {
                onWarning?(message)
            }
            return status
        }
        return nil
    }
}
