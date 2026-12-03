# Metis

Metis is an offline student planner built as a Swift Playgrounds app project for iPhone and iPad. It helps students organize modules, assignments, exams, grades, and study time. The document converter accepts multiple PDFs and images from Files and photo batches from Photos, focus sessions run up to eight hours, and the timer no longer offers study routines.

## Open in Swift Playgrounds

1. Move `Metis-0.3.16-Playgrounds.zip` to the iPad using Files, OneDrive, or AirDrop.
2. Open the ZIP in Files, then open the extracted `Metis.swiftpm` project in Swift Playgrounds.
3. Run it on iPad, or install/run it on a connected iPhone.

Metis stores its planner data on the device. It does not use accounts, a server, or an internet connection.

## Build an unsigned IPA on demand

The GitHub Actions workflow reads `displayVersion` and `bundleVersion` from `Metis.swiftpm/Package.swift`, builds the selected branch, and names the IPA and artifact with those values. It can be started manually whenever you want an iOS build.

1. Push the source and version you want to build to GitHub.
2. Open the repository's **Actions** tab and select **Build Metis unsigned IPA**.
3. Choose **Run workflow**, select the branch to build, and start the run.
4. Download the versioned artifact ZIP from the run's **Artifacts** section and extract the IPA. GitHub keeps the artifact for 14 days.

The IPA is unsigned and must be signed by your sideloading tool before installation.

## What is in this version

- Use Home for the next three open assignments and exams, ordered by deadline and assignment priority, alongside study totals and an average grade shown as a letter plus percentage.
- Check notification permission in Settings and send a test alert. Metis also presents deadline and study reminders while the app is open.
- Use Work to manage assignments, exams, and modules in one place. Empty sections have a centered quick-create prompt; each item is shown in its own card.
- Add, rename, and delete modules. Deleting a module also deletes its assignments and exams.
- Add assignments with due date and time, priority, status, estimated effort, subtasks, reminders, and an optional grade.
- Add exams with a date and duration. The weekly planner targets up to five hours of preparation for each exam.
- Enter grades as percentages, fractions, or letters. Set one editable letter-grade scale in **Settings → Grading**; remove unused grade bands there. It applies across modules and to the Home average.
- Open **PDF & image tools** on Home to import multiple PDFs and images, convert PDF pages to JPEG or PNG, combine images into a PDF, or convert between JPEG and PNG. Imports can be added from Files and Photos in separate batches; processing is on-device.
- Use the Study tab for a configurable focus timer with compact duration presets from five minutes to eight hours. Break length is adjustable, and only active focus time is logged.
- Preview the future app-blocking controls in Timer settings. App blocking and the iOS app picker are not active in this preview.
- Link a focus session to an assignment or log it as general study. Planned study routines stay in Plan and are not selectable from the timer.
- Use Plan to add recurring classes and commitments, optionally import timed Apple Calendar events, and review assignments, exams, and study sessions in a day-by-day agenda. Upcoming assignments and exams share one deadline list, and time labels keep AM/PM together.
- Generate an editable weekly plan around routines, preferred study hours, deadlines, estimated effort, and daily study limits. Suggestions can be kept, edited/rescheduled, passed on, or marked complete.
- Switch between light and dark appearance in Settings.
- Export converted files through the iOS share sheet. Planner data stays in the app's local data file.

The planner is deterministic and fully offline. Schedule and assignment data are not sent to a cloud AI service.

## Optional calendar import

You can add routines manually; calendar import is optional.

1. In Swift Playgrounds, open **App Settings** in the sidebar.
2. Open **Capabilities** and enable **Calendars**.
3. Add a purpose string such as: “Metis reads calendar events to plan study sessions around classes and commitments. Imported events are saved on this device.”
4. Run Metis and choose **Import calendar** in Plan. iPadOS will ask whether Metis may read calendar events.

Metis copies timed events for the selected week into its local data. Changes made in Metis do not modify Apple Calendar. All-day events are skipped because they do not describe a free-time window precisely.

