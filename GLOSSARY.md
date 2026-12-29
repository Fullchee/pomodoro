# Pomodoro

A macOS timer that splits work into timed blocks and locks every screen during the rest between them.

## Language

**Work session**:
One timed block of work, 10 to 45 minutes long, with a label. A **Break** follows every Work session.
_Avoid_: Section, pomodoro, work block

**Break**:
The lock that follows a **Work session**. It lasts 5 minutes after up to 25 minutes of work, 10 after up to 45, and 15 after an **Extension** or more than 45; time held for a call or meeting counts as work. One that starts after a Storm or Rain Check-in that Day is longer, by a set number of minutes. **Scheduled breaks** keep their own windows. Nothing ends it early, and it holds past its time until an **Intention** is set.
_Avoid_: Rest, pause

**Break phase**:
The part of a **Break** its lock is in. **Review** shows the Check-in, "Did you do it?", **Stand-up note** and **Day timeline** until you press "Rest" or 2 minutes pass. **Rest** shows only the time left, one suggestion and the body check ("Water? Food? Toilet? Move?"), which takes no answer, with a button that brings the Stand-up note back. **Intention**, from the last minute on, asks for the **Intention**, offers more time, and carries a Check-in or review left unanswered. Every phase locks equally.
_Avoid_: Admin phase, stage, step

**Intention**:
What you plan to do in the next **Work session**, typed on the **Break** lock in its last minute, or on the lock before an auto-start. Every Work session has one.
_Avoid_: Goal, next task

**Stop note**:
An optional line typed in the 1-minute warning: where you stopped, and the next tiny step. Return saves it, and the **Break** saves one still being typed. It shows in the menu bar and the badge tooltip through the next **Work session**, and goes to the Journal as a `stop-note` event with the Work session's label.
_Avoid_: Handoff note, resume note

**Start lock**:
The lock that covers the screens while idle when auto-start waits for an **Intention**; setting it starts the **Work session**. Unlike a **Break**, it is not enforced, and it lifts when the daemon is unreachable.
_Avoid_: Idle lock, ready screen

**Lock content**:
What a **Break** lock or **Start lock** shows: the big text and Check-in on every screen, and on the first screen also the review, **Intention**, **Extension** button, **Stand-up note**, today's events, **Day timeline** and **Task source** lists. On a Break, the **Break phase** decides which of them show. Task source lists show only while an Intention is asked for. When the lock lifts, the note goes to the Journal and any section open on the Day timeline closes. The **Self-test**'s invisible lock has none.
_Avoid_: Lock UI, lock view, shield content

**Warning**:
The banner over the screen as a **Work session** runs out: a notice, then an urgent one, then a countdown, each bigger and closer to the centre, on the same schedule every time. The urgent one plays one soft sound, which the menu bar can turn off without the **Settings password**. The first two offer to start the **Break** now. Its level only gets stronger, and it starts over once a lock or a clear screen has shown.
_Avoid_: Alert, reminder, warning tracker

**Scheduled break**:
A **Break** you set ahead of time, from the menu bar or from a calendar event whose title starts with "Break:". It locks for its whole window, and a **Work session** that runs into it ends at its start. You can cancel it until its warning starts.
_Avoid_: Stop, lockout, hard stop

**Bedtime**:
A nightly **Scheduled break** that starts at a time set behind the settings password and ends at a fixed morning hour. Only the password holder can change it.
_Avoid_: Curfew, nightly break

**Settings password**:
The password the holder sets once, which guards every change to the daemon's settings. Until it is set, only setting it, uninstalling and the Journal connection go through; a lost config refuses them all.
_Avoid_: Admin password, PIN

**Stand-up note**:
A rich-text box for what you did today, on the **Break** lock and in a floating window that Hyper-K (Control-Option-Shift-Command-K) opens mid-session. You copy it from the lock or the menu bar and paste it into the stand-up channel. It stays until you clear it. When a lock lifts or the window closes, a changed note goes to the Journal as a `standup-note` event.
_Avoid_: Daily summary, journal

**Front check**:
What decides if losing the front of the screen is an escape from the lock, and if the lock takes the front back. Another app or a user switch on a **Break** is an escape. The macOS lock screen, a login window dialog and anything on the **Start lock** are not. The lock takes the front back from any app, but leaves it to the macOS lock screen until the screen unlocks.
_Avoid_: Escape detector, focus check

