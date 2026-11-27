---
name: commit-message-on-change
description: Generates a laconic, informative Git commit message whenever proposing, creating, modifying, refactoring, or deleting files in a codebase.
---

# Commit Message on File Changes

Whenever you propose or apply changes to repository files, include a ready-to-use Git commit message at the end of your response.

## Formatting Rules

1. **Subject line:** Use Conventional Commits (`<type>(<optional-scope>): <imperative summary>`), capped at **72 characters** (aim for ~50).
    - Valid types: `feat`, `fix`, `refactor`, `perf`, `docs`, `test`, `build`, `ci`, `chore`, `style`.
    - Use imperative mood ("add", "fix", "remove", not "added" or "fixes").
    - State *what* changed and *why* if non-obvious. Omit filler words ("update files", "make changes", "various improvements").
2. **Body (optional):** Add 1–3 concise bullet points (`- ...`, max 72 chars per line) **only** when multiple distinct changes exist or the rationale cannot fit in the subject line. Skip the body for single, self-explanatory edits.
3. **Presentation:** Output the commit message inside a fenced `text` code block under a `### Suggested Commit` heading so it can be copied directly.

## Examples

**Single focused change (no body needed):**
```text
fix(auth): prevent token refresh race condition on parallel requests