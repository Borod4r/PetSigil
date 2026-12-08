<p align="center">
  <img src="media/posters/poster-400x400.png" alt="PetSigil" width="140" />
</p>

<h1 align="center">PetSigil</h1>

A lightweight, standalone World of Warcraft UI addon for **World of Warcraft: Forever (`1.60.1` / Interface `16001`)** that displays a customizable circular tracking beacon directly above your active **Warlock** or **Hunter** pet in 3D world space—with an automatic draggable **Static Fallback** position for instances and off-screen pets—and can hide your own pet's Blizzard or **EllesmereUI Nameplates** plate so only the beacon appears.

- **Zero external dependencies**
- **Warlock & Hunter only:** Stays completely dormant on other classes (no runtime events, frames, or Options panel registered)
- **Account-wide profiles:** Stored in `PetSigilDB` so characters can share a profile or use separate per-character/per-class profiles (includes automatic one-time migration from legacy `PetBeaconDB` and v1 flat settings)

---

## Screenshots

| Normal / Assist (Own Nameplate Hidden) | Attacking |
| :---: | :---: |
| ![Normal / Assist Beacon](media/screenshots/psigil_01.png) | ![Attacking Status Ring](media/screenshots/psigil_02.png) |
| **Low Health Alert (Pulsing Halo)** | **Static Fallback Mover (`/psi unlock`)** |
| ![Low Health Pulsing Beacon](media/screenshots/psigil_03.png) | ![Static Fallback Mover](media/screenshots/psigil_05.png) |

---

## Features

- **World-Space Circular Beacon:** Floats centered above your active demon or Hunter pet's nameplate anchor, strictly click-through (`EnableMouse(false)`), rendered on the `BACKGROUND` strata behind unit frames, bags, menus, and tooltips, and clamped to the nearest visible screen edge whenever the pet steps slightly off-screen while its nameplate is still tracked.
- **Static Fallback Beacon (Instances & Off-Screen):** Enabled by default (can be disabled per profile). Whenever your active pet's nameplate is unavailable—inside dungeons/raids/PvP instances where friendly nameplates are restricted, behind your camera, beyond draw distance, or with Friendly Nameplates disabled—PetSigil smoothly displays the exact same beacon (sharing size, opacity, icon, status rings, pulses, badges, and dimming) at a configurable screen position on the `MEDIUM` strata:
  - **0.3-Second Open-World Hold & Fade Transition:** When a live open-world nameplate disappears, PetSigil detaches cleanly and holds the beacon at its last screen position for `0.3 seconds` before fading out and fading in at the static position (and fades back onto the nameplate when it returns). Entering an instance or playing with Friendly Nameplates off transitions directly to the static position.
  - **Draggable & Lockable Mover:** Locked and strictly click-through by default. Click **Unlock Position** in Options or run `/psi unlock` to display a draggable mover anywhere on screen (even outside instances, in combat, or without a pet summoned); it stays unlocked across reloads until locked via **Right-Click** on the mover, **Lock Position** in Options, or `/psi lock`.
- **Dynamic Pet or Static Icon:**
  - **Warlock:** Automatically displays crisp summon/ability icons for **Imp**, **Voidwalker**, **Succubus/Incubus**, **Felhunter**, **Felguard**, **Infernal**, **Doomguard**, and **Enslaved Demons**, or locks to a static **Warlock Class Crest** marker.
  - **Hunter:** Automatically displays your active beast family's icon via `GetPetIcon()` (falling back to **Call Pet** in preview), or locks to a static **Hunter Class Crest** marker.
- **Prioritized Status Ring Alerts (Customizable Colors):** High-contrast circular ring with a subtle dark outer outline and gentle pulse on urgent alerts. All 5 ring colors and 2 badge colors can be customized per profile via clickable color pickers in Options:

