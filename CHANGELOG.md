# Changelog

Newest first. Each entry says what changed, why, and how it was verified.

## Beta 2.2.0 — December 2026

AI that no longer lift for nothing behind another car and use the slipstream, rule sets checked against the official
regulations season by season, official qualifying formats, better multi-class racing, and AC's own display given back every
time the game closes.

### Added
- **Your car on autopilot**: when the game's autopilot drives your car, the app now drives it like the other AI: pace, overtaking, delta times, safety car and yellow flags. Take the wheel and it is yours again at once.
- **Overtaking**: an AI no longer keeps extra distance behind another car when neither of them brakes and the next braking point is far away.
- **Standing starts**: an AI stuck behind a slower starter now pulls out as soon as there is room beside it, even at the same speed, as long as the first corner is not close. Before, a touch of brake in the pack was enough to cancel the move for the whole start. The AI also stay flat out right behind the car ahead until the first braking point, instead of keeping six to eight metres.
- **Overtaking everywhere**: in a race, the AI stay flat out until the braking point, take the inside when a queue leaves it free, and slip past on the side of slower cars in every corner, as long as there is room on the track.
- **A mistake ahead is an opportunity**: in a race, an AI that sees another one run wide, slide or crash no longer lifts when the way is clear: it keeps its pace and attacks the car in trouble. Other cars are still not overtaken under yellow.
- **First lap, fast bends**: an AI on the inside of a gentle fast bend is no longer held back at all; in tighter fast bends the limit now follows the bend.
- **The whole width of the track**: when the pack bunches up, the AI now spread over the full width of the road, three or more cars wide where there is room, instead of forming two long queues.
- **Your car on autopilot after the finish**: it now does the same slow lap back to the pits as the other AI. Take the wheel and it is yours again at once.
- **Your own line in the drivers table** now applies when the autopilot drives your car (it was ignored).
- **Crash fixed on older CSP versions** (0.2.x): the game could close with "ODE INTERNAL ERROR" a few seconds after the app put a crashed car back on the track. On these versions the car is now sent to the pits instead.
- **Brake lights**: the AI now react to the brake lights of the car right in front, and brake as hard as needed instead of 45 % at most.
- **After the finish**: an AI that stalls on the track during its slow lap is taken back to its pit box, so the cars behind it no longer pile up.
- **Yellow flags**: an AI is no longer penalised for passing a car in trouble it was allowed to pass, and a penalised AI is back on the throttle as soon as it has given the place back.
- **Slides after a touch**: an AI that has just been touched gets more help to catch the slide, and the help is no longer cut in the middle of it.
- **No room, no late braking**: in a race, when neither side is free, an AI brakes no later than the place where the car ahead braked, also when it gives up a move and comes back into the line. With a free side it goes there instead.
- **Practice and qualifying**: an AI on a fast lap no longer swerves on the straight for a car braking far ahead, which made it miss its braking point.
- **End of an online race**: your starting and finishing places are counted among the cars really there, no longer with the empty server slots, and the cars that finished before you still count once they have left the server.
- **Coming back on the track**: an AI that ran off waits at the edge of its side while faster cars go by, instead of cutting back to the racing line in front of them.
- **Back on the track**: an AI that ran wide gets more grip for 2.5 seconds as it comes back, and a slide starting then is caught sooner.
- **Close behind in a fast corner**: an AI less than 8 m behind another car aims up to 4 % lower in a fast corner, where the disturbed air used to send it wide. Never at the corner exit.
- **Side by side in a corner**: the AI that gives the corner now brakes a little instead of only lifting, so it really drops back.
- **Rain forecast**: the time announced before the rain is right as soon as the weather starts to change.
- **Level up to 110 %**: from 100 to 110 %, the app adds fewer driving mistakes, the AI keep a cleaner line and attack harder, with a little more grip; at 110 % no mistake is added (never with *Realistic pace*). With the whole field at 110 %, expect more contacts and spins than at 100 %: it suits one driver or a few of them best.
- **More overtakes under braking**: attacks are no longer given up before heavy braking zones, only before real fast bends.
- **Rolling start**: the field comes to the green in two tight, staggered columns, one by one, in grid order, and accelerates together; no car stays stuck on the grid, runs away or is left behind, and one more formation lap is run only if the field is still cut in two.
- **Corner exits**: in a race, the AI get back to full throttle earlier when leaving a corner, as long as the car is not sliding.
- **Log**: every time an AI lifts for no visible reason, the log says what the app was asking for.
- **Slipstream**: the AI now get the slipstream from 130 km/h, closer to the braking point, and on the first lap once the first corner is behind them. They stay in it and pull out late to attack.
- **Red flag**: a track fully blocked by crashed cars is now recognised where the racing line runs close to an edge. As before, no red flag while there is still room to pass.
- **Alternative lines** (on in the **Realistic race** and **Multi-class endurance** presets; Settings › Lateral movement): for each track, the app works out an inside line and an outside line, and lines for rain and snow. An AI attacking, defending or side by side with another car takes the line that fits, at a speed suited to it. Worked out in the background when the track opens; the track files are never modified.
- **More rule sets, from the official texts.** F1 2011, 2015, 2018 and 2024, the 2025 and 2026 Sprint weekends, GT
  Endurance, the GT World Cup and Le Mans join the existing ones. Every value was compared with the FIA, SRO and ACO
  regulations: DRS laps, restart after a red flag, refuelling, tyre obligations, pit entry under neutralisation, speed
  under Full Course Yellow.
- **Official qualifying format** (on in the **Flying-lap qualifying** preset; used as soon as you choose a rule set that has one). Q1/Q2/Q3, sprint qualifying, Hyperpole and the GT formats,
  with phases, eliminations and a timing sheet on the Home page. Assetto Corsa keeps its own standings and grid.
- **Realistic pace** (option, off by default). Club, Expert and Elite levels with no hidden help, tyre wear measured on
  the car, bumps remembered.
- **Give everything back to AC.** One button switches the app off and gives back everything it changed in AC and CSP,
  before uninstalling. It now says so if something could not be given back.
- **English log.** Every new log line is translated in DIAGNOSTICS.

### Changed
- **AC's own messages and flags come back at every close.** The CSP options the app ticks are given back each time the
  game closes, not only when the app is switched off.
- **F1: two dry compounds in every dry race**, as in the regulations, with no pit window. The rule is lifted under 5 laps.
- **F1 2007** restarts behind the Safety Car after a red flag; **F1 2010 and 2011** have no unlapping.
- **WEC, Le Mans and GT World Cup** impose no stop; **GT Endurance** asks for two in three hours or more.
- **GT and WEC**: fixed 80 km/h under Full Course Yellow, and a formation lap with a rolling start.
- **Multi-class.** A clearly faster class (10% or more) no longer waits behind a slower one. Classes learnt in practice
  and qualifying are kept for the race. Unknown cars are placed in the class of the nearest pace.
- **A slow but healthy AI is overtaken normally** instead of being treated as an obstacle, except where it cannot be passed.
- **After a formation lap**, a car that started it from the pits lines up at the back; everybody else keeps its own place.
- **Rain on a long track**: an AI called to the pits for tyres keeps its call for at least 1.3 laps.
- **Put back on screen** gives the overlay its default size. Slider marks and tooltips show what the right click gives back.
- **"Mandatory stop set by you"** is now part of race presets and of exported files.

### Fixed
- **DRS with the Formula 1 rules of 2011 to 2025**: only a car within one second of the car ahead at the detection line may open its DRS, on tracks that have DRS zones. Before, the leader and cars far behind could open it too. The log now says whether the track has DRS zones.
- **Your penalties**: a throttle cut given just before the finish line could not be served in time and led to a black flag. It now waits for the next lap, and never carries over to the next session.
- **Overlay**: "Track clear" shows for a few seconds after a flag, then the panel hides, also with *Always*.
- **Overlay**: the blue flag gap is shown in full, long messages are no longer cut, flags dim instead of turning black when they blink, "Race start" is no longer shown after a yellow flag, and there is no DRS call on the grid nor during the first lap of a race.
- **Overlay**: outside races, a lap deleted by the game (track cut) is no longer announced as a new best lap.
- **Behind the Safety Car**: an AI told to give a place back could hold the whole field at 30 km/h for half a minute when the other car did not come past. It now waits 16 seconds at most (nine places out of ten are given back within that time), then takes its penalty and the field moves on.
- **An AI could stay in its pit box for the whole race** after the game had sent it back there with an unfinished pit request.
- Outside races, an AI overtaking a car that gives way could stay beside it at the same speed for 15 to 30 seconds and
  hold up the traffic. It now closes in while its side is free, and gives up if it gains nothing with a car behind it.
- **No more regular hitch with a big grid.** The compiled code of the app no longer runs out of room and starts again from scratch every
  30 seconds or so, and the car files are read before the start instead of all at once at the green light.
- **Race after qualifying: part of the AI could start with almost no fuel** and run dry after a few laps, in rule sets with a
  single fill for the whole race. AC keeps the cars of the previous session for a few seconds; the app no longer decides on
  them. The staggered pit exits and the cold-tyre out lap were partly lost for the same reason.
- The player's own fuel is now shown in the overlay's session line, and pit or penalty notices no longer stay after the race.
- A slow AI that had moved aside could come back onto the line in a difficult part of the track, where nobody could pass it.
- Profiles imported from a file were erased by the session preset at the next session. A file exported by an older version
  no longer reports settings "out of range" that it simply did not have.
- The "Active for" choice of the track light panels was lost at the next session.
- A turn signal refused by CSP could stay on.
- An AI could make its mandatory stop from the second lap when the stop is allowed over the whole race.
- A repeated error in the app left the AI under its control; they are now given back to AC at once.
- Nothing was given back if AC could not be read while the game was closing.
- The cold-tyre grip of the first lap could stay after switching the app off.
- CSP's AI flood was no longer managed once changed outside the app.
- Track layouts with a space in their name are accepted by the track memory.
- Tooltips and texts that no longer matched what the app does.

## Beta 2.1.0 — December 2026

Teammates, livelier pit stops, smarter end-of-race calls, Formula 1 regulation eras, a smoother in-game update and a
drivers table you can sort.

### Changed
- **Sharp text and a much more compact window.** The settings window drew text at fractional sizes, which made it
  blurry while resizing or with a larger text size, and it took a lot of room on screen. Text is now drawn at whole
  pixels. Shrinking the window scales everything down in proportion, like a zoom, with text that stays sharp, down to
  half size (480 x 390 minimum); the full layout is kept, and only below half size do the side lists, the Home page
  and the performance tiles fall back to narrower layouts. The text size goes from 0.5x to 1.5x, and a fresh install
  starts smaller (0.85x, window 765 x 595, in-game overlay 0.85x). Existing sizes chosen by the player are kept. The
  in-game overlay text is drawn at whole pixels too.
- **Drivers table: every column fits.** When room runs short, the sliders of the drivers set by hand go first (- and +
  stay), then the name column (hover or click the position to see the driver and car), then the spacing between
  columns and the AUTO/MAIN word; a column is only hidden as a last resort.
- **No more freeze while the update installs.** The in-game update used to copy every changed file in one frame, which
  froze the screen for up to a second. The copy now runs a little each frame (at most a few milliseconds), with the same
  safety as before: the files it replaces are kept first, the manifest is copied last, file watching stays paused, and a
  copy cut short (game closed) is finished at the next launch. A small copy still ends in one frame.
- Because the update is installed by the version already in place, the update **to** 2.1.0 still copies the old way;
  the smoother copy applies from the next update on.

### Added
- **Teammates.** Two cars sharing the same car folder (one folder per team, as in team packs with two skins per car)
  are recognised as teammates, or, failing that, two cars with the same team name in their skin, as long as these
  pairs make up most of the field (a one-make field or a mixed grid has no teams). Teammates never defend against
  each other (braking defence included) and attack each other a little more gently; this also holds for the AI sharing the player's car.
- **Pit plan shared with companion apps.** A new read-only structure tells companion apps, for every car, the pit plan
  AdvancedIA is working to: mandatory stops still owed and the lap the AI will be called in for it, the next stop and
  the total number of stops, fitted and next compound, tyre wear, wear rate and pit threshold, and the pit window in
  each car's own laps. A mandatory stop is now visible even when the strategy itself plans no stop. Nothing the AI
  do changes.
- **Livelier pit stops.** In races, some stops now take a little longer (a slow wheel nut, or rarely a longer
  incident), without skewing the learned pit loss. An AI stuck close behind a slower car for three laps brings its
  stop forward (undercut), and cold tyres on the out-lap make it brake a little earlier.
- **Smarter rain calls near the end.** In a lap race, the AI no longer pit for rain tyres in the last two laps (unless
  they are on slicks in heavy rain). Treaded road, semi-slick and all-season tyres are no longer treated like slicks
  in the wet. In the rain, the log also records how much water CSP reports under the AI wheels, to prepare drying-line
  behaviour.
- **The Safety Car always goes out.** Once called, it leaves the pits after the call time and leads the field even
  when the incident is cleared within seconds; it comes in at most one lap after the queue has formed behind it, field
  bunched up or not; cars away from the queue catch up faster, so the field is bunched for the restart, including on the first
  lap, when their race pace is not known yet. Before, the
  neutralisation could end before it had left its pit box.
- **Grip per driver.** The drivers table has a new Grip column for AIs set by hand: from 80 % to 120 % of the
  normal AI grip (100 % by default and on right click). Above 100 % the AI is faster in corners, below it is slower.
  It works on every car, including cars where the AI level has little effect. Saved with the driver's other settings;
  older settings files are read as before.
- **Real Overtake Mode for AIs.** On cars with several electric deployment modes (MGU-K), an AI armed for Overtake
  Mode (less than the set gap behind at the detection point) now switches to the car's highest deployment mode for
  that lap, then goes back to its previous mode, instead of the small level gain. Cars without deployment modes keep
  the level gain. The log shows each switch with the mode read back and the battery charge.
  If the game or the car puts the previous mode back, the app writes the Overtake mode again every frame until the end
  of the armed lap.
- **Boost for AIs.** In races, on cars with several electric deployment modes, an AI now uses its battery
  like the Boost button: a few seconds of its highest mode on a straight while it attacks, or while a car closes in
  right behind it, only with enough charge left and never under flags, in the rain or at the start. Each boost and
  its end (reason, battery) are in the log, with a total at the finish. A boost now starts only on a real straight, away from
  the next braking point, and only ends on a real lift.
- **Cars that keep their own electric mode.** When a car puts its own deployment mode back whatever the app writes
  (even over several short boosts), the app notices it, gives the mode back, stops writing it, and that car's Overtake goes back to the small level gain
  (no Boost for it). One line in the log says so. With the 2026 rules, such a car now gets its Overtake through a
  little less drag on the straights of the armed lap (more than the straight-line mode), so the attacker really has
  extra speed.
- **The attacked car no longer cancels the DRS.** With the 2026 rules, a car with an attacker less than the detection
  gap behind using its DRS no longer gets the straight-line mode, and no longer uses a defensive Boost (unless it has its
  own DRS open too). The DRS and the tow give their advantage back.
- **Straight-line mode for 2026 rules.** With the F1 2026 rules, AIs on cars with a classic DRS (zones only) now get a
  straight-line mode on every straight: less drag and less downforce while flat out, back to normal on lifting or
  braking. The real DRS is still used in the zones, and cars with their own active aero are left to it. A summary line
  gives the runs and the average top speed.
- **Safer first lap at chicanes.** The first-lap lift (AI on the inside of a fast corner) is no longer used before a
  chicane, and it is never put on or taken off while the AI is braking.
- **Jolt diagnostics.** A big vertical jolt on an AI is written to the log with the place, how far it was from the
  racing line, the track edges, the app's offset and the car alongside (log only).
- **AI back on its line before braking.** When the AI drifts a few metres off its racing line on a straight without
  really attacking, the app brings it back to the line before the braking point, so it no longer swings across the
  track while braking. A car alongside or a real overtake is left alone. Where the AI keeps its own line off the
  AI spline and does not come back, the app stops trying at that braking point for the rest of the race.
- **No braking defence against a car that gives way.** The car ahead no longer brakes earlier to defend when the car
  next to it is already giving way, so the two can sort themselves out instead of staying side by side.
- **Offset reason in the log.** Spins and contacts now say which rule was holding the AI's lateral offset.
- **Cleaner pace summary.** Damaged cars no longer count in the free-air pace and in the level/pace link; their driver
  line says when they were damaged.
- **Fuller race logs.** At the finish, one summary line per AI (start and finish place, best lap, average level and
  grip written by the app, free-air pace compared with the field, also in corners, overtakes made and suffered,
  contacts, incidents), then one line linking level to pace (correlation and slope). The manual driver line now
  includes the grip.
- **Only one car defends at braking.** Two cars side by side no longer both brake early against each other: the
  first to defend keeps the defence, and a car that has just given the corner away does not defend against that car.
- **Restart when the Safety Car misses the pit entry.** If it crosses the line instead of entering the pits, the
  « no overtaking until the line » rule now counts the queue from its first car, not from the Safety Car far ahead;
  before, every car could overtake at once. The log also says where the queue is broken when it comes in.
- **No unfair penalty for passing the Safety Car.** An AI that passed the Safety Car is no longer penalised when the
  Safety Car never re-passes it, or when it crashes before it can give the place back; any place owed under
  neutralisation is also dropped if the car owing it crashes.
- **No qualifying tyres in the race.** On cars that offer a qualifying compound, the AI never start, pit for,
  or go back to the dry on it during a race, as long as another dry compound exists; it stays available in
  qualifying.
- **Slipstream only in the wake.** The slipstream speed boost now stops as soon as the following car is out of a
  wake cone that is narrow close behind and wider further back.
- **Safer put-back on track.** A car the app puts back on the track is never placed where it would catch a slower car
  ahead within six seconds.
- **Racing rules tab redesigned.** Pick the category first (Base, Formula 1, GT, Endurance), then, for Formula 1, the
  regulation era; the applied rule set is shown in a card below. The Home shortcut uses the same two selectors.
- **Formula 1 regulation eras.** 1950–1992, 1993–2006, 2007–2009, 2010–2014, 2015–2025, 2026 and 2027, each with its
  own neutralisation, mandatory stop, fuel, DRS / Overtake Mode, red-flag and restart rules. Eras without a mandatory
  stop never get one from the race distance.
- **Cutting a corner costs more when it gains more.** The throttle cut given to an AI for a corner cut with a time gain
  now lasts the set length for a small gain and longer for a big one, at most 15 seconds.
- **Position column and sorting in the drivers table.** The table of the session's drivers (race view and General
  settings) now starts with each driver's race position. Click any column header to sort by it (by position, it reads
  like a standings table), click again to reverse, a third time for the usual order. A small arrow shows the sorted
  column and its direction. The order follows the race; a missing value (position not known yet) goes last.
- **Class of each car model picked from a list.** Class patterns now list the car models of the session (one row
  per car folder, with its car count): pick AUTO (class found from pace) or a fixed class from 1 to 4, nothing to
  type. Free patterns stay available below for models that are not in the session.

### Fixed
- **Flying laps no longer stuck behind a car that lets them by.** In practice and qualifying, a car on its out-lap
  or in-lap that gave way to a flying lap only lifted a little on the straights and kept a flying pace in the corners, so
  the faster car could stay behind it for most of a lap. The in-lap now gets the same slower pace as the out-lap, and once
  aside, on the straight, the car really lifts so the flying lap goes by before the braking zone. Never in a corner and
  never on the racing line. The flying car also keeps its own line until it gets close, instead of pulling out far
  behind and losing time off line in every corner.
- **Safer car moves.** Some players reported a crash of AC's physics engine ("ODE INTERNAL ERROR 1") after a while
  with AI. The cause is not proven, but every time the app moves a car (putting a spun AI back on track, the push after
  it, a tow to the pit box, the grid alignment), the move is now checked first: no other car within a few metres of the
  spot, a racing line with a clear direction there, finite values only. A refused move is simply tried again later.
  Each move is also written to the session log straight away, so if a crash ever happens the log says what the app did
  just before.
- **One try only when putting a car back on track.** A player's logs showed both crashes a few seconds after the app
  asked to put a stopped AI back on track, a move that never worked on that setup, and the app tried it again every 2 s.
  Now each move is made once and checked on the car. If the car did not move, the app stops these moves until AC is
  restarted, writes it in the log, and handles stopped AI the older way (restart tries, then tow).
- **AI no longer stuck on the grid after a qualifying run with the Race profile.** With the Race profile picked by
  hand during practice or qualifying, AI waiting in their pit boxes were taken for stuck cars and retired, then stayed
  in neutral on the race grid. Waking up, putting back and retiring stopped cars, and race penalties, now only happen
  in a real race session; a released AI is also properly woken up and sent off once the race has started.
- **No more pointless tyre stops near the end of a race.** The AI now compare the time fresh tyres would gain until
  the finish with the time a stop costs, and stay out when the stop is not worth it (never when the tyres would
  finish too worn).
  The tyre wear threshold also adapts to cars that wear their tyres quickly, so they no longer all stop around
  two thirds of a short race.
- **Pit window shown as « no effect » without a mandatory stop.** When no mandatory stop applies (none set, none
  imposed by the race distance), its sliders are greyed out, « no effect » is shown next to the value, and a tooltip
  says the window only places a mandatory stop and does not stop the AI strategy.
- **No more zig-zags when a faster car arrives.** An AI could pick a new side for each manoeuvre and swap sides
  within seconds, and the room it allowed itself on one side closed in every corner and reopened on every straight.
  The side of the last manoeuvre is now kept for 6 seconds when it is free (never toward a car already on that
  side), and while an AI gives way or defends, the side room only reopens after it has stayed open for 1.5 seconds
  (it still closes at once when the track narrows).
- **AI avoid a spinning player.** A player car spinning ahead is now avoided like any other car in trouble.
- **Passes no longer carried into fast corners.** An AI that had moved aside to pass kept that offset into a fast
  corner and could go off. It now goes back toward its line before a fast corner and resumes the pass after it; if
  it is already alongside, it keeps its side and lifts slightly instead. A corner counts as fast when the car hardly
  slows for it: braking zones are left to normal passing. Each corner is judged once, from the straight before it, and
  the pass resumes as soon as the car is out of the corner. Known limits: very open curves (radius above about 700 m),
  a fast corner that follows a slow one with little or no straight between them, and a slow corner within about 30 m
  after a fast one are only partly covered.
- **Danger zones placed where cars lose control.** A learned danger zone was centred where the car came to rest,
  often well after the point where it lost the rear, so the speed cap started mid-corner. It is now placed at the
  start of the slide. In multi-class races, two exits of the same class at one spot now arm a zone for that class
  only (-5 %, then -10 %, at most -15 %); the other classes are not slowed.
- **Fewer queues in practice and track days on twisty tracks.** A car letting a faster one by only lifted on straights
  outside the race, so on a long, twisty track both cars could run side by side for many seconds without the pass
  finishing. Once it has moved aside and the faster car is alongside, it now lifts in corners too (never while the
  faster car is still behind it on the line). After two passes that stalled side by side, the faster car tries again
  after 60 s instead of 3 minutes (a car that keeps pulling away still gets the longer wait). Races are unchanged.
- The end-of-race summary counted 0 tows when an AI had been towed to its pit box: the tow lasts a single frame and the
  summary only looks a few times a second. Every tow is now counted.

### Verification
- New locked tests for flying laps in practice and qualifying: in-lap pace (ramp, pit lane, end of the in-lap, race),
  the car giving way really lifting on the straight only once aside, never in a fast curve, the flying car through
  before the braking zone and keeping its line until it gets close.
- New locked tests for the spread copy: copy over several frames, game closed in the middle (finished at the next
  launch), driver leaving while files are saved (copy postponed), a locked file in the middle (previous version back in
  place), file watching kept paused. Every update mutation is detected.
- New locked tests for the drivers table sorting (every column, both directions, back to the usual order, order following
  the race, missing values last) and for the tow count; every mutation of both is detected.
