import AppKit
import AVFoundation
import Darwin
import Foundation

let appName = "Android Emulator"
let avdName = "Android_Emulator"
let fileManager = FileManager.default
let resources = Bundle.main.resourceURL!
let sdkURL = resources.appendingPathComponent("sdk", isDirectory: true)
let emulatorDirectory = sdkURL.appendingPathComponent("emulator", isDirectory: true)
let emulatorURL = emulatorDirectory.appendingPathComponent("emulator")
let adbDirectory = sdkURL.appendingPathComponent("platform-tools", isDirectory: true)
let seedConfigURL = resources.appendingPathComponent("seed/\(avdName).avd/config.ini")

func showError(_ title: String, _ detail: String) -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.activate(ignoringOtherApps: true)

    let alert = NSAlert()
    alert.alertStyle = .critical
    alert.messageText = title
    alert.informativeText = detail
    alert.addButton(withTitle: "OK")
    alert.runModal()
    exit(1)
}

struct HostCamera {
    let name: String
    let identifier: String
}

struct PerformanceProfile {
    let cores: Int
    let memoryMB: Int
}

// Use most of a larger Mac's cores and memory without starving the host. The
// 8-core / 6 GB profile was measurably faster for launching apps in the
// benchmark; smaller Macs fall back to a lighter, safer allocation.
func selectedPerformanceProfile() -> PerformanceProfile {
    let cores = ProcessInfo.processInfo.activeProcessorCount
    let memoryGB = ProcessInfo.processInfo.physicalMemory / 1_073_741_824
    if cores >= 8 && memoryGB >= 16 {
        return PerformanceProfile(cores: 8, memoryMB: 6144)
    }
    if cores >= 4 && memoryGB >= 8 {
        return PerformanceProfile(cores: 4, memoryMB: 4096)
    }
    return PerformanceProfile(cores: max(2, min(cores, 4)), memoryMB: 3072)
}

// Use the Mac's built-in webcam rather than a Continuity or virtual camera.
// The AVFoundation unique ID also lets us match this device in the emulator's
// -webcam-list output, whose webcamN labels can change with the camera order.
func builtInHostCamera() -> HostCamera? {
    let session = AVCaptureDevice.DiscoverySession(
        deviceTypes: [.builtInWideAngleCamera],
        mediaType: .video,
        position: .unspecified
    )
    guard let device = session.devices.first(where: { $0.isConnected }) ?? session.devices.first else {
        return nil
    }
    return HostCamera(name: device.localizedName, identifier: device.uniqueID)
}

// The emulator's -camera-* flags require webcamN labels even though its own
// -webcam-list output also advertises the AVFoundation UUID. Resolve the
// built-in camera to its current label on every launch so the label remains
// correct if other cameras are connected or disconnected.
func resolveWebcamLabel(for camera: HostCamera) -> String? {
    let process = Process()
    process.executableURL = emulatorURL
    process.arguments = ["-webcam-list"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do {
        try process.run()
    } catch {
        return nil
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    let output = String(decoding: data, as: UTF8.self)
    for line in output.components(separatedBy: .newlines)
        where line.contains(camera.identifier) || line.contains(camera.name) {
        guard let labelStart = line.range(of: "label as '")?.upperBound,
              let labelEnd = line[labelStart...].firstIndex(of: "'") else {
            continue
        }
        let label = String(line[labelStart..<labelEnd])
        if label.hasPrefix("webcam") {
            return label
        }
    }
    return nil
}

func activateForAlert() {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.activate(ignoringOtherApps: true)
}

func showCameraAccessBlocked(_ camera: HostCamera) -> Never {
    activateForAlert()
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = "Camera access is turned off"
    alert.informativeText = """
    Android Emulator is set to always use “\(camera.name)” for its front and back cameras, but macOS has blocked camera access for this app.

    Open System Settings → Privacy & Security → Camera, turn on Android Emulator, then launch the app again.
    """
    alert.addButton(withTitle: "Open Camera Settings")
    alert.addButton(withTitle: "Quit")
    if alert.runModal() == .alertFirstButtonReturn,
       let settingsURL = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Camera") {
        NSWorkspace.shared.open(settingsURL)
    }
    exit(1)
}

func ensureCameraAccess(_ camera: HostCamera) {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
        return
    case .notDetermined:
        // Ask macOS to show its standard camera-consent prompt before handing
        // the process over to the emulator. A grant is remembered by macOS.
        activateForAlert()
        let semaphore = DispatchSemaphore(value: 0)
        let result = UnsafeMutablePointer<Bool>.allocate(capacity: 1)
        result.initialize(to: false)
        AVCaptureDevice.requestAccess(for: .video) { granted in
            result.pointee = granted
            semaphore.signal()
        }
        semaphore.wait()
        let granted = result.pointee
        result.deinitialize(count: 1)
        result.deallocate()
        if !granted {
            showCameraAccessBlocked(camera)
        }
    case .denied, .restricted:
        showCameraAccessBlocked(camera)
    @unknown default:
        showCameraAccessBlocked(camera)
    }
}

