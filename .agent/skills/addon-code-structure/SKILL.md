---
name: wow-addon-code-structure
description: Guides modular file organization, .toc load-order conventions, shared namespace usage, and WoW Lua 5.1 local/upvalue limits for World of Warcraft addons. Use this skill whenever adding, modifying, splitting, merging, or refactoring Lua files or addon architecture.
---

# WoW Addon Code Structure & Modularity Guidelines

Keep the addon easy to navigate, token-efficient for targeted edits, and well within WoW Lua 5.1 compiler limits while allowing the file and folder structure to evolve naturally.

## 1. Discover Structure from `<AddonName>/<AddonName>.toc`

The addon lives in the `<AddonName>/` subfolder (e.g., `PetBeacon/`) so it can be copied, zipped, or junctioned cleanly into `Interface/AddOns/` without repository dev files. `<AddonName>/<AddonName>.toc` is the single source of truth for active modules and their execution load order. Before placing new code or creating/removing files:

1. Inspect `<AddonName>/<AddonName>.toc` and the 1-line header comment at the top of each `.lua` file to understand existing module boundaries.
2. Keep `.toc` load order flowing from **foundation → domain logic → UI → event/command wiring** (exact filenames and subdirectories can vary by project):
    - **Foundation (e.g., `Core.lua`, `Init.lua`, `Utils.lua`):** SavedVariables initialization/defaults, shared state, general utilities, unit/API wrappers, and core data models.
    - **Domain Modules (e.g., feature-specific `.lua` files):** Self-contained feature logic, combat log/chat parsing, addon comms/sync, or specialized subsystems.
    - **Presentation (e.g., `UI.lua` or modular view files):** Frame/widget construction, templates, popups, combat lockdown handling, and UI refresh logic.
    - **Entrypoint & Wiring (e.g., `Events.lua`, `Commands.lua`):** Event registration/dispatch, tickers, and slash commands that delegate work to domain and UI modules.

## 2. When to Add, Split, or Merge Files

Add, split, rename, or merge `.lua` files freely as the addon grows or simplifies—avoid forcing code into a rigid file layout:

- **Create or split a file** when:
    - A new feature forms a distinct domain that does not cleanly belong in an existing module, **or**
    - An existing file grows past **~1,200–1,500 lines**, approaches **120 file-scope `local` declarations**, or contains a function approaching **45 upvalues**.
- **Merge or remove a file** when a module shrinks into a trivial wrapper that adds cross-file indirection without clarity.
- **Whenever adding, removing, or renaming a file:**
    1. Include a 1-line top comment (`-- <AddonName>: <module purpose>`) and unpack the shared addon table (`local addonName, PB = ...` or `local _, PB = ...`).
    2. Update `<AddonName>.toc` in strict dependency load order.
    3. Update any file tree or architecture section in `README.md` (if the repository maintains one).

## 3. Shared Namespace (`PB`) & Load-Order Rules

1. **Private Addon Table (`local _, PB = ...`):** Share cross-file functions, constants, and mutable state on the private addon table `PB` (PetBeacon's shared namespace abbreviation). Avoid polluting `_G` except for required WoW globals (SavedVariables declared in `.toc`, `SLASH_<ADDON>*`, `SlashCmdList`, `StaticPopupDialogs`, and named frames registered in `UISpecialFrames`).
2. **Mutable State Lives on `PB`:** Any state read or mutated across multiple files (such as SavedVariables references, active selections, or runtime flags) must be accessed directly via `PB.<field>` rather than cached in file-scope `local` variables that can go stale.
3. **Cross-File Calls:**
    - File-scope aliases (`local Foo = PB.Foo`) are safe **only** when `PB.Foo` is defined in a file loaded **earlier** in `<AddonName>.toc`.
    - When calling functions defined in a file loaded **later** in `<AddonName>.toc` (such as triggering a UI refresh from a core or domain module), call `PB.<Func>()` dynamically inside the function body.

## 4. WoW Lua 5.1 Compiler Guardrails

WoW's Lua 5.1 VM enforces hard compile-time limits of **200 local variables per file** and **60 upvalues per function**:

- Keep file-scope `local` declarations comfortably below **120 per file** to leave headroom for block-scoped locals.
- In large functions (such as event dispatchers or UI builders), call `PB.<Func>()` directly rather than creating dozens of file-scope `local <Func> = PB.<Func>` aliases—accessing any number of fields on `PB` consumes only **1 upvalue** (`PB`).