| Priority | Condition | Trigger | Default Visual Behavior |
| :--- | :--- | :--- | :--- |
| **1 (Highest)** | **Low Health** | Pet HP drops below configured threshold (default `35%`) | **Amber** (`#FF9E14`) ring at `100%` opacity with gentle pulse (never dimmed by Out of Range) |
| **2** | **Attacking** | Pet is actively engaging a hostile target (living hostile `pettarget`, active Pet Attack command, or offensive combat casting/channeling, ignoring friendly/defensive utility casts; overrides Passive and Defensive when engaging) | **Red** (`#FF3333`) static ring at configured opacity (`55%` when Out of Range) |
| **3** | **Passive Stance** | Pet is set to Passive mode | **Gray** (`#9EA6B3`) ring: static at configured opacity out of combat or on a Phase-Shifted Imp (`55%` when Out of Range); **pulsing at `100%` opacity** whenever you or your pet are in combat |
| **4** | **Defensive Stance** | Pet is set to Defensive mode and not attacking or at low health | **Shield Blue** (`#2E87FF`) static ring at configured opacity (`55%` when Out of Range, `45%` when Mounted) |
| **5 (Default)** | **Normal / Assist** | Pet is alive, healthy, and not attacking, Passive, or Defensive | **Class Color** (**Warlock Violet** `#AD5CFA` / **Hunter Green** `#AAD372`) static ring at configured opacity (default `95%`; `55%` when Out of Range); can be overridden manually per profile |

  - **Out of Range Modifier:** When your pet moves beyond range (~28 yd out of combat; hybrid combat-safe check in combat), any non-urgent static ring (**Normal**, **Defensive**, **Attacking**, or **Passive** out of combat / Phase-Shifted) dims to `55%` opacity (capped by your Normal Opacity) while preserving its active status color. Urgent pulsing alerts (**Low Health** and **Passive in combat**) stay at `100%` opacity.
  - **Mounted Modifier & Stance Memory:** While mounted (or on a flight path), PetSigil remembers your pet's last unmounted stance (**Assist**, **Defensive**, or **Passive**; persisted per character across reloads) instead of switching to WoW's mount-forced Passive state, and dims non-urgent static rings to `45%` opacity (capped by your Normal Opacity) to indicate your pet will not respond to commands until dismounted. Passive stays static while mounted (no combat pulse while riding past mobs), Idle-in-Combat is suppressed, and a brief `0.25s` dismount settle window prevents flickering while WoW restores the pet bar; urgent **Low Health** alerts (`100%` pulsing) and **CC** badges still display normally.
  - **State-Change Single Pulse (Optional, On by Default):** Plays a brief, snappier single halo + ring glow pulse (`0.58s`, distinct from the heavier `1.05s` continuous urgent pulse) whenever the ring switches to a different non-urgent state—including confirming when healed out of **Low Health** or switching off combat **Passive** (staying Passive while leaving combat stops pulsing quietly). Suppressed on initial appearance (login, summon, zoning), while mounted, and across `WORLD` ↔ `STATIC` fallback transitions, with a `0.25s` in-combat target-swap debounce when leaving **Attacking** so rapid target switches do not double-pulse (exiting combat pulses immediately).

- **Top-Right Combat & CC Corner Badges:** Proportionally scaled circular badge (`~44%` of beacon diameter, clamped to `10–24 px`) with a dark contrast outline and minimalist monochrome glyph at the beacon's top-right edge that stacks cleanly with the status rings (so CC or Idle alerts remain readable alongside Low Health, Attacking, or Out of Range). When **Pulse on State Change** is enabled, appearing badges also fire an independent mini expanding halo (`0.55s`) in the badge's color directly behind the corner badge so it remains visible even during continuous Low Health or combat Passive pulsing. The inner icon automatically switches between dark ink (`#0A0810`) on bright badge fills and white (`#FFFFFF`) on dark fills for contrast, and falls back to a plain colored dot on tiny beacons (`badge < 12 px`):
  - **Pet CC'd (Default Cyan `#38D9FF` Spiral Badge):** Displays a bold spiral icon when your pet is stunned, feared, banished, polymorphed, or otherwise crowd-controlled. Overrides the Idle badge.
  - **Idle in Combat (Default Yellow `#FFD629` Clock Badge):** Displays minimalist clock hands (using the circular badge itself as the clock face) when you are in combat and your pet has no target / isn't attacking for `2 seconds`. Automatically suppressed while Passive, CC'd, mounted, or on a Phase-Shifted Imp.
