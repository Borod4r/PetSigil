# PetBeacon

A lightweight, standalone World of Warcraft UI addon for **World of Warcraft: Forever (`1.60.1` / Interface `16001`)** that displays a customizable circular tracking beacon directly above your active **Warlock** or **Hunter** pet in 3D world space—and can hide your own pet's Blizzard or **EllesmereUI Nameplates** plate so only the beacon appears.

- **Zero external dependencies**
- **Warlock & Hunter only:** Stays completely dormant on other classes (no runtime events, frames, or Options panel registered)
- **Account-wide profiles:** Stored in `PetBeaconDB` so characters can share a profile or use separate per-character/per-class profiles (migrates legacy v1 settings automatically)

---

## Features

- **World-Space Circular Beacon:** Floats centered above your active demon or Hunter pet's nameplate anchor, strictly click-through (`EnableMouse(false)`) and rendered on the `BACKGROUND` strata behind unit frames, bags, menus, and tooltips.
- **Dynamic Pet or Static Icon:**
  - **Warlock:** Automatically displays crisp summon/ability icons for **Imp**, **Voidwalker**, **Succubus/Incubus**, **Felhunter**, **Felguard**, **Infernal**, **Doomguard**, and **Enslaved Demons**, or locks to a static **Warlock Class Crest** marker.
  - **Hunter:** Automatically displays your active beast family's icon via `GetPetIcon()` (falling back to **Call Pet** in preview), or locks to a static **Hunter Class Crest** marker.
- **Prioritized Status Ring Alerts (Customizable Colors):** High-contrast circular ring with a subtle dark outer outline and gentle pulse on urgent alerts. All 5 ring colors and 2 badge colors can be customized per profile via clickable color pickers in Options:

| Priority | Condition | Trigger | Default Visual Behavior |
| :--- | :--- | :--- | :--- |
| **1 (Highest)** | **Low Health** | Pet HP drops below configured threshold (default `35%`) | **Amber** (`#FF9E14`) ring at `100%` opacity with gentle pulse (never dimmed by Out of Range) |
| **2** | **Attacking** | Pet is actively engaging a hostile target (living hostile `pettarget`, active Pet Attack command, or combat casting/channeling; overrides Passive and Defensive when engaging) | **Red** (`#FF3333`) static ring at configured opacity (`55%` when Out of Range) |
| **3** | **Passive Stance** | Pet is set to Passive mode | **Gray** (`#9EA6B3`) ring: static at configured opacity out of combat or on a Phase-Shifted Imp (`55%` when Out of Range); **pulsing at `100%` opacity** whenever you or your pet are in combat |
| **4** | **Defensive Stance** | Pet is set to Defensive mode and not attacking or at low health | **Shield Blue** (`#2E87FF`) static ring at configured opacity (`55%` when Out of Range, `45%` when Mounted) |
| **5 (Default)** | **Normal / Assist** | Pet is alive, healthy, and not attacking, Passive, or Defensive | **Class Color** (**Warlock Violet** `#AD5CFA` / **Hunter Green** `#AAD372`) static ring at configured opacity (default `95%`; `55%` when Out of Range); can be overridden manually per profile |

  - **Out of Range Modifier:** When your pet moves beyond range (~28 yd out of combat; hybrid combat-safe check in combat), any non-urgent static ring (**Normal**, **Defensive**, **Attacking**, or **Passive** out of combat / Phase-Shifted) dims to `55%` opacity (capped by your Normal Opacity) while preserving its active status color. Urgent pulsing alerts (**Low Health** and **Passive in combat**) stay at `100%` opacity.
  - **Mounted Modifier & Stance Memory:** While mounted (or on a flight path), PetBeacon remembers your pet's last unmounted stance (**Assist**, **Defensive**, or **Passive**; persisted per character across reloads) instead of switching to WoW's mount-forced Passive state, and dims non-urgent static rings to `45%` opacity (capped by your Normal Opacity) to indicate your pet will not respond to commands until dismounted. Passive stays static while mounted (no combat pulse while riding past mobs), Idle-in-Combat is suppressed, and a brief `0.25s` dismount settle window prevents flickering while WoW restores the pet bar; urgent **Low Health** alerts (`100%` pulsing) and **CC** badges still display normally.

- **Top-Right Combat & CC Corner Badges:** Proportionally scaled circular badge (`~44%` of beacon diameter, clamped to `10–24 px`) with a dark contrast outline and minimalist monochrome glyph at the beacon's top-right edge that stacks cleanly with the status rings (so CC or Idle alerts remain readable alongside Low Health, Attacking, or Out of Range). The inner icon automatically switches between dark ink (`#0A0810`) on bright badge fills and white (`#FFFFFF`) on dark fills for contrast, and falls back to a plain colored dot on tiny beacons (`badge < 12 px`):
  - **Pet CC'd (Default Cyan `#38D9FF` Spiral Badge):** Displays a bold spiral icon when your pet is stunned, feared, banished, polymorphed, or otherwise crowd-controlled. Overrides the Idle badge.
  - **Idle in Combat (Default Yellow `#FFD629` Clock Badge):** Displays minimalist clock hands (using the circular badge itself as the clock face) when you are in combat and your pet has no target / isn't attacking for `2 seconds`. Automatically suppressed while Passive, CC'd, mounted, or on a Phase-Shifted Imp.
