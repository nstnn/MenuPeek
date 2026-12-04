# Days (formerly History)

Days replaces Today in the same window with a month calendar and grouped day details. The rail entry, heading and Back buttons say Days; code, routes and accessibility identifiers keep their `history` names. Past days are read-only, today points to the Today tab, and future days are editable plans (see [Planned days](#planned-days-recipe)). Browsing a past day is read-only. Explicit Continue today creates new attempts for selected unfinished past tasks while marking originals; old completed/total remains unchanged. Continued originals appear under All with their destination date and are excluded from Unfinished filters, the index and yesterday reminders.

## Sub-features

- `history-open` opens on tomorrow the first time from the Days control (later visits in the same run keep the last day and filter); the sidebar Today/Later controls return and keep the drafts. Days has no Back to Today button.
- `history-calendar` uses Previous month, Next month, and This month, with per-day labels ending in a status such as `0 of 1 complete`, `No tasks`, `2 planned`, or `No tasks planned` (for example `Monday, October 19, 2026, 0 of 1 complete`; match with `label~=`). Past days with tasks show a dot; future days with tasks show a ring. Every date can be pressed. This month selects Today with the All filter.
- `days-today` shows today's date and progress with `id=openTodayFromDays`, which selects the Today tab. Today's tasks are not listed in Days.
- `days-planned` shows a future day's planned tasks with Add task, inline edit, confirmed deletion, Move Up/Down/To and Move to Today/Tomorrow/Date…/Later. See [Planned days](#planned-days-recipe).
- `history-detail` shows the selected day's title, one year/completed-total line and grouped historical rows without card surfaces. Loaded empty days show No tasks saved and omit progress, filters and continuation controls. A filter with no matches keeps the filters and whole-day counts.
- `history-continue` selects one or more unfinished past tasks and explicitly continues them in Today; completed, continued, Today and future rows cannot be selected.
- `history-filter` changes the rows shown (All, Unfinished, Completed), not the count. The month controls, calendar grid and footer retain their natural height and top position when the detail length changes.
- `history-unfinished` lists earlier unfinished days and opens a day with the Unfinished filter. Contextual Back to History/Unfinished remains; Today/Later navigation uses the sidebar.
- `history-yesterday` opens yesterday with the Unfinished filter from the Today reminder.
- `history-read-only` leaves the database unchanged after browsing.

## How to get to it (user POV)

- Click the Days control in the Daybook rail (`Open Days`); from Later it selects Today first.
- Click the yesterday reminder on Today (`1 unfinished task from yesterday` with the `basic` seed; plural for more).
- Choose `Review unfinished…` inside History.

## Driving it with fixture.sh + mpax

Preconditions:

- A fresh run launched with `--seed basic`. Yesterday has 1 of 2 complete; three days ago has 0 of 1.
- Take `$F snapshot <run> before-history` now; it is the read-only baseline.

- **Open Days.** Run `$F ax <run> press id=taskHistoryEntry` and `$F ax <run> wait id=historyCalendar`. `value id=taskBrowserHeading` reads `Days`, `id=historyMonth` names the month that contains tomorrow (the next month on the last day), and tomorrow's `id=historyCalendarDay-<yyyy-mm-dd>` is `[selected]` with `id=plannedDayDetail` beside it. Press yesterday's cell: `value id=historyDayProgress` reads `1 of 2 tasks complete`. Do this first: Days keeps its last day and filter for the rest of the run, so after the yesterday reminder or an Unfinished day it reopens with Unfinished selected.
- **Pick a day.** Run `$F ax <run> press id=historyCalendarDay-<three days ago>`. `value id=historyDayTitle` names that date, and one row `label~=Unfinished: Renew library books` (an `id^=historyTaskRow-` element) is listed.
- **Filter.** Select yesterday again, then run `$F ax <run> press "role=AXRadioButton,label=Completed"`. Only `Completed: Send weekly report` remains, and `historyDayProgress` still reads `1 of 2 tasks complete`. Press `label=All` to restore.
- **Stable calendar layout.** Launch a fresh run with `--seed category-reordering`, then use `$F next-day <run>` (simulated rollover) and open History on the seeded day. At wide layout, compare `frame id=historyMonth`, `frame id=historyCalendar`, `frame id=historyCalendarDay-<seeded day>` and `frame id=historyThisMonth` under All, Unfinished and Completed, plus the expanded/collapsed long Learning group (`id=historyGroup-<category UUID>`). Return the browser to the top before comparing if it was scrolled. All four frames must stay identical as the detail changes between long and short. Use continuation through the interface if checking an empty Unfinished result against continued originals under All. Capture screenshots and before/after database/defaults snapshots; filtering must not write. Zoom in across the stacked-layout threshold and repeat, confirming that detail remains below the calendar and keyboard focus can still reveal its controls.
- **Months.** Run `$F ax <run> press id=historyPreviousMonth`; `historyMonth` changes to the previous month. `press id=historyThisMonth` returns and selects Today (`label~=Today\,`).
- **Unfinished.** Run `$F ax <run> press id=unfinishedHistoryEntry` and `$F ax <run> wait id=unfinishedDayList`. The rows `id=unfinishedDay-<yesterday>` and `id=unfinishedDay-<three days ago>` appear, newest first. `id=taskBrowserBack` reads `Back to Days` here. Press a day: its detail opens with the Unfinished filter, and `id=taskBrowserBack` (`Back to Unfinished`) returns to the list. `id=todayTab` returns to Today.
- **Yesterday reminder.** From Today, run `$F ax <run> press id=yesterdayHistoryEntry`. History opens on yesterday with the Unfinished segment selected.
- **Sidebar Today keeps the draft.** Before opening History, start a draft (`press id=addTask`, `type "Keep me"`). After `press id=todayTab`, `value id=newTaskDraft` still shows `Keep me`. Verify `taskBrowserBack` is absent on the calendar screen.
- **Compact calendar and empty day.** Dates with tasks have dots; other loaded dates have no count/dash. Today is underlined; selection has a tint/outline. Exact counts remain in AX/help. Select an empty past date: `historyDetailMessage` says No tasks saved, with no `historyDayProgress`, `historyFilter`, or `selectHistoryTasks`. Month failure remains an error with Retry, not an apparently empty month. Check the 240–260 pt calendar beside detail at wide content widths and the capped calendar stacked above detail in narrow columns; inspect Light/Dark, zoom, long task text and focused-control reveal.
- **Read-only proof.** Run `$F snapshot <run> after-history`. Its `db.txt` is identical to `before-history`, apart from intentional Today changes. Capture the calendar with `$F ax <run> screenshot build/verify-menupocket/evidence/<run>/history.png`.

- **Shared sidebar.** After opening History, `value id=daybookDate`, `value id=todayProgress`, `value id=manageCategories`, and `value "label=Open Settings"` remain reachable. Open Categories then Settings directly; `windows` lists one task window and no sheet. Use `press id=taskHistoryEntry` to return to History, or `press id=laterTab` to return to Later.

## Gotchas

- Day identifiers use the fixture's local date. Use `--now … --tz …` at launch when a recipe needs fixed dates, or read today's key from the launch log (`today=YYYY-MM-DD`) in `runs/<run>/fixture.log`.
- Future days are buttons whose label ends in `N planned` or `No tasks planned` (for example `Thursday, October 29, 2026, No tasks planned`). Every future day can be pressed and opens the planned-day detail.
- Days, Unfinished, and the yesterday reminder are disabled while editing, a planned-day edit or deletion confirmation is open, confirming a deletion, renaming a category, confirming a category removal, or with a Calendar block editor open. From the idle Categories pane only the History rail button is available (pressing it closes the pane); the yesterday reminder and Review unfinished… are not on screen there.
- The Unfinished list pages 31 days at a time. Testing `id=unfinishedLoadMore` needs a seed with more than 31 earlier unfinished days, which the `basic` seed does not have. Add a named seed in `FixtureMain.swift` rather than writing rows by hand, and until then report Load more as Not tested.
- `fixture.sh next-day` moves Today forward one day, so yesterday becomes the seeded Today. This is a simulated day change, not a real midnight.

### Continue today recipe

Use `basic` with `--now 2026-10-22T16:00:00Z --tz America/Toronto`. Take a snapshot before changing anything. The seed has four Today tasks (1/4) and yesterday has Call the dentist unfinished plus Send weekly report completed (1/2).

1. Open `id=yesterdayHistoryEntry`. No selection checkboxes appear initially. Press `id=selectHistoryTasks`; `id=continueHistoryTasks` is disabled until selection. Inspect `tree` for `id=continueSelection-<source UUID>`, labeled Select Call the dentist to continue today. Check the first eligible checkbox receives focus (or Cancel if every group is collapsed). Cancel or Escape must exit selection without writes; reopening starts at 0 selected. Select the checkbox, then Continue today. Verify the success message `id=historyContinuationMessage`, History still at 1/2, no unfinished row, and no second continuation action for this source.
2. Choose All. The source says Continued on Oct 22, 2026. Save a snapshot: source rowid/UUID/text/category/day/completion/order remain; only continued_on changes. `db.txt` has no timestamp columns, so compare `created_at`/`completed_at` with `sqlite3 -readonly build/verify-menupocket/runs/<run>/data/fixture.sqlite "select id,created_at,completed_at from notes"`. A fresh target UUID is appended to Today with matching text/category, no completion and the action-time creation instant. Menu bar is now 1/5.
3. Go back to Today: the dentist task appears, yesterday reminder is absent. Create a Today draft before another History visit and verify it survives. On Oct 19, continue Renew library books through keyboard focus/Space and the focused Continue today action; menu bar becomes 1/6. Inspect Unfinished: the original dates no longer qualify.
4. Select Today in History: there are no continuation selection checkboxes. Completed rows and marked originals also have none. Changing the selected day or filter clears an uncommitted selection; returning to the earlier source cannot continue it again.
5. Stop, snapshot stored state, relaunch the same artifact without reseeding and snapshot again. Compare UUIDs/markers/order and the displayed historical result/Today count. Complete the new dentist attempt through Today, then verify yesterday stays 1/2.
6. For batch selection after a simulated next-day, Today becomes yesterday: select two unfinished rows, press Continue today once, and confirm exactly two targets and two markers, with unchanged historical progress. Simulated rollover and hosted failure tests do not prove genuine midnight/time-zone or real disk failure behavior.

Once a task is selected the button reads `Continue today (N)`, so press it by `id=continueHistoryTasks`, not by label. Continuing also expands the target's Today group in `defaults.plist`. Stable handles: `selectHistoryTasks`, `cancelHistorySelection`, `historySelectionCount`, `continueHistoryTasks`, `continueSelection-<source UUID>`, `historyContinuationMessage`. The selector is hidden on Completed and loaded empty days. Select mode does not write; a failed Continue retains selection for retry. After selecting a checkbox, Shift-Tab to a calendar/header/sidebar control without activating it, then Escape: selection mode must exit and focus must return to the selector, preserving the Today draft. Zoom across the wide/stacked threshold while a selected checkbox has focus: it remains checked and is scrolled into view. Checkboxes choose work; they do not complete historical tasks. Save before/after snapshots and actions, then clean the run and hosted test bundles using the skill cleanup rules.

### Planned days recipe

Use a fresh run with `--seed days` (the `basic` seed plus one task tomorrow and two tasks four days from today, one in Work). Fix the clock with `--now … --tz …` when dates matter. Take `$F snapshot <run> before-days` first.

- **Markers.** Open Days. Tomorrow and today+4 show a ring and speak `1 planned` / `2 planned`; other future days speak `No tasks planned`. Past days keep their dots and counts.
- **Planned detail.** Tomorrow is selected: `id=plannedDayDetail`, `id=plannedDayTag` (`Planned`), `id=plannedDaySummary` (`… · 1 task · shows up in Today on <MMM d>`), and one `id^=plannedTaskRow-` row with no completion checkbox. Select today+4: rows are grouped General then Work.
- **Add.** Type into `id=plannedNewTaskDraft`, choose `id=plannedNewTaskCategory`, press `id=plannedAddTask`. The row appears, the cell's spoken count rises, `db.txt` gains a row on that day, and `todayProgress` and the menu bar count do not change. Empty text cannot be added.
- **Edit and delete.** Open `id=plannedTaskActions-<UUID>` (a native menu): Edit shows `id=plannedEditTaskDraft` with `id=plannedSaveEdit` / `id=plannedCancelEdit` (Escape cancels). Delete… shows `id=plannedDeletionConfirmation` with `id=plannedCancelDeletion` / `id=plannedConfirmDeletion`. While either is open, other calendar days, the rail and Today/Later are disabled.
- **Reorder.** Move Up, Move Down and Move To → Work/General change the order and group in `db.txt` (`display_order`, `category_id`) without changing the day.
- **Moves out.** Move to Today appends the task to Today (menu bar total +1). Move to Tomorrow and Move to Date… (a sheet, `id=dayPickerSheet`, with `id=dayPickerCalendar`, `id=dayPickerConfirm`, `id=dayPickerCancel`; the task's own day and days up to today cannot be confirmed) move it to another future day. Move to Later appends it to Later. Each shows `id=plannedDayNotice`.
- **From Today and Later.** A Today row's actions popover lists Move to Tomorrow and Move to Date… after Move to Later; the task leaves Today, the menu bar total drops by one, and `todayMoveNotice` reads `Moved task to <Weekday, Month d>.` An unfinished Later row lists Schedule for Tomorrow and Schedule…; the task leaves Later, `laterMoveNotice` reads `Scheduled for <Weekday, Month d>.`, and the menu bar count does not change. Completed and continued rows offer neither.
- **Command-N.** With a future day selected in Days, Command-N focuses `id=plannedNewTaskDraft` instead of opening Today.
- **Day change.** With tomorrow selected and an edit open, run `$F next-day <run>`: Today now lists tomorrow's planned task and the menu bar count includes it. Saving the open edit shows `This day is now Today. Open Today to edit it.` and keeps the text; `id=openTodayFromPlannedDay` selects Today. `next-day` is a simulated rollover, not a real midnight.
- **Persistence.** Stop and relaunch without reseeding; every planned row, order and category is unchanged. Compare `before-days` and `after-days` snapshots: only intended rows changed.
