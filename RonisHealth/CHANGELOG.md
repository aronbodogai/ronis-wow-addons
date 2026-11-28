# Roni's Health

## Unreleased

- **Only remind me in towns** (option, off by default): out in the world a
  due break waits until you are in a town or inn (the game's rested area) or
  on a flight. Natural pauses like a campfire or a meal still bring it.
  Bedtime cards wait for town too.
- Fixed: errors in instances and combat, where the game hides whether you
  are AFK, in combat, on a flight path, resting or moving. Health now treats
  a hidden value as unknown instead of reading it.
- With BugSack installed, every Health error goes to BugSack (not only the
  first), and the chat message points there.
- `/health error` says when the error happened; `/health error-clear` clears
  it.

## v0.5.0

- **Bedtime dashboard:** bedtime cards show your day in four tiles that count
  up: time played (not counting AFK), squats, eye breaks and skips, plus a
  line with squat sets, dungeons and a short verdict. A play day now runs
  06:00 to 06:00, so a late night counts as the evening it started in.
- **Skipping adds up.** After two skips in a row, the next eye or squat card
  gets an orange line under its title: how many you skipped, and one of a
  dozen short nudges picked at random. Bedtime does the same after two
  nights of **Not tonight** in a row. Doing a break (or a night without
  **Not tonight**) ends the run; snoozing doesn't count as a skip.
- **Bedtime is on by default**, also for anyone who had v0.4.0 (where it
  was off). Turn it off in the options or with `/health bed off`.
- Shorter bedtime cards; the repeats every 10 minutes just say "Time to log
  off."
- During the 20-second eye countdown, touching the keyboard or mouse (or
  walking) adds 2 seconds back, never past 20: you were looking at the
  screen. Counted at most once a second.
- Going AFK restarts the eye timer right away (the game flags you AFK after
  5 minutes without input, so your eyes had their rest) and closes an open
  eye card. Squat timers still only pause.
- Fixed: reminders, bedtime and the summary after a dungeon could stop until
  the next /reload. Health read your buffs while the game keeps them secret
  (in combat and in instances), which is an error; it now skips that check
  then. The clock also keeps going if anything else goes wrong, reports the
  first error once, and `/health error` shows it so you can send it in.
- Fixed: bedtime cards waited while the game had you flagged AFK. The
  options status now says when the break clocks are stopped because you are
  AFK.
- Options: the bedtime row reads "Bedtime from" so the label no longer runs
  under the time buttons.

## v0.4.0

- **One minimap button for all Roni's addons.** Click it for a window with a
  tab per addon. Tabs of Roni's addons you don't have are greyed out;
  hovering one says whether it is not installed or turned off.
  `/health` opens the Health tab.
- **Bedtime** (off by default: options or `/health bed on`). At 22:30 one
  card says not to start a new dungeon and to switch to easy stuff: queue up
  some crafting, brush your teeth or shower while it runs. Inside a dungeon
  or raid it waits until you come out. From 23:00 a bedtime card comes back
  every 10 minutes after you close it; **Not tonight** stops it until the
  next evening. Both times can be changed (19:00 to 02:00) and follow the
  game's 12/24-hour clock setting.

## v0.3.0

- **Natural pauses:** taking a flight, sitting down (/sit, /kneel, /sleep or
  the sit key), lying on a sleeping bag, sitting at a campfire or sitting
  down to eat or drink brings a break forward once 3/4 of its interval has
  passed. Sitting is caught the moment it happens; the sleeping bag by its
  rested spot switching on while you stand still. An early card has **Not now**,
  which leaves the regular clock alone and is not offered again for 5 minutes.
- **Calm moments:** a break that comes due while you are fighting and
  handing in quests waits until you have been out of combat for a bit
  (longer the busier you were), at most 5 minutes.
- **Why now:** every card starts with one line on what brought it up.
- **Weekly progression:** squats show a range (8-10 at Standard). Each week
  with 5+ breaks and few skips adds to it (9-12, 10-13, ...); a week of
  mostly skips steps it back. Picking a level or rep count starts over.
- **Long crafting queues:** queuing 2 or more crafts that will take 40 s or
  more counts as a natural pause too ("You queued up crafting (40 crafts,
  about 2:20)").
- **Reps fit the pause:** a long pause gets two rounds, a short one a single
  set, under 40 s no card. Flight times come from the OneForAll addon when
  it is installed (new optional dependency), otherwise from the route's
  length; crafting time from the queue.
- Flights are noticed reliably even when the game keeps the taxi flag up
  after landing.
- Options: a Smart timing section to switch each of these off.

## v0.2.0

- **Dungeon and raid summary:** reminders are held inside dungeons and
  raids (now on by default). Leaving shows one "Back from <instance>" card
  with how long you were in and which breaks you missed, plus a button to
  take each one now. Missed breaks count in the stats.

## v0.1.0

First release.

- **Eye breaks (20-20-20):** every 20 minutes of play a small card asks you
  to look at something at least 6 m (20 ft) away for 20 seconds and blink
  slowly a few times. **Start 20 s** counts the break down for you.
- **Squat breaks:** every 40 minutes a card asks for a short set of squats.
  Pick a level (Gentle 5 chair stands, Standard 10 squats, Strong 15,
  Athletic 20 slow squats), then change the move and reps to suit you.
- Every card has a one-line reason and a **More** button with the longer
  explanation, what the evidence does and does not show, and safety notes.
- Reminders wait until combat ends, the clock stops while you are AFK, and
  a short /reload keeps the countdown. Snooze, skip, pause, daily stats.