func applyCameraConfig(at url: URL, identifier: String) throws {
    var lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: .newlines)
    for key in ["hw.camera.back", "hw.camera.front"] {
        if let index = lines.firstIndex(where: { $0.hasPrefix("\(key)=") }) {
            lines[index] = "\(key)=\(identifier)"
        } else {
            lines.append("\(key)=\(identifier)")
        }
    }
    try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
}

func applyPerformanceConfig(at url: URL, profile: PerformanceProfile) throws {
    var lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: .newlines)
    let values = [
        "hw.cpu.ncore": String(profile.cores),
        "hw.ramSize": String(profile.memoryMB),
        "hw.gpu.mode": "host",
    ]
    for (key, value) in values {
        if let index = lines.firstIndex(where: { $0.hasPrefix("\(key)=") }) {
            lines[index] = "\(key)=\(value)"
        } else {
            lines.append("\(key)=\(value)")
        }
    }
    try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
}

// Locate the two files that the emulator cannot run without.
guard fileManager.isExecutableFile(atPath: emulatorURL.path) else {
    showError(
        "Android Emulator could not start",
        "The emulator runtime is missing from this app bundle. Please download the app again.\n\nExpected: \(emulatorURL.path)"
    )
}
guard fileManager.isExecutableFile(atPath: adbDirectory.appendingPathComponent("adb").path) else {
    showError(
        "Android Emulator could not start",
        "The bundled adb tool is missing from this app bundle. Please download the app again."
    )
}
guard fileManager.fileExists(atPath: seedConfigURL.path) else {
    showError(
        "Android Emulator could not start",
        "The clean virtual-device template is missing from this app bundle."
    )
}

guard let hostCamera = builtInHostCamera() else {
    showError(
        "No built-in camera found",
        "Android Emulator is configured to use your Mac's built-in camera for its front and back cameras, but no built-in camera is available. Make sure the camera is connected, then launch the app again."
    )
}

guard let webcamLabel = resolveWebcamLabel(for: hostCamera) else {
    showError(
        "Camera could not be selected",
        "The emulator could not map the built-in camera “\(hostCamera.name)” to a webcam label. Make sure the camera is available, then launch the app again."
    )
}

// Keep this app's device and logs completely separate from Android Studio.
let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
let libraryDirectory = fileManager.urls(for: .libraryDirectory, in: .userDomainMask)[0]
let supportDirectory = applicationSupport.appendingPathComponent("Android Emulator", isDirectory: true)
let avdHome = supportDirectory.appendingPathComponent("avd", isDirectory: true)
let avdDirectory = avdHome.appendingPathComponent("\(avdName).avd", isDirectory: true)
let configURL = avdDirectory.appendingPathComponent("config.ini")
let metadataURL = avdHome.appendingPathComponent("\(avdName).ini")
let logDirectory = libraryDirectory.appendingPathComponent("Logs/Android Emulator", isDirectory: true)
let logURL = logDirectory.appendingPathComponent("emulator.log")
let performanceProfile = selectedPerformanceProfile()