- **Account-Wide Profiles:** Switch between profiles per character, share one profile across all characters (with automatic class-colored Normal/Assist ring unless manually overridden), create fresh profiles (**New**), clone the active profile (**Copy**), or **Delete** custom profiles directly in Options.
- **Own-Pet Nameplate Hiding & EllesmereUI Compatibility:** Enabled by default (**Hide Own Pet Nameplate**), cleanly suppresses your own pet's nameplate—and your extra owned combat pets/guardians' nameplates—supporting Blizzard Default, **EllesmereUI Nameplates** (both Health-Bar and Name-Only modes), and other nameplate addons so only PetSigil shows (even while targeted). Uses tagged multi-plate tracking to restore pooled/recycled frames individually (preserving each frame's pre-suppression alpha) on unit removal, pet dismissal, mode switch, or disable, and never alters client CVars or other units' nameplates.
- **Extra Pets & Guardians (Secondary Beacons or Plate Hiding):** Handles additional player-owned combat pets and guardians on both **Hunter** (e.g., Hawk, Animal Companion, Dire Beasts, Pack Leader beasts) and **Warlock** (e.g., Wild Imps, Dreadstalkers, Grimoire demons), automatically excluding non-combat vanity/battle pets and operating even when no primary pet is summoned (such as a Marksmanship Hunter's Hawk). Configurable per profile via **Extra Pets & Guardians**:
  - **Secondary Beacons *(default)*:** Displays pooled, strictly 3D world-space beacons (no screen-edge clamping or Static Fallback, rendered beneath the primary beacon on `BACKGROUND` frame level `8`) at `70%` of primary Beacon Size (minimum `16 px`) and `85%` of Normal Opacity (`100%` on Low Health). Uses live 2D creature portraits via `SetPortraitTexture` in **Active Pet / Demon** icon mode (falling back to the class crest, and switching to the class crest in **Static Marker** mode), with **Low Health** (amber pulse, secret-curve-safe), **Attacking** (red), **Normal** (class/custom color), and **CC** corner-badge alerts. Hides their nameplates whenever **Hide Own Pet Nameplate** is checked.
  - **Hide Nameplates Only:** Suppresses default/EllesmereUI nameplates on extra owned combat pets and guardians without rendering secondary beacons.
  - **Default (Ignore):** Leaves extra owned pets and guardians untouched.
- **Automatic Lifecycle Handling:** Cleanly appears and hides across summoning/calling, dismissing, enslaving, mounting, flight paths, pet death, and zone transitions.

---

## Installation

1. Copy the `PetSigil/` folder from this repository into your WoW Forever `Interface/AddOns/` directory:
   ```text
   <WoW Forever>/Interface/AddOns/PetSigil/
   ├── PetSigil.toc
   ├── Core.lua
   ├── Profiles.lua
   ├── NamePlates.lua
   ├── Beacon.lua
   ├── SecondaryPets.lua
   ├── OptionsWidgets.lua
   ├── OptionsPreview.lua
   ├── Options.lua
   ├── Events.lua
   └── Textures/
       ├── BadgeCC.tga
       ├── BadgeIdle.tga
       └── Icon.tga
   ```
2. *(Upgrading from PetBeacon?)* To carry over your existing profiles and settings automatically, copy `WTF/Account/<ACCOUNT>/SavedVariables/PetBeacon.lua` to `PetSigil.lua` (or log in once with both addons enabled, then remove `PetBeacon`). PetSigil performs a non-destructive one-time migration from `PetBeaconDB` into `PetSigilDB`.
3. Restart the game or run `/reload`.
4. For 3D world-space tracking above your pet, ensure **Friendly Nameplates** (and Friendly Pet/Guardian/Minion Nameplates) are enabled in WoW's interface options (default keybind: `Shift+V`). When disabled—or inside instances where friendly nameplates are restricted—the **Static Fallback** beacon takes over automatically (unless disabled in Options).

---

## Configuration

Open settings via **Esc → Options → Addons → PetSigil**, or use the slash commands:

- `/psi` — Opens **Options → Addons → PetSigil** directly (prints a Warlock & Hunter-only notice on unsupported classes)
- `/petsigil` — Alias for `/psi`
- `/psi unlock` — Unlocks the **Static Fallback** mover so you can drag it anywhere on screen (enables Static Fallback if it was disabled)
- `/psi lock` — Locks the **Static Fallback** position and restores click-through behavior
- `/psi resetpos` — Resets the **Static Fallback** position to its default screen location (`X: 0, Y: -140`)

<p align="center">
  <img src="media/screenshots/psigil_04.png" alt="PetSigil Options Panel and Live Preview" width="760" />
</p>

All changes apply immediately in real time and persist in `PetSigilDB` (account-wide profiles mapped per character). Clicking the native **Defaults** button resets only the currently active profile to factory values.

| Setting | Control | Default | Range / Options | Description |
| :--- | :--- | :--- | :--- | :--- |
| **Profile** | Dropdown + `New` / `Copy` / `Delete` | `Default` | Any saved profile (`Default` protected) | Selects which profile this character uses, creates a fresh profile, copies the active profile, or deletes custom profiles (reassigning any characters on it back to `Default`). |
| **Enable PetSigil** | Checkbox | Checked | On / Off | Globally enables or disables PetSigil (unchecking also disables dependent controls, restores your pet's nameplate, and hides the fallback mover). |
| **Hide Own Pet Nameplate** | Checkbox | Checked | On / Off | Hides your own pet's Blizzard or EllesmereUI nameplate (and secondary pet/guardian nameplates when **Extra Pets & Guardians** is set to `Secondary Beacons`) while PetSigil is enabled so only beacons appear. |
| **Show CC Badge** | Checkbox | Checked | On / Off | Displays a top-right spiral corner badge (default cyan) when your pet (or a tracked secondary pet/guardian) is crowd-controlled. |
| **Show Idle in Combat Badge** | Checkbox | Checked | On / Off | Displays a top-right clock corner badge (default yellow) when you are in combat and your pet is idle for `2 seconds` (ignored while Passive, CC'd, mounted, or on a Phase-Shifted Imp). |
| **Pulse on State Change** | Checkbox | Checked | On / Off | Plays a brief single halo pulse (`0.58s`) whenever your pet's ring state changes, plus an independent mini-halo (`0.55s`) behind the top-right badge when CC or Idle appears (skipped on initial summon/zoning and while mounted, with a `0.25s` in-combat target-swap debounce when leaving Attacking). |
| **Icon Style** | Dropdown | `Active Demon` / `Active Pet` | `Active Demon` (Warlock) or `Active Pet` (Hunter), `Static Marker` | Switches between the active pet's dynamic icon (and live 2D portraits on secondary pets) and the static class crest. |
| **Extra Pets & Guardians** | Dropdown | `Secondary Beacons` | `Secondary Beacons`, `Hide Nameplates Only`, `Default (Ignore)` | Controls handling of additional owned combat pets and guardians (e.g., Hunter's Hawk, Animal Companion, Dire Beasts, or Warlock minions; excludes vanity pets): show 70%-scale secondary beacons, hide their nameplates only, or leave untouched. |
| **Beacon Size** | Slider | `34 px` | `16 px` – `64 px` (step `1`) | Sets the diameter of the circular beacon. |
| **Vertical Offset (Y)** | Slider | `12 px` | `-50 px` – `100 px` (step `1`) | Adjusts vertical distance above the pet's nameplate anchor. |
| **Horizontal Offset (X)** | Slider | `0 px` | `-50 px` – `50 px` (step `1`) | Adjusts horizontal alignment relative to center. |
| **Normal Opacity** | Slider | `95%` | `20%` – `100%` (step `5%`) | Sets beacon opacity during normal non-urgent static states. |
| **Low Health Alert** | Slider | `35%` | `0%` – `90%` (step `5%`) | Triggers the pulsing Low Health ring (default Amber) below this HP% (`0%` disables). |
| **Preview / Cycle State** | Toggle & Cycle Buttons | Off (`Live`) | `Live`, `Normal / Assist`, `Defensive`, `Attacking`, `Out of Range`, `Mounted`, `Low Health`, `Passive`, `Passive (Combat)`, `CC'd`, `Idle` | Displays an unobstructed preview inside the Options panel (dimming the mock nameplate with a `(Hidden)` label when **Hide Own Pet Nameplate** is checked) and lets you cycle through all ring and corner badge states (including single state-change pulses when enabled); automatically resets to Off (`Live`) when the Options window closes. |
| **Ring & Badge Colors** | Clickable Swatches + `Reset Colors` | Amber / Red / Gray / Shield Blue / Class Color; Cyan / Yellow | Native WoW Color Picker | Interactive legend below Live Preview for customizing all 5 ring colors and 2 circular icon-badge colors (with live auto-contrast icon tinting) alongside Live Preview updates; **Reset Colors** (or native **Defaults**) restores factory colors (returning Normal / Assist to automatic class color). |
| **Static Fallback (Instances / No Nameplate)** | Checkbox | Checked | On / Off | Displays the beacon at a configurable static screen position whenever your pet's nameplate is unavailable (after a `0.3s` hold in open world with fade-out/fade-in transition). Uncheck to hide the beacon whenever no nameplate is available. |
| **Unlock / Lock Position & Reset Position** | Toggle & Reset Buttons | Locked (`X: 0, Y: -140`) | Screen-clamped center offset | Unlocks a draggable mover on screen (also via `/psi unlock`; Right-Click mover or `/psi lock` to lock; `/psi resetpos` to restore default center offset). Position and lock state persist per profile across reloads. |

The Options panel also displays a live status banner indicating whether Friendly Nameplates (and Friendly Pet Nameplates, plus Friendly Guardian and Minion Nameplates when **Extra Pets & Guardians** is set to `Secondary Beacons`) are active, disabled, or restricted by an instance—noting when **Static Fallback** is handling display—detects **EllesmereUI Nameplates** (`EllesmereUINameplates`) when loaded, and tailors setup guidance accordingly.

---

## Architecture

Load order defined in `PetSigil/PetSigil.toc` (foundation → domain → presentation → wiring):

1. `Core.lua` — Shared constants/defaults (including Static Fallback defaults, secondary scale/opacity ratios, hold/fade timings, and `0.25s` Attacking-leave pulse debounce), `WARLOCK`/`HUNTER` class configuration, badge icon texture paths and relative-luminance auto-contrast helper, GUID-cached dynamic/static pet icon resolution, generalized per-unit Low-HP/Attacking/CC helpers (with hostile-target and offensive-cast filtering, localized spell-name CC fallback, and multi-alpha cached secret curves), single-pass pet-bar snapshot and combat-aware Passive/Defensive/mounted/range state evaluation (with pre-mount stance memory and dismount settle grace), EllesmereUI detection, and fallback-aware nameplate CVar status helpers.
2. `Profiles.lua` — Account-wide `PetSigilDB` profile storage (`schemaVersion = 2`) with seamless one-time migration from legacy `PetBeaconDB` and v1 flat tables, per-character active profile assignments and remembered pre-mount pet stance (`charState`), profile CRUD (`SelectProfile`, `CreateProfile`, `DeleteProfile`), class-default Normal ring resolution, and setting/color/extra-pets/static-fallback mutators.
3. `NamePlates.lua` — Weak-table tagged multi-plate suppression and saved-alpha restoration (primary and secondary plates independently restored without leaking recycled frames), `NamePlateDriverFrame` add/remove hooks, secret-safe frame-reference primary pet plate matching, and strict fail-closed owned secondary combat pet/guardian detection (`UnitIsOwnerOrControllerOfUnit` with exact player-name tooltip fallback, positive/negative GUID ownership cache, and totem/vanity-pet exclusion).
4. `Beacon.lua` — Circular masked beacon widget factory, ring contrast outline, shared pulse `OnUpdate` hub for layered alert & one-shot state-change pulse animations (supporting dynamic custom colors, secret-value Low Health overlays, `0.25s` Attacking-leave target-swap debounce, and an independent mini-halo behind the corner badge), top-right circular icon-badge overlay (with tiny-beacon plain-dot fallback), and `UIParent`-parented primary container managing world-space anchoring (`BACKGROUND`), `0.3s` open-world hold with scale-normalized position capture, secret-safe fade-out/fade-in transitions, static fallback positioning (`MEDIUM`), and draggable/lockable mover (`HIGH`).
5. `SecondaryPets.lua` — Pooled, strictly 3D world-space secondary beacons (`BACKGROUND` level `8`, `70%` size, `85%` normal opacity) for owned combat pets and guardians, live 2D creature portrait rendering via `SetPortraitTexture` (with class-crest fallback and `Static Marker` support), per-unit Low Health / Attacking / Normal / CC state updates, and independent lifecycle cleanup.
6. `OptionsWidgets.lua` — Reusable Options UI widget factories (`PS.OptionsUI`) for 1px border textures, shared dropdown menu registration/closing, tooltip-capable checkboxes, mouse-wheel sliders, and custom dropdown menus.
7. `OptionsPreview.lua` — Embedded Live Preview stage with state cycling (hidden-plate ghost preview and live transition pulse previews), interactive ring/badge color swatch rows, native WoW Color Picker integration (with circular spiral/clock badge previews and **Reset Colors**), and `PS.RefreshPreview` / `PS.RefreshColorSwatches`.
8. `Options.lua` — Native **Options → Addons → PetSigil** panel layout assembling the auto-hiding vertical scrollbar, EllesmereUI-aware status banner, Profile selector bar with `New` / `Copy` / `Delete` popups, left-column settings controls (with consistent dependent-control disabling), full-width **Static Fallback** bar (toggle, Unlock/Lock, and Reset Position), and **Defaults** / `PS.OpenOptions` entrypoints.
9. `Events.lua` — Warlock & Hunter class gate, split event dispatcher (`RegisterUnitEvent`-filtered primary pet events, on-demand secondary `UNIT_*`/portrait registration, primary-only refresh routing, coalesced zero-delay overlay refreshes, `PET_ATTACK_START`/`PET_ATTACK_STOP`, nameplate removal position capture, zone-transition history & secondary cleanup, and target-change suppression sync), lightweight `0.15s` active primary/secondary polling ticker, and `/psi` / `/petsigil` slash commands (`unlock`, `lock`, `resetpos`, `status`).
10. `Textures/` — Bundled 64×64 32-bit uncompressed `.tga` assets: `Icon.tga` (circular AddOn List icon declared via `## IconTexture` in `PetSigil.toc`), plus monochrome corner-badge glyphs (`BadgeCC.tga` spiral and `BadgeIdle.tga` clock hands) tinted dynamically via `SetVertexColor`.

---

## Known Constraints & Edge Cases

- **Friendly Nameplate Prerequisite (3D Tracking):** Because PetSigil never overrides client CVars or EllesmereUI settings automatically, 3D world-space anchoring above your pet requires Friendly Nameplates and Friendly Pet Nameplates to be enabled (and Friendly Guardian/Minion Nameplates for secondary pet beacons, in WoW Options or via **EllesmereUI** `/eui` when installed). Even when **Hide Own Pet Nameplate** is checked, WoW must still create the underlying pet nameplate so PetSigil has a 3D anchor. When disabled, PetSigil automatically uses the **Static Fallback** position (unless disabled in Options).
- **Instance Friendly Nameplate Restrictions:** When the client marks friendly nameplates as protected/forbidden (`:IsForbidden()`) inside dungeons, raids, or PvP instances, PetSigil leaves the forbidden plate untouched and seamlessly displays the beacon at your configured **Static Fallback** position (or hides cleanly if Static Fallback is disabled), updating the Options status banner accordingly.
- **Combat Range Detection:** Uses `CheckInteractDistance("pet", 4)` (~28 yd) out of combat and automatically switches to known friendly pet-targeted class spells during combat (`Unending Breath`, `Detect Invisibility`, `Health Funnel` on Warlock; `Mend Pet` on Hunter), falling back to `UnitInRange("pet")` when unavailable to avoid protected API blocks.
- **Secret Values Compatibility:** Guards all pet health, unit, aura, target, and range queries with `issecretvalue` / `canaccessvalue` checks so client-protected secret values never raise Lua errors. When pet health is returned as a secret number, the Low Health amber alert ring, pulse, and opacity override are driven natively via `UnitHealthPercent` and `C_CurveUtil` step curves (falling back gracefully if curve APIs are unavailable), while static-fallback fade transitions run on a parent wrapper frame so secret beacon alphas are never interfered with; CC badge queries use `C_UnitAuras` (`HARMFUL|CROWD_CONTROL`) cleanly without relying on secret aura textures, with a spell-ID and localized spell-name fallback when the filter is unavailable.
- **Camera & Crowd Culling:** While your pet is slightly past a screen edge and WoW still tracks its nameplate, PetSigil clamps the beacon to the nearest visible screen edge so you can see where your pet is. Once the pet moves behind the camera, beyond nameplate draw distance, or is culled by the client's simultaneous nameplate cap (~40 units), PetSigil holds for `0.3 seconds` and—if the nameplate has not returned—fades smoothly to the **Static Fallback** position (or hides immediately if Static Fallback is disabled).

---

## License

Released under the [MIT License](LICENSE).
