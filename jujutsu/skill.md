---
name: jujutsu
description: Use Jujutsu (jj) as the version control system. This skill should be used when working with jj-managed repositories (indicated by a .jj directory in the project root) or when the user explicitly requests jj commands. Provides guidance on jj workflows, commands, and concepts including change-based version control, revsets, and Git interoperability.
---

# Jujutsu (jj) Version Control Skill

This skill provides guidance for working with Jujutsu, a version control system that provides a more powerful and intuitive interface than Git, while maintaining Git compatibility.

## Detecting Jujutsu Repositories

A repository is managed by Jujutsu if there is a `.jj` directory in the project root. Always check for the presence of `.jj` before using jj commands. Note that jj repositories can also have a `.git` directory if they're backed by Git.

## When to Use This Skill

- Working in a repository with a `.jj` directory
- User explicitly requests jj commands
- Converting or explaining Git concepts in jj terms
- Setting up Git-backed jj repositories
- Performing operations on jj changes and revisions

## Core Concepts

### Changes vs Commits

Unlike Git's commit-centric model, jj uses a **change-centric** model:
- A **change** is a unit of work with a unique change ID
- A **commit** is a snapshot of the tree at a point in time
- The same change can have multiple commits (e.g., after rebasing)
- Change IDs persist across rebases and amendments

### The Working Copy Commit (@)

- `@` always refers to the working-copy commit
- The working copy is automatically tracked as a commit
- Changes in the working directory are automatically snapshotted before commands
- Use `--ignore-working-copy` to skip automatic snapshotting

### Revsets

Jujutsu uses a powerful revset syntax for specifying revisions:
- `@` - The working-copy commit
- `@-` or `@^` - Parent of working-copy
- `@--` - Grandparent of working-copy
- `main` - A bookmark (like Git branches)
- `::` - All ancestors (e.g., `::@` means @ and all ancestors)
- `~` - Descendants (e.g., `@~` means @ and all descendants)
- `|` - Union (e.g., `A | B`)
- `&` - Intersection (e.g., `A & B`)
- `~` - Set difference (e.g., `A ~ B`)

#### Revset Functions

Revsets support powerful filtering functions:

```bash
# Time-based filtering
jj log -r 'committer_date(after:"1 week ago")'
jj log -r 'committer_date(after:"2024-01-01")'
jj log -r 'committer_date(before:"yesterday")'

# Author/committer filtering
jj log -r 'author("alice")'
jj log -r 'committer("bob@example.com")'
jj log -r 'author(exact:"Alice Smith")'

# File-based filtering
jj log -r 'files(src/main.rs)'        # Changes touching specific file
jj log -r 'files("**/*.rs")'          # Changes touching any Rust file

# Conflict detection
jj log -r 'conflicts()'               # Find all conflicted changes

# Description/message filtering
jj log -r 'description("fix")'        # Changes with "fix" in description

# Empty changes
jj log -r 'empty()'                   # Find empty changes

# Combining functions with operators
jj log -r 'author("alice") & committer_date(after:"1 month ago")'
jj log -r 'files("*.rs") & main..'
```

### Bookmarks (formerly Branches)

In recent versions of jj, what Git calls "branches" are called **bookmarks**:
- `jj bookmark list` - List bookmarks
- `jj bookmark create <name>` - Create a bookmark
- `jj bookmark set <name> -r <rev>` - Move a bookmark
- `jj bookmark delete <name>` - Delete a bookmark
- Bookmarks can be tracked from remotes

#### Bookmark Tracking

Tracking establishes a relationship between a local bookmark and its remote counterpart:
- Allows `jj git push` to know which remote bookmark to update
- Shows the relationship in `jj log` (e.g., `main` vs `main@origin`)
- Enables default push behavior without specifying `--bookmark` every time
- Provides safety checks (fast-forward verification, conflict warnings)

Tracking is automatically established when:
- Fetching from a remote: `jj git fetch`
- Pushing a bookmark: `jj git push --bookmark <name>`

To manually establish tracking:
```bash
jj bookmark track main@origin
```

## Common Commands

### Repository Status and History

