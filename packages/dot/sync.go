package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/spf13/cobra"
)

const cloneURL = "https://github.com/divyam234/dotfiles.git"

var inProgressGitMarkers = []string{
	"rebase-merge",
	"rebase-apply",
	"MERGE_HEAD",
	"CHERRY_PICK_HEAD",
	"REVERT_HEAD",
	"BISECT_LOG",
}

func (a *app) abortInProgressGitOp(cmd *cobra.Command, repo, gitDir string) error {
	for _, op := range []struct {
		marker string
		args   []string
	}{
		{"rebase-merge", []string{"rebase", "--abort"}},
		{"rebase-apply", []string{"rebase", "--abort"}},
		{"MERGE_HEAD", []string{"merge", "--abort"}},
		{"CHERRY_PICK_HEAD", []string{"cherry-pick", "--abort"}},
		{"REVERT_HEAD", []string{"revert", "--abort"}},
		{"BISECT_LOG", []string{"bisect", "reset"}},
	} {
		if _, err := os.Stat(filepath.Join(gitDir, op.marker)); err == nil {
			if err := a.run(cmd, repo, "git", op.args); err != nil {
				return err
			}
		}
	}
	return nil
}

func (a *app) syncLocalRepo(cmd *cobra.Command, reset bool) (string, error) {
	repo, err := a.resolveLocalRepo()
	if err != nil {
		return "", err
	}

	if _, err := os.Lstat(repo); err != nil {
		if !os.IsNotExist(err) {
			return "", fmt.Errorf("inspect repository %q: %w", repo, err)
		}
		if err := a.run(cmd, "", "git", []string{"clone", "--", cloneURL, repo}); err != nil {
			return "", err
		}
	}

	if _, err := os.Stat(filepath.Join(repo, ".git")); err != nil {
		return "", fmt.Errorf("not a Git checkout: %q", repo)
	}

	gitDir, err := a.output(cmd, repo, "git", []string{"rev-parse", "--git-dir"})
	if err != nil {
		return "", err
	}
	gitDir = strings.TrimSpace(gitDir)
	if !filepath.IsAbs(gitDir) {
		gitDir = filepath.Join(repo, gitDir)
	}

	if reset {
		if err := a.abortInProgressGitOp(cmd, repo, gitDir); err != nil {
			return "", err
		}
		if err := a.run(cmd, repo, "git", []string{"reset", "--hard", "HEAD"}); err != nil {
			return "", err
		}
		if err := a.run(cmd, repo, "git", []string{"clean", "-fd"}); err != nil {
			return "", err
		}
	} else {
		for _, marker := range inProgressGitMarkers {
			if _, err := os.Stat(filepath.Join(gitDir, marker)); err == nil {
				return "", fmt.Errorf("dotfiles checkout %q has an in-progress Git operation (%s); finish or abort it first (or pass --reset)", repo, marker)
			}
		}

		status, err := a.output(cmd, repo, "git", []string{"status", "--porcelain"})
		if err != nil {
			return "", err
		}
		if strings.TrimSpace(status) != "" {
			return "", fmt.Errorf("dotfiles checkout %q has uncommitted changes; commit/push or stash first (or pass --reset)", repo)
		}
	}

	branch, err := a.output(cmd, repo, "git", []string{"symbolic-ref", "--short", "-q", "HEAD"})
	if err != nil || strings.TrimSpace(branch) == "" {
		return "", fmt.Errorf("dotfiles checkout %q is in detached HEAD state; check out a branch first", repo)
	}

	upstream, err := a.output(cmd, repo, "git", []string{"rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"})
	if err != nil || strings.TrimSpace(upstream) == "" {
		return "", fmt.Errorf("dotfiles checkout %q has no upstream tracking branch configured", repo)
	}

	if err := a.run(cmd, repo, "git", []string{"fetch", "--prune"}); err != nil {
		return "", err
	}
	if err := a.run(cmd, repo, "git", []string{"pull", "--rebase"}); err != nil {
		return "", err
	}
	return repo, nil
}

