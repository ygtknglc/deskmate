"""Create an isolated app that tests native alarm cancellation and disk writes."""
from pathlib import Path
import plistlib, subprocess
root = Path(__file__).resolve().parents[1]
app = Path('/tmp/DersOdak-NativeTests.app')
(app/'Contents/MacOS').mkdir(parents=True, exist_ok=True)
source = (root/'Sources/main.swift').read_text().split('let app = NSApplication.shared')[0]
source = source.replace('FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DersOdak", isDirectory: true)', 'URL(fileURLWithPath: "/tmp/DersOdak-NativeTests-Data", isDirectory: true)')
source += r'''
let delegate = AppDelegate()
delegate.systemLanguage = "tr-TR"
let end = (Date().timeIntervalSince1970 + 60) * 1000
var data: [String: Any] = ["courses": [], "sessions": [], "settings": ["soundEnabled": true, "notificationsEnabled": false], "timer": ["running": true, "endsAt": end, "mode": "focus"]]
func write() throws {
    let json = try JSONSerialization.data(withJSONObject: data)
    _ = try delegate.perform("save", text: String(decoding: json, as: UTF8.self))
}
try write()
let first = delegate.alarmTimer!
assert(first.isValid)
try write()
assert(delegate.alarmTimer === first, "Unrelated saves must not reschedule the alarm")
data["timer"] = ["running": false, "mode": "focus"]
try write()
assert(!first.isValid && delegate.alarmTimer == nil, "Pause/reset must cancel sound")
data["timer"] = ["running": true, "endsAt": end, "mode": "focus"]
try write()
let resumed = delegate.alarmTimer!
assert(resumed.isValid)
data["settings"] = ["soundEnabled": false, "notificationsEnabled": false]
try write()
assert(!resumed.isValid && delegate.alarmTimer == nil, "Turning sound off cancels the pending sound")
data["settings"] = ["soundEnabled": true, "notificationsEnabled": false]
try write()
let due = delegate.alarmTimer!
delegate.alarmEndsAt = Date().timeIntervalSince1970 - 0.01
data["timer"] = ["running": false, "mode": "break"]
try write()
assert(due.isValid, "Web completion must not cancel an alarm already due")
due.invalidate()
let bytes = try Data(contentsOf: delegate.folder.appendingPathComponent("data.json"))
let stored = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
assert((stored["timer"] as! [String: Any])["running"] as! Bool == false)
assert(FileManager.default.fileExists(atPath: delegate.folder.appendingPathComponent("data.backup.json").path))

// Exercise history in the isolated test data directory only.
let fm = FileManager.default
let historyFolder = delegate.folder.appendingPathComponent("History")
if fm.fileExists(atPath: historyFolder.path) { try fm.removeItem(at: historyFolder) }
let original = try Data(contentsOf: delegate.folder.appendingPathComponent("data.json"))
let firstDay = Date(timeIntervalSince1970: 1700000000)
try delegate.recordHistory(original, now: firstDay)
try delegate.recordHistory(Data("{\"courses\":[],\"sessions\":[],\"marker\":1}".utf8), now: firstDay)
assert(try! delegate.historyFiles().count == 1)
let firstHistory = try delegate.historyFiles()[0]
assert(try! Data(contentsOf: firstHistory) == original, "Same-day saves preserve the first snapshot")
for offset in 1...20 { try delegate.recordHistory(original, now: firstDay.addingTimeInterval(Double(offset)*86400)) }
assert(try! delegate.historyFiles().filter { $0.lastPathComponent.hasPrefix("daily-") }.count == 14)
for _ in 1...5 { try delegate.recordHistory(original, checkpoint: true) }
assert(try! delegate.historyFiles().filter { $0.lastPathComponent.hasPrefix("before-restore-") }.count == 3)
let listed = try delegate.perform("history-list", text: "") as! [[String: Any]]
assert(listed.count == 17)
let historyID = listed[0]["id"] as! String
let historyText = try delegate.perform("history-read", text: historyID) as! String
assert(try! JSONSerialization.jsonObject(with: Data(historyText.utf8)) is [String: Any])
do { _ = try delegate.perform("history-read", text: "../data.json"); assertionFailure("Traversal accepted") } catch {}
do { _ = try delegate.perform("history-restore", text: "{}"); assertionFailure("Invalid restore accepted") } catch {}
assert(try! Data(contentsOf: delegate.folder.appendingPathComponent("data.json")) == original)
_ = try delegate.perform("history-restore", text: "{\"courses\":[],\"sessions\":[],\"settings\":{},\"timer\":{\"running\":false},\"marker\":2}")
let restored = try JSONSerialization.jsonObject(with: Data(contentsOf: delegate.folder.appendingPathComponent("data.json"))) as! [String: Any]
assert(restored["marker"] as! Int == 2)
let safetyCopies = try delegate.historyFiles().filter { $0.lastPathComponent.hasPrefix("before-restore-") }
assert(safetyCopies.count == 3)
assert(try! Data(contentsOf: safetyCopies[0]) == original)
print("PASS: daily history, same-day preservation, retention limits, list/read, traversal rejection, invalid restore protection and pre-restore safety copy")

var testCalendar = Calendar(identifier: .gregorian)
testCalendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
let iso = ISO8601DateFormatter()
let now = iso.date(from: "2026-10-30T12:00:00Z")!
var quiz: [String: Any] = ["id": "quiz", "type": "Quiz", "title": "Quiz 1", "date": "2026-11-02", "done": false, "remind": true]
func fixture(_ assessment: [String: Any]) -> [String: Any] { ["courses": [["id": "course", "name": "Ders", "assessments": [assessment]]], "settings": ["soundEnabled": false]] }
var plans = delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar)
assert(plans.count == 1)
assert(plans[0].fireDate == iso.date(from: "2026-11-01T06:00:00Z")!)
assert(plans[0].sound == false)
assert(plans[0].title == "Yarın: Quiz")
let notificationComponents = testCalendar.dateComponents([.year,.month,.day,.hour,.minute], from: plans[0].fireDate)
assert(notificationComponents.hour == 9 && notificationComponents.minute == 0)
quiz["date"] = "2026-11-04"
plans = delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar)
assert(plans[0].fireDate == iso.date(from: "2026-11-03T06:00:00Z")!)
quiz["done"] = true
assert(delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar).isEmpty)
quiz["done"] = false; quiz["remind"] = false
assert(delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar).isEmpty)
quiz["remind"] = true; quiz["date"] = "2026-10-31"
assert(delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar).isEmpty)
quiz["date"] = "2026-02-30"
assert(delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar).isEmpty)
assert(delegate.deadlinePlans(["courses": []], now: now, calendar: testCalendar).isEmpty)
quiz["date"] = "2026-11-01"
var dstCalendar = Calendar(identifier: .gregorian)
dstCalendar.timeZone = TimeZone(identifier: "America/New_York")!
let dstPlans = delegate.deadlinePlans(fixture(quiz), now: now, calendar: dstCalendar)
assert(dstPlans[0].fireDate == iso.date(from: "2026-10-31T13:00:00Z")!, "Previous local day at 09:00 must respect DST")
quiz["date"] = "2026-11-03"; quiz["time"] = "23:59"; quiz["reminder"] = "twoHours"
let hoursPlans = delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar)
assert(hoursPlans.count == 1)
assert(hoursPlans[0].fireDate == iso.date(from: "2026-11-03T18:59:00Z")!)
assert(hoursPlans[0].title == "İki saat sonra: Quiz")
assert(hoursPlans[0].body.contains("23:59"))
quiz["time"] = "01:00"
assert(delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar)[0].fireDate == iso.date(from: "2026-11-02T20:00:00Z")!)
quiz["reminder"] = "day"; quiz["time"] = "23:59"
assert(delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar)[0].fireDate == iso.date(from: "2026-11-02T20:59:00Z")!)
quiz["reminder"] = "twoHours"; quiz["time"] = ""
assert(delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar).isEmpty)
quiz["time"] = "24:00"
assert(delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar).isEmpty)
quiz["time"] = "14:00"; quiz["date"] = "2026-10-30"
assert(delegate.deadlinePlans(fixture(quiz), now: now, calendar: testCalendar).isEmpty)

var weeklyFixture: [String: Any] = ["courses": [["id":"course","name":"Veritabanı"]],"personalNotes":[["id":"weekly","text":"Dosyaları kontrol et","done":false,"reminder":["enabled":true,"day":5,"time":"17:00","courseId":"course"]]]]
let weeklyPlan=delegate.deadlinePlans(weeklyFixture,now:now,calendar:testCalendar)
assert(weeklyPlan.count==1 && weeklyPlan[0].weekday==6)
assert(weeklyPlan[0].title.contains("Veritabanı"))
assert(testCalendar.component(.hour,from:weeklyPlan[0].fireDate)==17)
weeklyFixture["personalNotes"]=[["id":"weekly","text":"Done","done":true,"reminder":["enabled":true,"day":5,"time":"17:00"]]]
assert(delegate.deadlinePlans(weeklyFixture,now:now,calendar:testCalendar).isEmpty)
weeklyFixture["personalNotes"]=[["id":"weekly","text":"Off","reminder":["enabled":false,"day":5,"time":"17:00"]]]
assert(delegate.deadlinePlans(weeklyFixture,now:now,calendar:testCalendar).isEmpty)
weeklyFixture["personalNotes"]=[["id":"weekly","text":"Invalid","reminder":["enabled":true,"day":8,"time":"25:00"]]]
assert(delegate.deadlinePlans(weeklyFixture,now:now,calendar:testCalendar).isEmpty)
print("PASS: weekly note plans, weekday conversion, course name, done/off/invalid suppression")

print("PASS: timed day reminder, two-hour reminder, cross-midnight scheduling, missing/invalid time and elapsed reminder rejection")
print("PASS: reminder opt-in, previous day 09:00, local timezone/DST, date change, complete/delete/off cancellation, past and invalid dates")

assert(!usesEnglish([:], system: "tr-TR") && usesEnglish([:], system: "de-DE"))
assert(usesEnglish(["settings": ["language": "en"]], system: "tr-TR") && !usesEnglish(["settings": ["language": "tr"]], system: "en-US"))
var englishFixture = weeklyFixture
englishFixture["settings"] = ["language": "en"]
englishFixture["personalNotes"] = [["id":"weekly","text":"Check files","done":false,"reminder":["enabled":true,"day":5,"time":"17:00"]]]
assert(delegate.deadlinePlans(englishFixture, now: now, calendar: testCalendar)[0].title.hasPrefix("Reminder"))
print("PASS: language selection and English reminder text")
delegate.window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
delegate.window.isReleasedWhenClosed = false
delegate.buildMainMenu()
delegate.configureStudyControls()
for language in ["en", "tr", "en", "system"] {
    data["settings"] = ["language": language, "soundEnabled": false]
    try write()
}
assert(delegate.studyStatus.menu!.items.contains(delegate.statusToggle))
assert(NSApp.mainMenu!.items.count == 2 && delegate.studyStatus.menu!.items.count == 6)
print("PASS: live language switching rebuilds menus without crashing")
print("PASS: native sound schedule, unchanged save, pause, resume, sound off, completion race, atomic JSON and backup")
assert(AppDelegate.clockText(0) == "00:00" && AppDelegate.clockText(3599) == "59:59")
assert(AppDelegate.clockText(3600) == "01:00:00" && AppDelegate.clockText(7325) == "02:02:05")
assert(!delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared), "Closing the window must keep the timer alive")
delegate.window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled, .closable], backing: .buffered, defer: false)
delegate.window.isReleasedWhenClosed = false
delegate.window.orderOut(nil)
_ = delegate.applicationShouldHandleReopen(NSApplication.shared, hasVisibleWindows: false)
assert(delegate.window.isVisible, "Dock click must bring the window back")
delegate.window.close()
print("PASS: window close keeps app running, reopen restores window, menu clock format")
'''
path = Path('/tmp/dersodak-native-tests.swift'); path.write_text(source)
info = plistlib.loads((root/'Info.plist').read_bytes()); info['CFBundleIdentifier'] = 'com.dersodak.nativetests'; info['CFBundleExecutable'] = 'DersOdak'
(app/'Contents/Info.plist').write_bytes(plistlib.dumps(info))
subprocess.run(['swiftc', str(path), '-module-cache-path', '/tmp/dersodak-swift-cache', '-framework','Cocoa','-framework','WebKit','-framework','UserNotifications','-o',str(app/'Contents/MacOS/DersOdak')], check=True)
subprocess.run(['codesign','--force','--sign','-',str(app)],check=True)
print(app/'Contents/MacOS/DersOdak')
