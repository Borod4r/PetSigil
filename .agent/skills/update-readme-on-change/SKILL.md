---
name: update-readme-on-change
description: Keeps README.md synchronized with World of Warcraft addon codebase changes. Use this skill whenever adding, modifying, or removing files, features, bug fixes, UI controls, slash commands, settings, data structures, or user-facing behavior.
---

# Keep README.md Up to Date

Whenever you add or remove addon files, implement a new feature, fix a bug that alters documented behavior, or modify UI elements, slash commands, settings, or workflows anywhere in the repository, you **must** inspect `README.md` (when present in the repo) and update all affected sections in the same turn before finishing your task.

## Workflow

1. **Assess Impact:** Compare your changes across all addon files (`*.lua`, `*.xml`, `*.toc`, localization, or asset files) against the current contents of `README.md`.
2. **Audit All Affected Topics:** Because a single change often ripples through multiple parts of the documentation, scan `README.md` and update every place where these topics appear (or add/reorganize sections when the addon evolves):
   - **Overview & Metadata:** High-level feature summary, target WoW client/interface version (`## Interface` in `*.toc`), optional/required dependencies, and `SavedVariables`.
   - **Installation & File Tree:** Addon directory name, folder structure diagram when files or subdirectories are added, renamed, or removed, and any initial login/load chat message.
   - **Setup & Core Workflows:** Quick-start guides and step-by-step usage flows affected by new defaults, toggles, or mechanics.
   - **UI Controls, Displays & Interactions:** Windows, buttons, inputs, checkboxes, list/table columns, status indicators, tooltips, and mouse/keyboard interactions.
   - **Domain Logic, Rules & Templates:** Feature-specific mechanics such as chat or combat-log parsing, filters, alert conditions, addon-to-addon comms/sync, or customizable message placeholders.
   - **Settings & Defaults:** Configurable options, default thresholds/timers, reset behavior, and account-wide vs. per-character `SavedVariables` scopes.
   - **Slash Commands:** Added, renamed, removed, or modified `/command` triggers, subcommands, and arguments.
   - **Limitations, Compatibility & Backlog:** Client API/combat lockdown constraints, window/layout limits, known edge cases, and planned/backlog items (remove items from the backlog once implemented).
3. **Apply Updates:**
   - Match the existing `README.md` tone and conventions: clear, player-friendly, and concise, using **bold** for UI labels/controls and `code spans` for slash commands, filenames, and literal values.
   - Keep default values, limits, and reference tables accurate to the exact constants across the codebase.
   - Create, rename, reorder, or remove headings as needed so the documentation structure evolves naturally with the addon rather than forcing a rigid layout.
4. **Verify:** Re-read the modified parts of `README.md` to confirm there are no stale defaults, missing or deleted files in the installation tree, contradictory descriptions, or broken Markdown tables.