# DeskMate

**English** · [Türkçe](README.tr.md)

A macOS course and study tracker for students. It works fully offline and needs no account.

![Home](docs/en/home.png)

| Study timer | Calendar |
| --- | --- |
| ![Study timer](docs/en/study.png) | ![Calendar](docs/en/calendar.png) |

Data shown in the screenshots is sample data.

## Features

- **English and Turkish:** follows your Mac's language by default; you can change it in Settings.
- **Courses and deadlines:** midterms, finals, quizzes, projects and assignments, with reminders one day or two hours before.
- **Calendar:** add an exam, deadline or study session to any day.
- **Study timer:** 1–180 minutes, focus view, menu bar timer and a mini timer.
- **Study plan:** for work due in the next three weeks, how many minutes a day to study. Each type has a fixed target (a final 10 hours, a midterm 7, a project 8, an assignment 3, a quiz 2), less what you studied for that course in the last two weeks.
- **Statistics:** week, last 30 days, month and term, with charts in course colors.
- **Class schedule and attendance:** record attendance and see how many absences you have left.
- **Notes:** pinnable personal notes with weekly reminders.
- **Backups:** JSON export and restore, automatic backup history, term archive.

## Install

Requires macOS 12 or later; Apple Silicon and Intel.

1. Download `DeskMate-macOS.dmg` from [Releases](../../releases).
2. Drag DeskMate into the Applications folder.
3. The app is not signed with an Apple Developer ID and is not notarized. If macOS blocks the first launch, go to System Settings → Privacy & Security and choose **Open Anyway**.

Closing the window does not quit the app; the timer keeps running in the menu bar. Press ⌘Q to quit.

## Your data

Records are stored only on your Mac:

```
~/Library/Application Support/DersOdak/data.json
```

The folder keeps the app's former name, `DersOdak`, so existing records are preserved. Back up from Settings before updating.

## Build from source

Requires Xcode Command Line Tools.

```bash
cd macOS
zsh build.command
```

To package the DMG and ZIP:

```bash
zsh package-dmg.command
```

## Tests

Run from the `macOS/` folder. Requires Node 22 or later; `ui-preview.cjs` also needs Google Chrome.

```bash
node tests/smoke.cjs
```

```bash
node tests/features.cjs
```

```bash
node tests/ui-preview.cjs
```

```bash
python3 tests/native-check.py && /tmp/DersOdak-NativeTests.app/Contents/MacOS/DersOdak
```

## License

[MIT](LICENSE). The Plus Jakarta Sans font is distributed under the [SIL Open Font License](macOS/fonts/OFL.txt).
