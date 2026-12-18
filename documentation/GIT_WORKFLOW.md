# Daily Git workflow (GitHub Desktop)

## Words that matter
- **Commit:** saves a snapshot **on your computer only**. Nobody else can see it yet.
- **Push:** uploads your commits to GitHub. Now the team can see them and they're backed up.
- **Fetch:** checks GitHub for new changes without applying them.
- **Pull:** downloads new changes from GitHub into your branch.
- **Branch:** your own line of work. You work on yours; `main` is the combined, reviewed game.
- **Pull request (PR):** a request to merge your branch into `main`. Person 1 reviews it first.

## Every session
1. Open GitHub Desktop and check that **Current Branch** shows your branch (Person 3: `world-and-ui`).
2. Click **Fetch origin**, then **Pull origin** if it appears.
3. Work.
4. On the Changes tab, check the file list. Only files you meant to change should be there.
5. Write a summary like `Add Workshop lighting`, then click **Commit to world-and-ui**.
6. Click **Push origin**.

## Getting other people's finished work
When a PR has been merged into `main`:
1. Commit or stash your own changes first. The Changes tab should be empty.
2. Branch menu → **Update from main** (merges `main` into your branch).
3. Test that your work still runs, then push.

## Sending your work for review
1. Push your branch.
2. Branch menu → **Create Pull Request**. GitHub opens in your browser.
3. Set base: `main` ← compare: `world-and-ui`.
4. Describe what changed and how to test it, and list any contract changes.
5. Ask Person 1 to review. **Don't merge it yourself.**

## Never
- Commit on `main`, or on someone else's branch
- Choose "Discard changes" on work you aren't sure about
- Force push