// warnLocalChangesForRemote reminds the user when deploying to another host
// while the local checkout has unpublished work.
func (a *app) warnLocalChangesForRemote(cmd *cobra.Command) {
	repo, err := a.resolveLocalRepo()
	if err != nil {
		return
	}
	if _, err := os.Stat(filepath.Join(repo, ".git")); err != nil {
		return
	}
	if status, err := a.output(cmd, repo, "git", []string{"status", "--porcelain"}); err == nil && strings.TrimSpace(status) != "" {
		fmt.Fprintf(cmd.ErrOrStderr(), "warning: local dotfiles checkout %q has uncommitted changes (remote uses pushed Git commits; run 'dot push' first)\n", repo)
	}
	if ahead, err := a.output(cmd, repo, "git", []string{"rev-list", "--count", "@{u}..HEAD"}); err == nil {
		if count, convErr := strconv.Atoi(strings.TrimSpace(ahead)); convErr == nil && count > 0 {
			fmt.Fprintf(cmd.ErrOrStderr(), "warning: local dotfiles checkout %q has %d unpushed commit(s) (run 'dot push' first)\n", repo, count)
		}
	}
}

func remoteSyncScript(repoExpr string, reset bool) string {
	var script strings.Builder
	script.WriteString("set -e\n")
	script.WriteString("repo=" + repoExpr + "\n")
	script.WriteString("if [ ! -e \"$repo\" ] && [ ! -L \"$repo\" ]; then\n")
	script.WriteString("  git clone -- " + quoteShell(cloneURL) + " \"$repo\"\n")
	script.WriteString("fi\n")
	script.WriteString("if [ ! -e \"$repo/.git\" ]; then\n")
	script.WriteString("  echo \"Not a Git checkout: $repo\" >&2\n")
	script.WriteString("  exit 1\n")
	script.WriteString("fi\n")
	script.WriteString("cd -- \"$repo\"\n")
	script.WriteString("git_dir=$(git rev-parse --git-dir)\n")
	if reset {
		script.WriteString("if [ -e \"$git_dir/rebase-merge\" ] || [ -e \"$git_dir/rebase-apply\" ]; then\n")
		script.WriteString("  git rebase --abort\n")
		script.WriteString("fi\n")
		script.WriteString("if [ -e \"$git_dir/MERGE_HEAD\" ]; then\n")
		script.WriteString("  git merge --abort\n")
		script.WriteString("fi\n")
		script.WriteString("if [ -e \"$git_dir/CHERRY_PICK_HEAD\" ]; then\n")
		script.WriteString("  git cherry-pick --abort\n")
		script.WriteString("fi\n")
		script.WriteString("if [ -e \"$git_dir/REVERT_HEAD\" ]; then\n")
		script.WriteString("  git revert --abort\n")
		script.WriteString("fi\n")
		script.WriteString("if [ -e \"$git_dir/BISECT_LOG\" ]; then\n")
		script.WriteString("  git bisect reset\n")
		script.WriteString("fi\n")
		script.WriteString("git reset --hard HEAD\n")
		script.WriteString("git clean -fd\n")
	} else {
		script.WriteString("for marker in " + strings.Join(inProgressGitMarkers, " ") + "; do\n")
		script.WriteString("  if [ -e \"$git_dir/$marker\" ]; then\n")
		script.WriteString("    echo \"Dotfiles checkout has an in-progress Git operation ($marker): $repo\" >&2\n")
		script.WriteString("    exit 1\n")
		script.WriteString("  fi\n")
		script.WriteString("done\n")
		script.WriteString("if [ -n \"$(git status --porcelain)\" ]; then\n")
		script.WriteString("  echo \"Dotfiles checkout has uncommitted changes: $repo\" >&2\n")
		script.WriteString("  exit 1\n")
		script.WriteString("fi\n")
	}
	script.WriteString("if ! git symbolic-ref --short -q HEAD >/dev/null 2>&1; then\n")
	script.WriteString("  echo \"Dotfiles checkout is in detached HEAD state: $repo\" >&2\n")
	script.WriteString("  exit 1\n")
	script.WriteString("fi\n")
	script.WriteString("if ! git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then\n")
	script.WriteString("  echo \"Dotfiles checkout has no upstream tracking branch: $repo\" >&2\n")
	script.WriteString("  exit 1\n")
	script.WriteString("fi\n")
	script.WriteString("git fetch --prune\n")
	script.WriteString("git pull --rebase\n")
	return script.String()
}
