# dot

`dot` is a small Go + Cobra CLI that manages this flake from any directory
without depending on `just`, Bash, or Fish.
Home Manager installs the executable and its Fish completions together.

```console
dot build laptop
dot switch                 # sync, refresh cache, and switch current host
dot switch netcup homelab  # sequential rollout across multiple hosts
dot switch all             # sequential rollout across every configured host
dot status all             # inspect Git & nix-cache status across the fleet
dot pull all               # sync every host with git pull --rebase
dot cache refresh all      # refresh binary cache proxy on every host
dot clean all              # clean old Nix generations on every host
dot home bhunter@laptop
dot fmt
dot --repo /path/to/dotfiles update
```

Use `dot --help` for all commands. `DOTFILES_DIR` overrides the default
`~/dotfiles`; `--repo PATH` takes precedence over both. Repository options go
before or after the command. Commands accept only the arguments shown in help,
not arbitrary flags forwarded to underlying tools.

Host and standalone home targets come from the flake's configuration output
names at package evaluation time and are embedded in the binary. Help and Fish
completions come from the same Cobra command definitions. Completion invokes
only `dot` itself: no Nix evaluation, git/nh commands, or network access.
Rebuild Home Manager after adding a target. Repository overrides use the
installed target list, not the other checkout's live outputs.

## Sync, Activation, and Multi-Host Operations

`dot switch`, `dot test`, `dot boot`, `dot pull`, `dot clean`, `dot status`,
and `dot cache refresh` all accept `[host...|all]`. Omitting a host targets
the current machine; specifying one or more hosts (or `all`) runs sequentially
with per-host `==> <host>` headers and a pass/fail summary at the end.

Before activating (`switch`, `test`, `boot`) or pulling (`pull`), `dot` runs
the same sync pipeline locally or over SSH:

1. Auto-clones `https://github.com/divyam234/dotfiles.git` if the checkout is missing.
2. Fails fast if the checkout has uncommitted/untracked changes (`git status --porcelain`),
   an in-progress Git operation (rebase/merge/cherry-pick/revert/bisect),
   a detached `HEAD`, or no upstream tracking branch.
3. Runs `git fetch --prune` followed by `git pull --rebase`.

For `switch`, `test`, and `boot`, `dot` then refreshes the host's `nix-cache`
proxy (`POST http://127.0.0.1:7745/-/refresh`, warning and continuing if the
proxy or `curl` is unavailable) before running `nh os <action> . -H <host>`.
Pass `--reset` on `switch`, `test`, `boot`, or `pull` to abort any in-progress
Git operation and discard uncommitted/untracked changes (`git reset --hard HEAD`
and `git clean -fd`, preserving gitignored files) before syncing. Pass
`--no-sync` to skip the Git clean check/pull (cannot be combined with `--reset`),
or `--no-refresh` to skip the cache refresh.

When activating a remote host, `dot` warns if your local checkout has
uncommitted changes or unpushed commits (since remote hosts pull from GitHub;
run `dot push` first). SSH invocations use `-o ConnectTimeout=10`, with `-t`
for interactive commands (`switch`, `test`, `boot`, `clean`) and
`-o BatchMode=yes` for non-interactive commands (`pull`, `status`,
`cache refresh`).

## Other Commands

- `dot cache refresh [host...|all]` triggers `POST /-/refresh` on the local
  or remote `nix-cache` proxy (`--url` overrides `http://127.0.0.1:7745`).
- `dot status [host...|all]` prints repository path, branch/commit, working
  tree cleanliness, upstream ahead/behind counts, and `/healthz` proxy status.
- `dot push` runs `git add .` followed by
  `omp --no-session commit --no-changelog --push` in the local checkout.
- `dot build [host]` runs a local `nh os build`. `iso` requires an explicit
  host. Destructive disk flashing remains available only through `just flash-iso`.

## Development

Run `go test ./...` in `packages/dot`. Command/completion tests can be run on
their own with `nix build .#checks.<system>.dot`.

After switching Home Manager, start a new Fish session so an already-loaded old
`dot` function and completion do not shadow the installed command.
