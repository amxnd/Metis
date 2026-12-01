# Metis 0.3.1

Metis is an offline student planner built as a Swift Playgrounds app project for iPhone and iPad. Version 0.3.1 makes upcoming exams visible from the Plan tab, includes the exam start time, and combines assignment and routine selection in the Study timer.

## Open in Swift Playgrounds

1. Move `Metis-0.3.1-Playgrounds.zip` to the iPad using Files, OneDrive, or AirDrop.
2. Open the ZIP in Files, then open the extracted `Metis.swiftpm` project in Swift Playgrounds.
3. Run it on the iPad or install/run it on a connected iPhone.

The app stores its data as JSON in its local Documents folder. It does not use accounts, a server, or its own network connection. Calendar events you import are copied into Metis and remain available to the local planner.

## Calendar import in Swift Playgrounds

Calendar import is optional; you can always add your routine manually.

1. In Swift Playgrounds, open **App Settings** in the sidebar.
2. Open **Capabilities** and enable **Calendars**.
3. Add a purpose string such as: “Metis reads calendar events to plan study sessions around classes and commitments. Imported events are saved on this device.”
4. Run Metis and choose **Import calendar** in the Plan tab. iPadOS will ask whether Metis may read calendar events.

Metis copies timed events for the selected week into its local data. Editing or removing an imported event in Metis does not modify the event in Apple Calendar. All-day events are skipped because they do not describe a free-time window precisely.

## What is in this version

- Create, rename, and delete modules. Deleting a module also deletes its assignments and exams.
- Add assignments with due date and time, priority, status, estimated effort, and optional grade.
- Add exams with a date and exam duration. The weekly planner targets five hours of preparation per exam, scheduled before its date and around classes and commitments.
- Enter grades as percentages, fractions, or letter grades; each module has an editable default scale.
- Add checklist subtasks with notes, and configure local deadline notifications.
- Use the Study tab for a configurable focus timer. Focus and break lengths use dropdown menus, and only active focus time is logged.
- Start an upcoming planned session early from the Study tab. Its active focus time is credited to that routine and completes it when the planned duration is reached.
- Set local study session reminders in Plan preferences. They default to one hour before each session and can be adjusted or disabled.
- Use the Plan tab to add repeating classes and commitments, import one week's timed Apple Calendar events, and browse assignment deadlines and study suggestions in a day-by-day agenda.
- Generate an editable on-device plan that prioritizes upcoming assignments, estimated effort, daily study limits, routine conflicts, preferred study hours, and the Study tab's configured breaks. Work due the following week receives a lighter first step.
- Study sessions are clearly labeled `[Study]` and can be kept, edited/rescheduled, passed on, or marked complete. Assignment due items open their assignment details.
- Add and edit exams in the Exams tab; exam dates also appear in the Plan agenda.
- Switch between light and dark appearance in Settings.
- Assignment, exam, routine, study log, and generated plan data stay on device in the app's local data file.

The planner is deliberately deterministic and fully offline. It uses assignment deadlines and the routine you provide; it does not send schedule or assignment data to a cloud AI service.
