# PetBeacon

A lightweight, standalone World of Warcraft UI addon for **World of Warcraft: Forever (`1.60.1` / Interface `16001`)** that displays a customizable circular tracking beacon directly above your active Warlock demon in 3D world space—and can hide your own pet's Blizzard or **EllesmereUI Nameplates** plate so only the beacon appears.

- **Zero external dependencies**
- **Warlock-only:** Stays completely dormant on non-Warlock characters (no runtime events, frames, or Options panel registered)
- **Account-wide settings:** Stored in `PetBeaconDB`

---

## Features

- **World-Space Circular Beacon:** Floats centered above your summoned or enslaved demon's nameplate anchor, strictly click-through (`EnableMouse(false)`) and rendered on the `BACKGROUND` strata behind unit frames, bags, menus, and tooltips.
- **Dynamic Demon or Static Icon:** Automatically displays crisp summon/ability icons for **Imp**, **Voidwalker**, **Succubus/Incubus**, **Felhunter**, **Felguard**, **Infernal**, **Doomguard**, and **Enslaved Demons**, or locks to a static **Warlock Class Crest** marker.
- **Prioritized Status Ring Alerts (Customizable Colors):** High-contrast circular ring with a subtle dark outer outline and gentle pulse on urgent alerts. All 4 ring colors and 2 badge colors can be customized via clickable color pickers in Options:

| Priority | Condition | Trigger | Default Visual Behavior |
| :--- | :--- | :--- | :--- |
| **1 (Highest)** | **Low Health** | Pet HP drops below configured threshold (default `35%`) | **Amber** (`#FF9E14`) ring at `100%` opacity with gentle pulse (never dimmed by Out of Range) |
| **2** | **Attacking** | Pet is actively engaging a hostile target (living hostile `pettarget`, active Pet Attack command, or combat casting/channeling; overrides Passive when using `/petattack`) | **Red** (`#FF3333`) static ring at configured opacity (`55%` when Out of Range) |
| **3** | **Passive Stance** | Pet is set to Passive mode | **Gray** (`#9EA6B3`) ring: static at configured opacity out of combat or on a Phase-Shifted Imp (`55%` when Out of Range); **pulsing at `100%` opacity** whenever you or your pet are in combat |
| **4 (Default)** | **Normal / Assist** | Pet is alive, healthy, and not attacking or Passive | **Warlock Violet** (`#AD5CFA`) static ring at configured opacity (default `95%`; `55%` when Out of Range) |

  - **Out of Range Modifier:** When your demon moves beyond ~28 yd (hybrid combat-safe check), any non-urgent static ring (**Normal**, **Attacking**, or **Passive** out of combat / Phase-Shifted) dims to `55%` opacity while preserving its active status color. Urgent pulsing alerts (**Low Health** and **Passive in combat**) stay at `100%` opacity.

- **Top-Right Combat & CC Corner Badges:** Proportionally scaled circular badge (`~44%` of beacon diameter, clamped to `10–24 px`) with a dark contrast outline and minimalist monochrome glyph at the beacon's top-right edge that stacks cleanly with the status rings (so CC or Idle alerts remain readable alongside Low Health, Attacking, or Out of Range). The inner icon automatically switches between dark ink (`#0A0810`) on bright badge fills and white (`#FFFFFF`) on dark fills for contrast, and falls back to a plain colored dot on tiny beacons (`badge < 12 px`):
  - **Pet CC'd (Default Cyan `#38D9FF` Spiral Badge):** Displays a bold spiral icon when your demon is stunned, feared, banished, polymorphed, or otherwise crowd-controlled. Overrides the Idle badge.
  - **Idle in Combat (Default Yellow `#FFD629` Clock Badge):** Displays minimalist clock hands (using the circular badge itself as the clock face) when you are in combat and your demon has no target / isn't attacking for `2 seconds`. Automatically suppressed while Passive, CC'd, or on a Phase-Shifted Imp.
