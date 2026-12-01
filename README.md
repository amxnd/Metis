# Metis 0.0.6

Metis is an offline student planner built as a Swift Playgrounds app project for iPhone and iPad. Version 0.0.6 includes modules, assignments, task sheets, grades, due dates, local deadline reminders, and a focus timer with locally saved active study time.

## Open in Swift Playgrounds

1. Move `Metis-0.0.6-Playgrounds.zip` to the iPad using Files, OneDrive, or AirDrop.
2. Open the ZIP in Files, then open the extracted `Metis.swiftpm` project in Swift Playgrounds.
3. Run it on the iPad or install/run it on a connected iPhone.

The app stores its data as JSON in its local Documents folder. It does not use accounts, a server, or network access.

## Current milestone

- Create, rename, and delete modules. Deleting a module also deletes its assignments after confirmation.
- Add assignments with due date and time, priority, status, estimated effort, and optional grade.
- Edit and delete assignments from their detail screen or delete them from the assignment list.
- Enter grades as percentages, fractions, or letter grades; each module has an editable default scale that converts entries to a percentage and letter.
- Add checklist subtasks with notes and mark them complete.
- Switch between light and dark appearance in Settings.
- Configure deadline reminders per assignment, including default 6-hour and 1-hour alerts or a custom date and time. Notifications are scheduled locally on the device.
- Use the Study tab to choose focus and break lengths. Completed focus intervals and stopped partial focus sessions are logged; pauses and breaks are excluded.
- View accumulated study hours on the Today dashboard.

The default grade scale can be adjusted separately for each module. Entered letter grades convert to the midpoint of the selected band; percentage and fraction entries preserve their exact percentage.