```bash
# Show repo status
jj status
jj st  # alias

# Show revision history (graphical log)
jj log
jj log -r ::@  # Show all revisions up to @
jj log -n 10  # Limit to 10 revisions
jj log --reversed  # Older revisions first
jj log -p  # Include patch/diff

# Show a specific revision
jj show <rev>
jj show @  # Show working copy
```

### Creating and Editing Changes

```bash
# Create a new empty change
jj new
jj new <parent>  # Create with specific parent
jj new -m "description"  # With message
jj new --after A  # Insert after revision A
jj new --before C  # Insert before revision C
jj new @ main  # Create merge commit

# Update change description
# WARNING: Bare `jj describe` (without -m) opens an editor — hangs in agent contexts.
# Always pass -m.
jj describe -m "New description"
jj describe -m "New description" <rev>  # Describe a specific revision

# Edit a revision (make it the working copy)
jj edit <rev>

# Abandon a change (mark as abandoned)
jj abandon <rev>
```

### Viewing Changes

```bash
# Compare revisions
jj diff
jj diff -r @  # Changes in @ vs parent
jj diff --from main --to @  # From main to @
jj diff -r <rev>  # Changes in specific revision

# Diff formatting options
jj diff --git  # Git-format diff
jj diff --stat  # Histogram
jj diff --summary  # Modified/added/deleted only
jj diff --name-only  # Just file paths
jj diff -s  # Summary (alias)
jj diff --color-words  # Word-level diff

# Interactive diff editing
jj diffedit <rev>  # Touch up changes with diff editor
```

### Moving Changes

```bash
# Squash changes into parent
# WARNING: If both source and destination have descriptions, bare `jj squash`
# opens an editor to combine them — this hangs in non-interactive (agent) contexts.
# Always pass -m or --use-destination-message (-u) to avoid the editor.
jj squash -u                          # Keep parent's description
jj squash -m "Combined description"   # Provide explicit description
jj squash -r <rev> -u                 # Squash specific revision
jj squash --into <target> -u          # Squash into specific target
jj squash -i                          # Interactive squash

# Move changes between revisions
jj squash --from <src> --into <dest> -u

# Rebase revisions
jj rebase -r <rev> -d <dest>  # Rebase rev onto dest
jj rebase -s <rev> -d <dest>  # Rebase rev and descendants onto dest

# Split some changed files into their own revision
jj split -m "$MESSAGE" <files to split...> 

# Move between revisions
jj next  # Move to child revision
jj prev  # Move to parent revision
```

### Bookmark Management

```bash
# List bookmarks
jj bookmark list
jj bookmark list --all  # Include remote bookmarks
jj b l  # Short form

# Create bookmark — always specify -r to target the exact change you want
jj bookmark create <name> -r <rev>

# Move bookmark
jj bookmark set <name> -r <rev>

# Delete bookmark
jj bookmark delete <name>

# Track remote bookmark
jj bookmark track <remote>@<name>

# Rename bookmark
jj bookmark rename <old> <new>
```

### Git Interoperability

```bash
# Initialize Git-backed jj repo
jj git init
jj git init --colocate  # Share .git directory

# Clone from Git
jj git clone <url>
jj git clone <url> <path>

# Fetch from Git remote
jj git fetch
jj git fetch --remote origin
jj git fetch --branch main

# Push to Git remote
jj git push
jj git push --branch main
jj git push --all  # Push all bookmarks
jj git push --change <change-id>  # Push specific change

# Import Git changes
jj git import  # Import refs from Git

# Export to Git
jj git export  # Export bookmarks to Git refs

# View Git root
jj git root  # Show underlying .git directory

# Manage remotes
jj git remote add <name> <url>
jj git remote list
jj git remote remove <name>
```

### Operation Log and Undo/Redo

Jujutsu maintains an operation log of all commands:

```bash
# View operation history
jj operation log
jj op log  # alias

# Undo last operation
jj undo

# Redo undone operation
jj redo

# Load repo at specific operation
jj --at-operation <op-id> <command>
jj --at-op <op-id> <command>  # alias
```

### Advanced Features