**Self-test**:
A check that the lock would hold: every screen covered and the key tap on. It runs on an invisible lock for a second, or on the real one when a lock shows, and a lock that lifts mid-run is checked just before it goes. Every lock that starts also has its key tap checked. A failure stays in the menu until a run passes, whoever asked for it; a lock that starts with its tap on clears only the tap's failure.
_Avoid_: Lock probe, health check

**Day timeline**:
Today's **Work sessions** from every device, drawn as a calendar day on the **Break** lock. The plan's next Work session shows striped. You can add, move, relabel and delete past Work sessions on it; the changes go to the Journal. An answer asked for before the newest change is ignored, so it can't undo that change on screen.
_Avoid_: History, agenda

**Extension**:
Thirty more minutes for the running **Work session**, or the **Work session** a **Break** follows, which ends that Break.
_Avoid_: Snooze, overtime

**Extension allowance**:
The three **Extensions** each Journal Day allows, Monday to Friday in work hours. Moving the clock back to an earlier Day leaves none.
_Avoid_: Extension count, extension limit

**Storm or Rain cap**:
The shorter longest **Work session** allowed on a Day whose newest Check-in is Storm or Rain; a setting, never above 45 minutes. A plan hears about it only when it could start otherwise: not idle and the fixed 10-to-45 rule come first.
_Avoid_: Zone cap, max minutes

**Journal pass**:
One round of sending what this Mac owes the Journal, in order, then reading the **Day timeline** on a **Break**, at most every 5 minutes. A call with no answer, or a 401, 403 or 5xx, stops the pass, and the next one waits a minute. A call the Journal refuses (400) is dropped.
_Avoid_: Sync, flush

**Daemon link**:
The app's side of its talk with the daemon. Everything the app asks for goes through it, and everything the app shows comes from what it last heard, so a **Break** stays locked until its own end when the daemon is unreachable. From then on the app is idle everywhere: the lock lifts, the menu offers a start, and quitting works. One poll, one **Extension** and one "done" wait for an answer at a time. A refusal never shows over a lock.
_Avoid_: Daemon view, connection, poll result, app state

**Alert queue**:
What this Mac still owes the **Settings password** holder and healthchecks.io: pushes, which wait and retry when they fail, and pings, which don't.
_Avoid_: Outbox, notifications

**Task source**:
A service the **Break** lock lists items from to pick as an **Intention**: Jira or Todoist. Jira can also be searched, and the matches take the list's place until the search is cleared. Connecting again replaces its config and asks the current search again. Only the newest config's answer to the newest search counts.
_Avoid_: Integration, provider

**Connect form**:
What a **Task source** asks for when you connect it from the menu bar: the page to copy a token from and the boxes to fill in. A blank site for Jira, or a blank token for Todoist, disconnects it.
_Avoid_: Login, credentials dialog, settings

**Saved state**:
What the daemon keeps on disk so a restart can't end a **Work session** or **Break**: its timeline, its config with the **Settings password**'s hash, and what it owes the Journal. A reboot keeps all but the timeline. The config is lost when it can't be read, or when it's gone after a password was set.
_Avoid_: Store, snapshot, persistence

**Moment**:
The one instant a request or tick runs at, on both the monotonic clock and the wall clock, with its Journal Day. The daemon reads the clocks once for it, so an answer never mixes two Days when the wall clock steps back over midnight.
_Avoid_: Now, timestamp, clock reading

**Mac reading**:
What the Mac is doing at one **Moment**: how long it slept, the call that is on and its mic apps, whether a Held meeting is on, when input stopped, and when the next calendar event starts. The daemon takes one each second and on every request, and time passes on a **Work session** or **Break** only through one. A Mac that slept has no call to wait for, and idle time in a call doesn't count as rest.
_Avoid_: Snapshot, sample, activity

**Last activity**:
What the app last told the daemon: input idle time, the mic and camera, and the Mac's calendar. The daemon believes it for 5 seconds, then the app counts as gone, with no call, Held meeting or idle time. The calendar outlives that, so a **Work session** still ends before the next event. Each **Mac reading** is made from it, and so is the length of an auto-started **Work session**: the default, cut to fit the **Storm or Rain cap** and the time before the next event, less the **Break** that follows.
_Avoid_: Fresh activity, app report, heartbeat