- **Account-Wide Profiles:** Switch between profiles per character, share one profile across all characters (with automatic class-colored Normal/Assist ring unless manually overridden), create fresh profiles (**New**), clone the active profile (**Copy**), or **Delete** custom profiles directly in Options.
- **Own-Pet Nameplate Hiding & EllesmereUI Compatibility:** Enabled by default (**Hide Own Pet Nameplate**), cleanly suppresses only your own pet's nameplate—supporting Blizzard Default, **EllesmereUI Nameplates** (both Health-Bar and Name-Only modes), and other nameplate addons—so only PetBeacon shows (even while targeted). Automatically restores pooled/recycled frames on unit removal, pet dismissal, or disable, and never alters client CVars or other units' nameplates.
- **Automatic Lifecycle Handling:** Cleanly appears and hides across summoning/calling, dismissing, enslaving, mounting, flight paths, pet death, and zone transitions.

---

## Installation

1. Copy the `PetBeacon/` folder from this repository into your WoW Forever `Interface/AddOns/` directory:
   ```text
   <WoW Forever>/Interface/AddOns/PetBeacon/
   ├── PetBeacon.toc
   ├── Core.lua
   ├── Profiles.lua
   ├── Beacon.lua
   ├── Options.lua
   ├── Events.lua
   └── Textures/
       ├── BadgeCC.tga
       └── BadgeIdle.tga
   ```
2. Restart the game or run `/reload`.
3. Ensure **Friendly Nameplates** (and Friendly Pet/Minion Nameplates) are enabled in WoW's interface options (default keybind: `Shift+V`).

---

## Configuration

Open settings via **Esc → Options → Addons → PetBeacon**, or use the slash commands:

- `/pb` — Opens **Options → Addons → PetBeacon** directly (prints a Warlock & Hunter-only notice on unsupported classes)
- `/petbeacon` — Alias for `/pb`

All changes apply immediately in real time and persist in `PetBeaconDB` (account-wide profiles mapped per character). Clicking the native **Defaults** button resets only the currently active profile to factory values.

