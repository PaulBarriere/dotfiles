---
name: ship
description: Stage changes, draft a Conventional Commit message, and ask confirmation before committing and pushing
disable-model-invocation: true
---

Prepare and ship the current repository's changes cleanly:

1. Run `git status -s`, `git diff`, and `git diff --cached`.
2. Ensure no secrets, tokens, `.env`, `.kdbx`, or private keys are included. If hunks are already staged in the index, respect only those staged hunks; otherwise run `git add` on the relevant files.
3. Draft a concise English **Conventional Commit** message (`feat:`, `fix:`, `refactor:`, `docs:`, `chore:`).
4. Run `git commit -m "<message>"` and wait for Paul's approval.
5. Unless instructed not to push, run `git push` if a remote is configured and wait for Paul's approval.