```bash
# Resolve merge conflicts
jj resolve  # Use external merge tool
jj resolve --list  # List conflicted files

# Restore paths from another revision
jj restore --from <rev> <paths>
jj restore --to <rev> <paths>

# Duplicate changes
jj duplicate <rev>           # Create copy of a single change
jj duplicate A::B            # Duplicate a range, preserving internal parent-child relationships
jj duplicate A::B --onto C   # Duplicate range and reparent roots onto C (v0.24+)

# Parallelize revisions (make them siblings)
jj parallelize <revs>

# File operations
jj file list  # List files in revision
jj file show <path>  # Show file contents

# Absorb changes into stack
jj absorb  # Move working copy changes into appropriate revisions

# Fix files with formatters
jj fix  # Run configured fix tools

# Bisect — binary search for a bad revision
jj bisect run --range <good>..<bad> -- <command> [args...]
# Heads of the range are assumed bad; ancestors outside the range are good.
# Exit code 0 = good, non-zero = bad, 125 = skip, 127 = abort.
# Example: find which change broke the build
jj bisect run --range abc..@ -- make clean build
# Find the first *good* revision instead (inverted search)
jj bisect run --range <bad>..<good> --find-good -- <command>

# Sign revisions
jj sign <rev>  # Cryptographically sign
jj unsign <rev>  # Remove signature
```

## Common Workflows

### Basic Change Workflow

