package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/spf13/cobra"
)

func (a *app) statusCommand() *cobra.Command {
	return &cobra.Command{
		Use:               "status [host...|all]",
		Short:             "Show dotfiles Git and binary cache status for local or remote hosts",
		ValidArgsFunction: a.completeHosts(true, true),
		RunE: func(cmd *cobra.Command, args []string) error {
			if len(args) == 0 {
				return a.localStatus(cmd)
			}
			hosts, err := a.resolveHostTargets(args)
			if err != nil {
				return err
			}
			return a.runForHosts(cmd, hosts, func(host string, remote bool) error {
				if !remote {
					return a.localStatus(cmd)
				}
				return a.runSSH(cmd, host, false, remoteStatusScript(a.remoteRepo(), a.effectiveCacheURL()))
			})
		},
	}
}

func (a *app) localStatus(cmd *cobra.Command) error {
	out := cmd.OutOrStdout()
	repo, err := a.resolveLocalRepo()
	if err != nil {
		return err
	}
	fmt.Fprintf(out, "repo:   %s\n", repo)

	if _, err := os.Stat(filepath.Join(repo, ".git")); err != nil {
		fmt.Fprintln(out, "commit: missing (not a Git checkout)")
		fmt.Fprintf(out, "cache:  %s\n", checkCacheHealth(cmd.Context(), a.cacheClient(), a.effectiveCacheURL()))
		return nil
	}

	branch, err := a.output(cmd, repo, "git", []string{"symbolic-ref", "--short", "-q", "HEAD"})
	branchName := strings.TrimSpace(branch)
	if err != nil || branchName == "" {
		branchName = "DETACHED"
	}
	sha, err := a.output(cmd, repo, "git", []string{"rev-parse", "--short", "HEAD"})
	if err != nil {
		return err
	}
	subject, _ := a.output(cmd, repo, "git", []string{"log", "-1", "--format=%s"})
	fmt.Fprintf(out, "commit: %s @ %s (%s)\n", branchName, strings.TrimSpace(sha), strings.TrimSpace(subject))

	treeState := "clean"
	if gitDir, err := a.output(cmd, repo, "git", []string{"rev-parse", "--git-dir"}); err == nil {
		gd := strings.TrimSpace(gitDir)
		if !filepath.IsAbs(gd) {
			gd = filepath.Join(repo, gd)
		}
		for _, marker := range inProgressGitMarkers {
			if _, err := os.Stat(filepath.Join(gd, marker)); err == nil {
				treeState = "in-progress (" + marker + ")"
				break
			}
		}
	}
	if statusOut, err := a.output(cmd, repo, "git", []string{"status", "--porcelain"}); err == nil {
		trimmed := strings.TrimSpace(statusOut)
		if trimmed != "" {
			lines := len(strings.Split(trimmed, "\n"))
			dirty := fmt.Sprintf("dirty (%d file(s))", lines)
			if treeState == "clean" {
				treeState = dirty
			} else {
				treeState += ", " + dirty
			}
		}
	}
	fmt.Fprintf(out, "tree:   %s\n", treeState)

	syncState := "no upstream"
	if lr, err := a.output(cmd, repo, "git", []string{"rev-list", "--left-right", "--count", "@{u}...HEAD"}); err == nil {
		fields := strings.Fields(lr)
		if len(fields) == 2 {
			behind, err1 := strconv.Atoi(fields[0])
			ahead, err2 := strconv.Atoi(fields[1])
			if err1 == nil && err2 == nil {
				switch {
				case ahead == 0 && behind == 0:
					syncState = "up to date"
				case ahead > 0 && behind == 0:
					syncState = fmt.Sprintf("ahead %d", ahead)
				case ahead == 0 && behind > 0:
					syncState = fmt.Sprintf("behind %d", behind)
				default:
					syncState = fmt.Sprintf("diverged (ahead %d, behind %d)", ahead, behind)
				}
			}
		}
	}
	fmt.Fprintf(out, "sync:   %s\n", syncState)
	fmt.Fprintf(out, "cache:  %s\n", checkCacheHealth(cmd.Context(), a.cacheClient(), a.effectiveCacheURL()))
	return nil
}

func remoteStatusScript(repoExpr, cacheURL string) string {
	healthURL := strings.TrimRight(cacheURL, "/") + "/healthz"
	return "repo=" + repoExpr + "\n" +
		"printf 'repo:   %s\\n' \"$repo\"\n" +
		"if [ ! -e \"$repo/.git\" ]; then\n" +
		"  printf 'commit: missing (not a Git checkout)\\n'\n" +
		"else\n" +
		"  cd -- \"$repo\"\n" +
		"  branch=$(git symbolic-ref --short -q HEAD 2>/dev/null || echo DETACHED)\n" +
		"  sha=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)\n" +
		"  subj=$(git log -1 --format=%s 2>/dev/null || true)\n" +
		"  printf 'commit: %s @ %s (%s)\\n' \"$branch\" \"$sha\" \"$subj\"\n" +
		"  git_dir=$(git rev-parse --git-dir 2>/dev/null || true)\n" +
		"  state=clean\n" +
		"  for marker in " + strings.Join(inProgressGitMarkers, " ") + "; do\n" +
		"    if [ -n \"$git_dir\" ] && [ -e \"$git_dir/$marker\" ]; then\n" +
		"      state=\"in-progress ($marker)\"\n" +
		"      break\n" +
		"    fi\n" +
		"  done\n" +
		"  dirty=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')\n" +
		"  if [ \"${dirty:-0}\" -gt 0 ]; then\n" +
		"    if [ \"$state\" = clean ]; then\n" +
		"      state=\"dirty ($dirty file(s))\"\n" +
		"    else\n" +
		"      state=\"$state, dirty ($dirty file(s))\"\n" +
		"    fi\n" +
		"  fi\n" +
		"  printf 'tree:   %s\\n' \"$state\"\n" +
		"  if counts=$(git rev-list --left-right --count '@{u}...HEAD' 2>/dev/null); then\n" +
		"    set -- $counts\n" +
		"    behind=${1:-0}\n" +
		"    ahead=${2:-0}\n" +
		"    if [ \"$ahead\" -eq 0 ] && [ \"$behind\" -eq 0 ]; then\n" +
		"      sync_state='up to date'\n" +
		"    elif [ \"$ahead\" -gt 0 ] && [ \"$behind\" -eq 0 ]; then\n" +
		"      sync_state=\"ahead $ahead\"\n" +
		"    elif [ \"$ahead\" -eq 0 ] && [ \"$behind\" -gt 0 ]; then\n" +
		"      sync_state=\"behind $behind\"\n" +
		"    else\n" +
		"      sync_state=\"diverged (ahead $ahead, behind $behind)\"\n" +
		"    fi\n" +
		"  else\n" +
		"    sync_state='no upstream'\n" +
		"  fi\n" +
		"  printf 'sync:   %s\\n' \"$sync_state\"\n" +
		"fi\n" +
		"if command -v curl >/dev/null 2>&1 && curl -fsS --max-time 3 " + quoteShell(healthURL) + " >/dev/null 2>&1; then\n" +
		"  printf 'cache:  ok\\n'\n" +
		"else\n" +
		"  printf 'cache:  unreachable\\n'\n" +
		"fi\n"
}
