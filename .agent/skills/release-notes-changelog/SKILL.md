---
name: release-notes-changelog
description: Generates concise, player-friendly Markdown release notes for GitHub Releases and CurseForge from commits since the last tag, translating technical changes into user-facing benefits.
---

# Release Notes Changelog

Generate clear, player-focused release notes whenever preparing a release or changelog for GitHub Releases and CurseForge.

## Steps

1. **Collect Changes:**
   - Read `## Version` from `<AddonName>/<AddonName>.toc` (e.g., `PetSigil/PetSigil.toc`).
   - Run `git describe --tags --abbrev=0` and `git log <tag>..HEAD --oneline` to gather commits since the previous release (or use the change list provided by the user).

2. **Write for Players, Not Developers:**
   - Translate technical commits into observable in-game impact (behavior, UI, compatibility, smoothness).
   - Omit internal implementation details (Lua APIs, function/variable/frame names, hooks, caches, refactors); reference only player-facing terms (option labels, slash commands, spell/class names, supported addons).
   - Group related changes under only the applicable headings (**New Features**, **Improvements**, **Bug Fixes**, **Performance Improvements**), omitting empty sections.
   - Start each bullet with a bold topic (`- **Topic:** ...`) and keep descriptions concise (1–2 sentences).

3. **Output Format:**
   - Present a single copy-ready fenced `markdown` block starting with `## <AddonName> v<Version>` and a 1-sentence release summary.
   - Use standard Markdown only (avoid HTML tags or GitHub-only alert blocks) so the notes render cleanly on both GitHub Releases and CurseForge.