do {
    try fileManager.createDirectory(at: avdHome, withIntermediateDirectories: true)
    if !fileManager.fileExists(atPath: configURL.path) {
        try fileManager.createDirectory(at: avdDirectory, withIntermediateDirectories: true)
        try fileManager.copyItem(at: seedConfigURL, to: configURL)
    }
    // Keep the stored device settings in sync with the camera forced by the launcher.
    try applyCameraConfig(at: configURL, identifier: webcamLabel)
    // Apply the host-sized performance profile to both new and existing AVDs.
    try applyPerformanceConfig(at: configURL, profile: performanceProfile)
    let metadata = """
    avd.ini.encoding=UTF-8
    path=\(avdDirectory.path)
    path.rel=avd/\(avdName).avd
    target=android-37.0

    """
    try metadata.write(to: metadataURL, atomically: true, encoding: .utf8)
    try fileManager.createDirectory(at: logDirectory, withIntermediateDirectories: true)
} catch {
    showError(
        "Android Emulator could not prepare its virtual device",
        "The app could not create its data directory at \(supportDirectory.path).\n\n\(error.localizedDescription)"
    )
}

// The emulator process keeps a numeric lock file while it is open. If it is
// still alive, either activate it or leave it alone instead of starting a
// conflicting second instance on the same virtual device.
let lockURL = avdDirectory.appendingPathComponent("hardware-qemu.ini.lock")
if let lockData = try? Data(contentsOf: lockURL) {
    let lockText = String(decoding: lockData, as: UTF8.self)
        .replacingOccurrences(of: "\0", with: "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    if let pid = Int32(lockText), pid > 0, kill(pid, 0) == 0 || errno == EPERM {
        if let running = NSRunningApplication(processIdentifier: pid_t(pid)), !running.isTerminated {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            _ = running.activate(options: [.activateAllWindows])
            exit(0)
        }
        // It is alive but not exposed as an app; the existing window is still
        // usable, so don't start a second emulator for the same device.
        exit(0)
    }
    // A leftover lock from an interrupted run is safe to clear for our own AVD.
    try? fileManager.removeItem(at: lockURL)
}

// Camera access is required because the emulator camera is the host webcam.
ensureCameraAccess(hostCamera)

// Keep emulator output in a predictable, user-accessible place.
let logPath = logURL.path
let logFD = open(logPath, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
if logFD >= 0 {
    dup2(logFD, STDOUT_FILENO)
    dup2(logFD, STDERR_FILENO)
    if logFD > STDERR_FILENO {
        close(logFD)
    }
    let launchLog = "Android Emulator: camera=\(hostCamera.name) (\(webcamLabel)), CPU=\(performanceProfile.cores) vCPU, RAM=\(performanceProfile.memoryMB) MB, GPU=host\n"
    _ = try? FileHandle.standardError.write(contentsOf: Data(launchLog.utf8))
}
let nullFD = open("/dev/null", O_RDONLY)
if nullFD >= 0 {
    dup2(nullFD, STDIN_FILENO)
    if nullFD > STDERR_FILENO {
        close(nullFD)
    }
}

var environment = ProcessInfo.processInfo.environment
environment["ANDROID_HOME"] = sdkURL.path
environment["ANDROID_SDK_ROOT"] = sdkURL.path
environment["ANDROID_AVD_HOME"] = avdHome.path
environment.removeValue(forKey: "ANDROID_USER_HOME")
environment.removeValue(forKey: "ANDROID_EMULATOR_HOME")
environment["PATH"] = [
    adbDirectory.path,
    emulatorDirectory.path,
    "/usr/bin",
    "/bin",
    "/usr/sbin",
    "/sbin"
].joined(separator: ":")

// The emulator finds system-images, platform-tools and its libraries relative
// to its executable, so the whole SDK-shaped runtime is inside the app bundle.
let arguments = [
    emulatorURL.path,
    "-avd", avdName,
    "-cores", String(performanceProfile.cores),
    "-memory", String(performanceProfile.memoryMB),
    "-gpu", "host",
    "-no-metrics",
    "-camera-back", webcamLabel,
    "-camera-front", webcamLabel,
    "-no-boot-anim"
]

chdir(emulatorDirectory.path)

var argv: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) }
argv.append(nil)
var envp: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") }
envp.append(nil)

execve(emulatorURL.path, &argv, &envp)

let launchError = String(cString: strerror(errno))
showError(
    "Android Emulator could not start",
    "The bundled emulator could not be launched: \(launchError)\n\nSee \(logPath) for details."
)
