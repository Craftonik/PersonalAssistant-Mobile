import Flutter
import UIKit
import UserNotifications
import Vision
import ImageIO
import CryptoKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
    private var bridge: FlutterMethodChannel?
    private var reminderID: String?
    private var privacy = true
    private var covers: [UIView] = []
    private var schedulePending: (alarms: [[String: Any]], occurrences: [[String: Any]])?
    private var scheduling = false
    private let prefix = "pa-reminder-"
    private let testID = "pa-local-test"
    private let historyKey = "pa-reminder-signatures-v1"

    override func application(_ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(coverWhenInactive), name: UIScene.willDeactivateNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(removeCovers), name: UIScene.didActivateNotification, object: nil)
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        let channel = FlutterMethodChannel(name: "pl.personalassistant/device",
            binaryMessenger: engineBridge.applicationRegistrar.messenger())
        bridge = channel
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { result(FlutterError(code: "device", message: "Brak dostępu do urządzenia.", details: nil)); return }
            let args = call.arguments as? [String: Any] ?? [:]
            switch call.method {
            case "update":
                self.privacy = args["secure"] as? Bool ?? true
                if self.privacy {
                    let center = UNUserNotificationCenter.current()
                    center.getDeliveredNotifications { notifications in
                        let sensitive = notifications.filter {
                            $0.request.identifier.hasPrefix(self.prefix) && $0.request.content.title != "Personal Assistant"
                        }.map { $0.request.identifier }
                        center.removeDeliveredNotifications(withIdentifiers: sensitive)
                    }
                }
                let alarms = args["alarms"] as? [[String: Any]] ?? []
                self.schedulePending = (alarms, args["occurrences"] as? [[String: Any]] ?? alarms)
                self.scheduleNext()
                result(nil)
            case "permission":
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, error in
                    DispatchQueue.main.async {
                        if error != nil { result(FlutterError(code: "notification", message: "Nie można włączyć powiadomień.", details: nil)) }
                        else { result(nil) }
                    }
                }
            case "diagnostics":
                let center = UNUserNotificationCenter.current()
                center.getNotificationSettings { settings in
                    center.getPendingNotificationRequests { items in
                        DispatchQueue.main.async {
                            let allowed = [UNAuthorizationStatus.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
                            let report: [String: Any] = ["permission": allowed, "soundAllowed": settings.soundSetting == .enabled,
                                    "pending": items.filter { $0.identifier.hasPrefix(self.prefix) }.count,
                                    "pendingApproximate": false, "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled]
                            result(report)
                        }
                    }
                }
            case "testNotification":
                let silent = args["silent"] as? Bool ?? false
                let center = UNUserNotificationCenter.current()
                center.getNotificationSettings { settings in
                    let allowed = [UNAuthorizationStatus.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
                    guard allowed else { DispatchQueue.main.async { result(false) }; return }
                    let content = UNMutableNotificationContent()
                    content.title = "Personal Assistant"; content.body = "Test powiadomienia lokalnego"
                    content.sound = silent ? nil : .default
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
                    center.add(UNNotificationRequest(identifier: self.testID, content: content, trigger: trigger)) { error in
                        DispatchQueue.main.async { result(error == nil) }
                    }
                }
            case "consumeReminder":
                let id = self.reminderID
                self.reminderID = nil
                result(id)
            case "scanPrepare", "scanTransform", "scanRecognize":
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let value: Any
                        if call.method == "scanRecognize" {
                            value = try self.recognize(args)
                        } else {
                            value = try self.transform(args, prepare: call.method == "scanPrepare")
                        }
                        DispatchQueue.main.async { result(value) }
                    } catch {
                        DispatchQueue.main.async { result(FlutterError(code: "scan", message: "Nie udało się przetworzyć dokumentu.", details: nil)) }
                    }
                }
            case "refreshWidget":
                // Free Personal Team builds do not ship a shared App Group/widget extension.
                result(nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    @objc private func coverWhenInactive() {
        guard privacy else { return }
        removeCovers()
        for scene in UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene}) {
            for window in scene.windows where window.isKeyWindow {
                let cover = UIView(frame: window.bounds)
                cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                cover.backgroundColor = UIColor.systemBackground
                let label = UILabel()
                label.text = "Personal Assistant"
                label.font = UIFont.systemFont(ofSize: 24, weight: .semibold)
                label.textAlignment = .center
                label.frame = cover.bounds
                label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                cover.addSubview(label)
                window.addSubview(cover)
                covers.append(cover)
            }
        }
    }
    @objc private func removeCovers() {
        covers.forEach { $0.removeFromSuperview() }
        covers.removeAll()
    }

    private func validID(_ value: String) -> Bool {
        value.range(of: "^(?:[0-9a-f]{32}|[0-9a-f]{64})$", options: .regularExpression) != nil
    }
    private func scheduleNext() {
        guard !scheduling, let snapshot = schedulePending else { return }
        let alarms = snapshot.alarms
        schedulePending = nil
        scheduling = true
        let now = Date().timeIntervalSince1970 * 1000
        let desired = alarms.compactMap { row -> (String, Double, Double, String, String, Bool)? in
            guard let id = row["id"] as? String, validID(id),
                  let time = (row["when"] as? NSNumber)?.doubleValue,
                  time.isFinite, let title = row["title"] as? String, let body = row["body"] as? String
            else { return nil }
            let logical = (row["logicalWhen"] as? NSNumber)?.doubleValue ?? time
            guard logical.isFinite, abs(time) < 9e15, abs(logical) < 9e15 else { return nil }
            return (id, time, logical, String(title.prefix(200)), String(body.prefix(300)), row["silent"] as? Bool ?? false)
        }.sorted { $0.1 < $1.1 }.prefix(60)
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let owned = requests.filter { $0.identifier.hasPrefix(self.prefix) }
            let wanted = Set(desired.map { self.prefix + $0.0 })
            let active = Set(snapshot.occurrences.compactMap { $0["id"] as? String })
            let activeNames = Set(alarms.compactMap { ($0["id"] as? String).map { self.prefix + $0 } })
            let privateNames = Set(alarms.compactMap { row -> String? in
                guard row["title"] as? String == "Personal Assistant", let id = row["id"] as? String else { return nil }
                return self.prefix + id
            })
            center.getNotificationSettings { settings in
                DispatchQueue.main.async {
                    // A more recent snapshot may contain a new privacy or schedule setting.
                    if self.schedulePending != nil {
                        self.scheduling = false; self.scheduleNext(); return
                    }
                    center.removePendingNotificationRequests(withIdentifiers: owned.filter { !wanted.contains($0.identifier) }.map { $0.identifier })
                    var history = UserDefaults.standard.dictionary(forKey: self.historyKey) as? [String: String] ?? [:]
                    history = history.filter { active.contains($0.key) }
                    // Requests cancelled while pending were not delivered; allow explicit re-enable.
                    for request in owned where !wanted.contains(request.identifier) {
                        history.removeValue(forKey: String(request.identifier.dropFirst(self.prefix.count)))
                    }
                    UserDefaults.standard.set(history, forKey: self.historyKey)
                    let allowed = [UNAuthorizationStatus.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
                    center.getDeliveredNotifications { delivered in
                        let remove = delivered.filter { $0.request.identifier.hasPrefix(self.prefix) && (!activeNames.contains($0.request.identifier) || (privateNames.contains($0.request.identifier) && $0.request.content.title != "Personal Assistant")) }.map { $0.request.identifier }
                        center.removeDeliveredNotifications(withIdentifiers: remove)
                    }
                    let group = DispatchGroup()
                    if allowed {
                        for (id, time, logical, title, body, silent) in desired {
                            let name = self.prefix + id
                            let contentHash = SHA256.hash(data: Data((title + "\n" + body).utf8)).map { String(format: "%02x", $0) }.joined()
                            let unit = "\(Int64(logical))|"
                            let signature = unit + "\(Int64(time))|\(silent)|" + contentHash
                            let pending = owned.first { $0.identifier == name }
                            if pending != nil && history[id] == signature { continue }
                            // The logical due time identifies the occurrence even if quiet hours move delivery.
                            if pending == nil, let old = history[id], old.hasPrefix(unit) {
                                let parts = old.split(separator: "|")
                                let previousTime = parts.count >= 4 ? Double(parts[1]) ?? logical : logical
                                if previousTime <= now { continue }
                            }
                            let content = UNMutableNotificationContent()
                            content.title = title; content.body = body
                            content.sound = silent ? nil : .default
                            content.userInfo = ["pa_entry_id": id]
                            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, (time-Date().timeIntervalSince1970*1000)/1000), repeats: false)
                            group.enter()
                            center.add(UNNotificationRequest(identifier: name, content: content, trigger: trigger)) { error in
                                DispatchQueue.main.async {
                                    if error == nil {
                                        var saved = UserDefaults.standard.dictionary(forKey: self.historyKey) as? [String: String] ?? [:]
                                        saved[id] = signature
                                        UserDefaults.standard.set(saved, forKey: self.historyKey)
                                    }
                                    group.leave()
                                }
                            }
                        }
                    }
                    group.notify(queue: .main) {
                        self.scheduling = false
                        self.scheduleNext()
                    }
                }
            }
        }
    }

    override func userNotificationCenter(_ center: UNUserNotificationCenter,
         willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if notification.request.identifier.hasPrefix(prefix) || notification.request.identifier == testID {
            completionHandler(notification.request.content.sound == nil ? [.banner] : [.banner, .sound])
        } else {
            super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler)
        }
    }

    override func userNotificationCenter(_ center: UNUserNotificationCenter,
         didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.notification.request.identifier == testID { completionHandler(); return }
        if response.notification.request.identifier.hasPrefix(prefix),
           let id = response.notification.request.content.userInfo["pa_entry_id"] as? String, validID(id) {
            reminderID = id
            bridge?.invokeMethod("notificationOpened", arguments: nil)
            completionHandler()
        } else {
            super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
        }
    }

    private struct ScanError: Error {}
    private func checkedPath(_ raw: Any?, output: Bool = false) throws -> URL {
        guard let path = raw as? String else { throw ScanError() }
        let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        let roots = [URL(fileURLWithPath: NSTemporaryDirectory())] + FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
        let allowed = roots.contains { root in
            let canonical = root.standardizedFileURL.resolvingSymlinksInPath().path
            guard url.path.hasPrefix(canonical + "/") else { return false }
            let relative = String(url.path.dropFirst(canonical.count + 1))
            return relative.split(separator: "/").count == 2 && relative.hasPrefix("pa_scan_")
        }
        guard allowed, !output || url.pathExtension.lowercased() == "jpg" else { throw ScanError() }
        if !output {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0 && size <= 64 * 1024 * 1024 else { throw ScanError() }
        }
        return url
    }
    private func image(_ url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 3000
              ] as CFDictionary) else { throw ScanError() }
        return image
    }
    private func transform(_ args: [String: Any], prepare: Bool) throws -> [String: Any] {
        let input = try checkedPath(args["input"]), dest = try checkedPath(args["output"], output: true)
        var cg = try image(input)
        if let values = args["crop"] as? [NSNumber], values.count == 4 {
            let c = values.map { $0.doubleValue }
            guard c.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1 }), c[2] > c[0], c[3] > c[1] else { throw ScanError() }
            let r = CGRect(x: c[0] * Double(cg.width), y: c[1] * Double(cg.height),
                width: (c[2]-c[0]) * Double(cg.width), height: (c[3]-c[1]) * Double(cg.height)).integral
            guard r.width >= 16, r.height >= 16, let cropped = cg.cropping(to: r) else { throw ScanError() }
            cg = cropped
        }
        let rotation = (args["rotation"] as? NSNumber)?.intValue ?? 0
        guard [0,90,180,270].contains(rotation) else { throw ScanError() }
        let swap = rotation == 90 || rotation == 270
        let w = swap ? cg.height : cg.width, h = swap ? cg.width : cg.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ScanError() }
        ctx.setFillColor(UIColor.white.cgColor)
        ctx.fill(CGRect(x:0,y:0,width:w,height:h))
        ctx.translateBy(x: CGFloat(w)/2, y: CGFloat(h)/2)
        ctx.rotate(by: -CGFloat(rotation) * .pi / 180)
        ctx.draw(cg, in: CGRect(x:-CGFloat(cg.width)/2,y:-CGFloat(cg.height)/2,width:CGFloat(cg.width),height:CGFloat(cg.height)))
        guard let rendered = ctx.makeImage(), let writer = CGImageDestinationCreateWithURL(dest as CFURL, "public.jpeg" as CFString, 1, nil) else { throw ScanError() }
        CGImageDestinationAddImage(writer, rendered, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(writer) else { throw ScanError() }
        return ["width":w, "height":h]
    }
    private func recognize(_ args: [String: Any]) throws -> String {
        let source = try checkedPath(args["path"])
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        if #available(iOS 15.0, *) {
            let languages = (try? request.supportedRecognitionLanguages()) ?? []
            let preferred = ["pl-PL", "en-US"].filter { languages.contains($0) }
            if !preferred.isEmpty { request.recognitionLanguages = preferred }
        }
        try VNImageRequestHandler(cgImage: image(source), options: [:]).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        return lines
    }
}
