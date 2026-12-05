import Cocoa
import WebKit
import UserNotifications

/// "tr" and "en" are explicit choices; anything else follows the Mac's preferred language.
func usesEnglish(_ data: [String: Any], system: String) -> Bool {
    switch (data["settings"] as? [String: Any])?["language"] as? String {
    case "en": return true
    case "tr": return false
    default: return !system.hasPrefix("tr")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, WKUIDelegate, WKNavigationDelegate, UNUserNotificationCenterDelegate {
    var systemLanguage = Locale.preferredLanguages.first ?? "en"
    var english = false
    func L(_ tr: String, _ en: String) -> String { english ? en : tr }
    var alarmTimer: Timer?
    var alarmSignature = ""
    var alarmEndsAt: TimeInterval = 0
    let deadlinePrefix = "dersodak-deadline-"
    var deadlineSignature = ""
    var deadlineGeneration = 0
    var deadlineErrorSignature = ""
    let notificationID = "dersodak-current-timer"
    var window: NSWindow!
    var web: WKWebView!
    let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DersOdak", isDirectory: true)
    let studyStatus = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var studySnapshot: [String: Any] = [:]
    let statusClock = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let statusToggle = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    func configureStudyControls() {
        // Runs again on language change; an NSMenuItem can belong to only one menu.
        studyStatus.menu?.removeAllItems()
        let menu = NSMenu()
        menu.autoenablesItems = false
        statusToggle.target = self
        statusToggle.action = #selector(toggleStudy)
        statusClock.isEnabled = false
        menu.addItem(statusClock)
        menu.addItem(.separator())
        menu.addItem(statusToggle)
        let openItem = NSMenuItem(title: L("DeskMate’i Aç", "Open DeskMate"), action: #selector(showMainWindow), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: L("DeskMate’ten Çık", "Quit DeskMate"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        let image = NSImage(size: NSSize(width: 19, height: 18), flipped: true) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()
            let lamp = NSBezierPath()
            lamp.lineWidth = 1.6
            lamp.lineCapStyle = .round
            lamp.move(to: NSPoint(x: 2.5, y: 14))
            lamp.line(to: NSPoint(x: 2.5, y: 7))
            lamp.line(to: NSPoint(x: 6, y: 3.5))
            lamp.stroke()
            let shade = NSBezierPath()
            shade.move(to: NSPoint(x: 5.5, y: 7.8))
            shade.curve(to: NSPoint(x: 11.5, y: 4.8), controlPoint1: NSPoint(x: 4, y: 1), controlPoint2: NSPoint(x: 9, y: 0.5))
            shade.close()
            shade.fill()
            for x in [8.2, 10.4] {
                NSBezierPath(ovalIn: NSRect(x: x, y: 8, width: 1.2, height: 1.5)).fill()
            }
            for x in [5.0, 11.6] {
                let page = NSBezierPath()
                page.move(to: NSPoint(x: x, y: 10.8))
                page.curve(to: NSPoint(x: x + 5.8, y: 10.8), controlPoint1: NSPoint(x: x + 2, y: 9.7), controlPoint2: NSPoint(x: x + 4, y: 9.7))
                page.line(to: NSPoint(x: x + 5.8, y: 14.9))
                page.curve(to: NSPoint(x: x, y: 14.9), controlPoint1: NSPoint(x: x + 4, y: 13.8), controlPoint2: NSPoint(x: x + 2, y: 13.8))
                page.close()
                page.fill()
            }
            NSBezierPath(roundedRect: NSRect(x: 1, y: 15.8, width: 17, height: 1.5), xRadius: 0.7, yRadius: 0.7).fill()
            return true
        }
        image.isTemplate = true
        studyStatus.button?.image = image
        studyStatus.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        studyStatus.button?.setAccessibilityLabel(L("DeskMate sayacı", "DeskMate timer"))
        studyStatus.menu = menu
        updateStudyControls()
    }

    @objc func toggleStudy() {
        web?.evaluateJavaScript("window.dispatchEvent(new Event('desk-timer-toggle'))", completionHandler: nil)
    }

    static func clockText(_ seconds: Int) -> String {
        seconds < 3600 ? String(format: "%02d:%02d", seconds / 60, seconds % 60)
            : String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }

    func updateStudyControls() {
        let timer = studySnapshot["timer"] as? [String: Any] ?? [:]
        let courses = studySnapshot["courses"] as? [[String: Any]] ?? []
        let course = courses.first { ($0["id"] as? String) == (timer["courseId"] as? String) }
        let running = timer["running"] as? Bool == true
        let stored = timer["remainingSec"] as? Double ?? 0
        let endsAt = timer["endsAt"] as? Double ?? 0
        let remaining = running ? ceil(endsAt / 1000 - Date().timeIntervalSince1970) : stored
        let seconds = Int(max(0, min(10800, remaining)))
        let clock = Self.clockText(seconds)
        let completed = (timer["completedSeconds"] as? Double ?? 0) > 0
        let active = !completed && (running || stored < (timer["durationSec"] as? Double ?? 0))
        statusClock.title = active ? L("Kalan süre · ", "Time left · ") + clock : completed ? L("Çalışma tamamlandı", "Session complete") : L("Çalışmaya hazır", "Ready to study")
        studyStatus.button?.toolTip = statusClock.title
        studyStatus.button?.title = active ? clock : ""
        studyStatus.button?.imagePosition = active ? .noImage : .imageOnly
        statusToggle.title = running ? L("Duraklat", "Pause") : L("Başlat", "Start")
        statusToggle.isEnabled = course != nil && !completed
    }

    func storedData() -> [String: Any] {
        guard let bytes = try? Data(contentsOf: folder.appendingPathComponent("data.json")),
              let value = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { return [:] }
        return value
    }
    func buildMainMenu() {
        let menu = NSMenu()
        let item = NSMenuItem(); menu.addItem(item)
        let appMenu = NSMenu(); item.submenu = appMenu
        appMenu.addItem(withTitle: L("DeskMate Hakkında", "About DeskMate"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("DeskMate’i Gizle", "Hide DeskMate"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: L("DeskMate’ten Çık", "Quit DeskMate"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenuItem(); edit.title = L("Düzen", "Edit"); menu.addItem(edit)
        let editMenu = NSMenu(title: L("Düzen", "Edit")); edit.submenu = editMenu
        for (title, action, key) in [(L("Geri Al", "Undo"), "undo:", "z"), (L("Kes", "Cut"), "cut:", "x"), (L("Kopyala", "Copy"), "copy:", "c"), (L("Yapıştır", "Paste"), "paste:", "v"), (L("Tümünü Seç", "Select All"), "selectAll:", "a")] {
            editMenu.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        NSApp.mainMenu = menu
    }
    func applyLanguage(_ data: [String: Any]) {
        let next = usesEnglish(data, system: systemLanguage)
        guard next != english else { return }
        english = next
        guard window != nil, NSApp.mainMenu != nil else { return }
        buildMainMenu(); configureStudyControls()
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        english = usesEnglish(storedData(), system: systemLanguage)
        buildMainMenu()
        configureStudyControls()
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.updateStudyControls() }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        web = WKWebView(frame: .zero, configuration: config)
        web.uiDelegate = self; web.navigationDelegate = self
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "DeskMate"; window.minSize = NSSize(width: 400, height: 400)
        window.setFrameAutosaveName("DersOdakMainWindow")
        window.contentView = web; window.center(); window.makeKeyAndOrderFront(nil)
        let url = Bundle.main.url(forResource: "index", withExtension: "html")!
        web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        NSApp.activate(ignoringOtherApps: true)
    }
    // The menu bar timer and its sound alarm live in this process, so closing the window must not quit.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow(); return false
    }
    @objc func showMainWindow() {
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        guard frame.isMainFrame, frame.request.url?.isFileURL == true, prompt.hasPrefix("dersodak:") else { completionHandler(nil); return }
        if prompt == "dersodak:notification-permission" {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
                let payload: [String: Any] = error.map { ["error": $0.localizedDescription] } ?? ["value": granted]
                let bytes = try! JSONSerialization.data(withJSONObject: payload)
                DispatchQueue.main.async {
                    if granted { self.deadlineSignature = ""; self.deadlineErrorSignature = "" }
                    completionHandler(String(decoding: bytes, as: UTF8.self))
                }
            }
            return
        }
        do {
            let value = try perform(String(prompt.dropFirst(9)), text: defaultText ?? "")
            let result = try JSONSerialization.data(withJSONObject: ["value": value])
            completionHandler(String(decoding: result, as: UTF8.self))
        } catch {
            let result = try! JSONSerialization.data(withJSONObject: ["error": error.localizedDescription])
            completionHandler(String(decoding: result, as: UTF8.self))
        }
    }
    func historyFiles() throws -> [URL] {
        let directory = folder.appendingPathComponent("History", isDirectory: true)
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]).filter {
            $0.lastPathComponent.range(of: #"^(daily-[0-9]{4}-[0-9]{2}-[0-9]{2}|before-restore-[A-Fa-f0-9-]+)\.json$"#, options: .regularExpression) != nil
        }.sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
    }
    func recordHistory(_ bytes: Data, checkpoint: Bool = false, now: Date = Date()) throws {
        let object = try JSONSerialization.jsonObject(with: bytes)
        guard let value = object as? [String: Any], value["courses"] is [Any], value["sessions"] is [Any] else { throw CocoaError(.fileReadCorruptFile) }
        let directory = folder.appendingPathComponent("History", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        let name = checkpoint ? "before-restore-" + UUID().uuidString : "daily-" + formatter.string(from: now)
        let destination = directory.appendingPathComponent(name + ".json")
        if !FileManager.default.fileExists(atPath: destination.path) { try bytes.write(to: destination, options: .atomic) }
        let files = try historyFiles()
        for (prefix, limit) in [("daily-", 14), ("before-restore-", 3)] {
            for stale in files.filter({ $0.lastPathComponent.hasPrefix(prefix) }).dropFirst(limit) { try FileManager.default.removeItem(at: stale) }
        }
    }
    func perform(_ action: String, text: String) throws -> Any {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("data.json")
        switch action {
        case "system-language": return systemLanguage
        case "test-sound":
            NSSound(named: NSSound.Name("Glass"))?.play(); return true
        case "theme":
            switch text {
            case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
            case "light": NSApp.appearance = NSAppearance(named: .aqua)
            default: NSApp.appearance = nil
            }
            return true
        case "load": return fm.fileExists(atPath: file.path) ? try String(contentsOf: file, encoding: .utf8) : ""
        case "history-list":
            return try historyFiles().map { url -> [String: Any] in
                let attributes = try url.resourceValues(forKeys: [.contentModificationDateKey])
                return ["id": url.lastPathComponent, "date": ISO8601DateFormatter().string(from: attributes.contentModificationDate ?? Date()), "checkpoint": url.lastPathComponent.hasPrefix("before-restore-")]
            }
        case "history-read":
            guard let url = try historyFiles().first(where: { $0.lastPathComponent == text }) else { throw CocoaError(.fileNoSuchFile) }
            return try String(contentsOf: url, encoding: .utf8)
        case "history-restore":
            let object = try JSONSerialization.jsonObject(with: Data(text.utf8))
            guard let value = object as? [String: Any], value["courses"] is [Any], value["sessions"] is [Any] else { throw CocoaError(.fileReadCorruptFile) }
            if fm.fileExists(atPath: file.path) { try recordHistory(Data(contentsOf: file), checkpoint: true) }
            return try perform("save", text: text)
        case "history-checkpoint":
            if fm.fileExists(atPath: file.path) { try recordHistory(Data(contentsOf: file), checkpoint: true) }
            return true
        case "save":
            let bytes = Data(text.utf8)
            let object = try JSONSerialization.jsonObject(with: bytes)
            guard let dict = object as? [String: Any], dict["courses"] is [Any], dict["sessions"] is [Any] else { throw CocoaError(.fileReadCorruptFile) }
            if fm.fileExists(atPath: file.path) {
                let previous = try Data(contentsOf: file)
                try recordHistory(previous)
                try previous.write(to: folder.appendingPathComponent("data.backup.json"), options: .atomic)
            }
            if !fm.fileExists(atPath: file.path) { try recordHistory(bytes) }
            try bytes.write(to: file, options: .atomic)
            studySnapshot = dict
            applyLanguage(dict)
            updateStudyControls()
            syncAlarm(dict)
            syncDeadlineReminders(dict)
            return true
        case "backup":
            let panel = NSSavePanel(); panel.title = L("DeskMate Yedeğini Kaydet", "Save DeskMate Backup"); panel.nameFieldStringValue = L("DeskMate-Yedek.json", "DeskMate-Backup.json")
            guard panel.runModal() == .OK, let url = panel.url else { return false }
            try Data(text.utf8).write(to: url, options: .atomic); return true
        default: throw CocoaError(.featureUnsupported)
        }
    }
    func syncAlarm(_ data: [String: Any]) {
        let timer = data["timer"] as? [String: Any] ?? [:]
        let settings = data["settings"] as? [String: Any] ?? [:]
        let sound = settings["soundEnabled"] as? Bool ?? true
        let notifications = settings["notificationsEnabled"] as? Bool ?? false
        let end = (timer["endsAt"] as? NSNumber)?.doubleValue ?? 0
        let mode = timer["mode"] as? String ?? "focus"
        let running = (timer["running"] as? Bool ?? false) && mode == "focus"
        let signature = running ? "\(end)-\(sound)-\(notifications)-\(mode)-\(english)" : "stopped"
        guard signature != alarmSignature else { return }
        alarmSignature = signature
        // A just-completed web timer must not cancel an alarm already due.
        let previousAlarmIsDue = alarmEndsAt > 0 && alarmEndsAt <= Date().timeIntervalSince1970
        let center = UNUserNotificationCenter.current()
        if !previousAlarmIsDue {
            alarmTimer?.invalidate()
            center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        }
        alarmTimer = nil
        alarmEndsAt = running ? end / 1000 : 0
        let delay = end / 1000 - Date().timeIntervalSince1970
        guard running, delay > 0, delay <= 10800 else { return }
        guard notifications else { scheduleSound(after: delay, enabled: sound); return }
        center.getNotificationSettings { [weak self] permission in
            DispatchQueue.main.async {
                guard let self = self, self.alarmSignature == signature else { return }
                guard permission.authorizationStatus == .authorized || permission.authorizationStatus == .provisional else {
                    self.scheduleSound(after: max(0.1, end / 1000 - Date().timeIntervalSince1970), enabled: sound)
                    self.notificationWarning(); return
                }
                let remaining = end / 1000 - Date().timeIntervalSince1970
                guard remaining > 0 else { self.scheduleSound(after: 0.1, enabled: sound); return }
                let content = UNMutableNotificationContent()
                content.title = self.L("Çalışman tamamlandı", "Study session complete")
                content.body = self.L("Çalışma süren doldu. DeskMate’te yeni bir çalışma başlatabilirsin.", "Your study time is up. You can start a new session in DeskMate.")
                if sound { content.sound = .default }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, remaining), repeats: false)
                center.add(UNNotificationRequest(identifier: self.notificationID, content: content, trigger: trigger)) { [weak self] error in
                    guard error != nil else { return }
                    DispatchQueue.main.async {
                        guard let self = self, self.alarmSignature == signature else { return }
                        self.scheduleSound(after: max(0.1, end / 1000 - Date().timeIntervalSince1970), enabled: sound)
                        self.notificationWarning()
                    }
                }
            }
        }
    }
    struct DeadlinePlan {
        let identifier: String
        let fireDate: Date
        let title: String
        let body: String
        let sound: Bool
        var weekday: Int? = nil
    }
    // Local date-only deadlines are reminded the preceding day at 09:00.
    func deadlinePlans(_ data: [String: Any], now: Date = Date(), calendar: Calendar = .current) -> [DeadlinePlan] {
        let courses = data["courses"] as? [[String: Any]] ?? []
        let sound = (data["settings"] as? [String: Any])?["soundEnabled"] as? Bool ?? true
        var plans: [String: DeadlinePlan] = [:]
        let english = usesEnglish(data, system: systemLanguage)
        func L(_ tr: String, _ en: String) -> String { english ? en : tr }
        let typeNames = ["Vize": "Midterm", "Final": "Final", "Quiz": "Quiz", "Proje": "Project", "Ödev": "Assignment", "Diğer": "Other", "Teslim": "Deadline"]
        for course in courses {
            guard let courseID = course["id"] as? String else { continue }
            for assessment in course["assessments"] as? [[String: Any]] ?? [] {
                guard assessment["remind"] as? Bool == true, assessment["done"] as? Bool != true,
                      let assessmentID = assessment["id"] as? String,
                      let dateString = assessment["date"] as? String else { continue }
                let parts = dateString.split(separator: "-").compactMap { Int($0) }
                guard parts.count == 3 else { continue }
                let time = assessment["time"] as? String ?? ""
                let timeParts = time.split(separator: ":").compactMap { Int($0) }
                let validTime = time.range(of: #"^([01][0-9]|2[0-3]):[0-5][0-9]$"#, options: .regularExpression) != nil && timeParts.count == 2
                let twoHours = assessment["reminder"] as? String == "twoHours"
                if twoHours && !validTime { continue }
                var components = DateComponents()
                components.year = parts[0]; components.month = parts[1]; components.day = parts[2]
                components.hour = validTime ? timeParts[0] : 9; components.minute = validTime ? timeParts[1] : 0
                guard let due = calendar.date(from: components), calendar.component(.year, from: due) == parts[0],
                      calendar.component(.month, from: due) == parts[1], calendar.component(.day, from: due) == parts[2],
                      calendar.component(.hour, from: due) == components.hour,
                      calendar.component(.minute, from: due) == components.minute,
                      let fire = twoHours ? due.addingTimeInterval(-7200) : calendar.date(byAdding: .day, value: -1, to: due), fire > now else { continue }
                let identifier = deadlinePrefix + courseID + ":" + assessmentID
                plans[identifier] = DeadlinePlan(identifier: identifier, fireDate: fire,
                    title: (twoHours ? L("İki saat sonra: ", "In two hours: ") : L("Yarın: ", "Tomorrow: ")) + { (type: String) in L(type, typeNames[type] ?? type) }(assessment["type"] as? String ?? "Teslim"),
                    body: (course["name"] as? String ?? L("Ders", "Course")) + " · " + (assessment["title"] as? String ?? L("Teslim", "Deadline")) + (validTime ? " · " + time : ""), sound: sound)
            }
        }
        for note in data["personalNotes"] as? [[String:Any]] ?? [] {
            guard note["done"] as? Bool != true, let id=note["id"] as? String,
                  let reminder=note["reminder"] as? [String:Any],reminder["enabled"] as? Bool == true,
                  let day=reminder["day"] as? Int,(1...7).contains(day),let time=reminder["time"] as? String,
                  time.range(of:#"^([01][0-9]|2[0-3]):[0-5][0-9]$"#,options:.regularExpression) != nil else{continue}
            let parts=time.split(separator:":").compactMap{Int($0)}
            var components=DateComponents();components.weekday=day%7+1;components.hour=parts[0];components.minute=parts[1]
            guard let fire=calendar.nextDate(after:now,matching:components,matchingPolicy:.nextTime) else{continue}
            let linked=courses.first{($0["id"] as? String)==(reminder["courseId"] as? String)}?["name"] as? String
            let key=deadlinePrefix+"note:"+id
            plans[key]=DeadlinePlan(identifier:key,fireDate:fire,title:linked.map{L("Hatırlatma · ", "Reminder · ")+$0} ?? L("Hatırlatma", "Reminder"),body:String((note["text"] as? String ?? L("Not", "Note")).prefix(500)),sound:sound,weekday:components.weekday)
        }
        return plans.values.sorted { $0.identifier < $1.identifier }
    }
    func syncDeadlineReminders(_ data: [String: Any]) {
        let plans = deadlinePlans(data)
        let signature = plans.map { [$0.identifier, String($0.fireDate.timeIntervalSince1970), $0.title, $0.body, String($0.sound), String($0.weekday ?? 0)] }
        let signatureData = try! JSONSerialization.data(withJSONObject: signature)
        let key = signatureData.base64EncodedString()
        guard key != deadlineSignature else { return }
        deadlineSignature = key; deadlineGeneration += 1
        let generation = deadlineGeneration, center = UNUserNotificationCenter.current()
        let desired = Dictionary(uniqueKeysWithValues: plans.map { ($0.identifier, $0) })
        center.getPendingNotificationRequests { [weak self] pending in
            DispatchQueue.main.async {
                guard let self = self, self.deadlineGeneration == generation else { return }
                let old = pending.filter { $0.identifier.hasPrefix(self.deadlinePrefix) }
                center.removePendingNotificationRequests(withIdentifiers: old.filter { desired[$0.identifier] == nil }.map { $0.identifier })
                guard !plans.isEmpty else { return }
                center.getNotificationSettings { [weak self] permission in
                    DispatchQueue.main.async {
                        guard let self = self, self.deadlineGeneration == generation else { return }
                        guard permission.authorizationStatus == .authorized || permission.authorizationStatus == .provisional else {
                            center.removePendingNotificationRequests(withIdentifiers: old.map { $0.identifier })
                            self.deadlineWarning(key); return
                        }
                        for plan in plans {
                            if let request = old.first(where: { $0.identifier == plan.identifier }),
                               request.content.title == plan.title, request.content.body == plan.body,
                               (request.content.sound != nil) == plan.sound,
                               let savedTrigger = request.trigger as? UNCalendarNotificationTrigger,
                               savedTrigger.repeats == (plan.weekday != nil),
                               let nextDate = savedTrigger.nextTriggerDate(),
                               abs(nextDate.timeIntervalSince(plan.fireDate)) < 1 { continue }
                            let content = UNMutableNotificationContent()
                            content.title = plan.title; content.body = plan.body
                            if plan.sound { content.sound = .default }
                            var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: plan.fireDate)
                            if let weekday=plan.weekday{components=Calendar.current.dateComponents([.hour,.minute],from:plan.fireDate);components.weekday=weekday}
                            components.timeZone = .current
                            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: plan.weekday != nil)
                            center.add(UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger)) { [weak self] error in
                                if error != nil { DispatchQueue.main.async { guard let self = self, self.deadlineGeneration == generation else { return }; self.deadlineWarning(key) } }
                            }
                        }
                    }
                }
            }
        }
    }
    func deadlineWarning(_ signature: String) {
        guard deadlineErrorSignature != signature else { return }
        deadlineErrorSignature = signature
        web?.evaluateJavaScript("window.dispatchEvent(new Event('dersodak-reminder-error'))", completionHandler: nil)
    }

    func scheduleSound(after delay: TimeInterval, enabled: Bool) {
        guard enabled else { return }
        alarmTimer = Timer(timeInterval: delay, repeats: false) { _ in NSSound(named: NSSound.Name("Glass"))?.play() }
        RunLoop.main.add(alarmTimer!, forMode: .common)
    }
    func notificationWarning() {
        web.evaluateJavaScript("window.dispatchEvent(new Event('dersodak-notification-error'))", completionHandler: nil)
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        var options: UNNotificationPresentationOptions = [.banner, .list]
        if notification.request.content.sound != nil { options.insert(.sound) }
        completionHandler(options)
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = NSAlert(); alert.messageText = "DeskMate"; alert.informativeText = message; alert.runModal(); completionHandler()
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert(); alert.messageText = "DeskMate"; alert.informativeText = message
        alert.addButton(withTitle: L("Onayla", "Confirm")); alert.addButton(withTitle: L("Vazgeç", "Cancel")); completionHandler(alert.runModal() == .alertFirstButtonReturn)
    }
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
        completionHandler(panel.runModal() == .OK ? panel.urls : nil)
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(navigationAction.request.url?.isFileURL == true ? .allow : .cancel)
    }
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
