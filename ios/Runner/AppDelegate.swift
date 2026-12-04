import AppTrackingTransparency
import AVFoundation
import BackgroundTasks
import Darwin
import Flutter
import Photos
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let cleanerPlatform = CleanerPlatform()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    cleanerPlatform.registerBackgroundTask()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    cleanerPlatform.start(messenger: engineBridge.applicationRegistrar.messenger())
  }
}

final class CleanerPlatform: NSObject {
  private let taskId = "com.ol.your.mob.space.renew.app.autoclean"
  private var started = false

  func start(messenger: FlutterBinaryMessenger) {
    if started { return }
    started = true
    let channel = FlutterMethodChannel(name: "com.avg.cleaner/platform", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  func registerBackgroundTask() {
    BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
      self.handleBackground(task: task as! BGProcessingTask)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "storageStats":
      result(storageStats())
    case "listMedia":
      let kind = (call.arguments as? [String: Any])?["kind"] as? String ?? "photo"
      DispatchQueue.global(qos: .userInitiated).async {
        let payload = self.listMedia(kind: kind)
        DispatchQueue.main.async { result(payload) }
      }
    case "thumbnail":
      let id = (call.arguments as? [String: Any])?["id"] as? String ?? ""
      DispatchQueue.global(qos: .userInitiated).async {
        let data = self.thumbnailData(id: id)
        DispatchQueue.main.async {
          result(["ok": data != nil, "bytes": data ?? Data()])
        }
      }
    case "junkReport":
      result([
        "ok": true,
        "items": [],
        "note": "iOS cannot measure other apps’ caches or browser data. This scan stays inside the app sandbox.",
      ])
    case "clearOwnCache":
      result(clearOwnCache())
    case "googleAccount":
      result(["ok": false, "error": "iOS uses Sign in with Apple on this build. The Google account picker is Android-only."])
    case "deleteMedia":
      let ids = (call.arguments as? [String: Any])?["ids"] as? [String] ?? []
      deleteMedia(ids: ids, result: result)
    case "optimizePhotos":
      let args = call.arguments as? [String: Any] ?? [:]
      let ids = args["ids"] as? [String] ?? []
      let replace = args["replace"] as? Bool ?? true
      DispatchQueue.global(qos: .userInitiated).async {
        let payload = self.optimizePhotos(ids: ids, replace: replace)
        DispatchQueue.main.async { result(payload) }
      }
    case "optimizeVideos":
      let args = call.arguments as? [String: Any] ?? [:]
      let ids = args["ids"] as? [String] ?? []
      let replace = args["replace"] as? Bool ?? false
      DispatchQueue.global(qos: .userInitiated).async {
        let payload = self.optimizeVideos(ids: ids, replace: replace)
        DispatchQueue.main.async { result(payload) }
      }
    case "exportMedia":
      let id = (call.arguments as? [String: Any])?["id"] as? String ?? ""
      DispatchQueue.global(qos: .userInitiated).async {
        let payload = self.exportMedia(id: id)
        DispatchQueue.main.async { result(payload) }
      }
    case "listApps":
      result([
        "apps": [],
        "days": [],
        "note": "iOS does not allow listing installed apps or their screen time.",
      ])
    case "systemInfo":
      result(systemInfo())
    case "permissionStatus":
      permissionStatus(result: result)
    case "requestPermissions":
      let types = (call.arguments as? [String: Any])?["types"] as? [String] ?? []
      requestPermissions(types: types, result: result)
    case "scheduleAutoClean":
      let enabled = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
      if enabled { scheduleAutoClean() }
      result(["ok": true])
    case "networkStatus":
      result(networkStatus())
    case "storeInstall":
      let url = Bundle.main.appStoreReceiptURL
      let installed = url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
      result(installed)
    case "installedPackages":
      result(["installed": [:], "note": "iOS cannot detect other installed apps."])
    case "requestTracking":
      if #available(iOS 14, *) {
        importTracking(result: result)
      } else {
        result(["ok": false])
      }
    case "openAllFilesSettings", "openUsageSettings", "openAccessibilitySettings", "openAppSettings", "uninstallApp":
      result(["ok": false, "error": "Not available on iOS."])
    case "openNotificationSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        DispatchQueue.main.async { UIApplication.shared.open(url) }
      }
      result(["ok": true])
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func storageStats() -> [String: Any] {
    let home = NSHomeDirectory()
    let attrs = try? FileManager.default.attributesOfFileSystem(forPath: home)
    let total = (attrs?[.systemSize] as? NSNumber)?.int64Value ?? 0
    let free = (attrs?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
    let photos = photoAuthorized() ? libraryBytes(type: .image) : 0
    let videos = photoAuthorized() ? libraryBytes(type: .video) : 0
    return [
      "totalBytes": total,
      "freeBytes": free,
      "photos": photos,
      "videos": videos,
      "audio": 0,
      "other": 0,
      "apps": 0,
      "estimated": !photoAuthorized(),
      "note": photoAuthorized()
        ? "iOS reports this device volume plus the photo library. Other apps cannot be measured."
        : "Allow Photos to measure the library. App storage for other apps is hidden on iOS.",
    ]
  }

  private func libraryBytes(type: PHAssetMediaType) -> Int {
    let assets = PHAsset.fetchAssets(with: type, options: nil)
    var total = 0
    let cap = min(assets.count, 600)
    for index in 0..<cap {
      total += fileSize(assets.object(at: index))
    }
    return total
  }

  private func listMedia(kind: String) -> [String: Any] {
    guard photoAuthorized() else {
      return ["ok": false, "items": [], "error": "Photo permission is off."]
    }
    let type: PHAssetMediaType
    switch kind {
    case "video": type = .video
    case "audio": type = .audio
    default: type = .image
    }
    if kind == "other" || kind == "audio" {
      return [
        "ok": true,
        "items": [],
        "note": "iOS does not expose a general file or music library to this cleaner.",
      ]
    }
    let options = PHFetchOptions()
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
    options.fetchLimit = 400
    let assets = PHAsset.fetchAssets(with: type, options: options)
    var items: [[String: Any]] = []
    assets.enumerateObjects { asset, index, _ in
      var hash = ""
      var blur = 0.0
      var mean = 0.0
      if kind != "video" && index < 120 {
        let score = self.photoMetrics(asset)
        hash = score.hash
        blur = score.blur
        mean = score.mean
      }
      let bucket = asset.mediaSubtypes.contains(.photoScreenshot) ? "Screenshots" : ""
      items.append([
        "id": asset.localIdentifier,
        "name": self.fileName(asset),
        "kind": kind == "video" ? "video" : "photo",
        "bytes": self.fileSize(asset),
        "width": asset.pixelWidth,
        "height": asset.pixelHeight,
        "dateMs": Int((asset.creationDate?.timeIntervalSince1970 ?? 0) * 1000),
        "bucket": bucket,
        "hash": hash,
        "blur": blur,
        "mean": mean,
        "path": "",
      ])
    }
    return ["ok": true, "items": items]
  }

  private func fileName(_ asset: PHAsset) -> String {
    let resources = PHAssetResource.assetResources(for: asset)
    return resources.first?.originalFilename ?? "item"
  }

  private func fileSize(_ asset: PHAsset) -> Int {
    let resources = PHAssetResource.assetResources(for: asset)
    return resources.first?.value(forKey: "fileSize") as? Int ?? 0
  }

  private func thumbnailData(id: String) -> Data? {
    let assets = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil)
    guard let asset = assets.firstObject else { return nil }
    let options = PHImageRequestOptions()
    options.isSynchronous = true
    options.deliveryMode = .fastFormat
    options.resizeMode = .fast
    var data: Data?
    PHImageManager.default().requestImage(
      for: asset,
      targetSize: CGSize(width: 240, height: 240),
      contentMode: .aspectFill,
      options: options
    ) { image, _ in
      data = image?.jpegData(compressionQuality: 0.7)
    }
    return data
  }

  private func clearOwnCache() -> [String: Any] {
    let manager = FileManager.default
    var freed = 0
    if let caches = manager.urls(for: .cachesDirectory, in: .userDomainMask).first {
      let children = (try? manager.contentsOfDirectory(at: caches, includingPropertiesForKeys: [.fileSizeKey])) ?? []
      for url in children {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if (try? manager.removeItem(at: url)) != nil {
          freed += size
        }
      }
    }
    return ["ok": true, "freed": freed]
  }

  private func photoMetrics(_ asset: PHAsset) -> (hash: String, blur: Double, mean: Double) {
    let options = PHImageRequestOptions()
    options.isSynchronous = true
    options.deliveryMode = .fastFormat
    options.resizeMode = .fast
    var hash = ""
    var blur = 0.0
    var mean = 0.0
    PHImageManager.default().requestImage(
      for: asset,
      targetSize: CGSize(width: 32, height: 32),
      contentMode: .aspectFill,
      options: options
    ) { image, _ in
      guard let image else { return }
      hash = self.hash(image: image)
      let gray = self.gray32(image)
      if gray.count == 32 * 32 {
        mean = gray.reduce(0, +) / Double(gray.count)
        blur = self.laplacianVariance(gray)
      }
    }
    return (hash, blur, mean)
  }

  private func gray32(_ image: UIImage) -> [Double] {
    let size = 32
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var pixels = [UInt8](repeating: 0, count: size * size * 4)
    guard let context = CGContext(
      data: &pixels,
      width: size,
      height: size,
      bitsPerComponent: 8,
      bytesPerRow: size * 4,
      space: colorSpace,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ), let cg = image.cgImage else { return [] }
    context.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))
    return (0..<(size * size)).map { index in
      let offset = index * 4
      return 0.299 * Double(pixels[offset]) + 0.587 * Double(pixels[offset + 1]) + 0.114 * Double(pixels[offset + 2])
    }
  }

  private func laplacianVariance(_ gray: [Double]) -> Double {
    var values: [Double] = []
    values.reserveCapacity(30 * 30)
    let n = 32
    for y in 1..<(n - 1) {
      for x in 1..<(n - 1) {
        let center = gray[y * n + x]
        let lap = abs(
          4 * center
            - gray[(y - 1) * n + x]
            - gray[(y + 1) * n + x]
            - gray[y * n + (x - 1)]
            - gray[y * n + (x + 1)]
        )
        values.append(lap)
      }
    }
    guard !values.isEmpty else { return 0 }
    let mean = values.reduce(0, +) / Double(values.count)
    return values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
  }

  private func averageHash(_ asset: PHAsset) -> String {
    let options = PHImageRequestOptions()
    options.isSynchronous = true
    options.deliveryMode = .fastFormat
    options.resizeMode = .fast
    var hash = ""
    PHImageManager.default().requestImage(
      for: asset,
      targetSize: CGSize(width: 32, height: 32),
      contentMode: .aspectFill,
      options: options
    ) { image, _ in
      guard let image else { return }
      hash = self.hash(image: image)
    }
    return hash
  }

  private func hash(image: UIImage) -> String {
    let size = 8
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var pixels = [UInt8](repeating: 0, count: size * size * 4)
    guard let context = CGContext(
      data: &pixels,
      width: size,
      height: size,
      bitsPerComponent: 8,
      bytesPerRow: size * 4,
      space: colorSpace,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ), let cg = image.cgImage else { return "" }
    context.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))
    var lum = [Int](repeating: 0, count: 64)
    var sum = 0
    for i in 0..<64 {
      let offset = i * 4
      let value = (Int(pixels[offset]) + Int(pixels[offset + 1]) + Int(pixels[offset + 2])) / 3
      lum[i] = value
      sum += value
    }
    let average = sum / 64
    var bits: UInt64 = 0
    for i in 0..<64 where lum[i] >= average {
      bits |= 1 << UInt64(i)
    }
    return String(format: "%016llx", bits)
  }

  private func deleteMedia(ids: [String], result: @escaping FlutterResult) {
    let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
    var freed = 0
    assets.enumerateObjects { asset, _, _ in freed += self.fileSize(asset) }
    PHPhotoLibrary.shared().performChanges({
      PHAssetChangeRequest.deleteAssets(assets)
    }) { success, error in
      DispatchQueue.main.async {
        result([
          "ok": success,
          "deleted": success ? assets.count : 0,
          "freed": success ? freed : 0,
          "error": error?.localizedDescription ?? "",
        ])
      }
    }
  }

  private func optimizePhotos(ids: [String], replace: Bool) -> [String: Any] {
    let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
    var freed = 0
    var before = 0
    var after = 0
    var optimized = 0
    var failed = 0
    let semaphore = DispatchSemaphore(value: 0)
    assets.enumerateObjects { asset, _, _ in
      let old = self.fileSize(asset)
      let options = PHImageRequestOptions()
      options.isSynchronous = true
      options.deliveryMode = .highQualityFormat
      var data: Data?
      PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { imageData, _, _, _ in
        data = imageData
      }
      guard let data, let image = UIImage(data: data) else {
        failed += 1
        return
      }
      let longest = max(image.size.width, image.size.height)
      let scale = longest > 1920 ? 1920 / longest : 1
      let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
      let renderer = UIGraphicsImageRenderer(size: target)
      let resized = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
      guard let jpeg = resized.jpegData(compressionQuality: 0.7) else {
        failed += 1
        return
      }
      PHPhotoLibrary.shared().performChanges({
        let request = PHAssetCreationRequest.forAsset()
        request.addResource(with: .photo, data: jpeg, options: nil)
        if replace {
          PHAssetChangeRequest.deleteAssets([asset] as NSArray)
        }
      }) { success, _ in
        if success {
          optimized += 1
          before += old
          after += jpeg.count
          if replace { freed += max(0, old - jpeg.count) }
        } else {
          failed += 1
        }
        semaphore.signal()
      }
      semaphore.wait()
    }
    return [
      "ok": optimized > 0,
      "optimized": optimized,
      "failed": failed,
      "freed": freed,
      "before": before,
      "after": after,
      "message": replace ? "" : "Saved optimized copies in Photos. Originals were kept.",
    ]
  }

  private func optimizeVideos(ids: [String], replace: Bool) -> [String: Any] {
    let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
    var freed = 0
    var before = 0
    var after = 0
    var optimized = 0
    var failed = 0
    var note = ""
    let semaphore = DispatchSemaphore(value: 0)
    assets.enumerateObjects { asset, _, _ in
      if asset.pixelHeight > 0 && asset.pixelHeight <= 720 {
        note = "Skipped a clip already at or below 720p."
        return
      }
      let old = self.fileSize(asset)
      let options = PHVideoRequestOptions()
      options.isNetworkAccessAllowed = false
      PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
        guard let avAsset else {
          failed += 1
          semaphore.signal()
          return
        }
        guard let export = AVAssetExportSession(asset: avAsset, presetName: AVAssetExportPreset1280x720) else {
          failed += 1
          semaphore.signal()
          return
        }
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("opt-\(UUID().uuidString).mp4")
        export.outputURL = dest
        export.outputFileType = .mp4
        export.exportAsynchronously {
          let size = (try? dest.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
          if export.status == .completed && size > 0 {
            PHPhotoLibrary.shared().performChanges({
              let request = PHAssetCreationRequest.forAsset()
              request.addResource(with: .video, fileURL: dest, options: nil)
              if replace {
                PHAssetChangeRequest.deleteAssets([asset] as NSArray)
              }
            }) { success, _ in
              if success {
                optimized += 1
                before += old
                after += size
                if replace { freed += max(0, old - size) }
              } else {
                failed += 1
              }
              try? FileManager.default.removeItem(at: dest)
              semaphore.signal()
            }
          } else {
            failed += 1
            note = export.error?.localizedDescription ?? "Transcode failed."
            semaphore.signal()
          }
        }
      }
      semaphore.wait()
    }
    return ["ok": optimized > 0, "optimized": optimized, "failed": failed, "freed": freed, "before": before, "after": after, "message": note]
  }

  private func exportMedia(id: String) -> [String: Any] {
    let assets = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil)
    guard let asset = assets.firstObject,
          let resource = PHAssetResource.assetResources(for: asset).first else {
      return ["ok": false, "error": "Missing asset"]
    }
    let dest = FileManager.default.temporaryDirectory.appendingPathComponent(resource.originalFilename)
    let semaphore = DispatchSemaphore(value: 0)
    var failed = false
    PHAssetResourceManager.default().writeData(for: resource, toFile: dest, options: nil) { error in
      failed = error != nil
      semaphore.signal()
    }
    semaphore.wait()
    if failed { return ["ok": false, "error": "Could not export"] }
    return ["ok": true, "path": dest.path]
  }

  private func systemInfo() -> [String: Any] {
    let home = NSHomeDirectory()
    let attrs = try? FileManager.default.attributesOfFileSystem(forPath: home)
    let total = (attrs?[.systemSize] as? NSNumber)?.int64Value ?? 0
    let free = (attrs?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
    let hours = Int(ProcessInfo.processInfo.systemUptime / 3600)
    let ram = ProcessInfo.processInfo.physicalMemory
    let network = networkStatus()
    return [
      "model": deviceModel(),
      "os": "iOS \(UIDevice.current.systemVersion)",
      "uptime": "\(hours) hours since boot",
      "ram": "\(ram / (1024 * 1024)) MB physical",
      "storage": "\(free / (1024 * 1024)) MB free / \(total / (1024 * 1024)) MB",
      "wifi": (network["wifi"] as? Bool == true) ? "Connected" : "Not the active path",
      "ip": localIp(),
      "bluetooth": "Not queried. A Bluetooth prompt is not shown by this build.",
      "mobileData": (network["cellular"] as? Bool == true) ? "Active" : "Not the active path",
      "note": "iOS hides other apps, exact Wi-Fi names, and per-app battery use.",
    ]
  }

  private func deviceModel() -> String {
    var systemInfo = utsname()
    uname(&systemInfo)
    let machine = withUnsafePointer(to: &systemInfo.machine) {
      $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
    }
    return "\(UIDevice.current.model) (\(machine))"
  }

  private func localIp() -> String {
    var address = "Unavailable"
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    if getifaddrs(&ifaddr) == 0, let first = ifaddr {
      var pointer: UnsafeMutablePointer<ifaddrs>? = first
      while let current = pointer {
        let interface = current.pointee
        let family = interface.ifa_addr.pointee.sa_family
        if family == UInt8(AF_INET) {
          let name = String(cString: interface.ifa_name)
          if name == "en0" {
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(interface.ifa_addr, socklen_t(interface.ifa_addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            address = String(cString: host)
          }
        }
        pointer = interface.ifa_next
      }
      freeifaddrs(ifaddr)
    }
    return address
  }

  private func networkStatus() -> [String: Any] {
    return [
      "wifi": false,
      "cellular": false,
      "reliable": false,
      "ssid": "Unavailable on iOS without a special entitlement",
      "ip": localIp(),
    ]
  }

  private func photoAuthorized() -> Bool {
    let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    return status == .authorized || status == .limited
  }

  private func permissionStatus(result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let notifications = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
      DispatchQueue.main.async {
        result([
          "photos": self.photoAuthorized(),
          "notifications": notifications,
          "allFiles": false,
          "usage": false,
          "platform": "ios",
        ])
      }
    }
  }

  private func requestPermissions(types: [String], result: @escaping FlutterResult) {
    let group = DispatchGroup()
    if types.contains("photos") || types.contains("media") {
      group.enter()
      PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in group.leave() }
    }
    if types.contains("notifications") {
      group.enter()
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in
        group.leave()
      }
    }
    group.notify(queue: .main) {
      self.permissionStatus(result: result)
    }
  }

  private func scheduleAutoClean() {
    let request = BGProcessingTaskRequest(identifier: taskId)
    request.requiresNetworkConnectivity = false
    request.requiresExternalPower = false
    request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
    try? BGTaskScheduler.shared.submit(request)
  }

  private func handleBackground(task: BGProcessingTask) {
    scheduleAutoClean()
    let defaults = UserDefaults.standard
    let enabled = defaults.bool(forKey: "flutter.auto_clean_enabled")
    let premium = defaults.bool(forKey: "flutter.premium")
    if enabled && premium {
      let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
      if let cache = caches.first {
        if let files = try? FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil) {
          for file in files {
            try? FileManager.default.removeItem(at: file)
          }
        }
      }
    }
    task.setTaskCompleted(success: true)
  }

  @available(iOS 14, *)
  private func importTracking(result: @escaping FlutterResult) {
    if #available(iOS 14, *) {
      ATTrackingManager.requestTrackingAuthorization { status in
        DispatchQueue.main.async { result(["ok": status == .authorized]) }
      }
    }
  }
}
