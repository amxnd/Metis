# Metis 0.0.3

Metis is an offline student planner built as a Swift Playgrounds app project for iPhone and iPad. Version 0.0.3 includes modules, assignments, task sheets, grades, due dates, and a saved light/dark appearance choice.

## Open in Swift Playgrounds

1. Move `Metis-0.0.3-Playgrounds.zip` to the iPad using Files, OneDrive, or AirDrop.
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

The default grade scale can be adjusted separately for each module. Entered letter grades convert to the midpoint of the selected band; percentage and fraction entries preserve their exact percentage.