- **Own-Pet Nameplate Hiding & EllesmereUI Compatibility:** Enabled by default (**Hide Own Pet Nameplate**), cleanly suppresses only your own demon's nameplate—supporting Blizzard Default, **EllesmereUI Nameplates** (both Health-Bar and Name-Only modes), and other nameplate addons—so only PetBeacon shows (even while targeted). Automatically restores pooled/recycled frames on unit removal, pet dismissal, or disable, and never alters client CVars or other units' nameplates.
- **Automatic Lifecycle Handling:** Cleanly appears and hides across summoning, dismissing, enslaving, mounting, flight paths, pet death, and zone transitions.

---

## Installation

1. Copy the `PetBeacon/` folder from this repository into your WoW Forever `Interface/AddOns/` directory:
   ```text
   <WoW Forever>/Interface/AddOns/PetBeacon/
   ├── PetBeacon.toc
   ├── Core.lua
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

- `/pb` — Opens **Options → Addons → PetBeacon** directly (prints a Warlock-only notice on non-Warlock characters)
- `/petbeacon` — Alias for `/pb`

All changes apply immediately in real time and persist in `PetBeaconDB` (account-wide). Clicking the native **Defaults** button restores all factory values.

| Setting | Control | Default | Range / Options | Description |
| :--- | :--- | :--- | :--- | :--- |
| **Enable PetBeacon** | Checkbox | Checked | On / Off | Globally enables or disables the world-space pet beacon (unchecking also restores your pet's nameplate). |
| **Hide Own Pet Nameplate** | Checkbox | Checked | On / Off | Hides your own pet's Blizzard or EllesmereUI nameplate while PetBeacon is enabled so only the beacon appears. |
| **Show CC Badge** | Checkbox | Checked | On / Off | Displays a top-right spiral corner badge (default cyan) when your demon is crowd-controlled. |
| **Show Idle in Combat Badge** | Checkbox | Checked | On / Off | Displays a top-right clock corner badge (default yellow) when you are in combat and your demon is idle for `2 seconds` (ignored while Passive, CC'd, or Phase-Shifted). |
| **Icon Style** | Dropdown | `Active Demon` | `Active Demon`, `Static Marker` | Switches between the active demon's summon icon and the static Warlock crest. |
| **Beacon Size** | Slider | `34 px` | `16 px` – `64 px` (step `1`) | Sets the diameter of the circular beacon. |
| **Vertical Offset (Y)** | Slider | `12 px` | `-50 px` – `100 px` (step `1`) | Adjusts vertical distance above the pet's nameplate anchor. |
| **Horizontal Offset (X)** | Slider | `0 px` | `-50 px` – `50 px` (step `1`) | Adjusts horizontal alignment relative to center. |
| **Normal Opacity** | Slider | `95%` | `20%` – `100%` (step `5%`) | Sets beacon opacity during normal non-urgent static states. |
| **Low Health Alert** | Slider | `35%` | `0%` – `90%` (step `5%`) | Triggers the pulsing Low Health ring (default Amber) below this HP% (`0%` disables). |
| **Preview / Cycle State** | Toggle & Cycle Buttons | Off (`Live`) | `Live`, `Normal / Assist`, `Attacking`, `Out of Range`, `Low Health`, `Passive`, `Passive (Combat)`, `CC'd`, `Idle` | Displays an unobstructed preview inside the Options panel (dimming the mock nameplate with a `(Hidden)` label when **Hide Own Pet Nameplate** is checked) and lets you cycle through all ring and corner badge states; automatically resets to Off (`Live`) when the Options window closes. |
| **Ring & Badge Colors** | Clickable Swatches + `Reset Colors` | Amber / Red / Gray / Violet; Cyan / Yellow | Native WoW Color Picker | Interactive legend below Live Preview for customizing all 4 ring colors and 2 circular icon-badge colors (with live auto-contrast icon tinting) alongside Live Preview updates; **Reset Colors** (or native **Defaults**) restores factory colors. |

