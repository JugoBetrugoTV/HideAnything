# Changelog

All notable changes to Hide Anything.
Thanks to everyone who reported issues — almost every fix below started as a
user report.

---

## 1.11.1

Update for patch 12.1.7, plus a round of fixes.

### Changed
- **Interface number for Retail 12.1.7** added.
- **Frames that appear late are handled.** A hidden window that is only created
  long after login (load-on-demand Blizzard windows, other addons) is now hidden
  as soon as its addon loads; opacity and auto-hide rules follow too. Before,
  Hide Anything gave up a few seconds after login.
- The Wago link in the About tab and in `/hide bug` uses the readable address.

### Fixed
- **Specialization profiles on clients without the old spec functions.** The
  game moved them to `C_SpecializationInfo`; without the old names, the
  specialization rows and the automatic switch were missing.
- **Fade animation:**
  - A fade-out that ended just after combat started could cause a "blocked
    action" message. The frame now stays invisible and is hidden after combat.
  - Showing a frame (or "Show all") while it was still fading out did not work:
    it was hidden again when the fade ended.
  - With mouseover reveal on, a frame that faded back in kept ignoring the
    mouse, and the minimap stayed blank.
- **Undo / redo:**
  - Loading a profile can now really be undone and redone. The step was recorded
    but did nothing.
  - Undoing a hidden texture no longer adds a new step and clears redo.
  - Lock mode can no longer be bypassed with undo.
- **Auto-hide rules work right after a frame is shown again.** For a frame that
  was hidden at login, they only came back with the next /reload.
- Removing an own frame from the list no longer opens its window if it was closed.
- **"Hide login messages" now also hides friend online / offline messages**, as
  its description says. They were never recognized.
- Frames and textures that were still being retried after login are no longer
  hidden if you showed them or changed profile in the meantime.
- The `_AutoSave` profile now includes the frames marked for mouseover reveal.
- If a Blizzard function is missing after a patch, only the option that needs it
  is affected; the rest of the addon still starts.

## 1.11.0

### Added
- **Profiles per specialization** (Retail, MoP Classic): Settings > Automatic
  profiles > Specializations, or `/hide auto spec <profile>`. The profile loads
  when you switch to that spec. Spec choices are per character; a situation
  (open world, dungeon, raid ...) that has its own profile comes first.
- **Report a bug:** `/hide bug` (also `/hide report`) and a button in the About
  tab open a copy window with the GitHub and Wago links and the diagnostic
  report to paste.
- **Wago and GitHub in the About tab.** A click on a link line (also Twitch and
  Discord) opens it in a copy window, since the game cannot open a browser.
- The doctor report names the active spec and its profile.

### Fixed
- **Window size moved the window.** Changing the size slider shifted the
  window (bigger: right and down). Its top-left corner now stays in place.

### Behind the scenes
- The tests are now part of the repository and run on GitHub for every push
  and before every release.

## 1.10.1

### Changed
- Hide Anything is released on Wago and GitHub only. Links and texts in the
  README, license and changelog now point there.

## 1.10.0

Feature release: automation per situation, quicker commands, more conditions.

> **New home: Wago and GitHub.** From this version on, Hide Anything is
> released only on Wago and on GitHub (Releases page). Bugs and ideas: open a
> GitHub issue (paste
> `/hide doctor copy`) or comment on the Wago page.

