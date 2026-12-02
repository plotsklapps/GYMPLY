import AVFoundation
import ActivityKit
import Flutter
import StoreKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var liveActivityChannel: FlutterMethodChannel?
  private var audioChannel: FlutterMethodChannel?
  private var icloudChannel: FlutterMethodChannel?
  private var storeKitChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "GymplyLiveActivityPlugin") {
      setupLiveActivityChannel(messenger: registrar.messenger())
      setupAudioChannel(messenger: registrar.messenger())
      setupICloudChannel(messenger: registrar.messenger())
      setupStoreKitChannel(messenger: registrar.messenger())
    }
  }

  /// Silent, offline-capable StoreKit 2 entitlement check. Never triggers an
  /// Apple ID sign-in prompt (unlike StoreKit 1's restoreCompletedTransactions).
  private func setupStoreKitChannel(messenger: FlutterBinaryMessenger) {
    if storeKitChannel != nil { return }
    storeKitChannel = FlutterMethodChannel(
      name: "dev.plotsklapps.gymply/storekit",
      binaryMessenger: messenger
    )

    storeKitChannel?.setMethodCallHandler { call, result in
      switch call.method {
      case "hasActiveEntitlement":
        if #available(iOS 15.0, *) {
          let args = call.arguments as? [String: Any]
          let productIds = Set(args?["productIds"] as? [String] ?? [])
          Task {
            var isActive = false
            let now = Date()
            for await verificationResult in Transaction.currentEntitlements {
              guard case .verified(let transaction) = verificationResult else {
                continue
              }
              if !productIds.isEmpty && !productIds.contains(transaction.productID) {
                continue
              }
              if transaction.revocationDate != nil {
                continue
              }
              if let expiration = transaction.expirationDate, expiration <= now {
                continue
              }
              isActive = true
              break
            }
            await MainActor.run {
              result(isActive)
            }
          }
        } else {
          result(false)
        }

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func setupICloudChannel(messenger: FlutterBinaryMessenger) {
    if icloudChannel != nil { return }
    icloudChannel = FlutterMethodChannel(
      name: "dev.plotsklapps.gymply/icloud",
      binaryMessenger: messenger
    )

    icloudChannel?.setMethodCallHandler { call, result in
      switch call.method {
      case "isAvailable":
        ICloudDriveManager.shared.isAvailable { available in
          result(available)
        }

      case "readFile":
        guard let args = call.arguments as? [String: Any],
              let fileName = args["fileName"] as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing fileName", details: nil))
          return
        }
        ICloudDriveManager.shared.readFile(fileName: fileName) { data, error in
          if let error = error {
            result(FlutterError(code: "ICLOUD_READ_ERROR", message: error.localizedDescription, details: nil))
          } else if let data = data {
            result(FlutterStandardTypedData(bytes: data))
          } else {
            result(nil)
          }
        }

      case "writeFile":
        guard let args = call.arguments as? [String: Any],
              let fileName = args["fileName"] as? String,
              let typedData = args["bytes"] as? FlutterStandardTypedData else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing fileName or bytes", details: nil))
          return
        }
        ICloudDriveManager.shared.writeFile(fileName: fileName, data: typedData.data) { error in
          if let error = error {
            result(FlutterError(code: "ICLOUD_WRITE_ERROR", message: error.localizedDescription, details: nil))
          } else {
            result(true)
          }
        }

      case "deleteFile":
        guard let args = call.arguments as? [String: Any],
              let fileName = args["fileName"] as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing fileName", details: nil))
          return
        }
        ICloudDriveManager.shared.deleteFile(fileName: fileName) { error in
          if let error = error {
            result(FlutterError(code: "ICLOUD_DELETE_ERROR", message: error.localizedDescription, details: nil))
          } else {
            result(true)
          }
        }

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func setupAudioChannel(messenger: FlutterBinaryMessenger) {
    if audioChannel != nil { return }
    audioChannel = FlutterMethodChannel(
      name: "dev.plotsklapps.gymply/audio",
      binaryMessenger: messenger
    )

    audioChannel?.setMethodCallHandler { call, result in
      switch call.method {
      case "playTimerBell":
        NativeTimerBellPlayer.shared.playTimerBell()
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func setupLiveActivityChannel(messenger: FlutterBinaryMessenger) {
    if liveActivityChannel != nil { return }
    liveActivityChannel = FlutterMethodChannel(
      name: "dev.plotsklapps.gymply/live_activity",
      binaryMessenger: messenger
    )

    liveActivityChannel?.setMethodCallHandler { [weak self] call, result in
      if #available(iOS 16.2, *) {
        self?.handleLiveActivityCall(call: call, result: result)
      } else {
        result(false)
      }
    }
  }

  @available(iOS 16.2, *)
  private func handleLiveActivityCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "areActivitiesEnabled":
      result(ActivityAuthorizationInfo().areActivitiesEnabled)

    case "startActivity":
      guard let args = call.arguments as? [String: Any],
            let totalStartTimeNum = args["totalStartTimeMs"] as? NSNumber,
            let segmentLabel = args["segmentLabel"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing arguments", details: nil))
        return
      }

      let totalStartTimeMs = totalStartTimeNum.int64Value
      let segmentDetail = args["segmentDetail"] as? String
      let segmentStartTimeMs = (args["segmentStartTimeMs"] as? NSNumber)?.int64Value
      let segmentEndTimeMs = (args["segmentEndTimeMs"] as? NSNumber)?.int64Value
      let staleDateMs = (args["staleDateMs"] as? NSNumber)?.int64Value
      let exerciseName = args["exerciseName"] as? String

      LiveActivityManager.shared.start(
        totalStartTimeMs: totalStartTimeMs,
        segmentLabel: segmentLabel,
        segmentDetail: segmentDetail,
        segmentStartTimeMs: segmentStartTimeMs,
        segmentEndTimeMs: segmentEndTimeMs,
        staleDateMs: staleDateMs,
        exerciseName: exerciseName
      )
      result(true)

    case "updateActivity":
      guard let args = call.arguments as? [String: Any],
            let segmentLabel = args["segmentLabel"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing arguments", details: nil))
        return
      }

      let totalStartTimeMs = (args["totalStartTimeMs"] as? NSNumber)?.int64Value
      let segmentDetail = args["segmentDetail"] as? String
      let segmentStartTimeMs = (args["segmentStartTimeMs"] as? NSNumber)?.int64Value
      let segmentEndTimeMs = (args["segmentEndTimeMs"] as? NSNumber)?.int64Value
      let staleDateMs = (args["staleDateMs"] as? NSNumber)?.int64Value
      let exerciseName = args["exerciseName"] as? String

      LiveActivityManager.shared.update(
        totalStartTimeMs: totalStartTimeMs,
        segmentLabel: segmentLabel,
        segmentDetail: segmentDetail,
        segmentStartTimeMs: segmentStartTimeMs,
        segmentEndTimeMs: segmentEndTimeMs,
        staleDateMs: staleDateMs,
        exerciseName: exerciseName
      )
      result(true)

    case "stopActivity":
      LiveActivityManager.shared.end()
      result(true)

    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

@available(iOS 16.2, *)
class LiveActivityManager {
  static let shared = LiveActivityManager()
  private var currentActivity: Activity<GymplyTimerAttributes>?

  func start(
    totalStartTimeMs: Int64,
    segmentLabel: String,
    segmentDetail: String?,
    segmentStartTimeMs: Int64?,
    segmentEndTimeMs: Int64?,
    staleDateMs: Int64?,
    exerciseName: String?
  ) {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

    // End any current activity
    end()

    let totalStartTime = Date(timeIntervalSince1970: Double(totalStartTimeMs) / 1000.0)
    let segmentStartTime: Date? = {
      if let ms = segmentStartTimeMs, ms > 0 {
        return Date(timeIntervalSince1970: Double(ms) / 1000.0)
      }
      return nil
    }()
    let segmentEndTime: Date? = {
      if let ms = segmentEndTimeMs, ms > 0 {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000.0)
        return date > Date() ? date : nil
      }
      return nil
    }()
    let staleDate: Date? = {
      if let ms = staleDateMs, ms > 0 {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000.0)
        return date > Date() ? date : nil
      }
      return segmentEndTime
    }()

    let attributes = GymplyTimerAttributes(workoutName: "GYMPLY")
    let initialContentState = GymplyTimerAttributes.ContentState(
      totalStartTime: totalStartTime,
      segmentLabel: segmentLabel,
      segmentDetail: segmentDetail,
      segmentStartTime: segmentStartTime,
      segmentEndTime: segmentEndTime,
      exerciseName: exerciseName
    )

    do {
      let activity = try Activity.request(
        attributes: attributes,
        content: .init(state: initialContentState, staleDate: staleDate)
      )
      self.currentActivity = activity
    } catch {
      print("GYMPLY: Failed to start Live Activity: \(error)")
    }
  }

  func update(
    totalStartTimeMs: Int64?,
    segmentLabel: String,
    segmentDetail: String?,
    segmentStartTimeMs: Int64?,
    segmentEndTimeMs: Int64?,
    staleDateMs: Int64?,
    exerciseName: String?
  ) {
    guard let activity = currentActivity else { return }
    let totalStartTime: Date = {
      if let ms = totalStartTimeMs, ms > 0 {
        return Date(timeIntervalSince1970: Double(ms) / 1000.0)
      }
      return activity.content.state.totalStartTime
    }()

    let segmentStartTime: Date? = {
      if let ms = segmentStartTimeMs, ms > 0 {
        return Date(timeIntervalSince1970: Double(ms) / 1000.0)
      }
      return nil
    }()

    let segmentEndTime: Date? = {
      if let ms = segmentEndTimeMs, ms > 0 {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000.0)
        return date > Date() ? date : nil
      }
      return nil
    }()

    let staleDate: Date? = {
      if let ms = staleDateMs, ms > 0 {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000.0)
        return date > Date() ? date : nil
      }
      return segmentEndTime
    }()

    let updatedState = GymplyTimerAttributes.ContentState(
      totalStartTime: totalStartTime,
      segmentLabel: segmentLabel,
      segmentDetail: segmentDetail,
      segmentStartTime: segmentStartTime,
      segmentEndTime: segmentEndTime,
      exerciseName: exerciseName
    )

    Task {
      await activity.update(.init(state: updatedState, staleDate: staleDate))
    }
  }

  func end() {
    guard let activity = currentActivity else { return }
    Task {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    currentActivity = nil
  }
}

final class NativeTimerBellPlayer: NSObject, AVAudioPlayerDelegate {
  static let shared = NativeTimerBellPlayer()
  private var player: AVAudioPlayer?

  func playTimerBell() {
    guard let url = Bundle.main.url(forResource: "timerbell", withExtension: "wav") else {
      print("GYMPLY: timerbell.wav not found in main bundle")
      return
    }

    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(
        .playback,
        mode: .default,
        options: [.mixWithOthers, .duckOthers]
      )
      try session.setActive(true)

      player?.stop()
      let newPlayer = try AVAudioPlayer(contentsOf: url)
      newPlayer.delegate = self
      newPlayer.prepareToPlay()
      self.player = newPlayer
      newPlayer.play()
    } catch {
      print("GYMPLY: Failed to play timerbell: \(error)")
      deactivateSession()
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    guard player === self.player else { return }
    self.player = nil
    deactivateSession()
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    guard player === self.player else { return }
    self.player = nil
    deactivateSession()
  }

  private func deactivateSession() {
    do {
      try AVAudioSession.sharedInstance().setActive(
        false,
        options: .notifyOthersOnDeactivation
      )
    } catch {
      print("GYMPLY: Failed to deactivate AVAudioSession: \(error)")
    }
  }
}

final class ICloudDriveManager {
  static let shared = ICloudDriveManager()
  private let containerId = "iCloud.dev.plotsklapps.gymply"
  private let queue = DispatchQueue(label: "dev.plotsklapps.gymply.icloud", qos: .userInitiated)

  private func documentsURL() -> URL? {
    guard FileManager.default.ubiquityIdentityToken != nil else { return nil }
    guard let containerURL = FileManager.default.url(forUbiquityContainerIdentifier: containerId) else {
      return nil
    }
    let docsURL = containerURL.appendingPathComponent("Documents", isDirectory: true)
    if !FileManager.default.fileExists(atPath: docsURL.path) {
      try? FileManager.default.createDirectory(at: docsURL, withIntermediateDirectories: true)
    }
    return docsURL
  }

  func isAvailable(completion: @escaping (Bool) -> Void) {
    queue.async {
      let available = self.documentsURL() != nil
      DispatchQueue.main.async {
        completion(available)
      }
    }
  }

  func readFile(fileName: String, completion: @escaping (Data?, Error?) -> Void) {
    queue.async {
      guard let docsURL = self.documentsURL() else {
        DispatchQueue.main.async { completion(nil, nil) }
        return
      }
      let fileURL = docsURL.appendingPathComponent(fileName)
      let fm = FileManager.default

      // Always ask iCloud Drive to fetch the latest version of this file
      // (covers both undownloaded `.icloud` placeholders and stale local
      // copies after waking from background).
      do {
        try fm.startDownloadingUbiquitousItem(at: fileURL)
        let deadline = Date().addingTimeInterval(10.0)
        while Date() < deadline {
          let values = try? fileURL.resourceValues(
            forKeys: [.ubiquitousItemDownloadingStatusKey]
          )
          if values?.ubiquitousItemDownloadingStatus == .current {
            break
          }
          Thread.sleep(forTimeInterval: 0.25)
        }
      } catch {
        // File does not exist in iCloud yet; proceed to existence check below.
      }

      guard fm.fileExists(atPath: fileURL.path) else {
        DispatchQueue.main.async { completion(nil, nil) }
        return
      }

      var coordinatorError: NSError?
      var readError: Error?
      var resultData: Data?

      let coordinator = NSFileCoordinator()
      coordinator.coordinate(readingItemAt: fileURL, options: [], error: &coordinatorError) { url in
        do {
          resultData = try Data(contentsOf: url)
        } catch {
          readError = error
        }
      }

      DispatchQueue.main.async {
        completion(resultData, coordinatorError ?? readError)
      }
    }
  }

  func writeFile(fileName: String, data: Data, completion: @escaping (Error?) -> Void) {
    queue.async {
      guard let docsURL = self.documentsURL() else {
        let err = NSError(
          domain: "GYMPLY.ICloud",
          code: 1,
          userInfo: [NSLocalizedDescriptionKey: "iCloud Drive is not available on this device."]
        )
        DispatchQueue.main.async { completion(err) }
        return
      }
      let fileURL = docsURL.appendingPathComponent(fileName)

      var coordinatorError: NSError?
      var writeError: Error?

      let coordinator = NSFileCoordinator()
      coordinator.coordinate(writingItemAt: fileURL, options: .forReplacing, error: &coordinatorError) { url in
        do {
          try data.write(to: url, options: .atomic)
        } catch {
          writeError = error
        }
      }

      DispatchQueue.main.async {
        completion(coordinatorError ?? writeError)
      }
    }
  }

  func deleteFile(fileName: String, completion: @escaping (Error?) -> Void) {
    queue.async {
      guard let docsURL = self.documentsURL() else {
        DispatchQueue.main.async { completion(nil) }
        return
      }
      let fileURL = docsURL.appendingPathComponent(fileName)
      guard FileManager.default.fileExists(atPath: fileURL.path) else {
        DispatchQueue.main.async { completion(nil) }
        return
      }

      var coordinatorError: NSError?
      var deleteError: Error?

      let coordinator = NSFileCoordinator()
      coordinator.coordinate(writingItemAt: fileURL, options: .forDeleting, error: &coordinatorError) { url in
        do {
          try FileManager.default.removeItem(at: url)
        } catch {
          deleteError = error
        }
      }

      DispatchQueue.main.async {
        completion(coordinatorError ?? deleteError)
      }
    }
  }
}