The Options panel also displays a live status banner indicating whether Friendly Nameplates (and Friendly Pet/Minion Nameplates) are active or restricted by an instance, detects **EllesmereUI Nameplates** (`EllesmereUINameplates`) when loaded, and tailors setup guidance accordingly.

---

## Architecture

Load order defined in `PetBeacon/PetBeacon.toc` (foundation → presentation → wiring):

1. `Core.lua` — Account-wide `PetBeaconDB` initialization/defaults (including customizable ring and badge colors), badge icon texture paths and relative-luminance auto-contrast helper, demon icon resolution, Low-HP/Attacking/combat-aware Passive/range state evaluation, CC & Idle-in-Combat badge detection (with Phase Shift check and `2s` grace timer), EllesmereUI detection, and nameplate CVar status helpers.
2. `Beacon.lua` — Circular masked beacon widget factory, ring contrast outline, layered alert pulse animations (supporting dynamic custom colors and secret-value Low Health overlays), top-right circular icon-badge overlay (with tiny-beacon plain-dot fallback), `UIParent`-parented nameplate anchoring, and safe own-pet nameplate suppression/restoration (including `NamePlateDriverFrame` hooks).
3. `Options.lua` — Native **Options → Addons → PetBeacon** panel, checkboxes/sliders/dropdown controls, embedded live preview stage with state cycling (and hidden-plate ghost preview), interactive color swatch pickers (with circular spiral/clock badge previews and **Reset Colors**), EllesmereUI-aware status banner, and **Defaults** callback.
4. `Events.lua` — Warlock class gate, event dispatcher (including pet aura/target, `PET_ATTACK_START`/`PET_ATTACK_STOP`, and target-change suppression sync), lightweight `0.15s` active-pet polling ticker, and `/pb` / `/petbeacon` slash commands.
5. `Textures/` — Bundled 64×64 monochrome 32-bit `.tga` glyphs (`BadgeCC.tga` spiral and `BadgeIdle.tga` clock hands) tinted dynamically via `SetVertexColor`.

---

## Known Constraints & Edge Cases

- **Friendly Nameplate Prerequisite:** Because PetBeacon never overrides client CVars or EllesmereUI settings automatically, the beacon only appears when Friendly Nameplates and Friendly Pet/Minion Nameplates are enabled (in WoW Options or via **EllesmereUI** `/eui` when installed). Even when **Hide Own Pet Nameplate** is checked, WoW must still create the underlying pet nameplate so PetBeacon has a 3D anchor.
- **Instance Friendly Nameplate Restrictions:** If the client marks friendly nameplates as protected/forbidden (`:IsForbidden()`) inside dungeons, raids, or PvP instances, PetBeacon hides cleanly without touching the forbidden plate and notes the restriction in the Options status banner.
- **Combat Range Detection:** Uses `CheckInteractDistance("pet", 4)` (~28 yd) out of combat and automatically switches to known Warlock friendly spell range checks (`Unending Breath`, `Detect Invisibility`, `Health Funnel`, falling back to `UnitInRange`) during combat to avoid protected API blocks.
- **Secret Values Compatibility:** Guards all pet health, unit, aura, target, and range queries with `issecretvalue` / `canaccessvalue` checks so client-protected secret values never raise Lua errors. When pet health is returned as a secret number, the Low Health amber alert ring, pulse, and opacity override are driven natively via `UnitHealthPercent` and `C_CurveUtil` step curves (falling back gracefully if curve APIs are unavailable); CC badge queries use `C_UnitAuras` (`HARMFUL|CROWD_CONTROL`) cleanly without relying on secret aura textures.
- **Camera & Crowd Culling:** When the pet moves behind the camera, beyond nameplate draw distance, or is culled by the client's simultaneous nameplate cap (~40 units), the beacon pauses until the pet's nameplate reappears.