The recommended jj workflow is **create-first, then work** (unlike Git's work-first, then commit):

```bash
# 1. Create a new change with description (before making changes!)
jj new -m "Implement feature X"

# 2. Make your changes in the working directory
# (jj automatically tracks them in @)

# 3. View status and changes
jj status
jj diff

# 4. Optionally update description if needed
jj describe -m "Implement feature X with additional details"

# 5. Create next change to move on
jj new -m "Start feature Y"
```

This workflow ensures each change has intent (the description) before work begins, making history more intentional.

### Stacking Changes

```bash
# Start with base change
jj new main -m "First change"
# Make changes...
jj describe -m "Add base functionality"

# Stack second change on top
jj new -m "Second change"
# Make changes...
jj describe -m "Add feature on top"

# View stack
jj log -r 'main..'
```

### Squashing and Amending

```bash
# Amend current change (just keep editing)
# Changes are automatically tracked in @

# Squash current change into parent (keep parent's description)
jj squash -u

# Squash with explicit message
jj squash -m "Combined changes"

# Squash specific files
jj squash -u <files>

# Interactive squash
jj squash -i
```

> **Agent safety note:** Never run bare `jj squash` without `-m` or `-u`.
> If both the source and destination revisions have non-empty descriptions,
> jj opens an editor to combine them. In a non-interactive context this
> blocks indefinitely.

### Pushing to a New Empty Remote (e.g. fresh GitHub repo)

`jj git push --all` does nothing if no bookmarks exist. You must create a
bookmark first, then push it with `--allow-new` since the remote has no
matching branch yet:

```bash
# 1. Create the remote (e.g. via gh CLI)
gh repo create MyProject --private --source=.

# 2. Create a bookmark pointing at the commit you want to push
#    (use @- to skip the empty working-copy commit)
jj bookmark create main -r @-

# 3. Push — --allow-new is required for the first push to an empty remote
jj git push --bookmark main --allow-new
```

Note: `--allow-new` is deprecated but still necessary for initial pushes
where no remote bookmark exists to track. After the first push, the
tracking relationship is established and plain `jj git push` works.

### Working with Git Remotes

```bash
# Clone a Git repo
jj git clone https://github.com/user/repo.git
cd repo

# Make changes and create bookmark
jj describe -m "My changes"
jj bookmark create my-feature

# Push to remote
jj git push --branch my-feature

# Fetch updates
jj git fetch

# Rebase your change on updated main
jj rebase -r @ -d main
```

### Reviewing History

```bash
# View recent changes
jj log

# View changes in a bookmark
jj log -r 'main..'

# View changes with patches
jj log -p -r 'main..'

# Show specific change
jj show <change-id>

# Compare two revisions
jj diff --from main --to @
```

### Dropping a Commit from One Branch but Not Another (Shared Ancestry)

When two branches share a common ancestor and you want to remove a commit from one branch's lineage while keeping the other branch's history **exactly unchanged** (same commit hashes), you must **duplicate the shared segment** and rebase. Neither `jj abandon` nor `jj rebase -r` will work because both rewrite all descendants of the target commit, affecting both branches.

**Why `jj abandon` is wrong here:** `jj abandon` drops the commit's diff and rebases all descendants onto the abandoned commit's parent. Every descendant (on ALL branches) loses that commit's changes and gets new hashes.

**The correct approach — duplicate + rebase:**

```bash
# Given this topology:
#   main: ... <- up <- olvx <- nt <- xlo <- ys <- t <- ... <- tip  (default branch)
#                                                 \
#                                                  ut <- zn        (feature branch)
#
# Goal: remove olvx from default branch, keep feature branch unchanged.

# Step 1: Duplicate the shared segment (nt through ys) onto olvx's parent (up),
#          skipping olvx. Internal parent-child relationships are preserved.
jj duplicate nt::ys --onto up

# Step 2: Note the new change ID for the duplicated ys (ys') from the output.

# Step 3: Rebase the default-only lineage onto the duplicated chain.
#          't' is the first commit after the fork point.
jj rebase -s t -d <ys-prime-change-id>
```

After this:
- **Default branch**: `up → nt' → xlo' → ys' → t' → ... → tip'` (no `olvx`, new hashes)
- **Feature branch**: `olvx → nt → xlo → ys → ut → zn` (identical hashes, untouched)
- `olvx` remains in the repo only as an ancestor of the feature branch

If anything goes wrong: `jj op undo`

## Important Differences from Git

### Create-First Workflow

Unlike Git's "change-first, then commit" approach, jj encourages **"create a new commit, then work on it"**:
- **Git**: Make changes → Stage → Commit with description
- **jj**: Create change with description (`jj new -m "..."`) → Make changes → Move on (`jj new`)

This makes history more intentional - you declare what you're going to do before doing it. You can still describe changes after the fact with `jj describe -m "..."`, but creating the change first is the recommended pattern.

### No Staging Area

- jj has no staging area (index)
- All changes in working directory are part of `@`
- Use `jj squash` with paths to selectively move changes

### Automatic Working Copy Tracking

- Working directory changes are automatically snapshotted
- No need to manually commit frequently
- Use `jj describe -m "..."` to add descriptions to changes

### Change IDs Persist

- Change IDs remain constant across rebases and amendments
- Commit hashes change, but change IDs don't
- Reference changes by change ID for stability

### Conflicts Are First-Class

- Conflicts can be committed and resolved later
- Conflicts are materialized in the working copy when checked out
- Use `jj resolve` or manual editing to fix conflicts

### No Stash — Use `jj new` and `jj edit` Instead

jj has no `stash` command because it doesn't need one. Every working-copy state is already a change (commit). To temporarily set aside current work:

1. `jj new <other-rev>` — start a fresh change on top of another revision (your current work stays in its change)
2. Do whatever you need in the new change
3. `jj edit <original-change>` — go back to your original work
4. `jj abandon` the throwaway change if it's empty/unneeded

Example — test a build on `main` without losing in-progress work in change `abc`:
```bash
jj new main          # creates a new empty change on main; 'abc' is untouched
make build           # test whatever you need
jj edit abc          # switch back to your work
jj abandon <new-id>  # clean up the throwaway change
```

### Immutable Revisions

- Configured revisions are immutable by default
- Use `--ignore-immutable` to override (with caution)
- Prevents accidental history rewriting

## Global Options

All commands support these global options:

```bash
-R, --repository <path>     # Specify repository path
--ignore-working-copy       # Don't snapshot working copy
--ignore-immutable          # Allow rewriting immutable commits
--at-operation <op-id>      # Load repo at specific operation
--debug                     # Enable debug logging
--color <when>              # Control color output (always/never/auto)
--quiet                     # Silence non-primary output
--no-pager                  # Disable pager
--config <name=value>       # Additional config options
--config-file <path>        # Additional config file
```

## Configuration

jj uses TOML configuration files:
- System: `/etc/jj/config.toml`
- User: `~/.config/jj/config.toml` (or `$XDG_CONFIG_HOME/jj/config.toml`)
- Repo: `<repo>/.jj/repo/config.toml`

Example configuration:

```toml
[user]
name = "Your Name"
email = "your.email@example.com"

[ui]
default-command = "log"
diff-editor = "vimdiff"
merge-editor = "vimdiff"

[revsets]
log = "@ | ancestors(immutable_heads().., 2) | trunk()"

[colors]
"working_copy" = "green"
```

## Tips and Best Practices

1. **Check for .jj directory** before using jj commands
2. **Use descriptive change descriptions** with `jj describe -m "..."`
3. **Leverage revsets** for powerful revision selection
4. **Review with `jj log`** frequently to visualize history
5. **Use `jj op log` and `jj undo`** for safety net
6. **Stack changes** for easier code review
7. **Use bookmarks** to track important changes (like Git branches)
8. **Let jj auto-track** instead of manual staging
9. **Reference by change ID** for stable references
10. **Fetch regularly** to stay updated with remotes
11. **Run `jj new` before starting the next task** — all file edits go into the current change automatically (no staging area), so you must create a new change *before* editing files for a separate commit. The workflow is: finish changes → `jj desc -m "..."` → `jj new` → start next task.
12. **Always pass `-r <rev>` when creating bookmarks** — don't rely on the implicit default. `@` may or may not be the change you want depending on whether `jj new` was called. Be explicit: `jj bookmark create foo -r <rev>`. If you don't know which rev you're targetting, run `jj log` again.

## Troubleshooting

### Verify jj is managing the repository

```bash
# View repo root
jj root
```

### Conflicts

```bash
# List conflicted files
jj resolve --list

# Resolve with merge tool
jj resolve

# View conflict in specific revision
jj show <rev>

# View a conflicted file's content (with conflict markers)
jj file show -r <rev> <path>
```

#### Resolving Move-vs-Modify Conflicts

When one side moved/renamed files while the other side modified them in-place,
jj produces "2-sided conflict including 1 deletion" for each affected file.
The conflict markers use jj's format (`%%%%%%%` for diff, `+++++++` for side content),
not Git's `<<<<<<<`/`=======`/`>>>>>>>`.

Resolution strategy:
1. **Create a working copy on top of the conflicted commit** (or use the existing one):
   `jj new <conflicted-rev>`
2. **Delete the old-location files** — they should not exist since they were moved
3. **Apply the modifications to the new-location copies** — read the diff from the
   conflict markers to see what changed, then apply those changes to the `src/` (or
   wherever they were moved to) copies
4. **Squash the resolution into the conflicted commit**: `jj squash -u`

This pattern commonly arises when rebasing a "move files to new directory" commit
onto a branch that also modified those files in their original location.

### Operation mistakes

```bash
# View what happened
jj op log

# Undo last operation
jj undo

# Go back to specific operation
jj --at-op <op-id> <command>
```

### Bookmark tracking issues

If you get `Error: Non-tracking remote bookmark <name>@origin exists`:

```bash
# First, track the remote bookmark
jj bookmark track main@origin

# Then push normally (works for fast-forward pushes)
jj git push --bookmark main

# Or combine: set local bookmark, track remote, then push
jj bookmark set main -r <rev> && jj bookmark track main@origin && jj git push --bookmark main
```

This typically happens when a remote bookmark exists but isn't tracked locally. The `jj bookmark track` command establishes the tracking relationship, allowing subsequent pushes to work correctly.

## Resources

- Official documentation: https://jj-vcs.github.io/jj/
- Tutorial: `jj help -k tutorial`
- Revsets guide: `jj help -k revsets`
- Git comparison: https://jj-vcs.github.io/jj/latest/git-comparison/
- Command table: https://jj-vcs.github.io/jj/latest/git-command-table

## Quick Command Reference

| Task | Command |
|------|---------|
| Status | `jj status` or `jj st` |
| History | `jj log` |
| Create change | `jj new` |
| Describe change | `jj describe -m "msg"` |
| View diff | `jj diff` |
| Squash into parent | `jj squash -u` or `jj squash -m "msg"` |
| Move to parent/child | `jj prev` / `jj next` |
| Create bookmark | `jj bookmark create <name>` |
| Fetch from Git | `jj git fetch` |
| Push to Git | `jj git push` |
| Undo operation | `jj undo` |
| Edit revision | `jj edit <rev>` |
| Rebase | `jj rebase -r <rev> -d <dest>` |
| Show change | `jj show <rev>` |
| Bisect | `jj bisect run --range <good>..<bad> -- <cmd>` |