### Added
- **Frame identifier: `/hide id`.** Names *every* frame under the mouse, so you
  can find the exact name of something the picker does not catch - no more
  digging through `/fstack`. A small list next to the cursor shows every named
  frame there, innermost first, with its size and whether it is hidden,
  protected or already in the list. It also finds frames that ignore the mouse
  (like TomTom's arrow) and frames of other addons.
  - The mouse wheel or Up/Down marks a frame (a box shows which one), a click
    hides it, **Shift-click adds it to Own frames** without hiding it, so its
    auto-hide options can be set.
  - It is the picker's hover mode, so it is also one click away inside the
    picker (the button is now called "Identify frames"); `/hide identify` works
    too.
  - It reads the frame list only while it is open and only every few seconds,
    so it costs nothing the rest of the time.
- **Settings: more control, clearer shortcuts.**
  - **Window size** (Settings > Look & feel > This window): 70% to 125%. It is
    applied when you let go of the slider and again every time the window
    opens; "Reset options" sets it back to 100%.
  - **Reset window**: puts the window back in the middle of the screen at its
    normal size, e.g. when it was dragged half off the screen.
  - **Fade duration** under the fade animation (0.1 to 1.5 s, default 0.3 s);
    dimmed while the fade is off.
  - **Shortcut clashes are shown.** A shortcut row gets an orange line when its
    key is also another Hide Anything shortcut (only one of them works) or a WoW
    key binding (the shortcut takes the key first), with the binding's name.
  - Shortcuts read the way the game writes them ("Strg-Z" on a German client).
  - The settings page now grows with the window instead of leaving the extra
    width empty; its texts re-wrap to the new width.
- **Automatic profiles.** A profile can now load itself when you change
  situation: open world, dungeon, raid, battleground or arena. Set them in the
  new **Settings > Automatic profiles** card (click = next profile,
  right-click = previous) or with `/hide auto raid MyRaidProfile`
  (`/hide auto` lists them, `/hide auto raid none` clears one).
  - Switches only when the situation actually changes (and once after login),
    so a profile you loaded by hand is not overridden every time you zone.
  - Never in combat (postponed until it ends) and never in lock mode.
  - Hide sets can be edited freely: when an automatically managed profile is
    left, its current state is written back into it first, so nothing you hid
    while it was active is lost. A switch away from any other state goes into
    the undo history.
  - Profiles used this way are tagged in the profile list, and a deleted or
    renamed profile is followed/cleared automatically.
- **`/hide toggle <frame>`** hides a frame if it is shown and shows it if it is
  hidden - made for macros. Partial names work (`/hide toggle minimap`); when
  more than one frame matches, the candidates are listed instead.
  `/hide toggle` without a name still opens the options panel.
- **`/hide find <text>`** searches the frame catalog by technical or localized
  name and shows which matches are currently hidden.
- **Profiles can be copied and renamed**: a **Copy** button in the profile list,
  and `/hide profile copy A > B`, `/hide profile rename A > B`.
- **Four new conditional hides** in a frame's context menu: hide while **in a
  group**, **flying**, **swimming** or **stealthed**. They combine with the
  existing mounted / vehicle / pet battle conditions and travel with profile
  export and import.
- **Favorites.** Right-click a frame in the list and choose **Favorite** (or
  `/hide fav <frame>`; `/hide fav` alone lists them). Favorites appear in a
  quick-access block at the very top of the frame list - one click hides or
  shows them, no scrolling through sections. Frames only; the block shows up to
  8, sorted by name.
- **Focus mode.** `/hide focus` hides every frame in the list **except your
  favorites**; the same command again puts back exactly what was hidden
  before. Also a button in Settings > Safety (and on the Overview) and an entry in the
  minimap button's menu. Only frames are touched - CVars, textures, opacity and
  auto-hide rules stay as they are, and frames Hide Anything must not touch
  (protected ones, Edit Mode, its own windows) are never hidden. The previous
  state is stored with your saved data, so the mode survives a `/reload` or a
  logout and the way back still works. Showing everything or loading a profile
  is a deliberate new state and ends the mode (a safety copy is made first;
  an automatic profile switch leaves it alone). Needs at least one favorite
  that exists in your client - it says so otherwise. Refused in combat, in lock
  mode and during a peek. Changes you make while it is on are not kept when you
  turn it off.
- **Eight more hide conditions**, in a new **Conditions...** sub-menu of a
  frame's right-click menu: hide with a target, without a target, with a
  hostile target, with a pet, without a pet, while dead, indoors, outdoors.
  They are the same secure macro conditionals as "mounted" or "in a group" and
  combine with them and with combat hiding. The sub-menu stays open while you
  toggle several, shows a count on the main menu, and the main menu is short
  again. (The menu's items are now recycled instead of created anew on every
  open.)
- **Two new presets:** **Streamer / Privacy** (chat windows, Battle.net and
  friend popups, mail notice, minimap) and **Raid Focus** (keeps unit frames,
  bars and chat; hides tracker, banners, zone text, bags, micro menu).
  Applying a preset no longer prints a "not found" line for every frame the
  client does not have; it skips them and says how many in one line.
- **Peek and Roll Back in the minimap button's menu**, and a **"What's new"**
  note in chat once after an update to a release line that has one (1.10): not
  on a fresh install, not again on patch updates. It follows the login-message
  option.
- **Mouseover reveal for a single frame.** The general "Mouseover reveal"
  option applies to every hidden frame. Now one frame can be set on its own:
  right-click it in the list > **Reveal on mouseover** (or `/hide mouseover
  <frame>`; alone it lists them). Hide the action bar, keep everything else
  hidden for good, and still get the bar when the mouse goes to it. While such
  a frame is hidden it is faded out instead (invisible, its buttons switched
  off) and fades in when the cursor is over it, exactly like the general
  option does for all frames. The marks are saved per profile; the general
  option still covers everything when it is on. Unmarking returns the frame to
  plain hidden.
- **`/hide doctor`** prints a diagnostic report: addon and client version,
  what is hidden and how (alpha only / OnShow hook / full hooks), what state
  each hidden frame is really in (shown, alpha, protected, mouse off ...),
  frames hidden in the list but visible anyway, other addons loaded that manage
  the same frames (Bartender, Dominos, ElvUI ...), and whether the taint log is
  on. `/hide doctor copy` shows it in a window to paste into a bug report. The
  report is always English so it reads the same in every comment.
- **Option "Login message"** turns off the "Hide Anything loaded" chat line.
- **Safety copies and rollback.** Before anything that throws the current hide
  set away - Show all, a full reset, loading a profile or preset, an automatic
  profile switch - the set is kept (the last 5 distinct states). `/hide backups`
  lists them, `/hide rollback [number]` brings one back, `/hide backup` makes
  one by hand. A rollback is itself backed up, so it can be undone the same
  way, and a full reset no longer takes the copies with it. Options are not
  part of a safety copy and are never changed by a rollback.
- **`/hide peek [seconds]`** shows everything for a few seconds (default 8, up
  to 60) and then hides it again - a quick look at what the UI really looks
  like. The real set is written to the saved data first, so a `/reload`, crash
  or logout during a peek cannot lose it: it is put back at the next login. If
  the timer runs out in combat, the frames are re-hidden when combat ends.
  Running `/hide peek` again ends it early. Frames hidden *during* a peek are
  not kept.
- **Automatic profiles per character.** New switch "Separate for each
  character" in the Automatic profiles card: every character then keeps its
  own choices (the profiles themselves stay shared across characters).

- **Totem Bar** (`MultiCastActionBarFrame`) is now in the frame list for
  Shamans, in the Action Bars section. It is offered only on clients that
  actually have that bar. The existing "Totems" entry is now called **Totem
  Timers** to make clear it is the small duration icons, not the bar. (Thanks
  to the user who asked.)

- **The raid leader panel is now easy to find.** It was already in the list
  as "Raid Frame Manager", a name few people search for. It is now called
  **Raid Control Panel**, and the search box and `/hide find` also match
  "raid frame manager", "raid manager", "ready check" and "raid assist"
  (new catalog `alias` field). If the entry is missing on your client, run
  `/hide forever` - it lists catalog frames the client does not have.

- **About 105 more things to hide**, in the new file `CatalogExtra.lua`. Each
  one is offered only if your client really has it (frame, CVar or texture),
  so nothing shows up that cannot work, on WoW Forever, Retail or Classic:
  - **Class Resources** (new section): Holy Power, Soul Shards, Arcane Charges,
    Chi, Stagger, Essence and the combo points of Rogue, Druid and Classic.
  - **Micro Menu Buttons** (new section): every button on its own - Character,
    Professions, Talents, Spellbook, Achievements, Quest Log, Guild, Social,
    Group Finder, Collections, Adventure Guide, Housing, World Map, Game Menu.
  - **Frames:** Blizzard Damage Meter, Encounter Warnings, FPS display, Leave
    Vehicle button, bar page arrows and number, modern bar gryphons and border
    art, latency bar, XP/reputation bars (Classic), keyring, chat channel /
    scroll / voice buttons, Battle.net toast popup, weapon enchant buffs, target
    / focus / pet cast bars, compact and Classic party frames, pet happiness,
    low-health screen edge, minimap top bar / zone / tracking / difficulty /
    mail icons / zoom buttons / queue icons, Classic quest trackers and timer.
  - **CVars:** more floating combat text (pet damage, DoTs, absorbs, resists,
    spell mechanics, all auto-attacks), enemy guardian / totem nameplates,
    off-screen target plate, aggro-loss flash, threat percent, hostile /
    interactive / special NPC names, enemy totem names, sound in background /
    reverb / DSP / pet battle music, auto-place new spells, free bag slot
    counter, Cooldown Manager system switch, raid aggro highlight / incoming
    heals / tank-assist / pets, party background, Battle.net toasts, new player
    tips, unit frame value text.
  - **Border art and icons:** player / target / pet frame borders, resting, PvP,
    leader and combat icons, minimap top border, chat background, action bar
    background.
  - **And a second batch (about 55 more):**
    - *Objective Tracker Parts* (new section): Quests, Campaign, Achievements,
      Scenario / Dungeon, Bonus Objectives, World Quests, Tracked Recipes,
      Traveler's Log, Adventure - hide single blocks of the tracker instead of
      all of it.
    - *Modern unit frame parts:* player / target / focus portraits and border
      art, portrait hit numbers, status glow, leader / combat / role icons,
      group number, target reputation colour bar.
    - *Classic unit frame parts:* frame and name backgrounds, target PvP /
      leader / raid-marker icons, player and target name and level text, group
      indicator.
    - *Banners and buttons:* event toast banners, encounter timeline, GM ticket
      button, player choice button, minimap backdrop / compass ring, old
      landing page button.
    - *CVars:* soft-target icons (enemy, friend, interact), silhouette behind
      objects, threat warning sounds, own / others' armor sounds, value text on
      player / target / pet / party frames, dungeon-entrance and pet-tamer map
      pins.
  - **A third batch (about 25 more):**
    - *Tooltips* (new section): the health bar in unit tooltips, detailed
      tooltips, automatic gear comparison.
    - *Classic bars and frames:* stance bar (Classic and TBC names), pet bar,
      action bar art frame, consolidated buffs, second XP / reputation bar,
      player and target health / mana text, PvP timer text.
    - *Modern frame parts:* portrait corner icon, target threat number, target
      raid marker / leader / PvP icons, buff collapse button.
    - *Chat:* the "jump to bottom" button, class-coloured chat names, mouse-wheel
      scrolling.
  Dotted names such as `MinimapCluster.Tracking` now count as present when the
  parts exist, so they can be offered like any other frame.

### Changed
- **The whole window is redesigned.** All four tabs now share one look: a page
  header (icon, title, a line on what the page shows), content in cards, the
  same buttons, switches and tiles. Nothing was removed; every control of the
  old window is still there.
  - **Window:** 640 x 600 instead of 580 x 560; tabs carry an icon; the status
    bar shows the active profile, focus mode and lock mode next to the hidden
    count.
  - **Frames tab, sidebar:** search on top; the views *All frames*, *Hidden*,
    *Favorites*, *Recent* and *Own frames*; then one entry per category with
    its icon and an orange count of what is hidden in it (scroll with the
    mouse wheel). *Show All* and *Reset All* sit at the bottom, always in
    reach. The last view is remembered.
  - **Frames tab, page:** one card per category; rows show the readable name
    and, under it, the technical name with edition / type tags and the
    opacity; an orange bar marks hidden entries, a star marks favorites.
    Categories still fold in *All frames*. A search looks through every
    category (inside *Hidden* only through hidden entries) and says how many
    results it found. The frame picker and the highlight switch sit in the
    page header.
  - **Favorites, recently hidden, frames hidden by name** each have a view
    instead of a short block above the list; *Own frames* holds the
    add-by-name field (with a line on Add vs. Hide), the custom frames and
    the frames hidden by name.
  - **Profiles tab:** a *Save & load* card (name field, Save / Load / Delete /
    Export / Import in one row), a card with one row per profile (name, tags
    for *active* and the situations it loads in, what it holds, when it was
    saved; Load / Copy / **Export** / Delete) and the presets card. A click on
    a profile row puts its name into the field.
  - **About tab:** tiles for hidden frames, profiles, entries in this client
    and lock mode (they update whenever the tab is shown, before they were
    counted once), info & community, features in two columns, the commands
    (now including peek, focus, favorites, roll back and doctor) and actions,
    plus a */hide doctor* button.
- **The Settings tab is redesigned from scratch.** Every option is still there
  and works exactly as before; the page around them is new:
  - **Sidebar** with an icon per page: Overview, General, Look & feel, Keys,
    Auto profiles, Clutter, Safety. It stays in place while the page scrolls,
    and the last page used is remembered.
  - **Overview page:** tiles for hidden frames, active profile, focus mode and
    safety copies (each one a click away from its tab or page), quick actions
    (frame picker, peek, focus mode, save a copy), how many options differ from
    the defaults, the client and version, and a note with an Unlock button
    while lock mode is on.
  - **Pages are split into small cards** (for example General: Buttons /
    Behavior / Frame picker), each page with a title and a line on what it is
    for. Options that only matter while another is on (mouseover opacity) sit
    indented under it and are dimmed while it is off.
  - **Search in the sidebar** looks through every page at once; each hit shows
    which page it lives on, and a page or card name lists all of its options.
  - **Changed options are marked** with a small dot, the sidebar counts them
    per page, and a **"Reset page"** button appears on pages with changes.
    **Right-click** any option to put just that one back ("Reset options" in
    the sidebar still resets everything).
  - **Roll back is a list:** every stored safety copy is its own line with a
    Restore button, instead of a button to click through the copies.
  - **Frame highlighting** (the switch above the frame list) is also on the
    General page now.
  - Auto profiles show a hint with an "Open profiles" button while no profile
    is saved yet.
  View state is stored beside the settings, not in them, so profiles never
  carry or overwrite it.
- `/hide help` is grouped (everyday / selecting / profiles / other) instead of
  one long list.
- `/hide status` now also shows how many frames use combat, out-of-combat,
  conditional, opacity, CVar and texture rules, and the automatic profiles.
- `/hide list` and `/hide profiles` are sorted alphabetically (they changed
  order from one call to the next); `/hide list` shows the readable name next to
  the technical one plus [C] / [O] / opacity tags.

- **World Text / XP Popups (beta)** in the Combat Text section, for the purple
  "+XP" text that appears over your character. That text is not combat text -
  Blizzard draws it as world text - so none of the combat-text switches
  (including the ones from MSBT's own Blizzard toggle) reach it. The only
  workaround reported so far is a very large world text scale, which pushes it
  out of view; this entry does that (`WorldTextScale_v2` = 1000) and puts your
  own scale back when you show it again. **Not verified in the game client** -
  that is why it is marked beta. It affects all world text (stagger numbers
  and the like), not only XP. Offered only where the client has the CVar. If it
  does not hide the XP text for you, switch it off again: your scale returns.
  - Behind it: a CVar entry can now name its own hide / show values and the
    player's value is remembered (`cvarPrev`) and restored by show, show all,
    undo and profile loads.

- **Custom frames get the full set of options.** Any frame can be added by its
  global name - another addon's, like `TomTomCrazyArrow` - and now lives in a
  **Custom Frames** section with the same controls as every built-in frame:
  hide switch, opacity, **combat / out-of-combat auto-hide**, and the
  conditions (mounted, in a group, flying ...) in the right-click menu, whether
  or not the frame is hidden at the moment. Before, a custom frame could only
  be hidden for good. Ways in: the **Add** button next to the custom-frame box
  (adds without hiding), hiding it (box, `/hide hide`, the Frame Picker), or
  `/hide track <frame>`. Frames you had already hidden this way move into the
  section by themselves, and so do frames in a loaded profile. Right-click a
  custom frame > **Remove from list** (or `/hide untrack <frame>`) shows it
  again and clears its rules. The frame does not have to exist yet - it works
  once its addon has created it.

### Fixed
- **Shortcuts with two or three modifiers never fired.** The settings page
  saved Ctrl+Shift+Z as "CTRL-SHIFT-Z", but the key handler only understood
  one modifier. Every modifier counts now, and only the exact set fires a
  shortcut: Ctrl+Z no longer goes off on Ctrl+Shift+Z, so the game keeps its
  own Shift binding. Existing shortcuts keep working.
- **Button text ran over the button's edges in long translations.** WoW never
  clips a button label, so texts like "Sauvegarder le profil" or "Загрузить
  профиль" spilled past the border. Such labels now step their font down a
  little until they fit, and the Frame Picker button grows with its text.
- **The window could be dragged narrower than its content**, which cut off the
  switches on the right. It now stops at its normal width; a wider window
  gives the frame list more room.
- **The sidebar's scroll bar could slide past its end** when the list got
  shorter while scrolled down.
- **"Show" on a hidden texture that is not in the list did nothing.** The list
  of other hidden frames called the frame function with the texture's name
  plus "(Texture)"; it now shows the texture.
- **Invalid escape codes in the Frame Picker's help line.** A "|" separator
  with spaces around it is not a valid WoW escape sequence (a literal bar is
  written "||"). The two instruction lines, in every language and in the
  fallback text, now use "||". Found by the new localisation test, which also
  checks that every translation has the same placeholders as the English text
  (a mismatch would raise a Lua error for players of that language only).
- **Lua error in `ContainerFrame.lua` ("attempt to index local 'itemButton'")
  when the bag bar is hidden** (user report). I cannot reproduce it, so
  this is the cause I can see in the code: unhiding a frame - or the mouseover
  mode, which keeps hidden frames "shown at alpha 0" - called Show() on every
  hidden frame, including ones Blizzard keeps closed on purpose. Forcing a bag
  window open that way skips Blizzard's own opening, so the next bag update ran
  on a half-built window (size set, no item buttons) and failed. Hide Anything
  now remembers whether a frame was visible when it hid it and **restores that
  state** instead of forcing it open, and it **never shows a bag window
  (`ContainerFrame*`) itself**. The same rule keeps other frames Blizzard shows
  only when needed (party frame while solo, loot rolls ...) closed. Edit Mode
  reveal still shows what it needs to. If the error remains, tell me which
  entries were hidden (`/hide list`) and whether Mouseover reveal is on.
- **Micro menu / bags flashing and showing tooltips while hidden** (user
  report). I could not reproduce this in the game, so these are the causes I
  could find in the code, all fixed:
  - **Mouseover reveal could see a cursor that was not there.** Besides the
    game's own hover test, it did a rectangle check against the raw cursor
    position. With the mouse on another monitor (typing in a browser, say),
    the game reports positions outside - or clamped to the edge of - its window,
    and a bar in a corner like the micro menu and bags, which sit bottom right,
    counted as hovered: the bars flashed in and out as the mouse moved around
    the other screen. The cursor outside the window is now ignored, and the
    rectangle check is used only for frames that are really hidden (the
    minimap), never for ones merely faded out.
  - **Faded-out bars still answered the mouse.** In mouseover mode only the
    frame itself had its mouse input switched off; its buttons (micro buttons,
    bag slots) kept theirs, so hovering the invisible bag button still showed
    its tooltip. Blizzard's bars now have their children switched off while
    faded out and switched back on when they fade in.
  - **Action bar handling no longer catches the micro menu or bags.** The
    "alpha only" mode from the StanceBar fix (below) is now limited to real
    action bars (frames with an action button list); micro menu and bags keep
    the normal hide + OnShow hook. Its alpha check also runs on every frame now
    instead of twice a second, so a reset alpha is corrected before it is drawn.
  If it still flashes: `/hide hooks` and whether Mouseover reveal is on (Settings
  > Look & feel) would tell me which path is involved. Another addon that also
  manages the micro menu (Bartender, Dominos, ElvUI ...) fighting for the same
  frames would look the same.
- **"Show all" did nothing when only CVars or textures were hidden.** It
  stopped early with "no frames hidden" whenever no frame was hidden, leaving
  hidden CVars and textures in place. It now restores them as well.
- **`ADDON_ACTION_BLOCKED ... 'StanceBar:SetShownBase()'` in combat** (seen when
  a rogue entered stealth, possibly warrior stance changes too). Cause found:
  the action bars (main bar, MultiBars, StanceBar, PetActionBar, PossessBar)
  keep their own visibility bookkeeping and override Show / Hide / SetShown.
  Hiding one of them called those from Hide Anything's code, so the bookkeeping
  was written by tainted code. Nothing showed up out of combat, but the next
  time Blizzard's own code ran it in combat (`StanceBar:Update` on a form
  change) it read the tainted values and the whole call was blamed on the
  addon. Earlier fixes (1.9.2) reduced the hooks but still called Hide().
  **Action bars are now hidden by alpha only** - Hide Anything never calls
  Show, Hide or SetShown on them and installs no hooks on them. While hidden,
  the bar and its buttons have mouse input switched off (so an invisible bar
  cannot swallow clicks); a small timer, running from the addon's own context,
  puts the alpha back if Blizzard's layout resets it. Showing the bar again
  restores alpha and mouse input. All other frames are handled as before.
  `/hide hooks` lists such bars as "alpha only". Not verified in the game
  client - I can only reason about this taint path, not trigger it. If the
  error still appears, send the full report and `/hide hooks`.
  Known limit: bars that also use combat / out-of-combat / conditional hiding
  still go through the secure visibility driver, as before.
- **"NPC Names" did nothing on current clients.** On newer clients the
  `UnitNameNPC` switch only covers one kind of NPC; hostile, interactive and
  special NPC names have switches of their own, so turning NPC Names off left
  most names on screen. It now turns those off too (and back on with it), and
  the extra switches show up as hidden in their own entries. Switches a client
  does not have are skipped, and settings saved earlier are brought in line at
  the next login. (Names drawn by nameplates are a different system - see the
  Nameplates section.) Reported by a user.
- Small helper rows in the frame list (the highlight switch, "Recently
  hidden", section headers) are recycled between refreshes, and a recycled row
  kept its previous click handler. When a row came back in a different role, a
  click could trigger the old action. Handlers are now cleared on release.

### Optimized
- The keyboard shortcut handler allocated a table and three closures on every
  key press in the game and re-parsed the keybind strings each time. The
  table is built once and parsed binds are cached.
- Slash commands are dispatched through a table instead of a chain of string
  comparisons, so aliases and new commands are one entry each.

### Notes
- Everything above was checked with a scripted run of the addon's logic against
  stubbed game functions (profiles, auto switching, commands, settings and
  profile panels, all six languages). It has **not** been played in the actual
  game client yet; please report anything odd.

---

## 1.9.2

### Fixed
- **Reduced our footprint on Blizzard's action bars and Edit Mode to address
  `ADDON_ACTION_BLOCKED ... MainActionBar:SetPointBase()`.** That error comes
  from Blizzard's own Edit Mode layout code (it re-runs on events such as a
  druid changing form, via `StanceBar:UpdateState`), and the game blames
  whichever addon is mixed into that call chain; the stack shows only Blizzard
  code. The same trace has been reported against several unrelated addons, so
  this is a known Edit Mode weakness - but Hide Anything did sit inside that
  chain, and now sits there much less:
  - Frames that Edit Mode lays out (the action bars, stance / pet / possess
    bars, micro menu, bags, status bars and anything Edit Mode registers) are
    kept hidden with a **single `OnShow` script hook** instead of hooks on
    `Show`, `SetShown` and `SetAlpha`. Blizzard's layout code calls those three
    constantly; it no longer runs through our functions at all.
  - The "show hidden frames in Edit Mode" feature no longer registers
    callbacks in Blizzard's `EventRegistry` (that writes our function and our
    table into Blizzard's own callback tables, which its secure code reads).
    It now follows `EnterEditMode` / `ExitEditMode` with `hooksecurefunc`.
  - If Edit Mode closes because combat started, **nothing is touched in
    combat** any more; frames are put back as soon as combat ends.
  I cannot reproduce Blizzard's taint outside the game, so this is a reduction
  of the exposure rather than a proven cure. If the error still appears, see
  the new `/hide hooks` below and the taint-log steps in the notes.

### Added
- **`/hide hooks`** lists every hidden frame with the kind of hook it runs
  under (`OnShow only`, or `Show/SetShown/SetAlpha`) and whether Edit Mode
  manages it. Useful in a bug report.

---

## 1.9.1

Bug-fix and hardening release. Most of these were found by running the whole
addon through a scripted play-through (hide, undo, combat, profiles, slash
commands, UI) rather than from reports.

### Fixed
- **Profile export never worked.** Two independent bugs, either of which broke
  it: the export dialog threw an error the moment it opened (it read a
  variable that did not exist), and building the export string threw for any
  profile containing a hidden frame. Export works again.
- **`/hide hideall <pattern>` threw an error for patterns containing `[`, `(`
  or other special characters.** Wildcards `*` and `?` still work, matching
  is now case-insensitive, and anything else is taken literally.
- **Lock mode could be undone with one command.** `/hide showall`, "Show all"
  in the minimap menu and Shift-click on the button all restored frames while
  locked, although the lock says only the config panel or `/hide unlock` may.
  They are now refused while locked; the buttons inside the config panel still
  work, and so does the confirmed full reset. Applying a preset is refused
  while locked too, since it begins by restoring every hidden frame.
- **The frame highlight sat in the wrong place on frames with their own UI
  scale** (the eye button in the frame list).
- The frame picker did not find any frame to highlight and did not hide the
  frame you clicked — both fixed in 1.8.1 / 1.8.2, listed here for completeness.

### Security / robustness
- **Importing a profile string is validated.** Profile strings get pasted in
  from forums and chat, and were taken at face value. Now:
  - the profile name is validated like a typed one (and trimmed if too long);
  - an import **no longer silently overwrites** a profile with the same name —
    it is stored as "Name (2)", "Name (3)", ... instead;
  - strings over 100 000 characters and lists over 3 000 entries are refused;
  - opacity values are clamped to 0–100%, and unknown conditional-hide keys
    are dropped.
- **Saved variables carry a schema version** (new). On load, an old or damaged
  database is normalised: hide sets hold only `true`, opacity values are
  numbers between 0 and 1. A value that was "truthy but not true" used to make
  a frame count as hidden for the engine yet show as not hidden in the panel.

### Added
- **Settings: "Frame picker shows all frames"** switches the picker between the
  grid and hover picking from the Settings tab (it was only reachable from
  inside the picker).

---

## 1.9.0

### Added
- **Frame Picker grid.** Instead of hovering around hoping to land on the right
  thing, the picker now outlines **every frame that exists and can be hidden**
  at once, each labelled with its name:
  - green — can be hidden, click to hide it
  - orange — hidden by Hide Anything, click to bring it back
  - red — protected, cannot be touched
  Hovering a box shows its name and the technical frame name. The window stays
  open, so several frames can be dealt with in one go; right-click, ESC or the
  Cancel button close it. Only frames the running client really has and that
  are currently on screen get a box, so the picture follows the UI as it
  changes (it refreshes twice a second).
- **Hover mode stays available** with a button in the picker, for frames that
  are not in the list. The mode you used last is remembered.

---

## 1.8.2

### Fixed
- **The Frame Picker did not highlight any frame, so there was nothing to
  pick.** It opened, showed "Hover over a UI element...", and stayed that way
  wherever the cursor went. The game reports only the *topmost* thing under the
  cursor, and the picker's own full-screen overlay was always topmost — so the
  picker found nothing but itself. The overlay now lets hover pass through
  (it still catches the clicks), so the game reports the real frame underneath.
  Where a client does not allow that, the picker falls back to looking the
  catalog frames up by position and takes the smallest visible one under the
  cursor, so it works either way.
- The highlight box is now placed correctly on frames that use a UI scale
  different from the rest of the interface.

---

## 1.8.1

### Fixed
- **The Frame Picker never hid the frame you clicked.** Left-click first closed
  the picker, which cleared the name of the hovered frame, and only then asked
  for that frame to be hidden — so it was asked to hide *nothing*. The picker
  appeared to work (highlight, name label) but the click did nothing.
- **The picker could not always be cancelled.** Right-click and ESC each
  depended on the game delivering exactly that input to the picker overlay, and
  there was no second way out. There are now several independent ones: the
  right button is also watched directly, a released right button counts, ESC
  also works through the game's own special-frame handling, and there is a
  **Cancel button** on the overlay that always works.
- **Closing the picker some other way made the next toggle do nothing.** If the
  picker was hidden by anything but its own cancel logic, it still believed it
  was open, so the next `/hide picker` or Ctrl+P switched it *off* instead of
  on. The picker now resets itself whenever it is hidden.

---

## 1.8.0

### Changed
- **The settings have their own tab.** They used to sit in a long flat list above
  the frame list — with the search box *below* all sixteen of them, so you had to
  scroll past every option before you could even search. The Frames tab now
  starts with search and filter and goes straight into the list.
- **Options are grouped into four cards:** General, Appearance & behavior,
  Keybinds, and Reduce clutter.
- **A whole row is clickable**, not just the small switch.
- **Descriptions are easier to read** (more contrast) and rows grow with their
  text, so long translations no longer run into the row below.
- **Mouseover Opacity is dimmed while Mouseover Reveal is off.** It had no effect
  in that state, but nothing said so.

### Added
- **Reset options** button in the Settings tab. It puts every option back to its
  default after a confirmation and re-applies the ones with an immediate effect
  (minimap button, floating button, mouseover mode, nameplate auras). Hidden
  frames, profiles and presets are not touched — that is what "Reset All" in the
  Profiles tab is for.

---

## 1.7.0

### Added
- **Hidden frames are shown again while Edit Mode is open.** A frame hidden with
  Hide Anything also loses its Edit Mode selection box, so it could no longer be
  positioned — and Edit Mode gave no hint why. Hidden frames that Edit Mode
  manages now come back for as long as it is open and disappear again when it
  closes. Your hide list is never modified, so nothing is lost if the game
  crashes or you reload in between. Works on Retail and WoW Forever; there is a
  toggle in the settings (on by default).
- **Cooldown Manager frames** can be hidden: Essential, Utility, Tracked Buffs
  and Tracked Bars, plus one entry that toggles all four. They appear in a new
  "Cooldown Manager" section on every client that has them.
- **`/hide forever`** prints a client report: client version and interface
  number, a *login counter*, and the list entries that are offered but not found
  in the running client. `/hide forever all` prints the full list.
  The login counter exists because the WoW Forever beta has been seen writing
  addon settings on logout without loading them back. If the number does not go
  up after `/reload` or a new login, that is what is happening — and the report
  says so and suggests exporting a profile. Useful in bug reports, too.

### Changed
- The frame list on WoW Forever now includes Cooldown Manager and any other
  system the client really has, without waiting for an addon update.

---

## 1.6.2

### Fixed
- **Other addons' minimap icons no longer end up inside the minimap.** Hide
  Anything shipped a stripped-down stand-in for LibDBIcon-1.0 — the library
  nearly every addon uses for its minimap icon — that placed icons at a fixed
  distance from the minimap centre and claimed the same version number as the
  real library. Because all addons share one copy of that library, whenever
  Hide Anything's copy won, it positioned *every* addon's icon. On WoW Forever,
  whose minimap is larger, that put all icons inside the map instead of around
  its edge. Hide Anything now embeds the genuine, unmodified LibDBIcon-1.0,
  LibDataBroker-1.1, CallbackHandler-1.0 and LibStub, identical to the copies
  other major addons ship. Icons follow the real minimap size and shape again.
  *Reported by W_a_z_e_R.*
- The floating button's tooltip said right-click opens the quick menu; on that
  button it opens the Frame Picker. The tooltip now says so.

### Added
- **Ctrl+Right-Click the floating "HA" button to hide it.** Until now it could
  only be turned off in the settings, so someone who came to hide one frame was
  left with a new box on screen. A chat line explains how to bring it back.
  *Reported by mozzpa.*
- **`/hide button`** toggles the floating button.

---

## 1.6.1

### Changed
- **Updated for WoW Forever beta build 1.60.1.70009.** Measurements against the
  live client showed Forever is the *Retail* client running Classic+ content —
  not the Classic-API client the first community notes (and 1.6.0) assumed. It
  reports itself as Retail, which Hide Anything now accounts for: Forever is
  still recognised by its interface number (16001) and never mistaken for
  Retail. Build 70009 also repaired secure state drivers on that client, which
  combat / out-of-combat / conditional hides depend on.
- **Frame list on Forever is now decided entirely by the client.** Retail- and
  Classic-tagged entries alike are shown only if that frame, texture or CVar
  actually exists in your build, so the list no longer offers classic bar art
  Forever does not have.
- **Classic clients now offer Retail systems they have received**, such as Edit
  Mode, as soon as those frames exist in the client. Retail is unchanged.
- **TBC Anniversary updated to 2.5.6** (interface 20506).
- **Retail manifest also lists 12.1.5** (interface 120105), so the addon is not
  flagged out of date when the patch goes live.
- CVar toggles now use the `C_CVar` namespace, with the old globals only as a
  fallback — some clients have started removing legacy globals.

### Removed
- The speculative `_Forever` manifest from 1.6.0; no client uses that name.
  The `_Camelot` manifest stays as a fallback and now matches the main one.

### Known issue (Blizzard, WoW Forever beta)
- The Forever beta client currently saves addon settings on logout but does not
  load them back, so hidden frames reset every session. This affects every
  addon, not only Hide Anything. Until Blizzard fixes it, keep an export string
  of your profile (Profiles tab → Export) and re-import it after logging in.

---

## 1.6.0

### Added
- **World of Warcraft: Forever support** (Classic+, client 1.60.1, interface
  16001). The addon ships a `_Camelot` manifest — the suffix the Forever loader
  looks for — so it installs and loads on that client like on any other.
  A `_Forever` manifest and the interface number on the main manifest are
  carried as fallbacks in case the loader expects a different name.
- **Forever is detected as its own edition**, not folded into Classic Era. The
  options panel shows "WoW Forever" as the edition, and the frame list offers
  the classic-line entries instead of the Retail ones.
- **Frame entries are verified against the running client on Forever.** Forever
  has a vanilla-era API but still carries a few modern UI systems, and which
  ones will change between builds. Rather than guess, any entry the edition
  filter would drop is shown anyway if that frame, texture or CVar really
  exists in the client — checked on every list refresh, so frames the game
  builds on demand show up as soon as they exist.
- The About tab now shows the **client build and interface number** next to the
  edition, so a bug report from a new client line says exactly what it was run
  on.

---

## 1.5.5

### Fixed
- **Hidden frames no longer swallow mouse clicks.** With mouseover reveal on, a
  hidden frame stays technically shown at zero opacity. It was invisible but
  still captured clicks, so anything underneath it — for example another
  addon's minimap button — silently stopped responding. Faded-out frames now
  let clicks through and take input back when they fade in.
  *Reported by Askicky.*

---

## 1.5.4

### Added
- **Mouseover Opacity slider** in the settings. Mouseover reveal always showed
  frames at a reduced opacity, but the value was fixed at 40% with no control
  anywhere in the interface, so it could not be changed.

### Changed
- Default mouseover opacity is now **100%** — revealing a frame should make it
  properly visible. Existing users keep their saved value and can adjust it
  with the new slider.
  *Reported by OrtusX.*

---

## 1.5.3

### Fixed
- **Minimap now really hides in mouseover mode.** The minimap draws its map
  independently of transparency, so fading it only removed the border artwork
  and left the map itself on screen. It is now hidden properly, and the cursor
  is detected by position so hovering still brings it back.
  *Reported by OrtusX.*

### Added
- **"Minimap (map only)"** entry. Skinning addons such as SexyMap replace the
  container the minimap normally sits in, which could stop the existing entry
  from working. This one targets the minimap frame itself and works regardless
  of which addon owns the surrounding artwork.

- **LICENSE file** and a licence field in the addon metadata.

---

## 1.5.2

### Fixed
- **Mouseover reveal on action bars.** Hovering an actual button made every
  icon on the bar disappear, while hovering an empty slot worked. Action
  buttons are children of the bar, so moving onto one made the bar think the
  cursor had left it. Entering a bar directly over a button also failed to
  reveal it at all. Hovering is now detected from cursor position, so buttons
  and empty space behave identically.
  *Reported by lord_sazlar.*

---

## 1.5.1

### Changed
- **Support for Midnight 12.1.0** (interface 120100) and Classic Era 1.15.9.

### Fixed
- **Compatibility with the 12.1.0 aura rework.** The patch made aura frames
  "forbidden", meaning addon code touching them raises an error while auras are
  hidden from addons in combat. Frame lookups now skip such frames instead of
  erroring on them.

---

## 1.5.0

### Added
- **Out-of-combat auto-hide.** Next to the existing **C** button (hide when
  combat starts) there is now an **O** button that does the opposite: hides the
  frame while you are out of combat and shows it during combat. The two are
  mutually exclusive.
  *Requested by user_29pp9l1kju9h01yy.*

- **Conditional hiding** via right-click on any frame: hide while mounted, in a
  vehicle, or in a pet battle. These combine with combat auto-hide.

- **Independent micro bar and bag bar hiding on Classic.** Classic keeps both
  in a single container, so they could not be separated. Two new entries,
  **"Micro Menu Bar (only)"** and **"Bag Bar (only)"**, toggle the individual
  buttons instead.
  *Requested by imreddy.*

- **Minimap right-click menu** for quick access to the options, frame picker,
  show all, lock/unlock, and switching profiles.

- **Hide Nameplate Auras** option. Nameplates are created on the fly and have
  no fixed name, so they could not be targeted manually. This hides the auras
  above every nameplate, including ones that appear later.

### Changed
- Profiles now also store combat, out-of-combat and conditional hide
  assignments. Previously these were lost when saving a profile. Export and
  import carry them too.

### Fixed
- **Frames stayed broken after being shown again.** Hiding a frame disabled its
  events, which could never be restored, so a frame that was hidden and then
  shown again stopped updating until a reload.

- **No more blocked-action errors.** Hiding frames and changing settings are
  restricted during combat. The addon attempted them anyway when entering the
  world mid-combat, which produced errors in bug-catching addons. Those
  operations now wait until combat ends and are applied automatically.
  *Reported by evil_godly.*

- Several interface elements were rebuilt on every refresh instead of being
  reused, and the profile list changed order each time it was opened.

---

## 1.4.0

### Fixed
- **The addon now loads on Classic, TBC and MoP Classic.** It shipped with a
  single file describing all game versions, which those clients did not read
  reliably — the addon was treated as out of date and never loaded, so there
  was no slash command and no minimap icon. Each game version now has its own
  file.
  *Reported by user_29pp9l1kju9h01yy.*

### Added
- **Hide Help Tips** option, for the yellow tutorial pop-ups such as the
  unspent talent point reminder above the micro menu.
  *Requested by Vukolak.*

- An entry under **Escape → Options → AddOns** with a button that opens the
  configuration window, which is otherwise only reachable via `/hide`.

- **Immersive Mode** preset: hides bars, micro menu, bags and minimap while
  keeping unit frames and chat.

- **Zone Ability Button** added to the frame list.

### Changed
- Support for Midnight 12.0.7 (interface 120007).
- Visual pass over the options window: category icons and counters, clearer
  section headers, reworked toggles and tabs, stronger row highlighting.
- Faster searching in the frame list.