- New locked tests for the safer car moves (crowded spot, no direction, non-finite values, nearly vertical grid alignment, one refusal line per car and reason every few seconds, log written to disk in the same frame); every mutation is detected.
- New locked tests for the single try: the same request is never placed twice, an unseen move stops every later one (and the engine's placing), a seen move never does; every mutation is detected.
- New locked tests for passes before fast corners, danger zones placed at the slide and per-class zones (from a real race log); every mutation is detected.
- New locked test for the yield in corners (alongside: lift; behind or on the line: none); new locked test for the 60 s wait after side-by-side failures (the longer wait against a faster car is kept); every mutation is detected.
- New locked tests for the window scale (0.85x default, sharp zoom down to half size, 390 px high windows never cut,
  size reset) and for the drivers table (every column at a normal width, the name never shown while another column is
  hidden, name and car in the position's tooltip); the scale checked at every width from 360 to 1920 px.
- The 2.0.9 package check: 2.1.0 is accepted by the 2.0.9 update button.

## Beta 2.0.9 — December 2026

Your own setting for each AI driver, livelier race starts, overtakes that use the whole track, and settings that do
what they say.

### New
- **Drivers table** (Settings › General, and in the compact in-race view). One line per AI of the session: mode,
  level, aggression, caution, state, offset and gap, with the car followed by the camera highlighted. Each AI can be
  left on **Automatic** (the profile settings, as before) or set **by hand** (its own level, aggression and caution,
  with no spread). Hand settings are remembered by driver name and come back in the next sessions. Click a name to
  follow that car with the camera; hover it to see why the AI is in its current state. Buttons: levels from Content
  Manager, and **All automatic**.
- **AI start** (section Start, race only, standing start): **Soft**, **Normal** (default) or **Aggressive**. It
  shapes each AI's launch, from the green light to its first braking:
  - **Normal**: an AI behind a slower car keeps its foot down and pulls out while a side is free, with a little more
    aggression and a little less caution than before.
  - **Aggressive**: on top of that, the whole field runs at the level of the best AI (+2%), with the lowest caution
    and the highest aggression, quick reactions with no missed start, and extra grip off the line by each AI's skill
    (+10% to +25%) up to 100 km/h. Each AI gets its own settings back at its first braking.
  - **Soft**: more caution, an earlier radar, no pull-out, slower reactions and a little less grip off the line.
  - With **Realistic starts**, each AI gets its own launch skill: some make great starts, some spin their wheels.
  - Start section unticked: none of this applies, as before.
- **Pull-out at the start**: an AI with a good launch stuck behind a slow one pulls out at once to pass it, on the
  widest free side, up to the usable edge of the track (never on the kerb), after checking that nobody is beside it,
  passing on that side or where it goes. It gives up if the path closes or a flag comes out, and stops at its first
  braking. Standing starts only (Normal and Aggressive).
- **The window never opens by itself online.** In an online session the app no longer opens its settings window on
  its own; you can still open it from the app bar.
- **Log lines that tell what was applied**: the effective settings at the start of each session, a line for each
  setting changed in game, the player's place at the start and at each lap, a start summary after 25 s (pull-outs,
  throttle kept, field level) and one line per AI for its launch.

### Changes
- **Overtakes use the whole track.** An AI overtaking now goes fully beside the car it passes, up to 1 m from the edge
  of the track (never on the kerb), instead of stopping around the middle of its side.
- **No more lifting for an opponent when a side is free.** In a race (outside yellow flags, neutralisations and red
  flags), an AI catching a slower car keeps its foot down and moves out while a side is free up to the edge. Only when
  both sides are taken does it keep its distance, and its radar now lifts at 1.5 s from contact (2.5 s before). Under
  braking, and just before a braking point, it keeps its usual distance behind the car ahead. Dirty air in corners is
  unchanged.
- **Aggression up to 105%.** 100% is unchanged (95% of AC's maximum); 105% gives AC's maximum. The drivers table shows
  aggression on the same scale as the setting. If you go back to an older version, a value above 100% returns to the
  profile's default there.
- **Aggression at the start** goes back to ×1.00 at most; for stronger starts, use **AI start**.
- **Your changes survive the session preset.** The session preset no longer wipes the settings you changed by hand; a
  preset you load yourself, or a reset, still does. Touching a setting in an unticked section ticks that section for
  the profile (with a message and a log line). Right-click a setting to get the session preset's value back. A new
  **Reset this profile** button sits at the bottom of the section list.
- **Cold tyres and the first lap follow your start settings**: the cold-tyre grip hint, the first-lap braking
  anticipation and the lift on the inside of fast corners are lighter with a bolder start.
- **Compact in-race view**: title and session information on one line, switches side by side, elements in two
  columns, buttons on one row, and the drivers table.

- **Smoother, no freezes.** The session log file now stays open instead of being reopened every 2 seconds (a rare
  freeze of up to a second when Windows held the file); the track memory and danger zones are written in the
  background; the track setup is read over three frames when the app starts instead of one; the settings log is
  grouped while you drag a slider; the pit lane file is read in part instead of in full.

### Fixes
- **A level of 110% was sometimes written as 109%** (and the same for aggression and caution): a small lasting gap is
  now written too.
- **Global options applied at once** when changed (before, only at the next change).
- **Changing the language no longer jumps back to the Home tab.**
- **"Modified" marks and the profile reset** now compare with the same value as the right click (the session preset
  when it applies), so they all agree.
- **Content Manager levels** are taken for this computer's AI only, never for an online driver; a message tells you
  when the driver memory is full.

### Thanks
Thanks to everyone who plays, tests and sends logs. The per-driver settings come from an idea shared by **leon65**
on Overtake: thank you for sharing it and for your help, it's thanks to people like you that the app moves forward.

### Verification
- Every new behaviour came from the owner's own test starts and races, checked in their logs, then tuned with them
  until they were happy with all three start modes.
- A full adversarial review by five reviewers before publishing (starts, interface, dead code, compatibility with the
  previous version and companion apps, performance and freezes); every defect found was fixed and locked by a test.
- Before publishing: unit and locked tests (1,917 checks), log translation coverage, the package check (accepted by the
  previous version's update button) and the unchanged update and bridge code. The full chain (integration, mutation,
  performance and long-run benches) runs after publishing; its results will be added to the repository.

## Beta 2.0.8.1 — December 2026

Fixes for race starts and for incidents, and fewer AI spins.

### New
- **AI anti-slide** (global option, on by default). AI cars in Assetto Corsa often slide in the same corners, and a
  slide that grows fast often ends in a spin. When an AI's slide angle grows fast, the app gives it a little more grip
  for a moment (+20%, held 0.6 s, then handed back over 0.6 s) so it catches the car. Normal sliding at the limit is
  left alone, and so are the player, cars in the pits, slow cars and cars already spinning. Each slide helped is
  written to the session log with its angle 0.2 s and 0.5 s later, and the summary counts them. Untick it to keep
  Assetto Corsa's AI exactly as they are.

- **AI caution shared with other apps.** Assetto Corsa cannot report the caution it applies to an AI, so the app now
  publishes the caution it gives each AI it manages (`AdvancedIA.caution` in the shared store, read-only for other apps).
  Timing or HUD apps can show it next to the AI level and aggression. AdvancedIA does not need any other app.

### Fixes
- **An AI rolling back onto the track slowly lets the traffic go by.** After a spin or a stop off track, an AI coming
  back slowly (8 to 45 km/h) right in front of a car arriving at full speed is now kept at walking pace (15 km/h) off
  the track until the track behind is clear, for 10 s at most. It is never stopped, so it never gets stuck there.
  Cutting through an escape road is never slowed.
- **No more slowing down in the middle of a fast corner on the first lap.** The danger zones the app remembers for
  each track (places where cars crashed at the start) now only slow the AI down on the straight before the corner. An
  AI already turning there is left alone, so it no longer brakes in the middle of a fast corner and spins.
- **Cold tyres on the first lap.** On the first lap of a race the tyres are still cold, and AI cars on the inside of a
  fast corner, on the kerb, often spun there and caused pile-ups behind. On the first lap, the AI now expects a little
  less grip (it carries less speed through the corners), and an AI heading for the inside of a fast corner lifts off on
  the straight before it (down to 180 km/h at most, gently) and keeps that speed while it stays on the inside. It is
  never moved sideways and never made to brake hard in the corner. Everything goes back to normal once the AI crosses
  the line.
- **An AI sent back to its box by Assetto Corsa comes out again.** In a race, Assetto Corsa sometimes moves a stuck AI
  straight to its box, where it could stay for the rest of the race. The app now follows it like an AI it towed itself:
  woken in its box, and retired only if it really cannot leave.
- **No more runs after the chequered flag in practice and qualifying.** Once the session clock had run out, the time
  left read 0 and was taken as "unknown", so an AI back in its box was sent out again: an out-lap with no timed lap,
  then back in, again and again while you stayed in the session. Once a time left has been read in the session, 0 now
  means the session is over and the AI stays in its box. Sessions with no known time keep the old rule.
- **Careful first corner lasts until the first corner.** After a start, each AI stays careful (time gap to the car
  ahead, early braking) until it has passed the first braking zone of the lap. In 2.0.8 it ended at the first release
  of the brake anywhere, so when the field bunched up and braked on the start straight, most cars were no longer careful
  when they reached the first corner, which led to rear-end contacts and spins there. A brake release away from any
  known braking zone no longer ends it; a corner taken without braking ends it 100 m after the zone; the 25 s limit is
  unchanged. A pedal flicker in the braking zone does not end it; the brake must be released for a moment. A light
  brake at the launch that turns out not to be a braking point no longer counts for any car. The log gives one line
  per AI when its careful first corner ends: why, where and at what speed.
- **No false first-corner braking point on a bunched-up start.** When the back of the field caught slower cars on the
  start straight and braked, that braking could be learned as the braking point of the first corner, and the careful
  first corner then ended on the straight. A braking behind a slower car (in the same file or the other one) is no
  longer learned as a braking point, on the first lap or later in the session.
- **Avoiding a spinning car while braking no longer cuts the AI's level.** An AI that was already braking, at
  100 km/h or more, and had to go round a car spinning in front of it had its level cut all at once (down to 47 %),
  which could make it spin too. It now keeps its level for the whole avoidance (the game is braking already), even as
  it slows down or eases off the brake; it still moves aside and stays cautious. If the spinning car comes to a stop,
  the level is lowered gently. In front of a stopped car, a car coming back onto the track, or when it is not braking,
  nothing changes.
- **AI cars see a car coming back onto the track.** A car that had gone off was ignored until it was back on the
  track, so an AI arriving at full speed could hit it as it cut back across. A car off the track, much slower (at
  least 60 km/h slower, still rolling), heading back towards the AI's line and less than 3 s away is now avoided: the
  AI lifts and moves away from it. The check uses the car's position across the track, so a car running along the
  edge in a curve is not mistaken for one coming back, and once seen the car is followed for a second so the AI does
  not hesitate. Never for the player, nor for a car in or leaving the pit lane. The log says "rejoining".
- **Front radar reacts to a car braking much too early.** When the car ahead brakes hard 40 to 150 m before the usual
  braking point while the AI behind is still at full speed, the radar now reacts from 2 s before contact (instead of
  1.2 s) and brakes up to 70 % (instead of 45 %); with another car following closely, it stays gentle (12 %) so as not
  to be hit from behind. Never during the careful start, never on a track with no known braking point, never for an
  ordinary braking. The log says "early braking ahead".
- **No more crossed give-way in a corner.** When a faster AI gave way in a corner because its nose was just behind,
  then got its nose ahead a moment later, the other car could give way to it in turn under heavy braking: both lifted
  at once, which could end in a contact and two spins. A car that has just given way is no longer given way to in
  return while its give-way lasts.

### Verification
- Fixes checked over five more owner races of 22 to 33 AI on four tracks (logs and replays): the careful first corner
  now ends at the first real corner, the front radar's first version fired in ordinary braking zones and was
  narrowed, the rejoining check was narrowed to cars still rolling and close.
- New locked tests drawn from a real race log: braking on the start straight keeps the careful first corner, passing
  the braking zone ends it, a light brake that is not a braking point does not count, and the "careful first lap"
  setting is unchanged.
- A full adversarial review by five reviewers replayed each new behaviour on the test bench; every defect found was
  fixed and locked: the careful first corner (withdrawn point, pedal flicker, bunched-up braking everywhere), the
  level kept for the whole avoidance with a gentle end, cars coming back judged across the track and held, the early
  radar with a close follower and its limits.

## Beta 2.0.8 — December 2026

More overtaking between the AI, cars that get going again after an off, and a race summary in the log.

### New
- **Slipstream between AI cars, done by the app.** The game's own slipstream help has no effect on AI cars. In a race,
  an AI in the tow of another AI now gets a small forward push (up to 0.7 m/s², full within 20 m, none beyond 35 m),
  kept for 3 s after it pulls out. It stops 250 m before the next known braking point, under braking, in corners,
  under any flag, and when the car is closer than 5 m right behind. Never on the first lap, never behind you or the
  Safety Car.
- **An intact AI stopped off the track is put back on track.** The game's AI often sits still, brakes on, after an off.
  The app asks it to restart once; if it has not moved 4 s later, and nobody is about to arrive, it is put back on the
  racing line 60 m further on, pointing the right way, with a little speed, and races on with its laps intact. Only out
  of your sight; never a damaged car, never under a neutralisation. Otherwise it is towed to its pit box as before.
- **Race summary in the log, and a summary file.** At the end of each race the log gives the real overtakes between AI
  cars (on straights, under braking, in corners), the contacts by kind (at speed, under braking, in a traffic jam, at
  the start and on the first lap; rear-end or side), incidents, cars put back on track, tows, retirements, the time the
  slipstream push was active and the gap to the car ahead at the braking points, overall and for each twelfth of the
  lap. One line per race is added to `AdvancedIA-courses.csv` in the game's logs folder, to compare races and tracks.
- **A second window in the in-game app bar** opens the settings without going through the main window.
- **WHK Racing block on HOME**, with links to the other apps and to the support page (links open with the car stopped).

### Changes
- **Decisive overtakes.** For an AI in the middle of an overtake, corner priority is judged when the corner really
  starts, not at the first touch of the brakes: an attack on the inside has the whole braking zone to get alongside.
  Two cars nose to tail are no longer treated as side by side, which froze the attacker half pulled out. After a failed
  attempt in a race an AI tries again on the same car after 20 s (45 s at most) instead of 45 s then 3 minutes.
- **Calmer braking zones.** A defending AI brakes earlier only when a rival really overlaps it, not when one is a few
  metres behind. An AI attacking under braking is less cautious only once it has left its target's line. A hard
  braking with a car alongside is no longer mistaken for a contact (the AI was slowed for 4 s and hit from behind).
- **A car stopped on the racing line is cleared faster.** In a race, after the first lap, an intact AI stopped on the
  line gets a single restart attempt, then is put back on track or towed: about 6 s instead of 20 to 35 s, so the cars
  behind no longer pile into it.
- **Rejoining as soon as there is a gap.** An AI that went off rejoins when no car at speed would reach it within 2 s
  (4 s before), on the first lap too. Two cars stopped side by side off the track no longer block each other.
- **Careful first corner after a standing start.** With the careful first lap unticked (the default), each AI is now
  careful until the end of its first braking, as it already was after a rolling start. The rest of the lap stays free.
- **Faster class catching a slower one** pulls out at once instead of waiting in the tow; classes are told apart in
  qualifying too.
- **Lapped cars between the Safety Car and the leader** may pass the Safety Car, and the virtual safety car no longer
  has a minimum duration: it ends once the track is clear.
- **After a red flag,** an AI that stays in its pit box when the exit opens is woken up, then put on track, and retires
  only if neither works.
- **A damaged AI crawling on track** is towed to its pit box after 10 s; an AI towed and stuck in its box is put back
  once, then retired.
- **After the finish,** an AI brought back to its box by the game stays parked until the end of the session.

### Fixes
- The braking points used by the slipstream and the attacks are learnt during the whole race, not only on the first lap.
- A light lift on a straight no longer triggers the progressive throttle return.
- The "AI still in the pits" log line gives where the car was towed from (it said "?").

### Verification
1840 unit checks, 255 integration cases, 4328 of 4328 mutations detected, endurance run with 0 errors, package accepted by the updater of 2.0.7.1, and 25 test races on nine tracks read back from their logs and replays.

## Beta 2.0.7.1 — December 2026

Fix for the race places shown with a Safety Car classified ahead of you.

### Fixes
- **Places without the Safety Car, everywhere.** 2.0.7 removed the Safety Car from your finishing place in the race
  recap (no more "P23 of 22"), but two places still counted it when AC classified it ahead of you: the corrected
  classification (the recap then added "Corrected classification: P23" under "P22 of 22", and the race report and the
  place read by companion apps were one place too far back) and POS in the overlay during the race ("6/22" instead of
  "5/22"). Both now leave out a Safety Car classified ahead, like the recap. AC's own place is kept where the app shows it
  ("P23 in AC" in the corrected classification lines, ac_pos column of the race report). Real time penalties move places as before.

### Verification
1756 unit checks, 244 integration cases, 4022 of 4022 mutations detected, endurance run with 0 errors, and the in-game update replayed with the updater of 2.0.7, 2.0.6, 2.0.5, 2.0.4, 2.0.3, 2.0.2, 2.0.1, 2.0.0, 1.62, 1.59.1 and 1.58 (package accepted, every file in place, fonts held open as in the game).

## Beta 2.0.7 — December 2026

Fixes from race logs and replays, and better-timed attacks in the race.

### Fixes
- **A broken AI towed by the app retires again, as intended.** When AC reported the car in the pits a few frames after
  the tow (which can happen), the pending retirement was lost: the AI was repaired in its box and raced again after a
  few seconds instead of staying parked. The retirement is now kept while the tow is under way. An intact AI that could
  not restart is still towed, repaired, and races again, as before.
- **A towed AI no longer stays in its pit box for the rest of the race.** After a tow, an intact AI could stay in its
  box until the end even though nothing held it (no hold from the app, no pit request, no repair), or leave its box and
  stop a few metres further in the pit lane. In a race, an AI still in its box 20 s after the app's last hold is now
  woken up, like the released Safety Car: no start delay, no forced braking, every 2 s until it leaves. An AI stopped
  for 40 s in the pit lane, outside its box, with nothing holding it, is put back in its box once; if it is still stopped
  20 s later, it retires and stays parked in its box. One log line for each step.
- **An AI no longer swings wide where the announced track width jumps.** At some pit entries, the width announced by the
  AI line suddenly includes the pit lane: an AI holding a lateral offset (attacking or defending) was sent several metres
  wider at once, into the wall. The app now keeps the offset in metres there: the wider side is held at the width before
  the jump and widens gradually until it meets the announced one. Tracks without such a jump are not affected.
- **An AI that suddenly slows down on a straight (engine failure) is handled at once.** It was only noticed after
  several seconds, or at its spin, and the cars behind could run into it. An AI that drops under half its usual pace
  while slowing down hard without braking is now an obstacle for the cars behind right away, and its damage is read.
  Braking (in the last second, by the AI or by the app), the pit exit (10 s after the pit lane), pit calls and the app's
  speed limits are not concerned.
- **Race recap: no more "P23 of 22".** When the Safety Car was classified ahead of you, it counted in your finishing and
  starting places. It no longer does.

### Changes
- **Fewer pointless attacks in the race.** Most attacks started when the car ahead was already braking: the gap in
  metres shrinks there even when the car behind gains nothing, so the AI pulled out of line, lost time and gave up. In the
  race, an attack started only because the AI is closing in now also needs a real gain in time on the car ahead (the
  time since that car passed the AI's spot, about 0.1 s at 220 km/h). Held up, yielding, invitations, slow cars and blue
  flags are unchanged.
- **Attacks start at the right moment.** In the race (after the first lap), an AI that is really faster now starts its
  attack on the straight as soon as it has gained that time, then waits in the slipstream before pulling out. An attack
  started only because the AI is closing in also needs enough straight before the next braking point to come alongside;
  otherwise the AI waits for a longer straight. It no longer starts an attack on a car that is already braking, nor just
  before its own braking point. Attacks under braking are unchanged.

### Verification
1754 unit checks, 244 integration cases, 4016 of 4016 mutations detected, endurance run with 0 errors, and the in-game update replayed with the updater of 2.0.6, 2.0.5, 2.0.4, 2.0.3, 2.0.2, 2.0.1, 2.0.0, 1.62, 1.59.1 and 1.58 (package accepted, every file in place, fonts held open as in the game).

## Beta 2.0.6 — November 2026

A big one: the AI race more like humans. They go flat out in the slipstream from the start to the first braking, attack
on the inside of the coming corner and bring out fewer neutralisations, the level you choose now applies in corners too,
and the careful first lap is now off by default for more natural starts. The whole app was also reviewed again from top
to bottom, with many small fixes, plus a few things you asked for (more AI called in when the pit window is short, a
session log that keeps the end of long races, staggered pit exits without the General section, AI towed to their pit
box no longer retired by CSP while they wait there).
Thanks a lot to everyone who sent a log!

### Driving level
- **A little more challenge.** The same Level setting now gives the AI 2% more level (still capped at 110%, or at 100% when the
  level is capped there).
  Presets and saved settings are unchanged, and the AI make mistakes as often as before.
- **With General off, the AI keep their Content Manager level even when their names show the level.** It no
  longer drifts down to 30% (or up to 110%) during a session, and it is given back when the app stops.
- **The level you choose now applies everywhere on the lap, corners included.** Levels above 100% were held at 103% in
  every corner, so a higher setting made the AI barely faster. The caution floor in corners is kept.
- **The grip bonus now really adds grip on top of the level:** when it is allowed, the AI get extra grip in proportion
  to the part of their level above 100%, also while the native level is in use (before, it only acted when the native
  level was refused).

### Starts and formation lap
- **Starts more natural by default.** The careful first lap is now off by default and stays available in the Start
  settings. The AI learn the braking points of the first lap either way, without changing how they drive it, so from
  their second lap they keep their pace on the straights and in fast bends as they did with it on.
- **Flat out and in the slipstream from the launch to the first braking.** From the green to its first braking each AI
  now gets the slipstream boost behind the car ahead, with no braking anticipation before that first braking; with the
  careful first lap on, it also keeps its grid file until then. This works from the first start of a session, before
  the straights are learnt, up to 150 m before the next known braking point (no boost while no braking point is known).
  The session log counts the boost given at the launch.
- **First lap: a car that has spun is now avoided** by the cars arriving behind while it slides, and while it is still
  crawling afterwards, as on the other laps. A car that only slides at the pace of the pack is still not avoided.
- **First lap: an overtake left halfway across before a braking zone is given up** when the side has no more room: the
  attacker drops back behind its target instead of braking half across the lane of the car behind.
- **First lap: no abrupt lift with a faster car right behind.** An AI avoiding a car on the first lap now slows down
  more gently when a faster car is close behind it, so that car has time to react (careful first lap on).
- **A car stopped well away from the racing line is no longer avoided** by the AI arriving on the straight before it;
  before, they could lift and brake hard from far away.
- **A car that never moves off is no longer waited for.** During the formation lap, a car that stays stopped for 20 s
  with a clear track ahead of it (an AI that failed to launch, or you waiting on the grid) is no longer waited for: the
  others drive past it, it never leads the lap and the head of the field no longer slows down for it. It counts again
  as soon as it moves. Before, the whole field could stay behind it for up to 10 minutes.
- **A leader in trouble is replaced.** When the car leading the formation lap or a restart lap stops in an incident or
  is held, the next car leads, so the lap still ends at the grid. Before, the lap only ended after 10 minutes, with the
  green flag given wherever the pack was. During the two-file call of a rolling start, the new leader keeps the call.
- **Rolling start: no green with a stopped car just before the line.** An incident between the leader and the line now
  adds one more lap, like an incident just after the line.
- **Rolling start: pairs and call.** A car in the pit lane no longer breaks the pair of the two AI behind it, and the
  two-file call gives you your real place among the cars on track (before, with the car ahead of you in the pit lane,
  you could be told you lead the field).
- **Grid.** The last AI to reach its grid place is set exactly on it too, and the lights wait for that check. A car the
  app cannot move on the grid no longer shifts where the next cars are set. The red flag rule no longer counts the AI
  waiting on their grid places as stopped cars.
- **When the game sends the AI back to the pits from the grid.** On some installations the game sent every waiting AI
  back to the pits after a few seconds, although CSP said it could prevent it. Now, as soon as the game sends back an AI
  already waiting on its place while that protection is on, the app stops relying on it for the rest of the session:
  the lights go out within the usual time limit (never before the end of the light sequence) instead of waiting for
  cars that would be sent back. One line in the log says so.
- **No sanction at lights out for an old place.** A place an AI owed from the restart lap is dropped when the grid of a
  standing restart forms, and a place given back is now recognised even at its deadline.
- **No more lifting at the spot of a light brake at the start.** With the careful first lap on or off, a light brake at
  a standing start (before an AI's first real braking, one that takes at least 25 km/h and 15% off its speed) no longer
  becomes a braking point, so the AI no longer treat that spot on the straight as a braking zone and no longer lift there
  behind another car on the following laps. Such a light brake no longer counts as
  the first braking of the field either, so the cars behind keep their flat-out launch, with its slipstream gain, up to
  the real first braking zone. Real braking zones are learnt at the same place as before, and a brief dip of the AI's
  brake pedal inside a real braking (under 0.3 s) is not taken for a release, so the first braking zone keeps its place
  and timing.

### Passing and yielding
- **Attacks on the inside of the coming corner.** In a race with the automatic overtaking side, when the car ahead is
  almost on the same line and a real corner is coming, the AI now attacks on the inside of that corner if the track
  leaves room there; a side already taken, a car that has moved aside or no room still decide as before.
- **A pass that stays stuck alongside.** Outside the race, and for blue-flag and faster-class yields in a race: when the
  passing car stays alongside a car that has moved off the line for it for more than 2 s, the yielding car now lifts a
  little more, step by step (up to 18 % of its level), corners included, so the pass can be completed. Never a brake,
  never for a car that keeps its line, never with a car close behind it; its level comes back within 2 s once the other
  car has gone. The minute summary counts these lifts.
- **« Keep line » yield (outside the race).** The faster car may now pass on either side of a car that holds its line
  for it, and takes the wide side. With this setting, a yield to a faster class goes to the side set for blue flags
  instead of always the right.
- **Blue flag, side « auto ».** The lapped AI no longer moves to the wide side when the car lapping it, you included, is
  already on that side.
- **Pit exit behind a stopped car.** With avoidance on, an AI leaving the pits behind a stopped or crawling car now
  drives around it like any other AI, instead of stopping on the track next to it.
- **Multi-class.** An AI of a faster class behind a slower one no longer waits for an attack zone before passing.
- **Pit straight.** AI standing in their pit boxes no longer hide a car on the track from the AI around it.
- **A fresh start after a reset.** An AI moved by the game (teleport, pit exit, session change) keeps nothing of a pass
  or a yield it was making.
- **No lift for a car that is not in the way.** An AI going past a stopped or slow car that is clear of its path no
  longer lifts, even with a car alongside it on the other side (before, it could lose 40 % of its pace in front of the
  cars following it).
- **Slow cars recognised with a car alongside.** A damaged AI crawling with another car beside it is now recognised as
  a slow car, and the healthy car alongside is no longer taken for the slow one. A car pulling away from a hold-up is
  never judged slow while it accelerates hard, so it is no longer pinned to the edge or called to the pits for nothing.
- **No more giving way in a bend taken flat out.** With nobody braking and the next braking point still well ahead,
  two cars side by side both keep their line and their speed; the car behind no longer lifts and loses its attack.
  Into a real corner (braking, or a braking point close ahead) the corner-entry priority is unchanged.
- **Under a yellow, no early braking on the straight before a corner.** When the AI brake for a slower corner between
  them and the zone anyway, the approach braking now starts after that corner, and they still reach the zone speed at
  the zone start.
- **In a race, no more lifting behind a car on a straight.** An AI following another car on a straight, with no corner
  and no braking close ahead, keeps its pace behind a car going as fast as it. Closing in, at the start and on the
  careful first lap, it keeps its caution as before.
- **One-class fields stay one class.** In multi-class mode every car is now compared over the same places of the lap,
  so a car that has only learnt the fast parts is no longer taken for a faster class, and cars on the same lap no longer
  move aside for it as if it were lapping them.
- **A car that has moved aside no longer comes back across a car closing in.** In a race, after letting a lapping car
  or a faster class through, it waits while a car behind is coming up on its way back to the line, and a car behind
  missed for an instant is not given up.

### Practice and qualifying
- **Staggered pit exits without the General section.** Staggered pit exits and the AI distribution at the session
  start now also work with the General section unticked, for players who keep the level and aggression set in Content
  Manager. The qualifying warm-up and cool-down laps still need the General section.
- **A flying lap that ends under a yellow at the line is redone.** The yellow seen as the AI crosses the line now
  counts for the lap it has just finished, not for the next one.
- **An AI on an out or warm-up lap now moves aside, slows and lets a car on a flying lap through:** while the faster car
  is behind, it keeps its warm-up pace instead of speeding up after a corner, holds its line in a corner and moves aside
  on the exit, and it no longer gives up before the faster car has passed. The level shown after a driver's name now
  includes the warm-up cut.
- **Runs are planned from real lap times.** A practice or qualifying run is now planned from the AI's best real lap
  of the session, or else the best real lap of its class (or of the field), never from a lap that includes a wait in
  the box, so a lap time inflated by the AI's own box wait no longer keeps it in the pits while a run still fits. The
  pit request of the in-lap is now lifted 2 s before the planned wait ends, once AC has finished its service, instead
  of only after the car has left its box.

### Neutralisations in races
- **Fewer neutralisations for a car that leaves the racing line free.** A car stopped off the AI line now gets a local
  yellow (double when it is on the track within 5 m of the racing line, or just beyond its edge) while the app tries to restart it or tows it away. A
  VSC, FCY or Safety Car comes only for a car stopped on the line, for several cars stopped, or for a car still there
  30 s after the usual delay. The session log says when a stopped car does not neutralise the race.
- **A car that can no longer drive after an accident is removed from the track at once.** Once an AI is judged unable
  to drive (engine, suspension or gearbox broken, or no restart after its attempts), it stays so until it is towed,
  even if it moves off again; it is towed to its pit box as soon as no car is about to arrive on it, within 3 s. For a
  broken car in a race with neutralisations on, a Virtual Safety Car starts at once, wherever the car stands, and ends
  as usual once the track is clear; the car retires, as before. An intact car that could not restart is towed without a
  neutralisation, repaired, and races again. Outside the race the car is towed without a neutralisation and repaired in
  its box. A damaged car that can still drive rejoins carefully, as before.
- **A car cleared well off the track no longer keeps the yellow flag after it:** once the app clears an AI stopped off
  the track, far from the racing line, its yellow zone ends at once instead of being held a few more seconds; every
  other yellow is held as before.
- **Safety Car only for real danger:** from three cars stopped on the AI line, or for a car stopped a long time under
  VSC or FCY. Cars stopped off the line no longer count towards those three.
- **Green again sooner:** a neutralisation now ends 10 s after the track is clear (still at least its minimum time).
- **A car stopped on the track but well away from the racing line gets a single yellow**: the double yellow is kept
  for a car stopped on or near the line (within 5 m) and for a car stopped just beyond the edge on its side.
- **No more green flag a few seconds before a new VSC for the same stopped car:** while a car stopped off the racing
  line is still waiting (the app trying to restart it, or the usual delay not over), the neutralisation goes on.
- **The Safety Car no longer counts an escape when the game places it on the grid before the start:** it is brought
  back to its box as before, and a real escape still counts.

### Race
- **More AI called in when the window is short.** For the mandatory stop the app calls at least three AI at once, as
  before, and more when few laps are left in the window for the cars that still owe the stop (eight at most). A wide
  window gives the same calls as before. A window declared by CSP is unchanged.
- **Your own mandatory stop switch.** Turned on in a race of 100 km or less, after the distance waived the stop, it now
  applies at once (before: waived until the next session, with the switch shown on).
- **Timed races.** The first lap time is now counted from the start, not from the session load (the wait on the grid
  made the race look shorter). On installations where the game reports no leader laps, the mandatory stop of a timed
  race is still decided from the cars' own laps (before, the window could stay pending all race).
- **No more useless tyre stops.** With a low tyre-wear threshold and tyres not changed at the stop, an AI makes one
  useless stop at most (before: called in every lap).
- **Cool-down lap.** After the chequered flag, a finished AI with a car still racing behind it moves to the wide side of
  the track (before, it went to the narrow side). **PANIC** after the chequered flag now stops the cool-down lap too.
- **An AI crossing the finish line with a car alongside** (an AI or you): if it still holds an overtaking or defending
  move, it no longer steers back towards that car at once; it waits until the side is free.
- **Cool-down lap after a pass or a defence.** An AI that crosses the finish line still holding an overtaking or
  defending move now starts its cool-down lap from where it already is (before, it first swung back towards the racing
  line, then moved aside again).
- **Delta cleared.** When the race ends under a VSC or FCY, or the app is switched off, the last delta no longer stays
  on the overlay next to the chequered flag.
- **Live weather.** A dry session after a wet one no longer starts each AI with the old wetness.
- **Long sessions (beyond 24 hours of game time).** A red flag no longer waits for its maximum delay before the restart,
  old incidents no longer count as recent, a car being passed side by side on a straight no longer keeps its throttle
  limited past the usual few seconds, and the timers of passes, yields and starts follow the app's 24-hour clock reset
  (before, an attack push could start again and a yield could lose its reference).
- **Restart after a red flag.** A car that stays still in its pit box no longer holds the cars behind it in the
  order: they leave after a few seconds instead of waiting up to 20 s (45 s behind you). The Safety Car comes in one
  lap after the last car has left the pit lane, even if the field is not bunched up; if the last lap starts during
  that lap, the race finishes behind the Safety Car in single file, as after any Safety Car period.
- **Under a red flag, passing a car in obvious trouble is no longer penalised**, as under yellow; passing a healthy
  car still is.
- **An AI that passes the Safety Car gives the place back first** and is penalised only if it does not give it back
  in time, as for any pass under a neutralisation (before: penalised at once as well).
- **RACE OVER no longer stays on screen when the next race begins in the same session**, online or offline (servers
  that run two races in a row, or a restarted race): the summary, the chequered flag and the starting place start again
  for the new race, and its corrected classification, track limits, disqualification and race report are its own (the
  previous race's report is still written first). Your offence count and the AI's start again from zero, and an AI
  disqualified or retired in the previous race races again. The session log says when that happens.
- **An AI the app tows to its pit box is now kept from CSP's AI retirement** from the moment it stops until it is
  back on track, so it can leave its box again once repaired (every session): an intact AI also while it waits for
  the tow (at most 60 s standing still). A broken AI the app retires in a race stays parked, as before.
- **Danger zones kept for a track now only slow the AI at the start, on the first lap and at restarts:** no more
  slowdowns at the same places lap after lap. Such a zone is still counted and kept, so it still protects the next
  start, and inside that window the AI no longer slow down more and more just past it. A difficult spot found during
  the race still slows the AI there for a while, as before.
- **The speed a kept danger zone uses at the start now comes from free laps:** it is measured on later laps where the AI
  drive freely past the zone, never on the lap of the incidents, so the next start is no longer slowed far below the
  usual pace there. At the start where a zone is born, the pace of the field at that spot is used for that start only.
- **No more danger zones on flat-out straights.** A difficult spot and its danger zone are no longer set where the AI
  are flat out (no corner and no braking on the stretch the zone would slow down), so the field no longer lifts there
  every lap. A danger zone already kept for the track at such a place, including one kept after a start or first-lap
  pile-up, is ignored once the AI have learnt the places just before and after it (the stretch it slows down is judged
  from those places and from the speed recorded at the zone), and fades out of the track's file after five quiet
  launches. Corner exits and braking zones keep their zones.
- **A pile-up behind one accident counts as one incident:** cars that stop or spin behind a car whose incident is still
  in progress no longer turn that place into a difficult spot on their own.

### Lateral direction
- **Rerun no longer waits for a car off the track.** Each lateral offset the app writes now keeps the direction it was
  written with, also across a script reload, and is given back on the right side. So **Rerun** (DIAGNOSTICS › Sign
  calibration) starts at once, even when it changes the direction. Before, in 2.0.5, such a Rerun waited for any AI
  stranded off the track, with every AI handed back to AC meanwhile.
- **The measured direction wins.** When the measurement finds or confirms the direction, an AI off the track that still
  holds an app offset is judged with that measured direction when it rejoins, never with the guess the offset was
  written under.
- **Rerun after the end of a session** no longer releases the safety car and the other cars the app keeps parked.
- **The AI being measured is never steered back towards a car alongside** when the app is switched off, Rerun is
  clicked or that AI finishes the race during the measurement: the measurement gives its offset back once the side is
  free.

### Session log
- **The end of a long race is logged.** When the log reaches 4 MB, it goes on in a new `AdvancedIA.log` and the older
  files shift as at each launch, so at most four files are kept. If an older log is held open by another program, no
  recent log is overwritten: the log stops at 4 MB with a notice, as before. In the rare case where Windows refuses the
  switch halfway, the part set aside stays as `AdvancedIA.next.log` and is never overwritten.
- **Warnings and errors kept in busy seconds.** The limit of 20 lines per second now counts WARN and ERROR lines apart,
  so a second full of INFO lines (session start, race start) no longer drops them.
- **Clearer lines.** A track folder name that cannot be used as a file name is said once; the defence line names the
  real side; a few lines (light panels, pit strategy, update failures) are now fully translated in English DIAGNOSTICS.
- **New lines:** each avoidance names the AI, the car it avoids, the gap and how far both are from the racing line;
  each neutralisation says which car(s) and which rule started it; after a red flag, a released AI still in its pit
  box says what holds it; a pass sanctioned under a red flag says « red flag ».
- **More useful lines:** the slow-car line says whether CSP has retired the AI (or that it cannot tell); a yellow zone
  that becomes single again is logged; a pair of cars still touching at walking pace is no longer logged again every
  10 s; the lines written at the start of a session (each car's pace, the Safety Car held in its box) are no longer cut
  by the log limit; the app's yellow left on the light panels is logged as an information, not a warning.
- **Corner priority logged once:** the corner-priority line is written once per pair and episode, not every few seconds
  when the same two cars keep giving way in a jam.
- **Danger zones and yields explained:** one line when a danger zone is refused or a kept one is ignored at a flat-out
  place, and the end of a yield now says which test ended it when the car behind is « lost ».
- **Light brakes at the start explained:** one line when an AI's light brake at the start is not taken as a braking
  point or as the first braking of the field.
- **New line with each AI's best lap** in practice, qualifying and race, with the mean level, grip and caution in
  corners on that lap. Only laps really driven while the app runs count, and the minute summary gives the field's best
  real lap. The level line is also written when the app is switched on in the middle of a session.
- **New line when an AI towed to its pit box rejoins**, or, if it is still in the pits long after the app released
  it, one line with what keeps it there.

### Updates
- **Roll back only to a matching version.** After a manual install over a version installed with the **Update**
  button, the previous version is no longer offered for a roll back (it would mix two versions); the log says why. A
  previous version kept by 2.0.5 or older is still offered.

### Window and overlay
- **Overlay at the screen edge.** The overlay, or a detached element, dragged past the left or top edge of the screen
  now stays at the edge (before, it jumped back to its default place).
- **Overlay off.** While CSP still hides AC's messages, only the message is drawn, never the session values beside AC's
  own session box.
- **Language switch.** The tooltips of the in-game compact view, the companion-app warning, the window scale and the
  pit-request warning now follow the new language at once.
- **In-game compact view.** The Flag row goes back to « None » as soon as the flag is over, the AI row shows the full
  status with the profile, and the Preset row shows « - » when no preset is loaded.
- **Zones.** A driver attack zone is refused when the track already keeps the maximum (8), instead of being saved and
  then dropped at the next launch.
- **DIAGNOSTICS.** The AI race block keeps its panel and heading when it is only partly scrolled into view; online, an
  empty server slot is no longer counted as rejected data.

### Companion apps
- **AI Line Studio support.** When AI Line Studio is installed, AdvancedIA reloads the zones it writes into the track's
  zones file as soon as it asks, with no relaunch (the zones learnt during the session and your unsaved marks are
  kept), keeps those zones when AdvancedIA saves the file itself, answers each of its hellos once, and notes in the
  session log when its own AI lines are in use (distances to the AI line are still measured on the track's line).
  Without it, nothing changes.
- **Bridge.** The delta infraction and pit window closing counters count each event once, also when the game is paused
  or the session ends right after it; stint times stay published through the 24-hour clock reset; the AI sanction
  notice carries its own texts, in the same frame as its number.
- **Session key.** A restarted session starts its AI lap average from zero (before, it kept the laps of the run before
  the restart). When the next race begins in the same session, the previous race's last lap is no longer reported as
  just completed: the lap data start again as at a new session.

### Robustness
- **Damaged files no longer freeze the game.** A per-track file, a track light configuration or a presets file holding
  a long run of spaces is now read quickly (before, up to about 20 s frozen); extra preset sections beyond the limit are
  skipped without being read.
- **A damaged sanctions save no longer stops the app from loading**: the bad line is dropped.
- **A new session forgets the old one.** The strict single file report and the pit box release guard of the previous
  session are no longer carried into a restarted one.
- A little less work every frame (pit window, passing, formation lap), and an AI towed to its pit box gets no driving
  command in that same frame.

### Texts
- Tooltips now say what the app really does: the four race-control values (cool-down lap level, gap to a flying car
  that is let by, time stopped before a red flag, extra waiting on a track day); a rule set leaves the mandatory stop
  to the race distance (none up to 100 km, one above); a window set to close at 100 % closes before the last lap; the
  DRS badge, the flag panel, the section reset, the zone buttons and the damage pit stop are described as they work;
  two tooltips no longer name a track.
- Your track-limits throttle cut is now announced as a track-limits penalty, not as a corner cut.
- README: labels and numbers checked against the window and the code (rule-set table, session log, roll back, weather
  stops, formation lap, zones, overlay settings, the companion bridge).

### Verification
1744 unit checks, 244 integration cases, 3943 of 3943 mutations detected, endurance run with 0 errors, and the in-game update replayed with the updater of 2.0.5, 2.0.4, 2.0.3, 2.0.2, 2.0.1, 2.0.0, 1.62, 1.59.1 and 1.58 (package accepted, every file in place, fonts held open as in the game).

## Beta 2.0.5 — November 2026

A short fix for chaotic starts on some installations, plus a few small fixes. Thanks a lot to everyone who sent a log,
it made it easy to find!

### Starts
- **The left/right direction of the AI is repaired automatically.** On some installations the app had stored the
  direction in which the AI move left and right the wrong way round. At the start the two files were then sent to the
  wrong side: the AI cut across towards the racing line and touched each other. The app now puts this direction back
  to Assetto Corsa's usual convention when it updates, and confirms it with a measurement.
- **A more reliable measurement.** The app now measures how far the measured AI really moved away from the racing line
  (when CSP gives the track coordinates), instead of reading it against another car further ahead, which could fool it
  in a slight bend. A measurement that goes against the usual convention is only accepted after three identical ones in
  a row; a measurement is dropped as soon as the measured car leaves the track, even if it comes back before the end,
  and one interrupted by a pit stop or a session change is never used; the measured car entering the pit lane is given
  back to the game at once; and **Rerun** (DIAGNOSTICS › Sign calibration) no longer pauses the AI while a car is in the
  pits. After the chequered flag, **Rerun** no longer freezes the cool-down lap of an AI, and when it changes the
  direction it now also waits for a car that is off the track.

### Passing in races
- **Corner-exit passes on the open side.** An AI pulling out to pass at a corner exit, or to pass a car that made a
  mistake ahead, now first goes for the side away from that car, also when it is only slightly off line. Before, it
  could pull out into the narrower gap and stay stuck behind.

### Practice and qualifying
- **No more AI stuck in their pit box after a restart.** Restarting a practice or qualifying session could leave some AI
  in their box for the whole new session. Their runs now start afresh with the session.

### Session log
- **No recent log lost at launch.** When an older log is held open by another program, no recent log is overwritten or
  emptied (at most the oldest one is dropped, as at every launch): the new launch carries on in `AdvancedIA.log`.

### Verification
1566 unit checks, 201 integration cases, 3370 of 3370 mutations detected, endurance run with 0 errors, and the in-game update replayed with the updater of 2.0.4, 2.0.3, 2.0.2, 2.0.1, 2.0.0, 1.62, 1.59.1 and 1.58 (package accepted, every file in place, fonts held open as in the game).

## Beta 2.0.4 — November 2026

Better starts, especially with big grids. Thanks a lot for your reports, they made it easy to find!

### Starts
- **The two files now hold on a fresh install.** On a new installation the app did not know yet which side is left and
  which is right (it only learns it from a car alone at speed, never in a pack), so no file was held at the start and
  every AI headed for the racing line, with spins and pile-ups in big grids. The app now starts from Assetto Corsa's usual
  convention and keeps measuring to confirm it.
- **Standing start: the files no longer split after one second.** The brake pedal still pressed on the grid at the green
  was taken as the first braking, so the cars left their file almost at once. Only a real braking now ends the files.
- **Rolling start: the files are kept at the green flag.** Each car's file is taken again at the green flag of a rolling
  start (and when the lights go out on the grid after a formation lap), instead of every car aiming at the racing line at
  the same moment.

### Overlay and rules
- **The overlay hides with AC's apps.** Hiding the apps with Ctrl+H now hides the overlay too; it comes back with them.
- **No penalty when the pits were closed.** If the mandatory-stop window closes while the pits are closed (neutralisation),
  you could not stop any more, so the missed stop is no longer penalised.
- **The app now tells you when the game ignores its pit requests.** On some setups the AI never enter the pits even
  though the app keeps asking them to. After 5 laps without entering, the app writes it in the journal, shows it in
  **HOME › TO CHECK** and stops asking that AI (no penalty). Trying a newer CSP version is the first thing to check.

### Formation lap
- **Strict single file.** During the formation lap an AI now never gets closer than 6 m to the car ahead of it, wherever
  that car is across the track. Before, a car catching the queue at speed could end up level with a weaving car, with
  contacts and spins. A queue closing up under braking no longer grinds to a halt. The grid order is kept all lap, so the pack reaches the grid in order. Weaving, warm-up braking
  and burnouts are unchanged; a weaving car also freezes its lateral position while another car is level with it.
- **A car that lost the pack starts from the back.** A car that is no longer with the pack at the end of the formation
  lap (after an off, for instance) lines up behind the last slot, and the lights do not wait for it.
- **No more extra formation laps for an incident at the pit entry.** A car that stopped or spun near the pit entry, or a
  car that went into the pit lane, could cancel the standing start and add a formation lap. The start now goes ahead;
  only an incident elsewhere cancels it, as before.
- **Wider, sharper weaves.** On the formation lap the AI now weave over about 90 % of the track width, centred on the
  middle of the track: a decisive move to one side, then to the other, without small steering corrections. They still
  straighten up in corners and at the pit entry.
- **Burnouts and hard braking before the grid.** Near the end of the formation lap before a standing start, each AI
  slows down, launches flat out and brakes hard, one to three times, to warm its tyres.
- **Straight on the grid.** The AI line up with their slot earlier and no longer stop at an angle.
- **Everyone back to their own slot, exactly.** After the formation lap each car takes its own starting slot again, read
  on the grid itself at the start. The slot of a car in the pit lane stays empty (before, every AI behind it moved up one
  slot, into the other column), and a car sent to the back lines up behind the last slot. Each AI drives right up to its slot; once stopped, each
  AI is set exactly where the game placed it for the start, same position and same heading, wheels straight; the app
  then checks the result on the car itself and corrects it if needed.
- **No more swerving on the way to the grid.** The AI move to their column gently and never aim outside it (a small
  error in the grid data could send a car several metres sideways at speed).
- **No racing on the way to the grid.** No overtakes, defences or yields between the end of the formation lap and lights
  out, so no AI reaches its slot still offset by a pass. An AI creeping to its slot is no longer held a few metres short.
- **Rolling start side by side.** The two files form during the regroup at the end of the formation lap, and the cars
  now run in tight pairs, side by side with a slight stagger, instead of one behind the other; the pack closes up
  before the green flag.

### Race
- **AI parked off track are towed again.** An AI stopped off track, away from the racing line, closes its yellow zone
  after 15 s, but the app then forgot it: it could stay at the edge until the game dealt with it. It is now towed to its
  pit box after 30 s without moving away (also when it only spins its wheels on the spot), repaired and back in the race.
- **Give the place back first.** In a local yellow zone, an overtake now always leaves you at least 5 s to give the
  place back before any penalty, and the panel shows it inside the zone. The single-yellow message now says « no
  overtaking ». Under a neutralisation or a red flag nothing changes.
- **A faster class glued behind is let through.** With multi-class on, a car of a faster class sitting right behind a
  slower one at the same pace (15 m or less) is now let through, in every session; a car on a flying lap still never
  yields to one on its out-lap. The journal also writes the classes the app recognised (`classes reconnues: …`).

### Verification
1552 unit checks, 193 integration cases, 3332 of 3332 mutations detected, endurance run with 0 errors, and the in-game update replayed with the updater of 2.0.3, 2.0.2, 2.0.1, 2.0.0, 1.62, 1.59.1 and 1.58 (package accepted, every file in place, fonts held open as in the game). The starts and the formation lap were also checked in game, on replays and logs.

## Beta 2.0.3 — November 2026

A small follow-up to 2.0.2, built on your reports. Thanks a lot!

### Mandatory stop
- **Set by the race distance by default.** As long as you don't set the « Mandatory stop in the race » switch yourself,
  a race of 100 km or less has no mandatory stop and a longer race has one. As soon as you set the switch, your choice is
  kept whatever the distance; picking a championship rule set goes back to the default. The window status line and the
  session log say which applies.
- **The window opens even when the leader's lap count is not available.** On some setups the game reports 0 laps for the
  leader during the whole race, so the window stayed « pending » and no AI pitted. The app now takes the laps of the cars
  themselves in that case (one warning line in the log).

### Companion apps
- A small read-only key now tells companion apps whether the two-dry-compounds rule applies to you and which dry compounds
  you have used. The bridge does not change.

### Verification
1494 unit checks, 190 integration cases, 3262 of 3262 mutations detected, endurance run with 0 errors, package accepted by the in-game updater from 2.0.2, 2.0.1, 2.0.0, 1.63, 1.62, 1.59.1 and 1.58, and the real in-game update from 1.62, 2.0.1 and 2.0.2 checked with the fonts held open as in the game.

## Beta 2.0.2 — November 2026

Livelier racing between the AI, built on your feedback and on many test races. Thanks a lot for the logs and videos!

### Overtaking and slipstream
- **Real pace differences in races.** Tyre wear, compound and fuel load now weigh more on each AI's pace in the race, and
  start strategies are offset, so a car on fresher tyres really catches a car on worn ones. Bounded, and practice,
  qualifying and track days are unchanged.
- **A real tow between AI.** Assetto Corsa's slipstream setting only affects your own car, so on its own the AI barely
  gain anything behind another car. The app now gives an AI that sits in the tow on a straight a small, bounded extra pace
  (straights only, ending well before the braking zone, never under yellow). The session log notes AC's slipstream
  setting at the start.
- **Pull-out at the right moment.** The AI line up right behind in the tow and pull out at the slingshot point, late
  enough to keep the tow and early enough to get alongside before braking, instead of in the middle of the straight.
- **Attacks that don't give up too early.** An attacker no longer drops back as soon as the car ahead is briefly faster.
- **No more hesitating behind a slow car.** Any clearly slow car ahead, or a car that moved aside, is passed on the free
  side at the first safe chance, never at a braking point and never squeezing it. A car that is a lap ahead is never
  targeted.
- **The car that caused a yellow can be passed.** Under a local yellow, an AI may now pass the car that caused it (off
  track, spun or just rejoining) on the far side, as in real racing. Never under a safety car, VSC, FCY or red flag, and
  a car driving normally under someone else's yellow is still not passed. A car that rejoins and drives cleanly is no
  longer avoided at reduced speed after 1.6 s.
- **The anticipated defence now really triggers.** The car ahead covers the inside with a single move before the braking
  zone when a faster car sits in its tow; the distance to the braking point now comes from the learned braking points.

### Starts and incidents
- **Two abreast at the start.** After the lights, every AI keeps the side of its grid slot down the first straight and
  only merges onto the racing line, in order, near the first braking zone, so the back of the field no longer runs in a
  single file on one side.
- **Crashed AI wait for the queue.** An AI that crashed waits for the cars stopped or crawling just behind it before
  rejoining, which removes the low-speed bumping in a queue under yellow.
- **No more retirements of undamaged AI.** Since 2.0.0, every AI towed in a race retired, even without damage, so cars
  stopped and never came back. Now only a really broken car (engine, suspension or gearbox) retires; an undamaged car is
  repaired and rejoins. No progressive failure before two laps are completed.
- **Standing start after a formation lap kept** on a fresh install, where it could switch to a rolling start.

### Settings window
- **Window text size** (100 to 150 %) in SETTINGS › ADVANCED › Overlay › Interface. The window grows with it.
- **App sounds (beeps)**: one switch in the same place turns every beep of the app off.
- The tooltip of the built-in preset for the detected session now explains how to keep your own settings.

### Companion apps
- **SpotterEngineer** (formerly SpotterEnginer) is recognised under both names: its folder, its pit plan, its strategy and
  its update state. The bridge format does not change. Use SpotterEngineer Beta 2.1.1 or later.
- A companion version written as « Beta x.y.z » is now read correctly.

### Verification
1491 unit checks, 190 integration cases, 3245 of 3245 mutations detected, endurance run with 0 errors, package accepted by the in-game updater from 2.0.1, 2.0.0, 1.63, 1.62, 1.59.1 and 1.58, and the real in-game update from 1.62 and from 2.0.1 checked with the fonts held open as in the game.

## Beta 2.0.1 — November 2026

A fix-up release, built on your feedback on 2.0.0. Thanks a lot for the reports and logs!

### In-game update fixed
- **The Update button works again.** Sorry about this one: going from 1.62 to 2.0.0 in game failed with « Cannot write to
  the app folder: current version kept ». Beta 2.0.0 had changed the font files, and the game keeps them open while it
  runs, so they could not be replaced. Your previous version was safely kept, nothing was broken.
- The fonts now live in a new `fonts2/` folder, so the update from 1.62 or from 2.0.0 never has to replace a font the game
  is using. The old `fonts/` folder can stay where it is; it is simply no longer used.
- From now on, the updater keeps a font, sound or image it cannot replace (one warning line in the log) and carries on,
  instead of cancelling the whole update. The Lua files still update all together or not at all.
- If you are stuck on 1.62: press Update in game, or drop the zip on Content Manager with the game closed.

### Racing
- **A clearly slow car ahead gets passed**, including your own car when you slow down or move aside, also on the first
  lap: the AI behind pulls out to the side you leave free at the first safe chance, never at a braking point and never
  squeezing you.
- **Progressive slowing under yellow flags:** the car in front eases off gently when a faster car is close behind, and the
  car behind starts braking earlier, so there are no more rear-end chains when a double yellow comes out.
- The pull-out in the tow goes back to the earlier point (a few metres behind, or at the slingshot point): the AI rarely get
  closer than that, so the last-moment pull-out never happened.
- The anticipated defence (covering the inside before the braking zone) also covers a car that sits in the tow at the same
  speed, a bit further from the braking point.

### Practice, qualifying and track days
- An AI moving aside for you no longer slows down at a corner exit in front of you: it only accelerates less.
- AI on an out lap or cool-down lap drive at normal pace through the corners when a fast car comes up behind, and keep their
  slow pace on the straights only, off the racing line.
- A car on a flying lap can pass a car that is not on one at the corner exit.
- An AI only moves aside when the car behind is really closing in, and stops as soon as it no longer is.

### Verification
1466 unit checks, 187 integration cases, 3211 mutations detected, endurance run with 0 errors, package accepted by the in-game updater from 2.0.0, 1.63, 1.62, 1.59.1 and 1.58, and the real in-game update from 1.62 and from 2.0.0 checked with the fonts held open as in the game.

## Beta 2.0.0 — November 2026

A big one. Everything below was built and tuned over many long test races since Beta 1.62, with your reports from
Overtake. Two new settings (AI turn signals, overlay per desktop); everything else is for everyone. The interactive
guide shows how it all works: https://vincentchevalier44.github.io/AdvancedIA/

### Highlights

#### Racing and duels
- **Corner priority with real racing marks:** on the inside, a car keeps its right to the corner while its front axle
  is level with the other car's mirror; on the outside, while it is ahead of the other car's front axle.
- **Clean side-by-side in chicanes and slow corners:** under heavy braking, the car without the right to the corner
  now lifts clearly, brakes a little earlier, leaves a car's width and tucks in behind; the car with the right never
  squeezes the other one. After losing a duel, a car does not dive straight back in at the next part of the corner.
- **Passing at the corner exit:** an AI right behind that gets a better exit (close, and clearly faster) pulls out at
  once to the free side and goes for the pass instead of lifting behind the slower car.
- **Using a mistake ahead:** when the car ahead runs wide, slides or loses speed after a mistake, the AI behind no
  longer slows down with it: it passes on the other side, and leaves room to a car rejoining the track.
- **Grip guard in corners:** the app no longer pushes an AI's level above 103 % or its caution below 0.8 in a corner;
  the extra push of an attack and the low caution used to close in now stay on the straights.
- **Exits no longer held back by a kept danger zone:** a danger zone kept for a track now only slows the AI on the
  way in and just after the spot, never all along the exit.

#### Defence and slipstream
- **Anticipated defence:** the car ahead now covers the inside of the next corner before the attacker gets alongside,
  with a single move made before the braking zone, as in real racing. Never in the braking zone, never once the
  attacker is alongside, never against a car lapping it, never on the first lap.
- **Slipstream taken every time:** an AI in tow range lines up right behind the car ahead on the straights (within
  about 30 cm), stays in the tow and pulls out at the last moment: about 1 m behind, at the point where it can still
  get alongside before braking, or as soon as its speed lets it complete the pass, whichever comes first. The attack
  stays alive while it waits in the tow.

#### Blue flags and traffic
- **Backmarkers let the leaders through cleanly in corners:** while the faster car is alongside or just ahead, the
  backmarker keeps lifting, brakes earlier and keeps its side through the corner, and does not attack the car that
  just passed it for a few seconds.
- **AI turn signals:** an AI moving aside signals on the side it moves to, and a slow AI at the edge turns on its
  hazard lights (new setting, on in every preset; some car mods have no turn signals).

#### Incidents and yellow flags
- **Crashed AI keep their chance:** while the app tries to restart a crashed AI, AC no longer sends it back to its
  pit box after a few seconds.
- **Retirements in races:** an AI towed back to its pit box in a race (broken or stuck) now retires and stays parked
  until the end, as in real racing (not after a red flag).
- **Tail of the field on the first lap:** in braking zones, a car arriving much faster reacts earlier.
- **Track light panels while you watch:** when your car is in the pits, the CSP track light panels follow the car the
  camera is on and turn yellow as it nears a yellow zone (CSP has a single flag for the whole track).

#### Safety Car, red flag and starts
- Lapped cars unlap behind the Safety Car (single class), finish under the Safety Car, red flag that waits for a
  clear track, Safety Car leaving first after a red flag, aborted start with an extra formation lap. See the details
  below.

#### Strategy and pits
- A configured mandatory stop is always kept, whatever the race length; only a stop that is impossible in a very
  short race is lifted. A stop made under a neutralisation counts as the mandatory stop (F1 rules).

#### Overlay and window
- **Each overlay element can be shown, hidden and placed separately on each AC desktop**, and the app remembers it
  per desktop. The AdvancedIA window is now in AC's apps bar on every desktop and can be opened while you drive
  (compact view, full view a click away).

#### Companion apps: bridge v2
- The read-only bridge for companion apps moves to version 2: it now tells which AI retired, the reason for each
  AI's last sanction, and the track-limit and penalty-serving thresholds. Companion apps need their bridge-v2 update
  (SpotterEnginer 1.3.9 or later). AdvancedIA never depends on them.

### Details: the 2.0.0 work after the first test builds

#### AI turn signals
- **AI cars now use their turn signals:** an AI moving aside to let a car through signals on the side it moves to
  (track day, practice, qualifying; in a race only for blue flags or a faster class), and a slow AI held at the edge
  turns on its hazard lights. Never while attacking or defending, never on your car. On by default (Clignotants des
  IA / AI turn signals, in the lateral settings). Some car mods have no turn signals or have them swapped in their
  model.

#### Start
- **Aborted start on an app grid:** a new incident on the grid or at the lights of a standing start run by the app
  (after the formation lap, or a standing restart after a red flag) no longer launches the race under yellows. The
  whole field does one more formation or restart lap in single file, without overtaking, announced as « start
  delayed », then forms a new grid with new lights. The AI at the origin is held in place until the field has passed
  and moves off behind it, never teleported; a car at the origin that has been passed starts from the back of the new
  grid. A car hit while waiting in its place is not treated as the origin. After three aborted starts in a row, the
  extra lap ends with a rolling start. In a race too short for one more lap and a new start, the race is launched as
  before. AI jump starts at an app grid are now taken at lights out, so an aborted start forgets them, as it already
  did for the player.
  Verified by new locked tests (extra lap, back of the grid, hold, traffic behind, recovery, red-flag order, rolling
  start) and mutations.

#### Rules
- **Red flag: clear track at the maximum delay:** at the maximum delay, AI still stopped on the track are recovered
  to their pit box and the restart waits for a clear track (15 s at most); if they cannot be recovered, the restart
  comes anyway (race: behind the Safety Car, or under VSC/FCY; practice and qualifying: session resumed) with a log
  line naming the first car and where it stands. After such a forced restart, the restart lap keeps its normal length
  (the car left on the track stays under yellow, when yellow flags are on, and no longer extends it), and a standing
  restart becomes a rolling start if that car is still on the track at the end of the lap. Each AI keeps its own pit
  box (documented as a simplification).
  Verified by new locked tests (clear track, forced restart, practice and qualifying, scope, recovery line, restart
  lap, standing restart), integration cases and mutations.
- **Mandatory stop kept in short races:** a configured mandatory stop (from a rule set or set by hand) is always
  kept, whatever the race length, and never announced as a sprint race; the 1.63 short-race window still closes
  before the last lap. Only a stop that is impossible in a very short race (no lap left for the window) is lifted.
  Verified by locked tests and mutations.

#### Safety Car
- **Lapped cars unlap behind the Safety Car:** in a single-class race with a known length and at least three laps to
  go, once the queue has formed, the lapped cars in it are allowed one at a time, by name (overlay message and
  companion-app bridge), to overtake the queue and the Safety Car, which comes in at the end of the following lap. A
  car allowed to unlap is not under the Safety Car rules (no delta, no penalty for its passes) and drives at most
  30 km/h faster than the car it passes; the procedure has time limits and stops on a new incident, a red flag or a
  switch to FCY. Behind the Safety Car, the AI now weave only while their tyres are below working temperature.
- **Finish under the Safety Car:** when the last lap starts under the Safety Car, it comes in without a restart and
  the cars take the chequered flag in queue order, without overtaking; called during the last lap, it stays in the
  pits. No red flag after the chequered flag; finished cars are free; the hold ends once every car is home (one Safety
  Car lap at most), and the usual restart takes over if no chequered flag is shown. The Safety Car never leads the
  field through the pit lane (documented as a limitation).
  Verified by new locked tests and mutations.
- **Safety Car procedures, review fixes:** in a timed race with an extra lap, the neutralised finish waits for the
  real last lap, and the extra lap is counted in the laps left for unlapping. Unlapping now checks before each car is
  allowed that enough laps remain for the cars still to unlap plus the Safety Car's last laps, so it never makes the
  race end behind the Safety Car. Unlapped cars drive close to race pace until they near the back of the queue, then
  take its pace; the Safety Car still comes in at the same moment. A car on the leader's lap far behind him in a long
  queue is no longer taken for a lapped car. Multi-class detection now looks at every classified car, yours included.
  If the finish is neutralised while the Safety Car is leaving its box, it is brought back to its box, and a Safety
  Car that is neither leading the queue nor coming in is never a queue target and passing it is no offence. A
  neutralised finish cancelled with the Safety Car already recalled gives the green flag at once, with the usual
  restart rule. The last-lap message no longer says the Safety Car comes in.
  Verified by new locked tests and mutations.

#### Interface
- **Window in game:** the AdvancedIA window can now be opened while you drive from AC's apps bar. It opens on a
  compact view (profile and preset, AI state, current flag, overlay on/off) with a full view a click away; it stays
  closed until you open it, and settings read at the start of a session are greyed there.


### Details: the first 2.0.0 test builds

#### Replay and panels (community reports)
- Watching a replay in the middle of a race no longer ends the race in the app: while a replay is shown, nothing is read for the finish, the lap, the passes or a session change, and on return the app settles for 2 s before detecting a finish again; a real finish is still recognised.
- Track light panels: documented that they only show your own blue flag (CSP has a single race flag, the player's); AI backmarkers still get their blue flags and yield.

#### Rules
- **Mandatory stop under neutralisation (F1 rules, compound change on):** as in real F1, a stop made under a VSC, a
  Safety Car or an FCY now counts as the mandatory stop even before the window opens (the « cheap stop » strategy); the
  AI strategists no longer hold that stop back. A red-flag tyre change still counts as before; a green-flag stop before
  the window still does not; other rule sets keep their window. Journal: « arret aux stands compte sous neutralisation,
  avant la fenetre: <name> ».

- **Restart after a red flag:** the Safety Car now leaves first and the AI stay in their pit boxes until it is on
  track and 150 m past its entry, then leave one by one in the red-flag order; the restart waits for a calm pit lane.
  A Safety Car that stays stopped in its box is placed near the pit exit after 4 s, with every hold cleared and the
  field still held; the pit-exit position is kept per track for the next launch.
- **Safety Car pace:** no fixed speed cap any more (it no longer sat at 160–180 km/h on straights); it never goes
  faster than the car right behind it can follow, and cars far behind catch up relative to its own speed. A car that
  is ahead of it without having passed it lifts until it is back in front. It waits up to 3 laps for the queue to form.
- **Red flag on a pile-up:** only when 5 cars are still stopped for 10 s within the same 200 m; spins that rejoin no
  longer trigger it.
- **Danger zones kept per track:** a corner that produces a pile-up (first lap and restarts included) is kept in a small
  file per track, even with track memory off, and slows the AI there from lap 1 of the next launch; it goes up a level
  when incidents keep happening and fades after calm launches. Never applied to the player, a hotlap or a flying lap.

#### Racing
- **Danger zone:** a difficult spot (three cars off at the same place within five minutes) now also caps the AI's
  speed there, 4 % under the pace each AI learnt at that place, from 150 m before to 100 m after it; raised to 7 % after two
  more incidents close by. Some tracks have an AI line too fast for some cars in one corner, and the whole field went off
  there one after another (caution alone was not enough). Never the player's car; a spot kept by the track memory gets the
  first level. Journal: « zone dangereuse », « zone dangereuse relevee ».
- **Red flag on a pile-up:** 5 cars spun, stopped off the track or damaged within the same 200 m in less than a minute now
  bring out the red flag even when the track is still passable (first lap included, never the formation lap). Undamaged
  cars waiting behind the accident never count. Otherwise the rule is unchanged (track really blocked).
- **Cool-down lap after the chequered flag** (race): an AI that has crossed the finish line no longer does its in-lap
  flat out. Its top speed is capped at 70 % of the pace it learnt at each place (fallback: 70 % of its speed when it
  finished, never under 50 km/h), lowered by at most 3 m/s² so it never brakes hard; with a car still racing less
  than 150 m behind, it moves gently towards the wider free side (never towards a car alongside). The cap is kept once
  the session is over (the engine no longer drives the field then) and given back to AC in the pit lane, at the next
  session and when the app stops. The player's car is never touched. Journal: « tour de deceleration: <name> ».
- **Crashed AI that can still drive:** an AI stopped in an incident (3 s, or 8 s without moving away, against a wall)
  whose engine, suspension and gearbox still work is asked to restart (AC's post-incident wait lifted, car woken up)
  when the track behind is clear, at most 3 times, every 6 s, within 40 s; while it tries it is not towed. Once it
  has moved away it keeps lapping (the damage pit stop calls it in if needed). Towed as before only when it really
  cannot go on: engine dead, suspension or gearbox broken, or no move after its attempts. Red flag and neutralisation
  keep their own rules. Journal: « IA accidentee: redemarrage demande », « IA accidentee repart (redemarree, …) »,
  « IA accidentee ne peut plus rouler: <reason> ».

#### Closer racing between evenly matched cars
- **Attack push between AI (race):** an AI attacking a car less than about 1 s ahead (in the tow, pulling out or alongside) pushes like a real driver: level +3 % and normal caution on the straight and under braking, at most 10 s per attempt, not again on the same car for 20 s; never on the careful first lap, under a flag or against you.
- **No hesitation when a pass is on (race):** with a car less than about 1 s ahead, the attack arms after 0.2 s instead of the usual confirmation and needs half the ground gained; it can arm at a corner exit (no brake, throttle down, not on the careful first lap); « no closing » now ends an attempt only when the gap has really grown (3 m), an attempt at equal speed carries on (at most 30 s before being side by side).
- **Turn-1 pile-ups (careful first lap):** in a braking zone, a driver already braking with a car less than 6 m ahead gets a dosed brake (at most 0.3) instead of a lift that did nothing, even with a car right behind; a car touching close ahead in a corner (under 2.5 m, closing slowly) is now seen by the front radar.
- **Crashed AI under a neutralisation:** an AI that can still drive restarts under a VSC, an FCY or the Safety Car too (it was towed after 20 s); never under a red flag.
- **Journal:** one line per attack push (« attaque poussee: X -> Y ») and its count in the minute summary; a crashed AI declared unable to drive is no longer logged as restarting a second later, and its last restart attempt gets 6 s more before the verdict.
- **Slipstream:** an attacker right in the wake of the car ahead stays in the tow and pulls out at the last moment:
  3 m behind, when it can no longer close in, or when the straight left is just long enough to get alongside before
  braking (before: up to about 22 m behind at speed).
- **Blue flags in the race:** a lapping car less than 1.5 s behind keeps the blue flag shown even if it is briefly
  slower (braking); the lapped car lifts to 15 km/h under the lapping car on the straight, and its yield is not ended
  by the maximum duration while the lapping car is still right behind. The car lapping another one never gives it
  the corner.
- **Avoidance:** the swerve and the slowdown match how much the stopped car really overlaps the AI path; a car
  stopped beside the line (verge, corner) no longer makes the AI swerve or lift hard in a fast corner.
- **First lap:** extra caution capped lower (1.6 times the usual, was 2) and no extra caution below 70 % of the
  learned pace (was 60 %), so the back of the field flows through the first corners.
- **Damage pit stops:** bodywork threshold 150 (was 80): light touches no longer call a car in.

#### Big grids: fewer sanctions, fairer judging
- Under a Virtual Safety Car, Safety Car or FCY, an AI that passes another car is first told to give the place back; it is
  sanctioned only if it keeps the place beyond the give-back time. Before, every small reshuffle of a dense queue gave an
  immediate sanction.
- In a local yellow zone, a pass made on the careful first lap, or on a car that is avoiding or braking hard (under 70 % of
  the passer's speed), is also a place to give back first.
- Contacts: a nudge without loss of control (under 8 km/h of speed difference), or a first-lap contact under 30 km/h, is
  nobody's fault; a contact that sends the other car off is still judged.
- Track limits for the AI: an exit with another car right beside or just ahead or behind (pushed wide), or on the careful
  first lap, is excused; it still helps detect places where the AI line itself runs wide.

#### Journal
- A line when a yellow zone opens (car, place, single or double), when it turns double and when it closes, with
  yellow flags on.
- Internal: an unused field shared with the companion app is no longer reset (the companion app never read it).

#### SetupLab
- When the SetupLab app is installed, a read-only key `AdvancedIA.session` tells it the session, the rules, whether
  your current and last laps were clean (neutralisation, red flag, yellow, delta, penalty), whether DRS is allowed, the
  compound change still owed, the app's frame cost and the mean clean AI lap. Nothing is shown, no setting, nothing changes
  for the AI or for SpotterEnginer.

#### Review fixes
- Danger zones: an AI capped in a danger zone no longer learns its pace there (the learnt pace, the fleet median and the saved pace map no longer drift down lap after lap); never in hotlap or on a qualifying flying lap; on a track day the traffic cap no longer inherits the zone cap.
- Avoidance by overlap: the share is fixed when the avoidance starts and never decreases, so the AI clears the obstacle completely and no longer hesitates between the gap and its line.
- Corner priority: a car being lapped by the player is still given the corner when its nose is ahead (the player is not driven by the app); an AI being lapped gives the corner to the car lapping it even with its nose ahead (blue flag: it lifts and keeps its line).
- Red flag on carnage: only cars still down when the verdict falls (stopped or immobilised in an incident) count; spins that drive away do not.
- Crashed AI restart: attempts are counted per incident (a car that moves 15 m and stops again does not get three new attempts); on the track with traffic that never clears, it is towed after the usual delay.
- Attack push: never on a wet track nor while giving up an attempt; no extra level under braking.
- Corner-exit arming only on a real exit (curvature decreasing), never in the middle of a fast corner; in a race, an invitation in a corner starts in the armed state.
- Late pull-out from the wake and eager arming: between AI only, never behind the player.
- Blue flag hold: only for a blue flag already shown, and never against the « nuanced lapped cars » option.
- Formation lap: only a delayed car (spin or stop during the lap) loses its place; a car simply passed keeps its starting place, and the one that passed it goes back to its own.
- Grid: when the lights come on before the player has reached his place, reaching it at speed before the lights go out is a jump start, as from standstill.
- Race: an overtaking attempt now ends after 30 s without getting alongside (the pair is then put on hold), so a hopeless attempt does not block the attacker for ever.

## Beta 1.62 — November 2026

Built from test sessions and from rules
set for each kind of session (practice, qualifying, race, track day). Everything below is for everyone unless it
says otherwise; one new choice for an existing setting, no new setting.

### Passing in races
- A pair put on hold after repeated failed attempts is no longer reopened when the target yields to a faster class
  deduced from lap pace (track day with several classes): only a real blue flag (lapping) or a flying lap reopens it.
  The 1.54 attempt loop (the target speeding up each time it is attacked) could come back otherwise.
- An attacking AI whose target is already at least 1.2 m aside drives with normal caution on the straight (the rules
  for following a car were applied to it as if the target were still in its lane, hence the long hesitations); in
  braking zones and corners it is careful again, and the front radar is unchanged.
- « Target faster »: in a race, judged only on a straight outside braking zones, and only when the time gap has grown
  by 0.3 s (before: 0.1 s, also in corners, so an attack started under braking died at the corner exit).
- A car further ahead that is at most about 5 km/h slower than the attacker no longer closes its side; in a race, the corridor is not
  judged in corners or braking zones while the attack is being prepared.
- In a race an AI pulls out only if the straight left before the next known braking point gives it time to get
  alongside at its current closing speed, or if it is already in the slipstream within 8 m.
- No AI blue flag before the race start (lap counts from qualifying were read on the grid).

### Rules for each kind of session
- **Straight lines:** every « straight / not in a fast corner » rule now also looks at the lateral acceleration, so a
  fast sweeper (0.7 g at 250 km/h) is no longer taken for a straight.
- **Track day:** the slower car keeps its line and lifts on the straight; the faster one moves aside and passes (new
  « Keep line » choice of the yield side, used by the Track day preset; Nordschleife Touristenfahrten keeps « keep
  right, pass left », the right still allowed when the left is taken). Passes and invitations on straights only. A car
  that cannot pass keeps about a second behind instead of sitting on the bumper, with a wider margin when it passes.
  Progressive warm-up lap after leaving the pits, and a cool-down pace once the car is called to the pits. After an
  off, an AI waits up to 30 s for a clear track behind before rejoining.
- **Practice and qualifying:** a car that yields lifts only on a straight outside braking, never in a corner (it keeps
  its speed there and only moves aside). In qualifying, with a car on a flying lap within 2 s, the yield starts at once
  and the offset is kept through the corner. The side used for a car on a flying lap is the yield side you set. In a
  long practice run, an AI eases a car past only if it is clearly faster per lap (1.5 %). In qualifying, in the last 600 m of the
  lap, two cars on an out-lap do not pass each other (never against a car cooling down, slow or damaged). Lapses never start in a corner, under braking, within 3 s of
  a known braking point, nor with a car on a flying lap or a clearly faster car within 6 s behind. A damaged or very
  slow car moves off the line for the car coming (now outside the race too).
- **Qualifying:** a flying lap spoilt by track limits or a yellow flag is not counted; the AI goes for another flying
  lap instead of its cool-down (with real runs: always redone, at most twice per run). Its time stays in AC's
  classification. On the out-lap, an AI keeps at least 2 s to the car ahead by easing off early in the lap, never in
  the last part of the lap and never with a car on a flying lap coming; the out-lap slowdown stays bounded.
- **Race:** an AI that ignores three blue flags in a row (a car a lap ahead stays stuck behind it) gets a time penalty,
  under « Collisions and blue flags: AI sanctions ». In the pit lane, an AI stopped in its box waits for a car already
  coming down the fast lane (at most 8 s).

### Formation lap and grid
- Grid after a formation lap or a red flag (cars could stop short of the real grid, some sent back to
  the pits by AC, lights on a half-empty grid): the track's grid is now used when it lies after the line, and a slot a
  little outside the AI line is brought in instead of rejecting the whole grid; the log says why a grid is refused. The
  lights come on at most 12 s after the first AI is held (a car kept still too long is sent to its pit by AC); a
  latecomer keeps driving to its slot during the lights; a car AC sends to the pits is logged, never counted as in
  place, and starts from the pit lane.
- With Realistic starts: the AI weave edge to edge on the straights, never with a car alongside or close by, never
  near a car that brakes ahead, never with a wheel off, and not in the last 800 m before the grid; short hard brake
  applications on the straights to warm the brakes, never with a car close behind; a short burst of throttle just
  before the slot, always slow enough to stop in it.
- When the queue strings out (more than ten car lengths), the leader slows down until it regroups.

### Presets
- « Realistic race » now uses the passing aid, rear awareness, AI sanctions, realistic starts, dynamic personalities,
  finer inputs, wear-based pace and smart strategy, plus live weather, the pit stop for damage and varied starting
  strategies. The standing start stays the default, and your own contact penalties are never imposed.
- The other built-in presets now use the new options that make sense in their session: finer inputs, dynamic
  personalities, wear-based pace, rear awareness and live weather everywhere; the pit stop for damage and real
  practice and qualifying runs in « Free practice » and « Flying-lap qualifying ». Dynamic personalities stay frozen
  during a qualifying flying lap. Not imposed anywhere: track memory, the formation lap or rolling start, the passing
  aid outside the race, and your own contact penalties. On a track day, the pit stop for damage and the nuanced
  class behaviour are left out: they have no effect there.
- « Multi-class endurance » adds the nuanced lapped-car and class behaviour; on a track day it no longer applies the
  Nordschleife keep-right rule on every track.
- The progressive warm-up lap is on in both track-day presets. Defence is shown in the Race profile only (it has no
  effect elsewhere).

### Frame cost and diagnostics
- With a big grid, the cars' metadata (model, driver name, size, livery, tyre wear) is read again once a second in
  slices of 8 cars per frame, instead of every car in the same frame; the first read and a session change still read
  every car at once.
- The journal gives, once a minute, the mean cost of each stage of the frame (reading, engine, files, commands,
  update, CSP options, bridge, windows), and a « slow frame » line (above 40 ms, at most 20 per launch) with the cost
  of each stage, to locate in-game peaks.
- HOME: the warning about AC's own track-limit penalties no longer breaks the window (its link had no label).

### Whole-app review
- Minute summary: the « rear awareness » count showed another counter (refused starts, side occupied); overtakes ended by corner priority or by holding too long now count as cancelled, so tried = succeeded + cancelled; the rear governor's detail, side changes, nuance holds and the player's blue flags are published too.
- DIAGNOSTICS: labels for the reasons « line held », « corner priority given », « no progress », « attempt too long » and « follower lost ».
- Settings shown where they had no effect are hidden: race start and careful first lap outside the race, spacing outside the track day, ordinary yielding and pressure in the race.
- Track day preset: no lane bias (the slower car keeps its line); preset descriptions updated.
- Overtaking side « Opposite » with an automatic or « keep line » yield side now follows the automatic rule instead of always passing on the left; an automatic yield side outside the race no longer forces the pass to the left.
- Texts: singular forms (1 AI car driven, 1 item, 1 more car), « immediate penalty », « You overtook under a flag », race start labels without a Safety Car, the Start and Global options descriptions, contact warnings in practice and qualifying, the English log (« i.e. », « attacks awaited », early weather stops).
- README: defending is race only, presets also tick Sanctions, AI strategy and Track light panels, the F1 stop window is 20–95 %, where the updater writes, no more FLAGS window.
- Dead constants and exports removed.
- With an automatic overtaking side and an automatic yield side outside the race (the 1.59–1.61 Track day preset), the attacker now follows the automatic rule (side with room, away from the yielding car) instead of preferring the left; the slipstream break follows the same rule.

### Last fixes
- Blue flags between AI: no time counts towards an ignored blue flag while the lapped car cannot yield anyway (braking, a car alongside, a lapse imposed by the app, returning to its line, start phase, avoiding an obstacle, already yielding); the log gives one line per episode, at the flag that brings the penalty (up to 33 lines a minute with 60 AI before).
- Grid after a formation lap or a standing restart: once every AI is in place (or the bounded wait is over), the player then has 25 s to reach their slot, after which the lights start; before, the AI could sit still up to 120 s. The log line gives the real waiting time.
- Pit-lane priority: a car being serviced is not held and spends no waiting time; the hold starts when it moves off its box.
- Minute summary: nuance holds and side changes towards the room are counted once per car and target (they were counted every frame); overtakes ended any other way (yield, obstacle, contact, guard) are counted as « other », so tried = succeeded + cancelled within the minute.
- Calibration of the lateral sign no longer runs outside the race just because defending is ticked (it has no effect there).
- Internal: room left under LuaJIT's limits (60 upvalues in the director's main step, 200 locals in the window module), with a test that warns before the next change reaches them.
- Documentation: the README no longer describes how the window looks (fonts, colours, rendering); it keeps only what
  each part of the window is for.

### Tuning from test sessions
- **Slipstream seeking** (race, practice and qualifying, not track day; with the existing **Slipstream** option): on a
  long straight, an AI that follows a car (AI or player) sitting at least 1 m off its lane within about 2 s moves in
  behind it to use the tow, stays there, and pulls out late, just in time to get alongside before the next known
  braking point; it goes back to its line before the corner if it does not pass. Never towards an occupied side, under
  a flag or a neutralisation, at the start or during the careful first lap, while yielding, braking or alongside a
  car, behind a car that yields or is in trouble, nor when closing too fast. In qualifying, only on a flying lap and
  never with a car on a flying lap just behind. One journal line per episode, and a count in the minute summary.
- Frank passes: an attacker aside of its target keeps its normal caution in fast curves (the braking rule is
  unchanged) and gets no dirty-air penalty; the car being passed lifts to about 30 km/h under the attacker's speed; a
  car already at least 2 m aside frees the other side at once, and in a race the attacker pulls out to it straight away.
- Tracks whose width includes kerbs and walls (street circuits): a yielding car keeps its bodywork 1.2 m from the real
  edge of the wide side.
- Start: a car behind a missed launch lifts; the front radar brakes from 1.2 s to contact.
- Frame cost: each car's values are read once per frame, lights and horn only for the player, the lateral side only
  while it is being measured; the app-window list is read every 30 s; DIAGNOSTICS refreshes 5 times a second; the
  launch frame no longer counts as the slowest frame; a new « detailed cost » journal line.

### Verification
- 1189 unit checks, 175 integration cases, every setting effective, English journal coverage complete, reference
  journals compared with Beta 1.59.1 (every difference explained), 2661 / 2661 mutations detected.
- 8-hour soak: 0 errors, 0 rule errors; mean 0.48 ms.
- Package accepted by the updater from Beta 1.59.1, 1.59 and 1.58, and offered as the newer version.
- Engine cost against Beta 1.59.1 (offline bench, game closed, medians of 5 alternating runs). This bench replaces
  the game's car reading with a stub, so it does not show the reading savings of this version; in game, the reading
  of the cars now costs about a third less per car than before the last fixes:

  | | Beta 1.59.1 | Beta 1.62 |
  |---|---|---|
  | 9 AI | 0.077 ms | 0.084 ms |
  | 30 AI | 0.357 ms | 0.474 ms (+33 %) |
  | 60 AI | 0.922 ms | 1.306 ms (+42 %) |
  | Long track, mean | 0.390 ms | 0.747 ms |
  | Long track, P99 | 0.735 ms | 1.304 ms |

  The engine does more per car (slipstream seeking, session rules, presets with more options); the cost still grows
  with the number of AI, so fewer AI is what helps most on a heavy grid.

## Beta 1.61 — November 2026

Five new features, each behind its own switch, all off by default: with the switches off the app behaves exactly as
Beta 1.60 (reference journals byte-identical).

### Track zones: one model per track, learnt and kept (off by default)

- Caution zones, braking points, attack zones and alternative lines join the no-manoeuvre zones in one per-track file
  (`Documents\Assetto Corsa\AdvancedIA\tracks`) that you can save from DIAGNOSTICS. Nothing changes without a file.
- With **Track memory** on (Global options, off by default), the app learns braking points, attack zones and
  difficult spots and keeps them for the next sessions: a learnt zone acts once two sessions confirmed it and is
  forgotten after ten sessions without confirmation. **Forget this track** clears what was learnt.

### Track memory: pace kept from one session to the next (off by default)

- **SETTINGS › Global options › Track memory**: the pace the AI learn on a track is kept per car model, with the
  pit-stop loss, and used from the first lap of the next session there. Classes, free pace and flag speeds no longer
  start from nothing. What the AI learn in the session always wins; wet and online sessions are neither kept nor used.
- One file per track and layout in `Documents\Assetto Corsa\AdvancedIA\pace`, checked on every load, never executed.

### Lapped cars and classes with nuance (off by default)

- **Nuanced lapped cars (Blue flags):** blue flags between AI start when the lapping car is really arriving, never
  just before a braking point, and cost less when it is much faster; fighting backmarkers call a truce; a faster
  lapped car may un-lap itself without being defended against.
- **Nuanced classes:** the slower class holds its line once the faster car has chosen a side; the faster class does
  not dive at a braking point and gives an amateur more room; a group of the faster class passes as one.
- **Your blue flag** in two stages (advise, then order), also for a faster class on your lap, never in the 30 seconds
  after a start or restart. New side key `AdvancedIA.traffic` for companion apps.

### Realistic starts and restarts (off by default)

- **Realistic starts** (section Start, Race profile): each AI gets its own reaction time, and a few cars (three at
  most) make a poor getaway, more often in the rain. No car is ever left standing on the grid.
- With a formation lap, the grid leaves row by row, the leader keeps a slow pace out of the grid and before the line,
  and the AI weave on the straights to warm their tyres, also behind the Safety Car.
- In a rolling start the pack forms two files and the pole car chooses its moment between 300 m and 100 m before the
  line. Still no overtaking before the line. The rolling start is still never chosen for you.
- On the app's own grid, jump starts come in three grades: a small movement gives a warning, a jump start the usual
  penalty, a flagrant one a doubled penalty. Five seconds after lights out, a car that gained no place is judged one
  grade lower. An AI can jump the start, rarely, and only when the jump-start sanction is on.

### Live weather (off by default)

- **Live weather** (Weather › Rain): progressive pace that depends on the tyres fitted, a rain skill per driver, a
  crossover point per driver, early stops and gambles for bold drivers, tyre choice on the projected water, spread
  weather stops (three cars called at a time), no reversal within four minutes of a weather stop. Uses CSP's forecast
  when the weather controller provides it, the observed trend otherwise.
- Companion apps: new side key `AdvancedIA.weather` (trend, expected crossover, forecast, what the field is fitting).

### For everyone

- In the pit lane, the journal line for the tyres adapted to the weather is written once per pit-lane pass and target
  compound (the tyre order itself is still given while the car is in its box, as AC only fits it when the car leaves).
- A per-track zone file or pace file that cannot be read is set aside as `<key>.refused.ini` (never overwritten or
  deleted), so zones written by hand are never lost. SAVE and Forget this track write nothing when there is nothing
  to write.
- Jump starts (realistic starts): a car that started from pole and is still first has given nothing back, so it is
  not judged one grade lower; « flagrant » is measured from the real launch (above 3 km/h), not from the first creep.
- Passing: with no braking point known ahead, a pass is not started on the side that opens 2 s later (the straight
  cannot be judged); a failed pass against a lapped car in the race waits a short fixed 10 s before the next try.
- SpotterEnginer: during a blue flag the traffic key is rewritten every second (stamp advancing) and a change of
  stage, kind or car is published at once; when a switch is turned off, a final « none » record is written once.
- CSP's weather forecast is read only while Live weather is on; a failed read is tried again a minute later instead
  of being given up for the whole launch. With Live weather on, a car called in for a weather stop that does not
  enter the pit lane within 3 minutes gives its place in the wave to the next car.
- DIAGNOSTICS: the zone buttons are laid out on their own rows again (Export full width, as before).
- Frame cost, measured with the game closed on the offline bench (final release chain, 5 alternating passes,
  medians), Beta 1.59.1 against Beta 1.61: 0.081 / 0.071 ms with 9 AI, 0.369 / 0.353 ms with 30 AI, 0.962 / 1.218 ms
  with 60 AI (+27 %). Long-track bench: 0.392 / 0.622 ms mean (+59 %), P99 0.802 / 1.152 ms. Beta 1.61 does more work
  per car than 1.59.1 (rear awareness, lateral room, frank passes, refused-start reasons). The promise of Beta 1.60 to
  come back to the 1.59 cost is met with 9 and 30 AI, and not met with 60 AI nor on the long track.

### Verification

Beta 1.60 and Beta 1.61 were verified together on the final tree, against the published Beta 1.59.1.
- lint 66 files, 0 errors; test_pdr 1,120 checks, 0 failures; integration 174 cases, all pass; settings gate 244
  settings, 0 pending, 0 dead; English journal coverage 11,031 lines, 0 problems; parameter audit 244 + 52.
- Mutations: the full campaign found 2,549 / 2,550 detected; the one left (`160y`, side that closes again) was a test
  that no longer reached its case after the final review; the test was fixed (tests only) and its group re-run:
  3 / 3 detected.
- Reference journals compared counter by counter with Beta 1.59.1: every difference comes from the 1.60 changes for
  everyone or from new counters; no scene has an error.
- 8-hour soak (40 AI): 0 errors, 0 rule errors, 0.31 ms mean on the 30-AI benchmark, 1.45 ms peak; the strict memory,
  peak and mean criteria stay open, as for Beta 1.59.1. Bench figures above.
- Package accepted by the updater of Beta 1.59.1, 1.59 and 1.58 and by the public clone; the companion bridge layout is
  unchanged (byte-identical to SpotterEnginer's).
- An independent review of every 1.60 lot and of Beta 1.61; every finding fixed with a test.

## Beta 1.60 — November 2026

### For everyone: no brake-check with a car close behind, wrong-way judged on the car's orientation

- **No brake-checking.** With a car close behind, every slowing the app adds to an AI is bounded and ramped: the radar
  lifts before it brakes (brake at most 0.12, on a straight), speed caps come down at 6 km/h per second, level and
  caution are ramped, and no loss of focus or brake lock-up starts. A real obstacle ahead still gets the full brake.
  Flags, the Safety Car, the pit lane, the start and the first lap keep their own rules. In the logs of 10 November,
  7 of 12 rear-end contacts of a race and 6 of 12 of a track day followed such a slowing.
- **Cars that yield now really leave the line.** The lateral offset was bounded, on both sides, by the narrow side of
  the track, so wherever the racing line runs along an edge (corner exits, approaches) a yield or a pass moved the car
  by about half a metre only: cars lifted but stayed on the line (Silverstone qualifying of 11 November). Towards the
  wide side the bound is now the real room on that side: at most 4 m off the line, never closer to the edge than half
  a car plus 0.5 m, and it closes two seconds before the line crosses the track. Towards the narrow side nothing
  changes. Synthetic scenes use a symmetric track, so the reference journals do not move; the proof is in the log.
- **Log:** one line at the end of each yield, `cession finie: … (decalage voulu, atteint X soit N m vers la
  droite|gauche, piste alors … ; borne la plus basse …)`, and the same at the end of each overtake line: the largest
  offset reached, in metres, its side and the track widths at that moment, and apart the lowest bound met.
- **The side with room** (second review of the first in-game build): a yield goes to the other side when the set
  side has less than 1 m of room and the other has room; a pass goes to the side that has room, judged on the side
  really taken; a yielding car that cannot move aside does not lift. The wide-side room is for manoeuvres only, not
  for free driving. A side reported wider than 6 m counts for 6 m.
- **No brake-checking, refined:** the governor is judged on the radar's own target: never softened for a closing
  speed of 60 km/h or more, a car in an incident or abnormally slow, or under 0.8 s from contact; not while a
  standing grid forms nor under the pit-exit guard; it never raises a failure's throttle ceiling.
- **Overtaking outside the race** (Monza, Silverstone and Monaco practice of 11 November):
  - the 180 s wait after two failed attempts on the same car is lifted when that car is caught again at 25 km/h or
    more (log: `depassement rejuge`), and a « target faster » ending after a real gain no longer counts towards it;
  - a slower car no longer refuses to yield to a follower whose overall pace is at least 1 % better;
  - no attempt starts where the track leaves less than 1.2 m of room (Monaco: 18 attempts, 1 pass).
- A car reversing away from a wall is no longer reported as driving the wrong way (yellow flags, the AI black flag for
  wrong way, and the `wrong` field read by SpotterEnginer): the wrong way is judged on the car travelling nose first
  against the track direction.
- Front radar: the lateral tracking added in 1.59 no longer runs in the race, where it was never used. A stopped car
  that does not move is no longer measured again at every frame.
- Minute summary: new parts, written only when they happen (slowings softened, rear awareness, committed passes,
  passes judged again, attempts without room, cars in trouble under a flag).
- **Mandatory pit stop spread over the window again** (race at the Red Bull Ring of 11 November: 9 of 14 mandatory
  stops on laps 13 and 14 of 15). With the individual strategy on, the mandatory stop waited for the strategist's
  planned stop, and every car of the same model had the same planned lap, near the end, for fuel alone. A stop
  planned for fuel only no longer pulls the mandatory stop when the app refuels at that stop: each car stops at its
  own place in the window, as designed in 1.51. A stop planned for the tyres still does.
- Strategy log and overlay: a plan without a stop now reads `plan 0 arret(s), aucun arret prevu` (it printed « lap -1 »).
- **A car in trouble may be passed under a yellow flag or a neutralisation** (race at Baku of 11 November: five AI
  sanctioned for passing a damaged car that was still above 25 km/h). A car that was already a slow obstacle before
  the flag, or that has run for 3 s under half the pace it could hold there with nobody ahead holding it up, may be
  passed by the AI and by you without a sanction, and the queue does not form behind it (log: `voiture en
  difficulte: …, depassement permis sous drapeau`). Never under a red flag, on a relaunch or formation lap, in a slow
  corner, or when the car's usual pace there is unknown.
- **Neutralisation queue:** a car overlapping the car ahead by more than 1 m lost it as its queue target and went back
  to the catch-up speed (this is how the leader passed the Safety Car at Baku). The car ahead stays the target until
  it is entirely passed, and a car alongside it is limited to 10 km/h under its speed.
- **Corner-entry priority:** never under a yellow flag, a neutralisation or a red flag, and never towards a car that
  is already giving way to this one (two cars gave way to each other in turn).
- The fixes of Beta 1.59.1 (below) are included.

### Rear awareness and passing aid (slice A, off by default)

- **Rear awareness** (SETTINGS › Lateral movement). An AI never moves towards the side where a faster car will be
  alongside within 1 to 2 seconds. Outside the race it yields sooner to a much faster car, or keeps its line when it
  is too late to move. In the race it defends in one early move, never once the attacker has pulled out.
- **Passing aid** (SETTINGS › Overtaking; idea from Artood2s). Once an attacker is alongside or about to be, with
  room, the defender holds its line. Between two AI the attacker also gets a small, short level bonus, and its
  attempt is not ended by « no progress » for 6 s. Corner-entry priority still decides at the corner. When you are
  the attacker, the AI holds its line for you in the same way.

### Collision blame (slice B, off by default)

- **Collisions: blame and AI sanctions** (SETTINGS › Sanctions). In a corner the car whose nose is behind is at fault;
  on a straight, the car that hits from behind, or the car that moves across. When it is not clear (start, a car
  already stopped or spun, a pile-up, a light rub, noses level), it is a racing incident and nobody is penalised. An AI
  at fault gets warnings, then a time penalty on the corrected classification, or a drive-through when the other car is
  out. Practice and qualifying: warnings only.
- **Collisions: you are judged too** (race only). The same rules for you: two warnings on the overlay, then the penalty
  you chose for your track limits (the setting is now called « Your race penalty (track limits, contacts) »). Never a
  black flag, nothing else is done to your car, and AC's own classification is never changed.
- Race report (CSV, optional): one more column at the end, `contacts`.
- Bridge for companion apps: `penaltyReason='contact'` and the announcement `playerContact`. Layout unchanged.
- After the independent review: the lateral position used to judge a change of line is now read for every car on the
  track, you included, while a collision switch is on (it was only measured for AI during the race start, so that
  rule never applied in game). Until it is known for both cars, a nose-to-tail contact on a straight is a racing
  incident. A « corner » is judged from the track (rotation or lateral acceleration); braking alone counts only side
  by side, and never inside a local yellow zone. A car hit from behind while abnormally slow puts nobody at fault. The
  start protection also runs after a rolling start.

### For everyone: Safety Car at its own pace, never passed, field bunched up (11 November race at Baku)

From the driver's race at Baku (22 cars, F1 rules): the Safety Car stayed 40 s in its box, ran at a fixed 120 km/h, the
leader passed it before it came in without a line in the log, it came in after 60 s with the field split in two, and
after the green the cars far from the line spent up to a whole lap without overtaking or blue flags (the leader stuck
behind a lapped car).

- **Free pace.** The setting « Safety Car speed (km/h) » is removed. In front of the queue the Safety Car drives as
  fast as its AI does; it is only held to the pace of the car right behind it slowed by 25% (so it never drives away
  from a field of slower cars). It still runs at 80 km/h until the first car is within 120 m. Cars not yet in the queue
  catch up at their own pace slowed by 10% (unknown pace: 160 km/h as before).
- **Never passed.** A car behind the Safety Car or alongside it is held at its speed, whatever its lane (the queue rule
  let a car go as soon as it overlapped the car ahead by more than 1 m). The pass is watched on the track position, not
  on the cars' headings (in a tight corner the pass was not seen at all): log « voiture de securite: doublee par X a
  N m, place a rendre », the AI is sanctioned like any pass under neutralisation and gives the place back (at most
  60 s). A car ahead of it without having passed it is noted once (« X roule devant elle »).
- **Field bunched up before it comes in.** « In this lap » waits until every car on track is within 150 m of the car
  ahead, for at most one more lap at 120 km/h (logged when the wait runs out).
- **Green.** « No overtaking until the line » now applies to the queue behind the Safety Car only; a car elsewhere on
  the track races at once (blue flags included).
- **Out of its box.** Still standing in its box 10 s after its release, it is placed on the track at once (40 s
  before). AC's AI has never driven it out by itself in any recorded deployment.
- Tests: `tests/review160s.lua` (8 tests).

### Finer driving and dynamic personalities (slice C, off by default)

- **Finer driving** (SETTINGS › Human factor): progressive throttle out of corners, depending on the driver's style,
  the rain and the tyres; a short coast after heavy braking for amateurs; a small « at the limit » traction mistake for
  a car that slides at the exit. It uses the existing throttle ceiling and native mistakes: no new CSP function.
- **Dynamic personalities** (SETTINGS › Human factor): stress, fatigue and race phase now move each AI's aggression,
  caution, level, focus and mistake risk, within fixed bounds. Frozen at the start, in the careful first lap and under
  flags.
- Detailed log: one read-only line per car model with the values of its `ai.ini` (research for a later version;
  nothing is written).

### Wear, compound and fuel on pace; advanced strategy (slice D, off by default)

- **Pace from tyre wear, compound and fuel load** (SETTINGS › Weather; idea from Artood2s). Worn tyres cost pace, a
  little at first and a lot at the end of their life; a softer compound and a lighter tank push a little harder;
  overheated tyres cost a little. On worn tyres the AI brakes with more margin. Needs the tyre wear to be verified in
  the session, as for the pit strategy.
- **Advanced strategy** (SETTINGS › AI strategy, race). The app learns the time lost in the pit lane from the stops it
  sees. An AI due to stop avoids rejoining behind slower cars, takes a cheap stop under the Safety Car, or stays out
  for track position if it is a risk-taker. Undercut and overcut are judged on time gaps.
- Bridge contract agreed with SpotterEnginer 1.3.4: `standing` reads `form` (then `roll`) from the very frame the
  formation lap's neutralisation starts until the frame it ends (an aborted formation lap stays `form` under its
  FCY); the `formation` announcement carries 0 when a standing start follows and 1 for a rolling start; its advice key
  is `v=1;mode=undercut|overcut|cover|none;rival=…;gain=…;lap=…;stamp=…`. With an older SpotterEnginer installed and
  a « Race start » other than Standing, HOME shows a warning.
- SpotterEnginer: its undercut / overcut advice (`SpotterEnginer.strategy`) is shown after your pit-stop reminder and
  logged; the AI never use it. AdvancedIA publishes its learnt pit loss for it (`AdvancedIA.strategy`).

### Formation lap and rolling start (slice E, off by default)

- **Formation lap and rolling start**: new « Race start » choice in SETTINGS › Start (Standing / Formation, standing /
  Formation, rolling). Standing stays the default everywhere. The formation lap runs in single file in grid order; it
  ends on the grid with the app's lights, or with a rolling start (green near the line, no overtaking before the line,
  careful first corner). It reuses the red-flag restart machinery of Beta 1.34 to 1.50. AC counts the formation lap as
  lap 1: add one lap to the race. Ideas from Artood2s.
- A better getaway than the car beside you in the first 8 s after AC's lights is not counted as an overtake to give
  back. Tyre wear is not learnt and no opportunistic stop is decided on the formation lap.
- After the independent review: the formation lap and the green flag of a rolling start are always announced, even
  with flag messages off; no formation lap without an AI on the track; no opportunistic stop on a red-flag relaunch
  lap; a mandatory stop that is due is never delayed for traffic at the pit exit.
- Bridge for companion apps: `standing` can now be `form` (formation lap) or `roll` (rolling start called);
  announcements `formation`, `rollStart`, `rollGreen`. Layout unchanged.

### For everyone: frank passes on a granted yield, slower warm-up laps, real level in driver names (lot 3, the driver's sessions of 11 November)

The driver: « the AI do move aside, but the car behind hesitates, they reach the next corner and it starts again ». In his Nürburgring GP session one yield in fourteen ended with the follower past: followers sat 4 to 5 m behind for 25 s with 6 m of lateral separation.

- **Why the pair settled (proven in the code).**
  - The yielding car's speed cap was 15 km/h under the highest speed its follower reached during the yield. Anywhere but at the fastest point of the track that cap stayed above the speed of both cars, so nothing happened; in corners only its level (6 to 8% lower) acted.
  - The yielding car and its follower each chose « the side with room » on their own, sometimes the same side.
- **Frank pass.** When the car ahead yields to an AI and has really left the line (1 m of offset, or 0.4 m of lateral clearance when the track widths are unknown):
  - the attempt starts at once, with no confirmation delay, on the side opposite to the one the yielding car took, whatever room that side has (the line itself is free);
  - the attacker gets a small bounded level gain (2% for 8 s) and its caution and aggression are at least at their base; every safety caution (radar, first lap, flags, braking, corners) still applies afterwards;
  - the yielding car lifts frankly while the committed attacker is alongside or within 20 m: 30 km/h under its own usual pace at that place and under the attacker, at the usual ramp (6 km/h per second), and 6% of level less elsewhere; never with another car within 25 m behind it in its own lane, never a car that is already slow;
  - the yield lasts up to 15 s longer while the attacker is there.
  - Outside the race, and in the race for priority yields (blue flag, faster class). Journal: `passage franc: <name> -> <name> (N m, cible ecartee)`; minute summary `passages francs N, levers de pied francs N`.
- **Opposite sides.** The attacker of a yielding car always takes the side opposite to the yield, at the start of the attempt and when the car ahead starts yielding during it: the yielding car goes where it has room, and the line it frees is the attacker's.
- **Tracking line.** During a pass on a granted yield, every 2 s with the target within 30 m: `suivi du depassement: … | ecart, lateral | lui : km/h, niveau, prudence, limite, gaz, frein | cible : km/h, niveau, limite, gaz`. It shows which cap holds the attacker back in a real session.
- **Warm-up and cool-down laps** (practice and qualifying, flying-lap priority on): the out-lap is driven at a level 12% lower (on top of the tyre warm-up setting), the cool-down lap 18% lower (12% before). A car that is not on a flying lap sees a flying car 6 s behind it (3 s before) and is off the line before it arrives. Journal: `tour de chauffe: <name> (niveau -12 %)`, `tours de la cession: <name> (<lap>), suiveur <name> (<lap>)`.
- **Driver names.** Content Manager writes the entry list's level and aggression at the end of each AI driver name (`G. Tsaknis (100%, 100%)`, sometimes cut by AC: `P. Müller (100%`). The app applies its own values, so that suffix was false. It is removed and replaced by the level and aggression the app applies (`G. Tsaknis (98%, 39%)`, the NIV. and AGR. columns of the AI table), refreshed at most once a second; the player and a car the app does not drive show the name alone; a name without the suffix is untouched. The CSV race report shows the name alone. The bridge never published driver names: nothing changes for SpotterEnginer.

### For everyone: passes that are not given up too early, frame cost, review of lot 3 (lot 4, the driver's sessions of 11 November)

- **« Target faster » judged on the time gap.** An attempt used to end as soon as the car ahead was faster for 3 s, which is always true when both cars accelerate out of a corner (51 of 115 attempts at the Nürburgring GP, 27 of 76 in the Red Bull Ring race). It now ends only when the time gap has really grown by 0.1 s from its smallest value in the attempt.
- **Race: suspended pairs judged again.** After two failures a pair is suspended for 180 s; in the race too it is now judged again once, 20 s at least after the failure, when the car ahead is caught again at +25 km/h or more. A failure that follows a real gain is no longer counted towards the suspension in the race either.
- **Frank lift in corners (outside the race).** The log of lot 3 showed the attacker with no limit from the app, but level with the yielding car through the corners (it is off the racing line). The yielding car now also lifts in corners, from 50 km/h, with a gentler ramp (4 km/h per second); never with another car close behind it, never in the race.
- **Frame cost.** Two small functions were created inside the director's per-car step on every call; one of them captured its variables, which kept LuaJIT from compiling the car loop. They are now ordinary functions: same results, about a third less time per frame on the bench at 30 AI.
- **Review of lot 3.**
  - Two AI side by side under a neutralisation no longer slow each other down (only the car whose centre is behind queues).
  - A frank pass needs a real gap: the yielding car's offset plus the attacker's room on the other side. Without it, the ordinary rules apply.
  - A car never changes its yield side towards a follower already offset on that side; an attacker changes side mid-attempt only once the yielding car has really moved, and within the anti-weaving limit.
  - A long frame is no longer taken for a teleport (flying cars were sent back to a warm-up lap); a car already on the track when the app is reloaded gets no warm-up level drop.
  - A Safety Car that has stopped, spun or left the track can be passed without a sanction.
  - Driver names: the suffix is replaced only when it follows a space, and shows the level really written (warm-up laps included). SpotterEnginer's version is read even with a byte-order mark in its manifest.

### For everyone: race traffic, blue flags between AI, pass starts on narrow tracks, Safety Car review (lot 5, the driver's races of 11 November)

- **Pass starts on narrow, twisty tracks.** On a track where the racing line crosses from one edge to the other within two seconds, no side had the 1.2 m of room the rule asked for and almost no attempt started (race at Zandvoort: 18 attempts in 17 minutes, about 45 starts refused for room). An attempt may now start on the side that opens ahead, when the straight leaves time to get alongside before the next braking point. The lateral bound that keeps the wheels on the track is unchanged.
- **Why an AI does not try.** The minute summary counts the pass starts refused, by reason, once per target: no room, straight too short, pair suspended, first lap, zone, flag, start, corner or braking, direction budget, side occupied, corridor occupied, not closing enough, not enough advantage.
- **Blue flags between AI.** In a race, a lapped AI that lets another AI through is now logged (`drapeau bleu IA: … laisse passer …`), and so is one that still holds it up after 3 s, with the reason. Both are counted in the minute summary.
- **Lapped cars are not « attacked then given up ».** In a race, a failed attempt on a car being lapped is never counted, so the pair is never suspended.
- **Suspension of a pair in a race:** 180 s at most (it could reach 600 s).
- **A slow car never defends and moves aside.** A car flagged slow (« IA lente à contourner »), in trouble, or under half its own pace never starts a defence. In a race, a car flagged slow moves aside for the car arriving, as under a blue flag (side with room, yield held, frank pass for the follower); one line `IA lente: … s ecarte pour …`.
- **Safety Car (review of lot 3).**
  - Free pace: a finite speed while the pace of the field is unknown (140 km/h), and 120 km/h at most in or near a zone with a car stopped on the track.
  - Slow / free switch with hysteresis (slow beyond 120 m, free under 80 m).
  - Bunching: cars that cannot join the queue (dismissed incident, held, in trouble, off the track, crawling) no longer hold it out; the wait is 180 s at most.
  - When the time limit of a neutralisation is reached with the Safety Car on track, it comes in first; the green is given when it enters the pit lane.
  - A car catching the queue brakes along an envelope from 200 m (it used to start 60 m behind).
  - The player's delta under the Safety Car on track uses the catch-up pace of the AI (10 % under his pace), so he can join the queue.
  - A car that passed the Safety Car is never held under 60 km/h; if the Safety Car is stuck right behind it for 8 s, the place is left.
  - Called, then the neutralisation ends before it left: one line (`rappelee avant sa sortie`).
- **Car in trouble:** only the head of a slow train, never each car of the jam in turn.
- **Mandatory stop:** tyre-limited plans are brought forward by 0 to 2 laps depending on the car, so cars of the same model do not all pit on the same lap.
- **Out-lap in practice and qualifying:** no step in the level when flying laps resume after a red flag.
- **Frame cost.** The JIT compiler's trace limits are raised (one more protected call at launch, logged), and the radar's lateral smoothing computes its factor once per car. No effect on decisions.

### Verification

Verified together with Beta 1.61: see its Verification section above.

## Beta 1.59.1 — 11 November 2026

Fixes after bedstyboi's report (practice at Donington: a yellow flag that never left the last sector, a penalty for
passing crashed cars, a black flag in free practice).

- **Cleared off track, really.** The 1.59 rule « a car stopped off track, far from the racing line, is cleared after
  15 s » only worked during a race start: the distance to the racing line was not read at any other time. It is now read
  for every slow or stopped car off the track, in every session. Before, such a car kept its yellow flag until it was
  towed (30 s or more) or for up to 2 minutes.
- **Car wedged on the track.** A car in an incident on the track that keeps twitching without leaving a 15 m circle
  (against a wall, behind a barrier) was never « stopped » long enough to be towed, and kept a double yellow for ever. It
  is now towed to its pit box after 45 s (`IA immobile depannee a son stand (bloquee, …)`).
- **Passing a crashed car under yellow.** A car that has just crashed or just ended its incident can be passed for 30 s
  (10 s before, the yellow hold): it often rejoins slowly while another car's zone is still active. Same rule for the AI.
- **Red flag, « track really blocked ».** The decision of Beta 1.47 placed every stopped car on the racing line except
  during a race start, for the same reason (lateral position not read). The lateral position of every slow or stopped
  car is now read along the track direction (not the car's heading, wrong for a car sideways), in every session: cars
  across the whole width give the red flag, cars parked on one side with room to pass do not.
- **Throttle-cut penalty, explained.** The overlay's explanation line now reads « AC penalty: lift fully off the throttle
  for N s; it then clears by itself » (the penalty is AC's own; the app only requests it and shows AC's countdown).
- **No black flag outside the race.** In practice and qualifying, offences under flags beyond the allowed number keep
  giving the throttle cut; AC's black flag (disqualification) is for the race only. The « next offence disqualifies »
  warning follows the same rule.

Verified by `tests/review159n.lua` (6 checks) and 14 mutations. Journals of the reference scenes unchanged.

## Beta 1.59 — 10 November 2026

A review of Beta 1.58 after the driver's races of 10 November, the fixes asked for in the audit, and an « overlay off »
switch. The new features of this version (each off by default) are described in their own sections.

### Yellow flags and incidents (the driver's 10-lap race: 28 incidents, 13 yellow notices)
- **Spin.** A spin now needs a real loss of speed (25 km/h since the slide began) or a car slower than the obstacle
  speed. A long slide on a kerb or the grass at pace no longer raises a yellow flag.
- **Sliding car as an obstacle.** It must have slid for 0.6 s (`K.spinTime`). A one-frame slip no longer makes the car
  behind swerve.
- **Double yellow.** A car on the track that is stopped, driving the wrong way, or slower than the obstacle speed (never
  counted below 40 km/h). A car still rolling at pace is a single yellow, with the same first-lap fallback speed.
- **Cleared off track.** A car stopped fully off track (four wheels out or beyond the edge), more than 8 m from the
  racing line, is cleared after 15 s (`incident ecarte: arretee hors piste, loin de la trajectoire depuis 15 s`). It stays
  cleared until it moves or has been back on track for 2 s.
- **One notice per group.** A second incident within the zone length of one already announced gives the player no new
  notice or message. Zones, speeds, delta and light panels are unchanged.
- **Difficult spot.** Incidents of three different cars within 100 m in five minutes mark the spot (`point difficile:
  … m`). The AI then drive there with 15% more caution and start no overtake within 100 m. The spot is forgotten after
  10 minutes in a race (30 elsewhere). The start, restarts and the careful first lap never arm one, and at most a quarter
  of the lap is covered.

### First lap
- The caution cap of the careful lap also applies under a yellow flag.
- An AI already slower than 60% of its learnt pace is no longer slowed further.
- The braking-zone caution is ×1.25 (×1.4 before).
- In a corner, in the pack, the radar lift is graded by the time to contact, as on a straight. A real obstacle (closing
  at 60 km/h or more) still gets the full lift.

### Race and AI
- **Last laps.** At most 20% of the race (estimated laps in a timed race), and at least one lap.
- **Mistakes.** At least 60 s between two mistakes in the field (20 s before).
- **Failures.** At least 5 minutes between two failures in the field.
- **General section unticked.** No AI distribution and no staggered pit exits by the app at the session start.
- **Undercut on the mandatory stop.**
  - Since 1.47, an AI whose only remaining stop was the mandatory one requested the undercut and withdrew it in the same frame (« arret retire (plus necessaire) »), so it never happened.
  - Undercut, cover and overcut now really move the mandatory stop, inside the window, within the shared pit-call limit.
  - It also works against the player: an AI that owes its mandatory stop can now really cover or overcut your stop.
  - A car towed to its box no longer counts as a rival's stop.
  - A marked request is only made early enough in the window (the same margin as the pit-stop placement).

### Track-day traffic (decision 19: the driver's 1.58 track days, 139 yields with 5 passes, 393 and 685 refusals)
Track day, Practice and Qualifying only; the race is unchanged.
- **A yielding AI really lifts:** top speed 15 km/h under the follower's on straights (40 m range), lowered gently at 6 km/h/s from the highest follower speed seen (no spiral when the follower brakes), released gently at 8 km/h/s; no cap with two cars or more queued behind it for 3 s, nor for a car already slow.
- **The follower commits** on a car yielding to it: no *target faster*, *no progress*, *no closing* or *attempt too long* abort; safety aborts unchanged.
- **Yield refusal only for a clearly slower follower** (more than 3 km/h of usual pace lower; the 1.55 rule refused anyone not 3 % faster).
- **Slow car with an unknown usual pace:** an obstacle under 50% of its class pace (before: diagnostic only); the whole queue behind it (up to six cars) may go round or pass it; AC's light gap braking (under 30%) no longer blocks it on straights.
- **Front radar:** no braking for a car moving aside that will be clear at contact (the player making room); real overlaps unchanged.
- **Corner-entry priority (decision 19i, every profile):** side by side at a corner, the car whose nose is more than 2.2 m behind gives way (leaves its pass or defence, gentle lift-off without a car close behind, no move towards the other car), decided in the first second of the corner; journal line and minute counter.
- **Player moving aside:** AC's own light gap braking (under 30%) no longer blocks the pass when the player is 2 m or more off the AI's line within 40 m on a straight (no invitation was ever logged: the pass guard stopped before it).
- New minute-summary part: slow-car passes, queue passes, yield caps lifted for a queue.
- **Queue behind a car that made room (first 1.59 track day: 42 *fast follower* aborts out of 113 attempts):** outside the race, an attempt on a car yielding to it, on the player moved aside or on a slow car or its queue is no longer given up because a faster car arrives behind (it follows through the same gap); a car of the queue already past in the passing lane no longer closes it; against the player moved aside and slower than the AI's usual pace here, no *target faster* abort either.
- **Review of this section:** the radar exemption needs a straight, a car that is not turning nor in an incident and a lateral speed of 0.5 m/s held 0.15 s; corner priority only opens in a corner or under real braking, one line per corner; the yield cap reference lasts the whole yield; Nordschleife recognised from 15 km.
- **Yields and passes that work together (second 1.59 track day: 70 yields, 2 completed, 19 passes given up to yield):** outside the race, an AI in the middle of a pass no longer starts an ordinary yield to a faster follower or to another AI's headlight flash (the follower goes through behind it; the player's flash, blue flag, class and flying lap rules are unchanged); a yield granted to an AI is now attacked by that AI unless it is clearly slower here, even at a similar pace; corner priority needs a car really alongside (not the car straight ahead in the line) and only ends the pass when that car is its target.

### Track day built-in preset (decision 20)
- New built-in **Track day** preset for every track but the Nordschleife: as Nordschleife Touristenfahrten, but free yield and overtaking sides and fewer headlight flashes.
- The session preset of a track day is now chosen by track: Nordschleife Touristenfahrten when the name contains *nordschleife*, or *nurburgring* / *nuerburgring* over 15 km (fn_nurburgring was missed before); Track day elsewhere (fn_imola got the Nordschleife preset before). A personal preset or Multi-class endurance is kept.

### Pit lane (review of the 1.58 fix)
- A pass through the lane counts as served only once the car has really stopped in its box.
- A box touched while still rolling counts as the same arrival: the service is still allowed, and the stop is never
  counted twice.
- AC's pit-request field is read on its own, tried once per launch. On a CSP without it, the car reads no longer fall
  back to the missing-field path.

### Player pit reminder
- When the window opens, the overlay says so for 15 s.
- After that, the reminder shows at most once per lap, for 10 s, just before the pit entry once it is known (otherwise in
  the last third of the lap). It is never permanent.
- **SpotterEnginer pit plan.** Read only, contract v1, `ac.store` key `SpotterEnginer.pitplan`, read every second
  while SpotterEnginer is installed.
  - A fresh plan is followed: the stamp must have moved in the last 6 s of engine time. Nothing is shown before the
    planned lap, and the reminder comes on that lap.
  - *Box now* is never shown while the pits are closed. Near the end of the window, our own reminders come back.
  - In every other case, the app's own reminders apply: a stale, absent or unreadable plan, *none*, a plan lap outside
    our window, or *done* while the stop is still owed.

### Overlay off (decision 15) and the overlay steps given on Overtake (decision 16)
- **App overlay (off: AC's own displays)**, in SETTINGS › ADVANCED › Overlay › CONTENT, on by default. When it is off:
  - the app draws no overlay at all, in any state;
  - AC's session box is shown again;
  - the two CSP hide options are given back to the user's values.
  - The FLAGS window stays empty too, and AC's messages are no longer blocked.
  - While CSP still hides AC's flags or messages (not re-read yet, write limit, read-only file), only the game's flags,
    penalties and messages are drawn, so nothing is lost.
  - Driving, rules, penalties and the bridge are unchanged.
- **App flag panel while driving** off: the band now shows only the game's own flags and penalties, as its tooltip and
  the README always said. The lap line, DRS and update notices no longer appear there.
- Each step is now checked by a test: flag panel in every profile, session info, end-of-race summary, AC messages, the
  two CSP options, overlay off.
- The overlay path in the flag-panel tooltip is now SETTINGS › ADVANCED › Overlay.

### Restarting the same race (decision 17, found by the SpotterEnginer session)
- **Symptom.** When AC restarted the same race (same session index), the previous race's result stayed. A second,
  empty `fin de course` line was written, and the bridge kept publishing `finished=true` with the old places.
- **Fix.** The overlay's race state (summary, starting place, finish) now starts again when the session's start drops
  back. The log says `course relancee: recapitulatif et place de depart remis a zero`.
- **Bridge.** Its values are now correct after a restart. The layout is unchanged.

### Detailed log
- DEBUG lines of the pure modules (the 1.58 `arrivee a l emplacement` line) are written only with the detailed log on,
  like every other DEBUG line.

### Interface and texts
- **HOME.** A one-click rule-set selector, the same choice as the RACING RULES tab. It is locked while a race is
  running and logged as `regles de course: … (changement)`.
- **SpotterEnginer 1.1.0 and 1.1.1.** These versions cannot update themselves, so HOME says to update them by hand.
- **Sanctions.** The 1.56 settings are under their own headings: *Repeat offences* and *Player*.
- **Light panels.** The frozen yellow switch is no longer shown; yellow is always on.
- **Tooltips.** Corrected for the fallback speed, the start caution, the last laps, the careful lap and the General
  section.

### Settings-effectiveness gate (new)
- `tests/effectiveness.py` checks every profile setting in two ways:
  - **Static:** it has a runtime reader outside the settings window.
  - **Dynamic:** the same scene, run with the setting at both ends, changes the engine's commands or log; or a targeted
    test names the setting.
- A setting that passes neither check fails the gate.
- Six settings that the generic scene cannot show now have a targeted test: zone end after the incident, VSC and
  red-flag delta, the two Overtake Mode settings, and the weather message.

### New features (each off by default)
- **Real AI runs in practice and qualifying** (switch **Practice and qualifying: real AI runs**, Yielding section, off by default).
  - Qualifying: out-lap, one flying lap (rarely a second one), in-lap, a wait in the box, then again, on the softest dry compound with little fuel. A run that no longer fits before the flag is not started.
  - Practice: a programme drawn per AI and per run (qualifying simulation, long run, tyre test, fuel test, setup test); every run ends in the pits and never goes past the end of the session.
- **Detailed log:** a line when an AI enters the pits in a race without an app request.
- **Varied starting strategies** (Race, off by default, AI strategy section).
  - Part of the AI start on a softer or harder dry compound, one step at most. The back of the grid leans harder and the front softer.
  - Their stops follow their wear.
  - Cars with compounds that cannot be ranked by name are left alone.
- **Pit stop for damage** (Race, Practice and Qualifying, off by default, Accidents section).
  - Damage is now read while driving.
  - A damaged AI pits for repairs when its bodywork, suspension or engine damage passes a threshold (gearbox damage cannot be repaired: log only).
  - Never under a flag or neutralisation (unless the car is unsafe) or in the last two laps, and within the shared pit-call limit.
- With both switches off (the default), behaviour and journals are unchanged.
- **Preset export and import** (HOME, under your custom presets).
  - EXPORT writes your custom presets and the settings of the five profiles to `Documents\Assetto Corsa\AdvancedIA\AdvancedIA-presets.ini`, to keep or share. If CSP refuses that folder, it falls back to the app folder in CSP and says so.
  - IMPORT reads the file back after a confirmation. Every value is validated; unknown keys are ignored, out-of-range values take the default, and a damaged file is refused as a whole.
  - The seed, the detailed log and the settings outside presets are never written or imported.
  - No new setting. Nothing changes unless you use the buttons (journals identical).

### Companion bridge
- Bridge: spin/wrong/halt/onTrack values corrected (layout unchanged). `spin`, `wrong` and `halt` were always false because the app keeps them as durations; they now follow the incident decision (the 1.59 spin with its speed loss, the wrong-way and stop times). `onTrack` now says whether each car is on the track at that moment, for every car, the player included. Found by the SpotterEnginer session.

### Review of the merged features
An independent review of the merged features (before the final chain) led to these fixes:
- Real AI runs: a called car keeps its place until it reaches the pit lane (before, the three places were handed out again every frame); run fuel uses the consumption learnt in the session with a lap and a half of reserve; no dry compound on a wet track; nothing planned during a penalty pass; no box wait under a red flag; compounds ranked like the starting strategies (Pirelli C1–C6 included).
- Pit stop for damage: calls already under way count towards the shared limit; the gearbox no longer calls an AI in nor makes it « unsafe » (it cannot be repaired); an AI in its box for another reason with damage is repaired too; state reset when the same race restarts.
- Settings: two nested blocks closed the list of new keys too early, so recent rules and sanctions keys were treated as old ones by the built-in preset match; fixed.
- Restarts and clock rebases now also cover the real runs and the damage calls; the duplicate « practice and qualifying only » note is gone; the preset file accepts a leading UTF-8 byte-order mark, and a file over the size limit is refused before it is read.

### Verification
- lint, test_pdr, integration and the effectiveness gate pass.
- New unit tests are in `tests/review159.lua`, with integration cases for decisions 16 and 17 and mutation anchors.
- The long chain (mutations, golden, race142, soak, bench, package) runs once on the merged tree.

## Beta 1.58 — 10 November 2026

First public update since Beta 1.52. It fixes the AI that went crazy in the pit lane after the race and a mandatory
stop that could be serviced in a loop, and it brings everything from Beta 1.53 to Beta 1.57.

### Fix: AI handed back to AC in the pit lane
Reported by a player on Overtake and seen by the driver too: after the chequered flag, AI returning to the pits crashed
into the pit wall and into each other instead of driving to their spots.

- **Cause.** The app never writes to a car in the pit lane (`src/applier.lua`, the per-car loop: `driven` requires
  `not car.pit`). When a car it was driving entered the lane, its last values stayed: lateral offset, speed cap,
  level, aggression, caution, grip. The restore path also skipped cars in the pits, so a finished car kept them while it
  drove to its box. The same happened during a race pit stop when the tyres are managed by the app.
- **Fix.** In the pit lane, a car the app was driving is handed back to AC: the offset returns to zero over a short ramp
  (`K.laneReleaseRate`, 1 per second, at most one second), then the speed cap is lifted and the original level,
  aggression, caution and grip are given back. Cars held on purpose (parked, held at their box, Safety Car) are not
  touched, and a pit stop requested by the app stays requested. The car is driven again normally when it leaves the
  lane.
- **Log.** `voiture rendue a AC apres l arrivee: <name>` or `voiture rendue a AC dans la voie des stands: <name>`, once
  per car and session, only when an offset or a speed cap was left. English patterns added.

### Fix: a requested stop serviced in a loop
Seen in the driver's race at Imola (10 laps, F1 rules, mandatory stop with a compound change): one AI sat in its box for
the last three minutes, fitted with new tyres eight times (SS, S, SS, S…), and its mandatory stop never counted.

- **Cause.** Its stop was requested, then it went off and stopped; AC or CSP moved it to its box. An arrival at the box
  right after a move does not count as a stop (a recovery is not a stop), so the request stayed. The app never cancels
  AC's pit request inside the pit lane, so AC kept bringing the car back to its box without it ever leaving the lane,
  and every new arrival was serviced again (`src/pits.lua`, the box arrival; `src/applier.lua`, the pit request). Each
  service picked "another dry compound than the one fitted", so the tyres alternated.
- **Fix.**
  - An AI whose stop is requested and that reaches its box after a move by AC or CSP is serviced there and that stop
    counts. A recovery by the app still never counts as the stop.
  - **One service per pass through the pit lane**: back in its box without having left the lane, a car gets no new
    tyres or repairs and no stop is counted (`emplacement de nouveau sans sortie de la voie des stands`, once per car).
  - Once the car has been serviced and has left its box, and the app no longer wants a stop, AC's pit request is lifted
    inside the lane too; a stop that did not count is requested again once the car is back on track.
  - F1 rule: until the car has raced on two different dry compounds, the app fits one it has not raced on yet (never
    back to the starting compound after a recovery); after that, as before, another than the one fitted.
  - Safety net for the mandatory stop only: serviced twice during its request without counting, the request is dropped
    for the session, with one warning (`arret demande abandonne`); a GT red-flag parking without work does not count.
  - Detailed log: one line per arrival at the box with AC's pit request (`isRequestingPitStop`), to check the cause in game.

### Everything since Beta 1.52
- **AI levels above 100 %** (1.53): in Automatic mode the native level is written up to 110 %; the probe result and the
  applied level are shown in the log and in DIAGNOSTICS.
- **DIAGNOSTICS in English** (1.53) when the interface is in English; the log file stays in French.
- **Overtaking and yielding** (1.54, 1.55): no more endless attempts on a car that is just as fast; outside the race,
  attempts without progress stop after 8 s (15 s at most); an AI only yields to a car that is really faster; fewer AI
  headlight flashes.
- **Rain tyres in the dry** (1.55): CSP's rain-tyre flag is set back to dry when it comes back on a dry track; the tyre
  list of each car model is logged.
- **Flying-lap warning** (1.55): « let it pass » only for a car that is really catching you.
- **Your own track limits** (1.56, off by default): warnings, then a time penalty or AC's throttle cut; escalating
  penalties and a CSV race report, also off by default. The section is now called « Sanctions ».
- **Older CSP versions and « online » by mistake** (1.57): an older CSP (for example preview212) no longer makes the app
  believe it is online; the suspension says why (online session, CSP alt-online mode, game state unreadable).

### How to report a problem
Please send three things: your log (`Documents\Assetto Corsa\logs\AdvancedIA.log`; the `.1`, `.2` and `.3` files are
the previous sessions), your CSP version (Content Manager, Custom Shaders Patch settings, or the DIAGNOSTICS tab), and
the session type (track day, practice, qualifying, race, hotlap), with the track and the car if you can.

### Verification
- lint 49 files, 0 errors; test_pdr 742 checks, 0 failures (11 new in `tests/review158.lua`); integration 152 cases, all
  pass (4 new: finished car handed back in the lane, app pit request kept in the lane, a requested stop after a move to
  the box served once while the car stays in the lane, a recovery then the mandatory stop); mutations 1,794 / 1,794
  detected (31 new); English journal coverage 59,708 lines, 0 problems (the driver's 10 November race log included);
  parameter audit 230 + 50.
- Journals against Beta 1.57: golden, race142 and the 8-hour soak identical line for line; golden and golden142 result
  files byte-identical. The unit-suite journal adds the new tests' lines and loses one: a player arrival at the box
  again without leaving the pit lane (a test artefact) is no longer counted as a second stop. Integration differs by
  the new cases, the updater fixtures' version numbers, timings and the weather pit case, where AC's pit request is now
  lifted once the car has left its box.
- Three existing tests follow the new rules: the reload case keeps the car on track (in the pit lane it is now handed
  back), the repair revisits leave the pit lane between visits, and the red-flag tow check has no pending request.
- Bench medians 9 / 30 / 60 AI: 0.067 / 0.304 / 0.756 ms (1.57: 0.067 / 0.304 / 0.751); long track 0.350 ms mean, P99
  0.761 ms (1.57: 0.349 / 0.768); 8-hour soak 0 errors, 0.21 ms mean (the same two strict criteria as before stay open);
  companion bridge unchanged. The package is accepted by the Beta 1.57, 1.56 and 1.52 updaters; `bridge_layout.lua`
  identical to SpotterEnginer's.
- To see in game: the AI after the chequered flag drive to their boxes cleanly; a requested stop is served once, even
  after AC moves the car to its box (`docs/VALIDATION.md`).

## Beta 1.57 — 10 November 2026

A player on Overtake (offline, connection off, CSP 0.3.0-preview212) saw *Online session: commands suspended* and the
app did nothing. Two fixes: the suspension is named, and an older CSP is read field by field. With a complete CSP
(preview675) nothing changes in behaviour: the golden, race and soak journals are identical to Beta 1.56.

### Named suspension (texts and log only)
The app used the same "online" status for three different cases. All three still suspend every command as before.

- **Named suspension.** The snapshot keeps `online` as the only flag that suspends, and adds its kind: a real online race
  (`isOnlineRace`), a CSP **alt-online** mode (`isAltOnlineRace`, a fake online race run by a New Modes Lua script,
  reported even offline), or a **failed read** of the game state (the protected read that already fell back to
  "online").
- **Texts (FR/EN).** The header status, the status chip and the HOME banner name each case: *CSP alt-online mode:
  commands suspended* (the banner says to start a normal offline session from Content Manager) and *Cannot read the game
  state: commands suspended* (the banner points to DIAGNOSTICS and the log). The real online texts are unchanged. The
  engine guard stays `online`, so the SpotterEnginer bridge is unchanged.
- **Log.** One line when a suspension starts or its kind changes: `suspension: session en ligne, aucune commande`,
  `suspension: mode alt-online de CSP (script New Modes, …)`, `suspension: lecture de l etat du jeu impossible
  (<error>)`. The error text is one line, without folders, at most 120 characters. A suspension of the same kind that
  comes back is logged again at most every 60 s. English patterns added for the DIAGNOSTICS log.
- **README**: Compatibility (alt-online), the safety guard table and a Troubleshooting entry.

### Older CSP versions read field by field
- The same player runs **CSP 0.3.0-preview212** (our reference is preview675), on a plain offline Track Day, and the app
  stayed "online". `ac.getSim()` and `ac.getCar()` return FFI structures, and reading a field that an older CSP lacks
  raises an error. The whole session read was protected as one block, so a single missing field (for example
  `isAltOnlineRace`) made it fail every frame, and the safety fallback suspended the app for ever. The car reads had the
  same weakness: one missing car field and no car was ever read.
- Now, at the first failure, every known session field (and, at the first failed car, every known car field) is tried
  once under protection. Missing ones are remembered for the whole launch and read as absent through a view of the
  structure, which gives the usual neutral value (online false, replay false, no DRS…). There is no protection per field
  and per frame: with a complete CSP no view is used and the reads are exactly as before.
- Only a missing car count or session index stays a real read error, now named: *Cannot read the game state*, log
  `suspension: lecture de l etat du jeu impossible (champ de CSP essentiel absent: carsCount)`.
- The race read (flag, pit window, leader laps) degrades the same way. The missing fields are logged once per new list
  (`champs de CSP absents (version plus ancienne, lus comme absents): session … | voitures …`, English pattern added) and
  listed under DIAGNOSTICS › CSP capabilities.
- The player's logs (Beta 1.52) showed `session: indice -1, … voitures 0, longueur 0 m` and `garde online, IA 0` for
  8 minutes with `erreurs 0`: the failed reads were counted nowhere visible. The minute summary now ends with
  ` | lectures de l etat du jeu en echec N` (since the launch, written only when N > 0), and DIAGNOSTICS › Rejected
  data includes them. A car that cannot be read is still marked invalid on its own; the other cars stay read.

### No reference to another app's visual style
- The driver's rule: the README, the tooltips (FR/EN), the API notes, the history and the source comments no longer
  compare the window or the overlay with another app. The README section is now *The settings
  window*. Texts only: no setting, behaviour or journal line changes.

### Verification
- lint 49 files, 0 errors; test_pdr 731 checks, 0 failures (7 new in `tests/review157.lua`); integration 148 cases, all
  pass (1 new: alt-online and real online named); mutations 1,763 / 1,763 detected (20 new); English journal coverage
  59,208 lines, 0 problems; parameter audit 230 + 50.
- Journals against Beta 1.56: golden, race142 and the 8-hour soak identical line for line; pdr only adds the new tests'
  lines; integration differs only by the new case, the updater fixtures' version numbers and timings. golden and
  golden142 result files byte-identical.
- Bench medians 9 / 30 / 60 AI: 0.067 / 0.306 / 0.781 ms (1.56: 0.070 / 0.317 / 0.768); long track 0.344 ms mean, P99
  0.686 ms (1.56: 0.341 / 0.702); 8-hour soak 0 errors, 0.20 ms mean (the same two strict criteria as before stay open).
- Package accepted by the Beta 1.56 and 1.55 updaters; `bridge_layout.lua` identical to SpotterEnginer's.
- Still to see in game: an older CSP (the player's preview212) listing its missing fields and driving the AI.

## Beta 1.56 — 9 November 2026

The driver approved three options after comparing AdvancedIA with Mavil Track Limit Manager. All three are **off by
default**: with the defaults the app behaves exactly as Beta 1.55.

### Your track limits handled by the app (optional)
- New switch **Your track limits handled by the app** in the **Sanctions** section (Practice, Qualifying, Race). It is
  meant for players who switch AC's own penalties off in Content Manager because a single off is enough for AC to
  penalise them.
- Same rules as the AI: at least three wheels off for 0.3 s at 40 km/h or more, no spin or contact just before, not under
  your yellow flag, a red flag or a neutralisation, nothing in the first seconds of a race or in the pits. The rule that
  ignores a place where the AI line itself leaves the limits does not apply to you, and your offs never feed it.
- Practice and Qualifying (**Your offs in practice and qualifying**): lap invalidated in the app (default), or a warning
  only. AC's lap times and grid never change.
- Race: the shared **Warnings before a penalty**, then **Your track-limits penalty (race)**: a time penalty in the app's
  corrected classification (default), or AC's native throttle cut. The throttle cut goes through the same channel as
  the flag penalties, never counts towards the black flag, and is never written over a decision taken less than 1 s
  earlier; if it is not written within 2 s (or CSP lacks it), a time penalty is given instead and the throttle cut is
  never written afterwards. Track-limit penalties never lead to a black flag.
- The app never drives your car. Notices go to the overlay's session line (also with AI notices off); the race recap
  adds *Track limits: N warning(s), +N s*.
- AC's penalties still on (read once per session) while the option is on: one WARN line
  (`limites de piste joueur: penalites d AC actives (roues dehors autorisees N), …`), a HOME warning that links to the
  section, and one overlay notice; AC's own cut banner seen: `limites de piste joueur: AC sanctionne encore les coupes`.
  The app's rule keeps running (the driver's choice). The app never changes AC's settings.

### Escalating penalties for repeat offences (optional)
- **Escalating penalties for repeat offences**, **Increase per repeat (s)** (5) and **Maximum penalty per off (s)** (30):
  each further track-limits time penalty of the same car, AI or you, adds the increase (5, 10, 15 s…), never above the
  maximum nor below **Time penalty (s)**. Track limits only; never a black flag. The journal line ends with
  `, recidive N`.
- Consistency fix that also applies with the option off (no visible change then): a place later found to be the AI
  line's own off gives back exactly the seconds that were added.

### Race report (optional)
- **Race report (CSV file)**: `Documents/Assetto Corsa/logs/AdvancedIA-race.csv`, written once per race when every car
  still racing has finished or 90 s after you finish; a partial report (`complete=0`) on a session change or when the
  app unloads during a started race. Five kept, rotated like the session log, at most 256 KB. RFC 4180, comma-separated:
  positions (corrected and AC), driver, car, class, laps, warnings, penalties by type, served, unserved time added,
  places given back, time added, black flag.

### Section name
- « Sanctions des IA » / "AI sanctions" is now « Sanctions » / "Sanctions" (label only; setting ids and stored settings
  are unchanged).

**Verification**: 724 checks, 0 failures (`tests/test_pdr.py`, 9 new tests in `tests/review156.lua`; the 1.42 schema test allows the
practice-only setting, the 1.42 practice track-limits test also checks the player's new wording); 147 integration cases
(five new: defaults, race time penalty, AC throttle cut and its fallback, AC penalties on, race report; the settings case
covers the seven new settings); 1,743 mutations, all detected (19 new); clean lint (49 files); parameter audit (230
profile parameters, 50 global options). Journal coverage: every new line has its English pattern; the 59,203 distinct
lines of the suites, the soak and the author's in-game logs of 9 November all translate. **With the defaults, French
journals identical to Beta 1.55**: golden (2,150 distinct lines, 2,255 lines) and full race (182 / 193) identical, golden
result files byte-identical, 8-hour soak identical (54,030 distinct lines, 75,078 lines); unit suite: no line removed,
only the lines of the new tests added; integration: the new cases, the updater fixtures' version numbers and timings.
With the three options switched on in the race defaults: golden race scenarios, full race and 8-hour soak without error
(soak memory 7.5–8.4 MB, as with the defaults). Benchmark medians against Beta 1.55 (9/30/60 AI): 0.068 / 0.300 /
0.732 ms (0.065 / 0.301 / 0.745); long track 0.355 ms mean, P99 0.763 ms (0.341 / 0.742); companion bridge 0.007 /
0.011 / 0.019 ms; soak 0.21 ms mean, memory 7.4–8.3 MB (the same two strict criteria as before stay open). Package
accepted by the Beta 1.55 and Beta 1.54 updaters.

## Beta 1.55 — 9 November 2026

The driver chose three fixes from the audit of the 9 November session logs (Nordschleife track day, Imola practice),
then reported AI on rain tyres in the dry and flying-lap warnings for cars that never came.

### Futile overtake attempts (outside the race)
- On the Nordschleife, attempts lasted 9 s on average and up to 62 s, and 27 of 43 ended « target faster »: the AI sat
  off its line behind a car exactly as fast, because the « not closing » abort is reset by every small closing moment.
- Outside the race, before the cars are side by side, an attempt that gains less than 3 m on the target in 8 s is
  aborted (`sans progres`), and an attempt is capped at 15 s unless it gained ground in the last 4 s
  (`tentative trop longue`). An attempt that keeps gaining is never cut. Both feed the same per-pair wait as « target
  faster » (45 s, 3 min, 10 min). Never against the player; the race is unchanged.
- The minute summary counts them in `annules` and appends `abandons : sans progres N, tentative trop longue N` when
  there were any.
- Integration case (6 min, a target that matches the attacker's pace when attacked): Beta 1.54 made 3 attempts, the
  longest 166 s; Beta 1.55 makes 1 attempt, cut after 8 s, then waits.

### Yields without a pass
- 36 yields in 10 min, 4 followed by a pass: an ordinary yield was triggered by a closing moment of 6 km/h (often a
  braking zone), so the yielding car kept the follower's pace and nobody passed.
- An ordinary yield to an AI (not a blue flag, a class, a flying lap or a headlight flash) now also requires the
  follower to be really faster at this point (learned free pace); unknown pace still yields. The player is not
  affected. A refusal is logged once per follower and episode: `cession refusee: A ne cede pas a B (pas plus rapide ici)`.
  The yield slowdown is unchanged.
- The minute summary appends how the yields ended besides passes and lost followers:
  `fins de cession : duree max N, jaune N, autres N`, and `cessions refusees (suiveur pas plus rapide) N`.
- Integration case (6 min, a follower of the same learned pace closing in bursts): 10 yields with Beta 1.54, none with
  Beta 1.55.

### Headlight flashes (outside the race)
- 80 AI flashes in 10 min, the same car yielding to the same flasher four times without being passed.
- After two yields to the same AI's flashes that end with no pass, that AI no longer flashes that car for 2 minutes
  (`appels de phares suspendus: A -> B apres 2 cessions sans passage, plus d appel pendant 120 s`). After an attempt
  that ended « fast follower » or « yields to its follower », the AI waits 20 s before flashing that target again
  (before: at once, 8 s after its previous flash). Race flashes (lapping, faster class) are unchanged.
- Integration case (6 min, a flasher held behind a car that yields but is never passed): 35 flashes and 69 yields with
  Beta 1.54, 4 flashes and 8 yields with Beta 1.55.

### AI rain tyres in the dry (Imola practice)
- The minute summary only counted compounds (`secs 23, pluie 0`), while CSP keeps a separate AI rain-tyre flag
  (`isAIUsingRainTyres`, set by `physics.setAIRainTyres`), independent of the compound index. Once the app had asked
  for dry tyres, a later return of that flag to « rain » was never corrected.
- On a dry track with tyres managed, the dry request is given again when the flag is back on (at most every 10 s;
  `pneus pluie de CSP revenus sur piste seche: consigne sec redonnee`, once per car).
- The `pneus IA` part of the minute summary ends with `drapeau pluie de CSP N` (the AI whose flag is on).
- Each AI car model's compounds are logged once per session with the class the app gives them:
  `gommes du modele <model>: <short> (<long>) sec|intermediaire|pluie|non autorise, …`.

### Flying-lap warning to the player (Practice, Qualifying)
- At Imola the player on an out-lap was warned five times in 45 s for cars that never caught them: the warning used
  the instantaneous closing speed and gap/speed, which swing in every braking zone.
- The warning now uses the time gap measured at the same point of the track (the moment the player passed that point
  against the moment the AI passes it) and needs a confirmed catch: at least 0.1 s gained per second over 3 s, or
  0.3 s per second over 1 s, a projected catch within 15 s, confirmed within 6 s of the car coming within 3 s. A car
  in the pit lane or off the track is never announced. The criterion is the one SpotterEnginer 1.1.1 uses. With the
  debug log on, an unconfirmed candidate is noted once: `tour lance non confirme: <name> (ecart, rapprochement)`.
- Integration case (Qualifying, 60 s): a car at the player's pace with ±25 km/h swings was announced twice by Beta 1.54,
  never by Beta 1.55; a car 25 % faster is announced by both.

**Verification**: 715 checks, 0 failures (`tests/test_pdr.py`, 11 new tests in `tests/review155.lua`; the Beta 1.51
flying-lap warning test now drives moving cars, since a warning needs a confirmed catch); 142 integration cases (four new:
futile attempts, yields without a real advantage, flashes toward a car that yields without being passed, the flying-lap
warning); 1,724 mutations, all detected (32 new; four older anchors follow the reworded lines, and the « not closing »
mutation is now caught by a race test, where it is still the only judge); clean lint (49 files); parameter audit
(223 profile parameters, 50 global options). Journal coverage: 6,023 distinct lines of the suites, all covered; the
59,172 distinct lines of the suites, the soak and the author's in-game logs of 9 November (Nordschleife, Imola) all
translate. French journals against Beta 1.54: full race identical; golden: the same counters in all three scenarios,
plus the new ones (track day: one yield refused, one flash suspension, five flash holds), two attempts starting 1 m
earlier and one front-radar line moved by that divergence; every minute summary gains `drapeau pluie de CSP N` and, when
used, the new parts; each session lists the compounds once per car model. 8-hour soak (40 AI): attempts 24,836 against
24,811, 3 « no progress » and 22 « attempt too long » aborts (none before), « target faster » 249 against 239, strict
waits 51 against 25, 205 yields refused, 5 flash suspensions, AI flashes 146 against 134, incidents 6 = 6, 0 errors.
Benchmark medians against Beta 1.54 (9/30/60 AI): 0.068 / 0.314 / 0.785 ms (0.067 / 0.308 / 0.766); long track
0.355 ms mean, P99 0.736 ms (0.361 / 0.773); companion bridge 0.008 / 0.013 / 0.019 ms; soak 0.21 ms mean, memory drift
819 KB over 8 h, 11 KB in the last hour (the same two strict criteria as before stay open). Package accepted by the
Beta 1.54 and Beta 1.53 updaters.

## Beta 1.54 — 9 November 2026

The driver's request after a track day on the Nordschleife (38 AI, 10 min): « many incidents, 14 spins, and AI stuck
behind another AI ».

### Overtake loop on the same target (fixed)
- In the session log, one AI attacked the same car six times in 6 minutes, each attempt ending « target faster », and
  flashed it 33 times. The pair wait after a « target faster » failure (45 s, then 3 min, then 10 min) existed, but a
  quicker learned pace at that point let a closing-only attempt through during the wait, and AI-to-AI flashes ignored the
  wait altogether (the target no longer yields to that car during it).
- From the second « target faster » failure on the same car (`K.passIgnoreStrict`), the wait only lets through an
  abnormally slow (damaged) target or an invitation; the learned-pace exception of Beta 1.47 still applies after the first
  failure. Outside the race an AI never flashes a car it is waiting behind (race flashes for lapping and classes are
  unchanged). A line `depassement suspendu: A -> B apres N echecs (cible plus rapide), plus de tentative pendant T s` is
  logged when the stricter wait starts.
- Integration case reproducing the loop: 8 attempts and 31 flashes in 6 min with Beta 1.53, 3 attempts and 1 flash
  (after the wait) with Beta 1.54.

### Spins: investigation, no retuning
- The 14 spins happened at the same places as in the Beta 1.50 sessions on this track (21 km, 18 km, 17 km), at a rate
  of 1.3 per minute against 1.9 to 2.7 in 1.50. The spinning AI were at levels 0.90 to 1.02 (no higher than the
  others), with no app braking, no injected mistake and no manoeuvre just before. Nothing in the log points at a 1.53
  change; whether the app plays a part at all needs an APP OFF run. Nothing was retuned.
- The spin context line now also gives the app's speed limit, whether a lapse in focus was running and the state the
  AI had just left (`limite …, inattention …, etat precedent …`), so the next session tells whether the spacing cap,
  a lapse or a return from an off-track excursion comes first.

**Verification**: 704 checks, 0 failures (`tests/test_pdr.py`, 4 new tests in `tests/review154.lua`); 138 integration cases
(one new: the overtake loop on the same target, 6 minutes); 1,692 mutations, all detected (9 new); clean lint (49 files);
parameter audit (223 profile parameters, 50 global options). Journal coverage: 5,949 distinct lines of the suites, all
covered; the 58,250 distinct lines of the soak, the suites and the author's in-game logs of 9 November all translate.
French journals against Beta 1.53: full race identical; golden adds one `depassement suspendu` line (race scenario, second
failure on the same pair; same overtake, flash and abort counts); the 8-hour soak diverges after its first strict wait
(25 of them): 24,811 attempts against 24,839, 239 « target faster » failures against 245, flashes unchanged (134);
spin context lines carry the three new fields. Golden fingerprints: the track-day ones identical, the race ones change
from frame 30,000 by the one extra journal line (the fingerprint counts journal lines). Benchmark medians against
Beta 1.53 (5 alternated passes, 30,000 frames): 0.066 / 0.312 / 0.748 ms at 9 / 30 / 60 AI (1.53: 0.066 / 0.311 / 0.784);
long track (60.6 km, 46 AI): 0.335 ms mean, P99 0.753 ms (1.53: 0.341 / 0.735); companion bridge 0.008 / 0.012 /
0.018 ms. 8-hour soak: 0 errors, 0.31 ms mean, memory drift 1,010 KB, 10 KB in the last hour; the strict peak and memory
criteria are still open, as in earlier versions. The package is accepted by the Beta 1.53 and Beta 1.52 updaters.

## Beta 1.53 — 9 November 2026

Two requests from the driver: AI levels above 100% (« I see no AI above 100% »), and the DIAGNOSTICS window entirely in
English when the interface is in English.

### AI levels above 100% (driver's decision)
- CSP's `physics.setAILevel` accepts a level from 0 to 2 (SDK); only the `aiLevel` value it reads back is documented
  from 0 to 1. Until now the **Automatic** mode waited for a 1.05 read-back, and with a read-back capped at 1.00 (and the
  grip bonus off by default) every command stopped at 100%: no AI could go above it.
- **Automatic** now writes the native level up to 110% (`K.nativeLevelMax`) as soon as the command exists. The 1.05
  probe is still made once (original value restored) and becomes information: a read-back below 1 proves a cap
  (`caps.clampProven`); only then, and only if the grip bonus is allowed, does Automatic switch to the grip bonus.
  Writing 1.05 to a CSP that caps the value gives the same result as the old cap.
- **Native if confirmed** keeps its meaning (needs the 1.05 read-back, caps at 100% otherwise); **Grip bonus allowed**
  and **Cap at 100%** are unchanged. A cap seen later on any car no longer cuts Automatic back to 1.00; it is logged once.
- Session log: `niveau au-dessus de 100 %: sonde 1.05 relue … (niveau d origine …) -> natif (jusqu a 110 %) (mode demande
  auto, bonus de grip non autorise)` at the end of the probe, a line at each later mode change, and a WARN line with the
  car, the value written and the value read back when a cap is first seen while driving.
- DIAGNOSTICS: the level mode note says *native (CSP 0–2), read-back: 1.05* or *read-back capped at 1.00*; the **AI CARS
  DRIVEN** table shows *requested>applied* (for example *1.05>1.00*) when the level written to the car differs from the
  one asked for.
- With 95% and an 8% spread (track day defaults), the AI range from about 87% to 103% plus the 2% slow pace variation:
  only some of them go above 100%, by a few points.

### DIAGNOSTICS window in English
- The event log of the DIAGNOSTICS window now shows its lines in the interface language. The session log file
  (`Documents/Assetto Corsa/logs/AdvancedIA.log`) stays in French, byte for byte as before (audits and tests read it).
- New `src/journal_en.lua`: 346 patterns, one per journal line format (driver names, values and CSP or Lua error texts
  copied as they are), 186 known phrases (reasons, states, choices) and the expressions of composite lines (minute
  summary, lists). `src/journal.lua` compiles it on first use; the window translates each new line once per language,
  never per frame, and redraws the lines when the language changes.
- Driver names from Content Manager can contain parentheses (« Name (100%, 100%) »): the patterns take the longest name
  that leaves the rest of the line valid.
- New `tests/journal_coverage.py`: every line written by the PDR, extended, integration, golden and race suites must be
  recognised by a pattern and keep, once in English, no accented letter and no common French word (names and copied
  values masked); ERROR lines and DEBUG state codes are kept as they are.

**Verification**: 700 checks, 0 failures (`tests/test_pdr.py`, 5 new tests in `tests/review153.lua`); 137 integration cases (one new:
auto mode above 100% with a capped read-back, applied level and English log in the DIAGNOSTICS window, French again after
the language change); 1,683 mutations, all detected (11 new); clean lint (49 files); parameter audit (223 profile
parameters, 50 global options). Journal coverage: 5,927 distinct lines of the suites, all covered; the 57,944 distinct
lines of the 8-hour soak, the suites and the author's in-game logs of 9 November all translate with no French left. French
journals against Beta 1.52: golden, full race and soak identical line for line; integration only adds the new level
lines (and the test fixtures' version numbers and timings). Golden fingerprints identical to Beta 1.52. Benchmark medians
against Beta 1.52 (5 alternated passes, 30,000 frames): 0.065 / 0.319 / 0.786 ms at 9 / 30 / 60 AI (1.52: 0.067 / 0.315 /
0.800, within noise); long track (60.6 km, 46 AI): 0.345 ms mean, P99 0.743 ms (1.52: 0.364 / 0.792); companion bridge
0.010 / 0.014 / 0.023 ms. 8-hour soak: 0 errors, 0.29 ms mean, memory drift 917 KB, 13 KB in the last hour; the open
criteria (single-frame peak under 1 ms, total memory variation under 256 KiB) are still open, as in earlier versions. The
package is accepted by the Beta 1.52 and Beta 1.49 updaters.

## Beta 1.52 — 9 November 2026

A full adversarial review of Beta 1.51 (five reviewers, then four areas fixed and merged), plus one feature asked for
by the driver: the SpotterEnginer update is announced on the HOME tab.

### SpotterEnginer update announced on HOME, never installed by AdvancedIA (driver's decision)
- SpotterEnginer publishes the state of its own update in `ac.store('SpotterEnginer.update', 'v=1;installed=…;latest=…;state=available|uptodate|checking|error|incompatible[;needs=…]')`,
  200 bytes at most; unknown fields are ignored.
- AdvancedIA reads that key only when SpotterEnginer is installed, every 10 s at most. Under **HOME › TO CHECK** it shows
  *SpotterEnginer x.y available (installed: a.b)* or *SpotterEnginer needs AdvancedIA x.y*; the **SpotterEnginer ›** link
  opens the spotter's window, which handles its own update.
- No GitHub request for it and no repository written in AdvancedIA. SpotterEnginer has its own repository and its own
  update module; it depends on AdvancedIA (silent without it, never online). Install AdvancedIA alone, or both.

### AI driving
- The `yieldBlue`, `yieldQuali` and `yieldClass` flags are cleared when the yield ends. An AI that had yielded once (blue
  flag, class or flying lap) used to lose its last-laps urgency and its tow breaking, and its owed place was cancelled
  until its next stop.
- `bluePending` is cleared when the yield is not judged (yellow, neutralisation, braking, lapse, car alongside): the level
  no longer stays at ×0.92 for a whole neutralisation.
- During the anti-weaving rest (up to 20 s), priority yields (blue flag, class, flying lap) can start and are no longer cut
  short.
- A chained overtake goes through the same guards as the first one: anti-weaving rest and limit, lapse, flying laps,
  careful first lap, ignored pair, target yielding on the same side. The log notes every chained attempt.
- Practice and qualifying: the « a car not on a flying lap never attacks a flying car » guard can no longer be bypassed by
  a headlight flash between AI, and an AI's flash no longer hides the flying car.
- The planned cool-down lap (qualifying) needs the **General** tab: without it, no level is written.
- Laps that are not flying laps no longer enter an AI's learned pace, which no longer drifts down.
- Eleven AI timers are now rebased with the 24-hour clock rebase (courtesy after a pass by the player, logs, overtakes).
- Flying laps: the logged reason is right (out-lap, cool-down, in-lap, damaged car, car too slow); the « in a row » count is
  reset after an aborted lap; a red flag during a cool-down lap hands the level back gently; the loop no longer runs
  outside practice and qualifying.
- The minute-summary counters are exact: every end of a priority yield is counted (completed and lost), and held overtakes
  once per episode.
- Clean-up: direction counting factored, `paceBin` and four dead fields removed, hard-coded values named (`launchCare`,
  `blueForgetMult`, `passSideAssert`, `mergeOutlierCount`), `string.format` moved out of the hot path, defence tested in
  the race only.

### Racing rules and engine
- **F1, player's stop:** a stop validated after the window has closed, while the compound change is still pending, is no
  longer penalised: the penalty waits for the compound decision.
- **F1, « same compound » warning:** no longer lost after a standing start.
- **Mandatory-stop window closed:** a stop made afterwards no longer counts, even under a red flag, and no AI is called for
  the mandatory stop any more; the strategy no longer reacts to a mandatory stop after the window has closed.
- The maximum stint no longer counts the wait on the grid.
- A slow damaged AI called to the pits counts in the limit of simultaneous pit calls.
- The overlay no longer shows « Stop 0/1 » when the stop is waived (race turned wet).
- The strategy learns the lap time even when fuel is left to AC.
- Flag panel: it reads the current frame's values (player's pit stop, place to give back); the player's pit fields are
  cleared at a session change.
- 24-hour clock rebase: the overlay (`HudInfo.rebase`), the strategy out-lap, the slow-car teleport, AI flood, the
  staggered pit exits, the grid, incident and recovery timers are now shifted too. No more hold of about 86,400 s.
- An « abnormally slow » car is forgotten at a session change.
- **Session preset:**
  - switching profile A → B → A in the same session no longer applies the preset again;
  - new key `track#index#profiles served` (the old key is still read);
  - never while the app is switched off;
  - the old Beta 1.29 rule no longer applies in a replay or online.
- Mandatory stop on/off: dead code removed (spreading over several stops, next slice); texts say « mandatory stop to do ».
- The `depart:` log line also counts the feet held on the straight.
- The pit-stop draw no longer uses the same salt as the driving mistakes (`pitSalt` 80000 → 8152).
- Hard-coded values named: `lightsOutSalt`, `gridGapFine`, `gridGapStep`, `queueSpeedMargin`, `strategyRivalMinSpeed`.
- Strings built every frame removed: preset key, Safety Car state, weather key, fuel key.

### Host layer (restore, Safety Car, updates)
- **Safety Car held, or AI parked:** after a session change or an app reload they are no longer restored then written
  again every frame. Before: four writes per frame and a log line every 5 s (visible in the 6 November log).
- **Repairs:** an AI repaired in practice is repaired again at its first stop of the race.
- **Safety Car wait lifted** when its hold ends without a release. Before, a native 600 s wait stayed set.
- **Race fuel set again** after a session restart.
- **Safety Car exits** are reset at every session. Before, after two exits it stayed parked for the whole game launch.
- The race saves (pits, penalties, strategy, sanctions) are cleared at a session change: a restart followed by a reload
  no longer resumes the previous race.
- Lateral sign measurement: no longer cancelled in a loop.
- **App switched off:**
  - the player is read again, so an update installs in the pits and is no longer refused « while driving »;
  - the other cars are marked invalid for the bridge.
- **Unload:** protected read; lateral offset handed back to 0 unconditionally; CSP options handed back only when rolling
  back to a version older than Beta 1.40.
- The recovery point also keeps the requested fuel and the Safety Car hold (two columns; the old format is still read).
- Mean cost in the summary: right even when the engine is not running.
- **Performance:** the global settings, the capability report, the window check and the measurement-block check are no
  longer computed every frame; car sizes are read with the metadata; loops run over the real number of cars.
- Updates: one asset prefix (`Update.assetPrefix`); dead leftovers of the Beta 1.33/1.34 module removed (`legacyMarker`,
  `legacyReport`); the module error is kept in the log.
- Old ACAdvancedIA installation: when its folder has no manifest any more, the leftover of its update module
  (`cfg/extension/state/ACAdvancedIA-update`) is deleted once, after checking every name, with a log line.
- Hard-coded values named: `tyreWriteGap`, `nativeLevelMax`, `weatherGripMax`, `minCaution`, `levelReadMax`,
  `storeMaxBytes`, `flagLeftoverDelay` (the restore resend is now in seconds instead of a frame count),
  `windowCheckPeriod`.

### Settings, presets and interface
- **Race, Rules tab unticked:** the escalation Safety Car no longer comes out.
- **Custom presets saved with an older version:**
  - the Beta 1.42 settings (strategy, failures, sanctions, dirty air, out-lap, lock-ups) take the profile's default, no
    longer the track day's;
  - preset revision 15: data revisions 20 (tyre wear 75 → 30 %) and 21 (start wait 1 → 2 s) are replayed;
  - `firstLapCare`, `qualiTraffic` and `qualiCoolLaps` take the profile's default when they equal the track day's.
- **Data revision 22:** a custom preset loaded before Beta 1.51 gets the `Perso` mark, once, so the session preset no
  longer replaces it.
- `Perso` mark: saving a custom preset sets it; deleting the loaded preset clears it; **Restore** also clears the last
  preset loaded for that profile, and its tooltip says the next session will apply the recommended preset.
- **Staggered pit exits** is hidden in the race and in hotlap, where it has no effect.
- The start panel gives the right instruction in practice, qualifying and hotlap when the panel is unticked.
- Interface: the count of changed settings is cached (about 240 calls per frame before); named constants for the caches,
  the blinking, the slider steps and one shared tolerance; flags through `K.flag*`; the numbers of `K` are no longer
  copied into the French and English texts; the duplicated lists of `src/config.lua` are reused.
- Clean-up: dead constants removed (`startCorner`, `sanStraightCurve`, `cspReloadRelease`, `flagLeftoverEvery`), six dead
  language keys and dead migration branches removed; `lightsYellow` documented as a purely visual switch; no text speaks
  of a « number of stops » any more.

### Repository, documentation and tests
- New tests: `tests/review152a.lua` (10), `review152b.lua` (7), `review152c.lua` (16), `review152d.lua` (5),
  `review152e.lua` (2) and an integration case for the SpotterEnginer line; each fails on Beta 1.51. Tests updated because
  they froze a fixed defect: `FIXSA_WINDOW_HOLD_142`, `MANDATORY_PIT_WINDOW`, `PIT_CALLS_NEVER_WITHDRAWN`, preset revision
  14 → 15 (`extended.lua`, `schema142.lua`), `updates.lua` (leftovers of the old module) and the sleeping-car reads of the
  integration cases.
- `tests/mutate.py`: one flat list of mutations, anchors re-aligned on Beta 1.52, nine new mutations for the 1.52 fixes;
  the useful tree is copied once per process, each mutated file is restored byte for byte, the clean result is computed
  once per test, the strict-globals runtime of `test_pdr.py` is used, and `--jobs`/`--only` were added. Three mutations
  whose code became the real code or was removed are gone; the mutations no test caught any more are caught again
  (`REVIEW152C_SC_HELD_NO_LOOP_SESSION` checks that no restore is pending right after the session change; the Safety Car
  relaunch case checks the immediate start at every repeat; the yellow-flag queue mutation is checked by
  `AI_ZONE_QUEUE`).
- Test tools: `integration.py` no longer overwrites its results with a filtered run (`INT_FILTER`); `lint.py` writes
  `tests/lint-results.json`, read by `report.py`; the PDR case count, the fuzz length and the release frame count are read,
  not hard-coded; `report.py` takes the previous version's measurement from the last `docs/RELEASE_STATUS.json` and checks
  that the README shows the manifest version without any link into `dist/`; `package.py` ships the README without its
  banner (docs/ is not shipped) and reads the font list from `src/applier.lua`; `audit.py` covers the Hotlap profile and
  every global option, without line numbers; `devtools.py` paths come from `ADVANCEDIA_GAME` and `ADVANCEDIA_SETTINGS`.
- Documentation: frozen October audits (`AUDIT.md`, `docs/AUDIT_RC4.md`, `docs/AUDIT_V1.md`, `docs/AUDIT_V1_1.md`),
  `COMPATIBILITY.md` and `docs/INTERFACE.md` removed (their useful parts are in the README); entries up to Beta 1.39 moved
  to [docs/HISTORY.md](https://github.com/VincentChevalier44/AdvancedIA/blob/main/docs/HISTORY.md); generated result files
  are no longer tracked.
- `docs/API_NOTES.md` rewritten as a current reference sorted by topic (manifest and entry points, state, AI commands
  and their restore, flags, pits, storage, files and updates, gui.ini, windows and drawing, companion bridge, pitfalls
  seen in game), without a version log; APIs no longer called were removed, those the code uses were added.
- The window callback `script.HUMANAI__FLAGS`, absent from the manifest since Beta 1.25, is removed (tests draw the flag
  panel through `HUMANAI.drawFlags`).

**Verification**: 695 checks, 0 failures (`tests/test_pdr.py`, the 78 PDR situations included); 136 integration cases;
1,672 mutations, all detected (`tests/mutate.py`); clean lint (48 files); parameter audit (223 profile parameters, 50
global options). Golden runs against Beta 1.51: the full race (12 AI, 12 laps) has the same journal and stops, only the
« app-led overtakes » count moves (12 → 14, chained overtakes now attributed); the track day and rules scenes have fewer
chained overtakes (they now pass the guards) and two more yields (blue flags cleared). Benchmark medians against Beta 1.51
(5 alternated passes, 30,000 frames): 0.069 / 0.322 / 0.810 ms at 9 / 30 / 60 AI (1.51: 0.072 / 0.318 / 0.796, within
noise); long track (60.6 km, 46 AI): 0.355 ms mean, P99 0.793 ms (1.51: 0.374 / 0.884). 8-hour soak: 0 errors, 0.32 ms
mean, memory drift 847 KB, 13 KB in the last hour (1.51 on the same machine: 0.40 ms, 981 KB, 14 KB); the open criteria
(single-frame peak under 1 ms, total memory variation under 256 KiB) are still open, as in earlier versions
(`docs/MESURES.md`). The package is accepted by the Beta 1.51 updater.

## Beta 1.51 — 9 November 2026

### Built-in preset for the session detected (driver's request)
- With the automatic profile, each new session (track and session index) gets its built-in preset, applied and lit at
  once: practice → **Free practice**, qualifying → **Flying-lap qualifying**, race → **Realistic race**, track day (the
  Nordschleife included) → **Nordschleife Touristenfahrten**; hotlap: none. Another built-in preset chosen for that
  profile (Multi-class endurance) is kept; a custom preset loaded into that profile (new mark `Perso`) is never replaced.
- The profile's championship rules (rule set, mandatory stop, Safety Car), the driver's preferences and class patterns
  are kept; the driver's changes during the session stay until the next one; reloading the app in the same game launch
  does nothing (session key kept in `ac.store`, `humanai:presetsession`).
- New switch **Built-in preset for the session detected** (HOME › BUILT-IN PRESETS, global `presetBySession`, on by
  default). Off, or with a manual profile: the Beta 1.29 rule (recommended preset once for a profile never set, nothing
  lit). This reverses the Beta 1.29 decision.
- A built-in preset tile now lights without comparing the championship rules (`C.presetMatchSkip`). One shared code path
  for the tile click and the session (`C.applyBuiltin`).
- Log: `preset_session: <name> (profil <P>[, circuit Nordschleife])`, `preset_session: aucun (...)`.

### Mandatory stop: on or off (driver's request)
- **Mandatory stop in the race** is now on or off: one stop is required in the window, then every car (AI strategy and
  player) makes as many stops as it needs. The 0–3 slider is gone (the switch stays); profiles and custom presets saved
  with 2 or 3 stops read back as 1, without a validation error.

### Practice and qualifying: flying laps first (in-game report: an AI leaving the pits forced its way past the player on a flying lap)
- New module `src/quali.lua` and setting **Practice and qualifying: flying laps first** (`qualiTraffic`, Yielding tab, on
  in Practice and Qualifying, hidden elsewhere). Each car is on a flying lap or not: out-lap from the pit exit to the line
  (one more lap if the line comes within 30 s of the pit exit), cool-down or aborted lap (under 75 % of the fleet's pace
  there, corrected by the car's long pace, for 4 s, until the line), in-lap (called in), damaged car.
- An AI not on a flying lap yields to the closest flying car within 3 s behind it that is closing in (or within 30 m), like
  under a blue flag: through the queue rule (car ahead within 60 m), the follower-stall and pair-ignore rules, and a
  slower car closer behind no longer hides it; the flying AI takes the gap at once.
- It never attacks a flying car ahead (unless invited, or that car is abnormally slow). A flying AI does no standard
  yielding for a car that is not on a flying lap (the player's headlight flash is still honoured).
- Pit exit: the end-of-pit-lane hold (track day since 1.41) now also applies in Practice and Qualifying, for flying cars
  only.
- AI cool-down laps in qualifying (`qualiCoolLaps`, on by default, Qualifying only): after one or two flying laps in a row
  (drawn per AI), a lap at a level 12 % lower, until the line, then a new flying lap; never when less than 2.5 laps of
  session time remain. Counted in the minute summary (`refroidissements des IA N`).
- Player on an out-lap or cool-down lap: message **Flying lap — <driver> is coming on a flying lap: let them by** when a
  flying AI is within 3 s behind (once per AI every 30 s), new bridge kind `fastCar` (shown; value = AC index, extra = gap
  in s).
- Log: `cede a <name> en tour lance (...)`, `tour lance: <name> arrive derriere le joueur (...)`, `jonction des stands: X
  attend Y en tour lance`, and in the minute summary `tours lances : cessions N (abouties N, perdues N), attaques retenues
  N, retenues a la jonction N, avis au joueur N`.

**Verification**: new `tests/quali151.lua` (9 tests, including a 20 min animated qualifying scene). The fixture keeps
hand-set scenes free of the session preset and of the flying-lap rules (`g.presetBySession=false`, `qualiTraffic=false`),
which their own tests switch on. Known before 1.51 (also fails on the installed 1.50 sources):
`QUEUE_NOT_BEHIND_SERVING` (65.3 / 65.3).

## Beta 1.50 — 5 November 2026

### Start and first lap: no more lifting on the straight (Monza, 25 cars, 5 November 11:23)
- In the start and the first lap, on a straight (driver not braking, car straight, outside the anticipation window of a
  braking point), an AI keeps its foot down in the slipstream: no time-gap caution and no radar caution there.
- The front radar lifts only when contact is less than 0.6 s away, by a graded amount, with no free lane alongside,
  and **never** when the car behind is closer to hitting it than it is to hitting the car ahead (the player at full
  throttle 6 m behind an AI that lifted rear-ended it). Real obstacles (closing faster than 60 km/h) keep the previous
  behaviour; the anticipation before braking zones is unchanged.
- The straight is judged on geometry only (car straight, outside the anticipation of the pack's first braking or of a
  learnt braking point): AC's own following brake in the pack no longer turns the straight into a corner approach (in
  the 13:09 start with the first 1.50 build it did, so the rule almost never applied). Only a free brake (no car within
  the free headway ahead) sets the pack's first braking point; a following brake no longer ends the launch phase.
  No follow caution on the straight during the start and the first lap either.
- Log: minute summary « ligne droite : pied tenu N fois (dont voiture de derriere plus pres M) »; every radar lift or
  brake of the start and the first lap now says why: « (anticipation du freinage) », « (courbe) », « (approche
  rapide) », « (contact X s, aucun couloir libre) », « (contact X s, dernier recours) ».

### Safety Car leaves the pits by itself
- In service the Safety Car is held in its pit box by AC's own wait (start delay and brake counter, renewed) instead of
  being parked without a driver; released, it drives down the pit lane and joins the track. Normal deployment: released
  when the leader is about 20 s from the pit exit (at most 90 s after the call); red-flag restart: it leaves first and
  the AI follow 3 s later in the frozen order.
- If it does not leave its box within 40 s, or the pit lane within 45 s, it is placed on track as in 1.48, but never
  within the player's sight (800 m ahead, 300 m behind). In the first real deployment (5 November 14:57) it still did
  not leave its box (the fallback placed it after 10 s); every 5 s the journal now writes « voiture de securite: sortie
  en cours X s (V km/h, emplacement oui/non, voie des stands oui/non) » so the next deployment shows why. Recalled after the green flag without entering the pits, it is
  sent back to its box only once out of the player's sight (at most 60 s).
- Log lines: « retenue a son emplacement », « liberee, sort par la voie des stands », « sortie de son stand »,
  « sortie en piste devant <name> », « en tete de la file », « rentre ce tour », « rentree a son stand ».
- Bridge: the new internal phase `exit` is published as `call` (as `place` already was).

### No overtaking under VSC, FCY, Safety Car and the restart lap (5 November 14:57)
- In the first real Safety Car the AI passed the leading player one after another, and some passed the Safety Car
  itself; the player finished 15th. Under neutralisation every AI now queues behind the nearest car ahead on the track
  within 60 m, whatever its lane — the player, an AI or the Safety Car — matching its speed (the limit is set at once
  within 30 m). Only a crashed car may be passed; a slow player or the Safety Car is never « passable » any more.
- A car serving a penalty (the player's throttle cut, an AI's 5 s lift) stays in the queue under neutralisation:
  passing it is an infraction, as for any car (outside neutralisation, a car serving a penalty may still be passed).
- An AI that passes illegally under neutralisation or on the restart lap now also **gives the place back**: it slows
  below the passed car's pace until that car is ahead again (at most 30 s), on top of the 5 s lift and the strike. The
  passed car may retake the place without penalty. Dropped if the passed car leaves the race, enters the pits or
  crashes. Log: « sanction IA: X rend la place a Y (au plus 30 s) », « place rendue IA: X a Y (neutralisation) »,
  « place a rendre IA: X a Y, abandonnee (raison) ». Local yellow zones are unchanged.
- With the fallback placement, the queue forms behind the race leader (the player when he leads): « en tete de la
  file » names the first car behind the Safety Car.

### Companion bridge announcements (SpotterEnginer)
- New kinds, silent (never a top-of-screen message), re-emitted on the next frame if dropped: `scOut`, `scLeading`,
  `restartPlace`, `restartRetake`, and `pitPlanOk` (the player fixed his Quick Pitstop strategy after a « same
  compound » warning; the warning is cleared at once) (see README, « Companion app bridge »).

### F1 mandatory stop: reminder latched
- The « change compound » reminder before the pit entry is latched until the entry point: braking inside the window no
  longer hides it and announces it a second time (it is released if the car moves more than 200 m away from the
  entry).
- The player's tyre catalogue is now read (it was read for the AI only): compound names in the journal, the overlay
  and the announcements (« SS → S »), and the Quick Pitstop strategy is finally checked. Mapping confirmed in game:
  the compound spinner goes from -1 (no change) to 3, 0..3 = SS, S, M, H.

**Verification**: 646 checks, 645 passed; 134 integration cases; clean lint; 8-hour soak without errors (`docs/RELEASE_STATUS.json` of Beta 1.50).

## Beta 1.49 — 5 November 2026

The app is renamed **AdvancedIA** (it was ACAdvancedIA). Driving and rules are unchanged.

### New name everywhere
- Folder `apps/lua/AdvancedIA`, entry script `AdvancedIA.lua`, name in AC's app list and in the window header
  (**ADVANCED**·**IA**), the overlay, the update notices, the tooltips and every text; session log
  `Documents/Assetto Corsa/logs/AdvancedIA.log`.
- GitHub repository `VincentChevalier44/AdvancedIA`, packages `AdvancedIA-Beta-X.zip` / `.sha256`. The update button
  reads the new repository and accepts only packages under `apps/lua/AdvancedIA/`; its work folder is now
  `state/AdvancedIA-update` (the old `ACAdvancedIA-update` is never read, so a rollback can never put an old version
  in the new folder).
- New banner (JPEG).
- Kept on purpose: the companion bridge keys `ACAdvancedIA.Bridge.*` (frozen format shared with SpotterEnginer,
  `src/bridge_layout.lua` unchanged), the settings prefixes `humanai:*`, and the CSP state file
  `ACAdvancedIA-cspgui.ini`, which holds your original CSP display options.

### F1 mandatory stop: compound change (Monza log, 5 November 09:55)
- The player's stop counted only if the compound read at the box exit differed; it is now followed from the box
  arrival until the pit-lane exit plus 3 s (AC may update the fitted compound a little later), and counted as soon as
  it changes. The log names the compounds (`compte: compose change (SS -> S, …)`, `non compte: compose inchange
  (SS -> SS)`). The player's compound names are now read too (they were read for the AI only, hence `0 -> 1`).
- Overlay, F1 rules, while the stop is due: *Mandatory stop · change compound*; about 20 s before the pit entry
  (learnt from the other cars, otherwise the last third of the lap), in the pit lane and in the box: *Change compound:
  you are on SS → fit S or M*. After the stop: *Mandatory stop validated (SS → S)*, or for 8 s *Stop not counted: same
  compound (SS → SS). In F1, change compound.* Never above a flag, a penalty, the blue flag or DRS.
- Pit strategy check: the compound of the selected Quick Pitstop preset (`ac.getPitstopSpinners`, CSP 0.2.7+) is read
  at the start, every 2 s while the stop is due and on entering the pit lane (never per frame, never changed by the
  app). Same compound planned: *Pit strategy: same compound planned (SS). In F1, choose another compound (S or M) in
  the pit menu.* for 8 s, and in the pre-entry reminder; otherwise *Pit strategy: S planned, stop valid*. The value to
  compound mapping is only used when unambiguous (one value per compound, or one more for « no change »), and the
  whole menu is written once to the log (`strategie des stands (Quick Pitstop): …`). Older CSP: one log line
  (`strategie des stands illisible`), no warning.

### Race start wait: 2 s by default
- *Start delay (s)* (Start section, Race profile) now defaults to 2 s instead of 1 s (driver's request). A Race profile
  still on the old 1 s default moves to 2 s on the first launch (`profils mis a jour …: C:attente au depart 2 s`); a
  value you set yourself stays as it is.

### Moving from ACAdvancedIA (one manual install)
- The update button of Beta 1.48 and older cannot move the app to the new folder: install this version by hand
  once (README › *Moving from ACAdvancedIA*): close the game, back up and delete `apps/lua/ACAdvancedIA`, extract the
  package at the AC root, and rename `state/lua/app/ACAdvancedIA.ini` to `AdvancedIA.ini` before the first launch to
  keep your settings.
- While the old version (`apps/lua/ACAdvancedIA/manifest.ini`) is still installed, AdvancedIA drives nothing (no AI
  command, flag, CSP option, AI flood or bridge write) and shows the instruction in its window and on screen, in
  French and English; one log line (`ancienne version ACAdvancedIA encore installee`). An empty leftover folder is
  harmless.
- First launch without the old settings file renamed: *ACAdvancedIA settings not carried over* under **HOME › TO
  CHECK**, with the file to copy; one log line.

**Verification**: 629 checks; 132 integration cases; 1,611 mutations, all detected; clean lint, parameter audit; the reference scenes are identical to Beta 1.48 (they set their own start wait; also identical with the old 1 s default); the end-to-end race scene too; 8-hour soak with 0 errors (memory between 10.8 and 12.1 MB, peak frame 0.79 ms); engine bench, median of five alternating runs, 9 / 30 / 60 AI: 0.064 / 0.303 / 0.757 ms (Beta 1.48: 0.058 / 0.275 / 0.738 ms); long track (60.6 km, 46 AI): 0.324 ms, P99 0.763 ms (Beta 1.48: 0.317 ms, P99 0.726 ms); companion bridge with SpotterEnginer installed: 0.010 / 0.015 / 0.023 ms per frame (9 / 30 / 60 AI), none without it.

## Beta 1.48 — 4 November 2026

Red-flag restart and Safety Car, from the 4 November Monza log (18:11): the Safety Car never left its pit box, the
restart order was not the red-flag order, and the overlay showed no restart position.

### The Safety Car really leads
- AC's AI never drove the Safety Car out of its box, in any deployment (`restee dans la voie des stands`, then an FCY
  fallback). It is now **placed on the track** through CSP, the method already used to spread the AI on a track day:
  - red-flag restart, pit exit known: 200 m after it, the AI waiting in their boxes until it is placed;
  - pit exit unknown: 250 m ahead of the first car out, once that car is 30 m onto the track;
  - ordinary deployment: 200 m ahead of the leader, after the 10 s call;
  - always on a point with no car within 80 m, retried every 2 s; not placed within 15 s: VSC (F1 restart) or FCY, logged.
- It drives at 80 km/h while the first car behind is more than 120 m back, then at its set speed.
- In its last lap, if it misses the pit entry and crosses the line, the green comes there and it is sent back to its box.
- It is only ever parked in its pit box (never across the track after a failed return).
- Log: `voiture de securite: posee en piste a X m, Y m devant <name> (jonction|premiere sortie|meneur)`.

### Restart order frozen at the red flag
- The classification at the red flag, the player included, sets the pit exit, the standing-restart grid, the overlay
  and the overtaking exemption (`drapeau rouge: ordre fige (N voitures), joueur P7 derriere <name>`).
- The restart waits until every AI is at its box, not just in the pit lane.
- Each car leaves its box once the one before it in the order has left and passed its box: at most 20 s of waiting,
  45 s behind the player (`sortie des stands: X attend Y`, `attente maximale`).

### Restart indicator on the overlay
- In the pits: a **RESTART P7** box and *Stay in the pits · restart P7 behind …*, *Wait: … leaves before you*,
  *Go: P7 behind …* (P1: *behind the Safety Car*). On track: a green *P7 · BEHIND D. FERRO* pill, or an amber
  *RETAKE P7: PASS … (ALLOWED)* pill. The session line shows the frozen position. French and English.

### Retaking your place is not an overtake
- During the pit exit, the restart lap and until the line, passing a car classed behind you in the frozen order is
  allowed, for the player and the AI (`reprise: X reprend sa place sur Y`). Passing a better-classed car or the
  Safety Car is still penalised; nothing changes after the line.

### Stops under the red flag
- F1: the tyre change under the red flag counts even before the pit window opens (lap 1).
- GT and Endurance: no work and no stop counted, also for a car that reaches its box after the restart.
- With a compulsory compound change, the player's stop counts only if the compound changed; the player's stops are logged.

### Companion bridge
- Layout v1 unchanged; the new placing phase is reported as `call`.

**Verification**: 625 checks; 129 integration cases; 1,570 mutations, all detected; clean lint, parameter audit; the reference scenes are identical to Beta 1.47; the end-to-end race scene too; 8-hour soak with 0 errors (memory between 9.6 and 10.6 MB, peak frame 1.03 ms); engine bench, median of five alternating runs, 9 / 30 / 60 AI: 0.055 / 0.253 / 0.662 ms (Beta 1.47: 0.053 / 0.249 / 0.637 ms); long track (60.6 km, 46 AI): 0.283 ms, P99 0.595 ms (Beta 1.47: 0.294 ms, P99 0.597 ms); companion bridge with SpotterEnginer installed: 0.007 / 0.011 / 0.016 ms per frame (9 / 30 / 60 AI), none without it.

## Beta 1.47 — 4 November 2026

AI behaviour fixes from the 4 November logs, and CSP display options kept ticked.

### Race starts
- The launch phase no longer ends on a brief yaw blip on the straight (the yaw must be held 0.3 s) or on the app's own
  radar brake read back from the pedal; it ends at the AI's own first real braking, or 2.5 s before the point where the
  pack ahead first braked, and never comes back.
- Front radar before the first braking zone: brake capped at 0.18, and with a car close behind (less than 0.6 s, at
  least 8 m: the same rule for an F1 at 300 km/h and a road car at 100 km/h), a throttle lift only (no brake). On the
  Monza pack scene: radar brakings in the first 10 s 28 → 0. The start log line counts the lifts.
- Standing still on the grid no longer counts as being stopped on track: a car still slow a second after the lights went
  out was an obstacle to avoid, and the cars behind it swerved (AVOID) in the middle of the pack.

### Careful first lap (new setting, Start section, on in the race presets)
The driver's idea: on the first lap everyone is really careful. In a race, at the start and at every restart (green flag
after the safety car, end of a red-flag restart lap, standing restart), every AI drives its first lap as a careful
driver. Every rule is counted in time, never in metres, so it behaves the same for F1, GT3/GT4, road cars and mixed
classes:
- **Gap counted in time**: below 0.8 s to the car ahead, caution rises gently (up to ×1.3 under 0.25 s), never on the
  launch straight; never a brake or a speed limit on a straight.
- **Every braking zone of the lap anticipated**: braking points are learnt live where a car with nobody close ahead
  brakes from 60 km/h or more (no fixed distance, no data needed from earlier sessions); with a car less than 0.8 s
  ahead, caution rises 2 s before such a point or as soon as the car ahead brakes.
- **Radar: throttle lift first.** Above 0.8 s to contact, or on a straight, or with a car close behind: lift only. Below
  0.8 s while braking: a light brake (0.18). A full radar brake only for a contact less than 0.4 s away (a real
  obstacle).
- No defence, no tow-breaking, no dirty-air lift; overtakes only on a real straight, away from braking zones (its own,
  the target's or a learnt point ahead), with 1.5× the usual advantage and a 1.3× longer free corridor.
- Avoidance (AVOID) only for a stopped or very slow car (under 30 % of the AI's own speed, or under the obstacle speed):
  a braking wave or a hairpin is never an obstacle.
- Aggression at most 85 % of the base; overall caution at most 2× the base (start, following, radar and braking
  multipliers stacked up to 3 or 4 and slowed the pack to a crawl into the first corner), except under yellow flags,
  neutralisation or red flag.
- The mode ends for each AI at its first crossing of the line (a crossing in the first 10 s after a restart does not
  count), when the pack has spread around it (more than 2 s ahead and behind for 3 s), after 3 minutes at most, or when
  it enters the pits; it is then released over 3 s. From lap 2 the commands are exactly those of a race without the mode.
- Journal: `premier tour: mode attentif pour N IA (depart|relance|depart arrete)` at the start, `premier tour: fin du mode
  attentif apres X s (… ligne franchie, peloton etire, delai, stands ; N point(s) de freinage appris)` at the end, and a
  `premier tour attentif : …` segment in the minute summary (anticipations, radar lifts and brakes, avoidances refused,
  overtakes held).
- Start bench (tests/startbench147.lua, simplified model of AC's AI: Monza, Spa, a first corner 400 m from the grid, a
  narrow street circuit × F1, GT3, road cars, mixed classes, 24 AI, 3 draws): lap-1 rear contacts 216 → 142 (AC alone
  320), at the first braking zone 137 → 94, avoidances in the pack 29 → 7, radar brakings on straights 66 → 33 (18 of
  them for a contact less than 0.4 s away), lap-1 time +0.5 %.

### Red flag only when the track is really blocked (the driver's decision)
- The red flag now needs at least 3 cars (setting unchanged) stopped for 10 s **because of an incident**: damage, a
  spin, stopped off the racing line (more than 4 m) or off the track, or stopped alone on the track. Undamaged cars
  waiting on the racing line behind a stopped car (the queue behind the accident) never count.
- And the track must be really blocked: where those cars stand (within 40 m), they leave no 2.5 m passage across the
  track width (each car's width plus 0.3 m on each side; checked for both sides of the line).
- Otherwise the race goes on under yellows, VSC or Safety Car as before, by severity. The journal says why, once per
  episode: `pas de drapeau rouge: N voitures arretees dont M dans la file[, piste encore passable]`; the red flag line
  reads `drapeau rouge: N voitures accidentees immobilisees 10 s, piste bloquee`.
- On the start bench (two cars spun at the first corner, 16 scenes × 3 draws), the pile-ups no longer stop the race:
  383 of 384 AI complete lap 1 (before: 255, red flag in several draws with half the field sent to the pits), cars slowed
  by a yellow 163 → 58, rear contacts 175 → 114.

### Double yellow with an unknown pace
- Before the pace is learnt (first lap of a session), the double-yellow speed is relative to the car: 35 % of its top
  speed seen so far, never under the « unknown pace » speed (50 km/h). Before, every car, F1 or road car, was slowed to
  50 km/h through the whole zone after a first-lap pile-up. Cars slowed by the yellow on the start bench: only those
  at most about 350 m (9 s) before the incident.

### Defence, overtaking, yielding
- Defence only against a follower clearly to one side (≥ 0.5 m), at most 20 km/h faster (or ≥ 1.5 s to contact), on a
  real straight with straight ahead, never alongside, on an out-lap, during the pit-exit guard or near the pit junction.
  Every defence is logged (`defense:`).
- Overtake loops: a pair ignored after "target faster" is no longer re-attacked on closing alone without a real
  advantage, and needs 2.5× more closing.
- Practice and qualifying: a yield nobody uses ends after 3.5 s.
- Blue flag: a lapped car's yield is never refused or counted by the anti-zigzag cap; "laisse passer" no longer logged
  twice when the lap gap flickers at the line.
- Pit exit: the lateral offset restarts from zero.

### Strategy and sanctions
- Tyre wear threshold before a stop: default 30 % (was 75 %, never reached at the 1–1.4 % per lap measured in game),
  minimum 10 %; profiles still on 75 % move to 30 % (data revision 20), tuned values stay.
- Undercut and cover also for a mandatory stop still due.
- No track-limits warning within 3 s of a contact (car pushed off).

### Log
- "carburant demande" only when the request changes by 5 L or more; the radar line notes the follower's gap; the
  summary of the last, partial minute is written when the app closes.

### CSP display options (Hide system messages, Hide race flags)
- They now stay ticked while the app is installed and active, also with the game closed, so Content Manager shows them
  ticked. Panic, closing the game, unloading the app or a crash no longer give your original values back.
- Your original values come back when you switch the option off in Overlay › AC displays, switch the app off (APP
  button), turn off the app's flag panel in the profile in use (flags), or when the overlay stops taking over AC's
  messages (messages). An option you ticked yourself is never touched. After uninstalling the app, untick them in
  Content Manager › Custom Shaders Patch › GUI if you want AC's own flags and messages back.

### Track light panels and overlay after a red flag
- After a red flag and a session restart (Monza, 4 November), CSP could keep showing the app's own red (AC's black flag, value 5) once it was handed back; the app then took it for a native AC black flag: panels stuck red, overlay stuck on the black flag, every later yellow or green refused (« drapeau natif 5 »).
- The app now remembers the last flag it wrote. After handing it back, that value still shown is treated as its own (never a native black flag, overwritten when a new colour is wanted); the restore is sent again (3 times, 1 s apart), then AC's start flag is written and handed back. Every new session, restarts included, hands the flag back again. A real AC black flag the app never wrote is still respected.
- The missing « rouge » journal line at that red flag was dropped by the journal rate limit (20 « carburant demande » lines in the same second); those lines are now written only when the request changes.

### Updates and bridge
- The update report names the version that was really running before an in-app update (it could show « Beta 1.45 -> Beta 1.45 » when CSP had kept an older compiled copy of the app).
- Includes the Beta 1.46 companion-app bridge for SpotterEnginer, still inactive unless SpotterEnginer is installed.

**Verification**: 621 checks; 127 integration cases; 1,522 mutations, all detected; clean lint, parameter audit; the reference scenes are those of the 1.47 fixes, except the intended relative double-yellow fallback (identical again with the old fallback); the end-to-end race scene is identical; 8-hour soak with 0 errors (memory between 10.0 and 11.0 MB, peak frame 0.95 ms); engine bench, median of five alternating runs, 9 / 30 / 60 AI: 0.055 / 0.258 / 0.651 ms (Beta 1.46: 0.053 / 0.233 / 0.595 ms); long track (60.6 km, 46 AI): 0.290 ms, P99 0.604 ms (Beta 1.46: 0.281 ms, P99 0.561 ms); companion bridge with SpotterEnginer installed: 0.008 / 0.011 / 0.017 ms per frame (9 / 30 / 60 AI), none without it.

## Beta 1.46 — 4 November 2026

Companion-app bridge for SpotterEnginer, inactive unless SpotterEnginer is installed.

- **Bridge**: when `apps/lua/SpotterEnginer/manifest.ini` exists (checked once at launch), the app opens two shared structures (`ac.connect`, layout v1 in `src/bridge_layout.lua`, identical in both apps) and copies its engine state into them every frame, read only. SpotterEnginer reads them to speak flags, neutralisations, the delta, penalties, the pit window and the AI sanctions and stops.
- **Without SpotterEnginer**: nothing is opened or computed; one journal line « pont des apps compagnes: SpotterEnginer absent, pont inactif ». The AI, the windows and the overlay behave exactly as in Beta 1.45.
- **Isolation**: the bridge never writes into the engine; an error in it closes the bridge alone (one journal line), never the engine or the interface; it is closed when the app unloads.
- **Dev tools**: `tests/devtools.py install` now gives copied files a fresh modification time (CSP kept running Beta 1.44 code after a 1.45 install that preserved the old dates).

**Verification**: 588 checks; 125 integration cases; 1,453 mutations, all detected; clean lint, parameter audit; the reference scenes identical to Beta 1.45 and the end-to-end race scene too; 8-hour soak with 0 errors (memory between 9.5 and 10.6 MB, peak frame 0.85 ms); engine bench, median of five alternating runs, 9 / 30 / 60 AI: 0.055 / 0.254 / 0.647 ms (Beta 1.45: 0.055 / 0.260 / 0.652 ms); long track (60.6 km, 46 AI): 0.306 ms, P99 0.713 ms (Beta 1.45: 0.301 ms, P99 0.713 ms); companion bridge with SpotterEnginer installed: 0.006 / 0.010 / 0.040 ms per frame (9 / 30 / 60 AI), none without it.

## Beta 1.45 — 4 November 2026

No grey frame around the settings window any more: the window has no CSP background or padding, and the app paints its dark background edge to edge.

- **Window**: `manifest.ini` `[WINDOW_0]` gains `NO_BACKGROUND` and `PADDING=0,0`, and loses `BACKGROUND_COLOR=SETUP`. Nothing else changes: same size, minimum size, settings group, no title bar, no scroll bar.
- **When it shows**: CSP reads the window declaration when the game loads the app (`App is loaded … windows: 1` in `custom_shaders_patch.log`); the restart after an in-app update only reloads the script. After updating from the app, the window keeps its old frame until the next game launch.

**Verification**: 588 checks; 124 integration cases; 1,444 mutations, all detected; clean lint, parameter audit; the reference scenes identical to Beta 1.44 and the end-to-end race scene too; 8-hour soak with 0 errors (memory between 7.1 and 7.9 MB, peak frame 3.51 ms); engine bench, median of five alternating runs, 9 / 30 / 60 AI: 0.063 / 0.299 / 0.776 ms (Beta 1.44: 0.065 / 0.285 / 0.731 ms); long track (60.6 km, 46 AI): 0.286 ms, P99 0.624 ms (Beta 1.44: 0.311 ms, P99 0.786 ms).

## Beta 1.44 — 4 November 2026

The AI no longer stays behind you when you slow down or move aside to let it by (practice, qualifying and track day).

- **Never written off after one try.** An AI that gave up passing you because you sped up again (« cible plus rapide ») used to leave you alone for 45 s, then 3 min, then 10 min. Outside the race it now tries again as soon as you slow down; in the race nothing changes.
- **Invitations in gentle corners.** Outside the race, moving aside in front of an AI now invites it past in a gentle corner too (up to about 0.4 g), not only on a straight. The lateral gap counts once the part due to the curve itself is taken off, so a car simply following the bend is never taken for an invitation. In the race, invitations still need a straight.
- **A crawling player is passed.** Below 30 km/h the AI could neither treat you as an obstacle (under 25 km/h) nor overtake (30 km/h minimum). Outside the race, behind a player clearly slower than its own pace here, it may now pass at your speed, and the courtesy rule (no counter-attack right after you passed it) no longer holds it back once you slow down clearly.
- **Log**: `invitation du joueur non suivie` now names two more reasons, `joueur plus rapide` (you were pulling away) and `virage` (corner tighter than 0.4 g outside the race). A car held behind you or alongside you is no longer reported as a « slow vehicle ahead » (`vehicule lent devant le joueur … 0 m devant`). At the pit exit, an AI no longer « waits » for the car that has just left the pit lane in front of it (`attend … dans 0.0 s`, then `repart apres 0.0 s`).

**Verification**: 587 checks; 124 integration cases; 1,441 mutations, all detected; clean lint, parameter audit; the reference scenes identical to Beta 1.43 and the end-to-end race scene too; 8-hour soak with 0 errors (memory between 9.7 and 11.0 MB, peak frame 0.68 ms); engine bench, median of five alternating runs, 9 / 30 / 60 AI: 0.053 / 0.240 / 0.618 ms (Beta 1.43: 0.054 / 0.254 / 0.640 ms); long track (60.6 km, 46 AI): 0.291 ms, P99 0.640 ms (Beta 1.43: 0.272 ms, P99 0.626 ms).

## Beta 1.43 — 4 November 2026

AI sanction notices redrawn on the overlay as in the mockup.

- **AI sanction notices** get their own overlay panel, like the Safety Car and restart badges:
  - a badge with the code: DT drive-through, SG stop-and-go, +N time penalty, CUT throttle cut, POS give the place back; a black square with a white edge for a black flag;
  - the AI driver's name as the title, the sanction and its reason below (« Drive-through (jump start) », « +5 s (track limits) »);
  - a short label on the right of the session line: Sanction, Give the place back, Black flag.
- The panel takes the band only when it is free: nothing shown, or simple information (green, start, lap, update). Under one of your flags, the flag keeps the band and the notice goes to the session line, as before.
- Same timing and limits as before: one notice every 6 s at most, black flags always, and only when the overlay takes over AC's messages. The app's own AC message is never shown twice, and the log is unchanged.

**Verification**: 578 checks; 124 integration cases; 1,429 mutations, all detected; clean lint, parameter audit; the reference scenes identical to Beta 1.42 and the end-to-end race scene too; 8-hour soak with 0 errors (memory between 9.7 and 10.9 MB, peak frame 0.69 ms; Beta 1.42 on the same machine the same morning: 9.3 to 10.6 MB, 0.75 ms); engine bench, median of five alternating runs, 9 / 30 / 60 AI: 0.052 / 0.237 / 0.613 ms (Beta 1.42: 0.052 / 0.243 / 0.629 ms); long track (60.6 km, 46 AI): 0.277 ms, P99 0.601 ms (Beta 1.42: 0.307 ms, P99 0.675 ms).

## Beta 1.42 — 4 November 2026

AI race strategy and AI sanctions, breaking the tow and dirty air, tyre warm-up and wear, progressive failures and last-laps urgency: two new settings sections (**AI strategy**, **AI sanctions**) and new subgroups in **Overtaking** and **Weather**, all in the built-in presets.

- **AI strategy** (race): each AI plans its own stops from its tyre wear, its fuel and the laps left, with a random strategist character (cautious to bold), undercut and overcut against its direct rivals, refuelling for the next stint, and a stretched last stint rather than a stop one or two laps from the flag.
- **Progressive failures** (race, rare): a leak, overheating, a slow puncture or a battery drain lowers the pace gradually; the AI goes to the pits, is repaired, and is never parked on the track.
- **Out-lap warm-up and tyre wear**: a slightly slower out-lap after a real stop; more lock-ups on worn, asymmetric front tyres at the end of a stint, each adding a small flat spot.
- **Breaking the tow, dirty air, last laps**: one move on a long straight to break a direct rival's tow; a slight throttle lift and quicker micro-corrections in a car's wake in corners; more aggression and an earlier defence in the last laps against direct rivals only.
- **AI sanctions**, the same rules as yours: track limits (invalidated laps in practice and qualifying; warnings then time penalties in the race), a gradual throttle cut for a corner cut with a time gain, jump start, pit-lane speeding and pit-exit line (drive-through, stop-and-go or time penalty), wrong way and ignored penalties (black flag, car parked at its box), and giving a place back after an off-track overtake.
  - Honest note: AC cannot give its own penalties to an AI nor change its results. Time and unserved penalties go to the app's **corrected classification** (Diagnostic, journal, race recap). An AI drive-through is a pit call without service: AC's AI still stops briefly at its box. AI invalidated laps exist only in the journal and the Diagnostic.
- **Safety first**: a throttle cut only on a straight, never with a car closing behind; no sanction for an off caused by the app's own manoeuvre or under a yellow flag; a place where the AI line itself leaves the limits is ignored and its warnings taken back; a penalty the AI cannot serve (pit lane never used by the AI) becomes a time penalty; unticking a section or a switch stops what is under way.
- **Fixes found by a full race simulation**: an AI is no longer taken for an abnormally slow car after a standing start (its usual pace ratio is bounded); a strategist no longer pits one lap from the flag nor covers a rival with fresh tyres; a penalty pass is never counted as a stop.
- **Fixes from adversarial reviews**:
  - Sanctions: a jump start is counted once (sustained movement), unticking a section stops what is under way, safer throttle cuts (straight, closing speed, hysteresis), give-backs only between cars on the same lap, no black flag for a penalty the app could not ask to serve, a correct corrected classification with lapped cars, track-limit penalties never lead to a disqualification, the throttle always returns exactly to normal, and a disqualified AI is parked only at its box.
  - Strategy: no useless stop in the last laps (stop need decided on raw capacity), new tyres fitted at strategy stops and no repeated stop that changed nothing, a shared and stable pit-call limit, stops held until the mandatory window opens, no fuel learning under neutralisation, critical fuel always called, tyre wear used only once its scale is checked in game.
  - Tow and urgency: the tow move goes away from the follower and never towards the forced overtaking side, never against a faster or overtaking follower or you, returns before the braking zone, never followed by a defence on the same straight; urgency counted on each car's own laps; tow and dirty-air counters in the minute summary.
- **Fixes from a review of the fixes** (interactions between rule stops, strategy stops and penalty passes): a penalty pass no longer restarts the maximum-stint clock and never takes fuel, even when a rule stop falls due in the lane; a penalty waits for a rule or strategy stop that is due, and a new penalty call respects the shared pit-call limit; critical fuel is judged after the after-stop check (no extra stop right at the pit exit); fuel is judged only after a fuel stop (never after a failure stop); an unneeded stop request not yet called is withdrawn; overcut and reaction reset at any box visit; the tyre-wear probe counts laps observed since it started (app reloaded mid-race); a stop under a red flag never abandons tyre stops; no tyre forced in the wet when the app does not manage the weather; laps left of a timed race from the car's own pace, as for fuel; flat spots reset only when new tyres were fitted; no checkpoint save on every throttle write.
- **Note**: the out-lap warm-up and the level part of a failure act through the AI level and need the **General** section ticked; the throttle part of a failure works either way.

**Verification**: 574 checks; 123 integration cases; 1,418 mutations, all detected; clean lint, parameter audit; the three reference scenes identical to Beta 1.41 byte for byte with every new setting off and with them on; a new end-to-end race scene (12 AI, 12 laps: fuel, tyre wear, jump starts, cuts, pit speeding, wrong way, failures, tow, last laps, finish) with safety checks on every frame; 8-hour soak with 0 errors (memory between 8.6 and 9.7 MB, peak frame 0.63 ms); engine bench, median of five alternating runs, 9 / 30 / 60 AI: 0.051 / 0.234 / 0.588 ms (Beta 1.41: 0.046 / 0.215 / 0.571 ms); long track (60.6 km, 46 AI): 0.278 ms, P99 0.523 ms (Beta 1.41: 0.241 ms, P99 0.480 ms). Not yet checked in the game: see docs/VALIDATION.md (AI strategy and sanctions in a real race).

## Beta 1.41 — 3 November 2026

AI traffic fixes from an exhaustive audit of the 3 November track days (Fonteny, Isle of Man 60.6 km, Nordschleife Touristenfahrten): slow damaged AI, overtaking loops, pit-exit collisions and the anti-zigzag count.

- **Slow damaged AI:**
  - What was wrong: an AI crawling at 30 km/h where its class runs at 200 (damage) was too fast to be an obstacle and too slow to be overtaken, so a queue formed behind it for minutes. The app did not brake those cars: they were damaged by AC (suspension, body).
  - What changes: the car at the head of such a queue (below 60 % of *its own* usual pace, so a slow road car among GT cars is never concerned) becomes an obstacle the cars behind drive around after 5 s, and can be passed at any speed. It slows no further when it yields.
  - Damaged (suspension or body) and slow for 30 s, it is brought back to its pit in track day, practice and qualifying (the move itself repairs it), or called in during a race (once per session when the Rules tab is unticked, since such a stop repairs nothing).
  - In track day, practice and qualifying, a damaged AI that reaches its pit by itself is now repaired there.
  - A new log line `IA lente a contourner:` says when a slow AI becomes an obstacle. A slow spot that ends before 5 s is never added to the next one.
  - Until an AI's own usual pace is known (its first 20 s of free driving), the slow-AI line of Beta 1.39 is still written from its class pace, for the log only: nothing is commanded then.
- **Overtaking loops:**
  - What was wrong: up to 100 % of the attempts in a session ended because the target was faster, the same two cars trying up to 16 times.
  - What changes: an AI now overtakes a yielding car or the car holding it up only if that car is not pulling away and the AI is really faster at that spot (its learned free pace, 3 % margin).
  - After a failed attempt the pair is left alone for 45 s, then 3 min, then 10 min. This wait never delays a blue flag or a yield to a faster class.
  - An AI no longer yields to an equally fast AI that is merely close behind. A yield another AI does not use ends after 6 s on a straight; a yield to you is never ended that way.
  - While yielding, the AI's top speed on the straights is held 8 km/h under its usual pace, so the follower can get by. In track day with the Traffic tab, its speed limit then rises back gradually after the yield, at the Traffic tab's usual rate.
  - The overtaking corridor (free space needed ahead) is judged on the free pace only behind an abnormally slow AI; elsewhere it is unchanged.
- **Long tracks:** the learned pace now has one point every 50 m at most (Isle of Man: 1,213 points instead of 400).
- **Pit exit:**
  - The app learns where the pit lane joins the track.
  - Cars moving in the last 100 m of the pit lane (or rolling within 30 m of the merge) are seen by the cars on track (forward radar, avoidance). A car stopped in the pit lane, you included, is not.
  - **Track day only:** an AI driving out of the pit lane, past its own pit box, waits at the end of the lane, 10 s at most, while a car on track will reach the merge within about 5 s. It uses the same native stop as the hold in the pit box; the app still sends no line, speed or level command in the pit lane. In practice, qualifying and races, the pit exit stays AC's.
  - The first pit exit of each session is not covered yet: the merge point is learned from it.
- **Anti-zigzag limit:** a return to the AI's own line is no longer counted as a move to the other side, and a target frozen on the current offset (braking, car alongside) is never counted.
- **Track day:** the Safety Car is identified before the AI are spread on the track, so it is never placed on track and sent back.
- **AC's cut and penalty banners shown once:**
  - What was wrong: in your Beta 1.40 sessions, AC still drew its red banners *CUT DETECTED: LAP WILL NOT COUNT* and *PENALTY, SLOW DOWN FOR 9 SECONDS OR SLOW DOWN TO 35 KMH* although the app had ticked CSP's **Hide system messages** (and CSP had re-read it). The overlay showed them too, so you saw them twice.
  - Honest note: CSP has no option or function that hides these banners; AC keeps drawing them.
  - What changes: the overlay no longer shows AC's cut and penalty messages again (cut, slow-down, drive-through, stop and go, jump start, disqualification; matched on AC's own texts, any case). Every other message (other apps, votes, assists) is still shown as before. They are all still written to the session log, with one line per session: `messages d AC: penalites et coupes laissees a l affichage d AC (CSP ne permet pas de les masquer)`.
  - The overlay's own flags, signals and infractions are unchanged, and so are the app's own announcements (its *Penalty* messages in English are recognised as its own and still shown).
  - Limit: a message from another app that starts with *Penalty* or names a drive-through, a stop and go, a jump start or a disqualification is treated like AC's and not shown again (it stays in the log).
- **Track light panels (Melbourne 2026 layout):**
  - What was wrong: the panels stayed green under the app's yellow flags (log `panneaux lumineux du circuit: non detectes`). The layout's configuration includes its flag panels with paths such as `../../common/…`, and the app skipped every include containing `..`.
  - What changes: included files are now found the way CSP finds them: from the folder of the file that includes them (`..` allowed), `common/…` in CSP's track configurations, and `extension/…` also from the Assetto Corsa folder. A file is read only if it stays inside the track's own folder or CSP's configuration folder; absolute paths and anything outside are refused.
  - At most 64 files and 8 MB are read, once per track. When nothing is found, the log says how many files were read and how many includes were not read, and why.
  - On the author's installation, 25 of 46 tracks are now detected (76 of 151 layouts, 68 before): the 2026 layouts of Melbourne, Baku, Barcelona, Silverstone, Montreal, Monza, Shanghai and the Red Bull Ring.
- **Session log:**
  - **Minute summary:** contacts now counts real contacts between cars; yields where nobody passed are counted apart from completed ones.
  - **Slow AI lines:** the slow-AI line gives the AI's usual pace, its position, its pedals and the reason the episode ended.
  - **Plain-language reasons:** every overtake end reason is in plain words.
  - **Frame cost:** the cost per frame is measured again (with a fallback clock), and the clock used is logged.
  - **Pit exit:** new `jonction des stands:` lines.
- **No new setting:** settings, profiles and presets are unchanged.

**Verification**: 487 checks; 122 integration cases; 1,230 mutations, all detected; clean lint, parameter audit; golden scenes changed only as intended (*cible plus rapide* share of the attempts: track day 4 % to 0 %, race with 30 AI 24 % to 6 %, race with 60 AI 17 % to 4 %; completed passes stable or slightly up); 8-hour soak with 0 errors (memory between 8.2 and 9.5 MB, peak frame 0.99 ms); engine bench with 30 AI, median of five alternating runs: 0.218 ms (Beta 1.40: 0.221 ms); long track (60.6 km, 46 AI, 1213 pace points, pit exit merge learned and holds running), median of five alternating runs: 0.254 ms, P99 0.568 ms (Beta 1.40: 0.206 ms, P99 0.484 ms). Not yet checked in the game: the targets above come from decision-rule tests and must be confirmed with real session logs (see docs/VALIDATION.md), and the pit exit hold has not run in the game yet.

## Beta 1.40 — 3 November 2026

AC's own displays that the overlay takes over are now hidden while the app is active (your request: *every basic Assetto Corsa function we take over must no longer be shown*).

- **AC's top message banner** (*CUT DETECTED: LAP WILL NOT COUNT*, assists…) stayed on screen although the overlay already showed it: `ac.blockSystemMessages` does not hide it. The app now ticks CSP's own option **Hide system messages** (`Documents/Assetto Corsa/cfg/extension/gui.ini`, section `[HIDE]`) while the overlay takes over the messages.
- **AC's own flags** (top left corner): the app ticks CSP's **Hide race flags** while it is active. This also allows red on the track light panels.
- **Your settings are kept:**
  - an option you already ticked is never touched;
  - before the first write, the app saves the original file and values in its own state file (`cfg/extension/state/ACAdvancedIA-cspgui.ini`, never read by CSP), so a crash loses nothing;
  - the values come back when the app, **PANIC** or the switch stops hiding: the original file byte for byte when nothing else changed it, otherwise only the two keys;
  - a value you change yourself while the app holds it is left as it is;
  - no `.bak` is left behind, and there are at most 8 writes of `gui.ini` per game session (no write loop).
- **When it takes effect:**
  - if CSP re-reads `gui.ini` during the session, at once;
  - otherwise at the next game launch. The window says so, and the options are then kept until that launch, because restoring them on exit would mean they never apply.
  - Until CSP has applied **Hide race flags**, the app still counts AC's flags as shown: no red (AC's black flag) on the panels. **TO CHECK** says *effective at the next game launch*.
- **The test message also checks CSP's option:**
  - once it applies, a test message must still reach the overlay;
  - if it does not, the option is restored, the choice is kept, and the window says so;
  - ticking the switch again retries.
- **Overlay › Assetto Corsa displays:** two new switches, both on by default.
  - **Hide AC system messages (CSP option)**;
  - **Hide AC's own flags (CSP option)**;
  - a status line under them: waiting for CSP, next launch, applied, cannot be changed, or messages lost.
- **Other AC HUD elements stay as they are:** fuel, starting lights, damage, leaderboard, proximity, mirror, wrong way and ping. The overlay does not fully replace them:
  - fuel is shown only once its consumption is known;
  - the start lights only for the app's own standing restart.
  - Only the session box was already hidden.

**Verification**: 453 checks; 122 integration cases; 1,159 mutations, all detected; clean lint, parameter audit; golden scenes identical to Beta 1.39; 8-hour soak with 0 errors (memory between 7.6 and 8.8 MB, peak frame 1.17 ms); engine bench with 30 AI, median of five alternating runs: 0.210 ms (Beta 1.39: 0.223 ms). Not yet checked in the game: whether CSP's *Hide system messages* removes the *CUT DETECTED* banner, and whether CSP applies it live or at the next launch (see docs/VALIDATION.md).

## Older versions

Beta 1.39 and older, the 1.x.y versions and the release candidates are in the changelog archive,
[docs/HISTORY.md](https://github.com/VincentChevalier44/AdvancedIA/blob/main/docs/HISTORY.md) (in the repository, not
shipped with the app).