| Setting | Control | Default | Range / Options | Description |
| :--- | :--- | :--- | :--- | :--- |
| **Profile** | Dropdown + `New` / `Copy` / `Delete` | `Default` | Any saved profile (`Default` protected) | Selects which profile this character uses, creates a fresh profile, copies the active profile, or deletes custom profiles (reassigning any characters on it back to `Default`). |
| **Enable PetBeacon** | Checkbox | Checked | On / Off | Globally enables or disables the world-space pet beacon (unchecking also restores your pet's nameplate). |
| **Hide Own Pet Nameplate** | Checkbox | Checked | On / Off | Hides your own pet's Blizzard or EllesmereUI nameplate while PetBeacon is enabled so only the beacon appears. |
| **Show CC Badge** | Checkbox | Checked | On / Off | Displays a top-right spiral corner badge (default cyan) when your pet is crowd-controlled. |
| **Show Idle in Combat Badge** | Checkbox | Checked | On / Off | Displays a top-right clock corner badge (default yellow) when you are in combat and your pet is idle for `2 seconds` (ignored while Passive, CC'd, mounted, or on a Phase-Shifted Imp). |
| **Icon Style** | Dropdown | `Active Demon` / `Active Pet` | `Active Demon` (Warlock) or `Active Pet` (Hunter), `Static Marker` | Switches between the active pet's dynamic icon and the static class crest. |
| **Beacon Size** | Slider | `34 px` | `16 px` – `64 px` (step `1`) | Sets the diameter of the circular beacon. |
| **Vertical Offset (Y)** | Slider | `12 px` | `-50 px` – `100 px` (step `1`) | Adjusts vertical distance above the pet's nameplate anchor. |
| **Horizontal Offset (X)** | Slider | `0 px` | `-50 px` – `50 px` (step `1`) | Adjusts horizontal alignment relative to center. |
| **Normal Opacity** | Slider | `95%` | `20%` – `100%` (step `5%`) | Sets beacon opacity during normal non-urgent static states. |
| **Low Health Alert** | Slider | `35%` | `0%` – `90%` (step `5%`) | Triggers the pulsing Low Health ring (default Amber) below this HP% (`0%` disables). |
| **Preview / Cycle State** | Toggle & Cycle Buttons | Off (`Live`) | `Live`, `Normal / Assist`, `Defensive`, `Attacking`, `Out of Range`, `Mounted`, `Low Health`, `Passive`, `Passive (Combat)`, `CC'd`, `Idle` | Displays an unobstructed preview inside the Options panel (dimming the mock nameplate with a `(Hidden)` label when **Hide Own Pet Nameplate** is checked) and lets you cycle through all ring and corner badge states; automatically resets to Off (`Live`) when the Options window closes. |
| **Ring & Badge Colors** | Clickable Swatches + `Reset Colors` | Amber / Red / Gray / Shield Blue / Class Color; Cyan / Yellow | Native WoW Color Picker | Interactive legend below Live Preview for customizing all 5 ring colors and 2 circular icon-badge colors (with live auto-contrast icon tinting) alongside Live Preview updates; **Reset Colors** (or native **Defaults**) restores factory colors (returning Normal / Assist to automatic class color). |

The Options panel also displays a live status banner indicating whether Friendly Nameplates (and Friendly Pet/Minion Nameplates) are active or restricted by an instance, detects **EllesmereUI Nameplates** (`EllesmereUINameplates`) when loaded, and tailors setup guidance accordingly.

---

## Architecture

Load order defined in `PetBeacon/PetBeacon.toc` (foundation → domain → presentation → wiring):

1. `Core.lua` — Shared constants/defaults, `WARLOCK`/`HUNTER` class configuration, badge icon texture paths and relative-luminance auto-contrast helper, dynamic/static pet icon resolution, Low-HP/Attacking/combat-aware Passive/Defensive/mounted/range state evaluation (with pre-mount stance memory and dismount settle grace), CC & Idle-in-Combat badge detection (with Phase Shift check and `2s` grace timer), EllesmereUI detection, and nameplate CVar status helpers.
2. `Profiles.lua` — Account-wide `PetBeaconDB` profile storage (`schemaVersion = 2`) with seamless v1 flat-table migration, per-character active profile assignments and remembered pre-mount pet stance (`charState`), profile CRUD (`SelectProfile`, `CreateProfile`, `DeleteProfile`), class-default Normal ring resolution, and setting/color mutators.
3. `Beacon.lua` — Circular masked beacon widget factory, ring contrast outline, layered alert pulse animations (supporting dynamic custom colors and secret-value Low Health overlays), top-right circular icon-badge overlay (with tiny-beacon plain-dot fallback), `UIParent`-parented nameplate anchoring, and safe own-pet nameplate suppression/restoration (including `NamePlateDriverFrame` hooks).
4. `Options.lua` — Native **Options → Addons → PetBeacon** panel, Profile selector bar with `New` / `Copy` / `Delete` popups, checkboxes/sliders/dropdown controls, embedded live preview stage with state cycling (and hidden-plate ghost preview), interactive color swatch pickers (with circular spiral/clock badge previews and **Reset Colors**), EllesmereUI-aware status banner, and **Defaults** callback.
5. `Events.lua` — Warlock & Hunter class gate, event dispatcher (including pet aura/target, `PET_ATTACK_START`/`PET_ATTACK_STOP`, and target-change suppression sync), lightweight `0.15s` active-pet polling ticker, and `/pb` / `/petbeacon` slash commands.
6. `Textures/` — Bundled 64×64 monochrome 32-bit `.tga` glyphs (`BadgeCC.tga` spiral and `BadgeIdle.tga` clock hands) tinted dynamically via `SetVertexColor`.

---

## Known Constraints & Edge Cases

- **Friendly Nameplate Prerequisite:** Because PetBeacon never overrides client CVars or EllesmereUI settings automatically, the beacon only appears when Friendly Nameplates and Friendly Pet/Minion Nameplates are enabled (in WoW Options or via **EllesmereUI** `/eui` when installed). Even when **Hide Own Pet Nameplate** is checked, WoW must still create the underlying pet nameplate so PetBeacon has a 3D anchor.
- **Instance Friendly Nameplate Restrictions:** If the client marks friendly nameplates as protected/forbidden (`:IsForbidden()`) inside dungeons, raids, or PvP instances, PetBeacon hides cleanly without touching the forbidden plate and notes the restriction in the Options status banner.
- **Combat Range Detection:** Uses `CheckInteractDistance("pet", 4)` (~28 yd) out of combat and automatically switches to known friendly pet-targeted class spells during combat (`Unending Breath`, `Detect Invisibility`, `Health Funnel` on Warlock; `Mend Pet` on Hunter), falling back to `UnitInRange("pet")` when unavailable to avoid protected API blocks.
- **Secret Values Compatibility:** Guards all pet health, unit, aura, target, and range queries with `issecretvalue` / `canaccessvalue` checks so client-protected secret values never raise Lua errors. When pet health is returned as a secret number, the Low Health amber alert ring, pulse, and opacity override are driven natively via `UnitHealthPercent` and `C_CurveUtil` step curves (falling back gracefully if curve APIs are unavailable); CC badge queries use `C_UnitAuras` (`HARMFUL|CROWD_CONTROL`) cleanly without relying on secret aura textures.
- **Camera & Crowd Culling:** When the pet moves behind the camera, beyond nameplate draw distance, or is culled by the client's simultaneous nameplate cap (~40 units), the beacon pauses until the pet's nameplate reappears.