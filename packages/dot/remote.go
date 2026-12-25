package main

import (
	"strings"

	"github.com/spf13/cobra"
)

type activationOptions struct {
	noSync    bool
	noRefresh bool
	reset     bool
}

func sshArgs(interactive bool, host, script string) []string {
	args := []string{"-o", "ConnectTimeout=10"}
	if interactive {
		args = append(args, "-t")
	} else {
		args = append(args, "-o", "BatchMode=yes")
	}
	return append(args, "--", host, "sh -c "+quoteShell(script))
}

func (a *app) runSSH(cmd *cobra.Command, host string, interactive bool, script string) error {
	return a.run(cmd, "", "ssh", sshArgs(interactive, host, script))
}

func (a *app) outputSSH(cmd *cobra.Command, host, script string) (string, error) {
	return a.output(cmd, "", "ssh", sshArgs(false, host, script))
}

// Resolve defaults on the remote host, not against the local environment.
func (a *app) remoteRepo() string {
	if a.repo != "" {
		return quoteShell(a.repo)
	}
	return `"${DOTFILES_DIR:-$HOME/dotfiles}"`
}

func quoteShell(value string) string {
	return "'" + strings.ReplaceAll(value, "'", `'"'"'`) + "'"
}

func remoteCacheRefreshScript(cacheURL string, fatal bool) string {
	endpoint := strings.TrimRight(cacheURL, "/") + "/-/refresh"
	if fatal {
		return "set -e\n" +
			"if ! command -v curl >/dev/null 2>&1; then\n" +
			"  echo 'curl is required on the remote host to refresh the cache' >&2\n" +
			"  exit 1\n" +
			"fi\n" +
			"curl -fsS --max-time 360 -X POST " + quoteShell(endpoint) + "\n"
	}
	return "if command -v curl >/dev/null 2>&1; then\n" +
		"  if ! curl -fsS --max-time 360 -X POST " + quoteShell(endpoint) + " >/dev/null; then\n" +
		"    echo 'warning: cache refresh failed; continuing' >&2\n" +
		"  fi\n" +
		"else\n" +
		"  echo 'warning: curl not found; skipping cache refresh' >&2\n" +
		"fi\n"
}

func (a *app) remoteActivation(cmd *cobra.Command, host string, nhArgs []string, opts activationOptions) error {
	command := []string{"nh"}
	for _, arg := range nhArgs {
		command = append(command, quoteShell(arg))
	}

	var script strings.Builder
	if opts.noSync {
		script.WriteString("set -e\nrepo=" + a.remoteRepo() + "\n")
		script.WriteString("if [ ! -f \"$repo/flake.nix\" ]; then\n")
		script.WriteString("  echo \"No accessible flake.nix in $repo\" >&2\n")
		script.WriteString("  exit 1\n")
		script.WriteString("fi\n")
		script.WriteString("cd -- \"$repo\"\n")
	} else {
		script.WriteString(remoteSyncScript(a.remoteRepo(), opts.reset))
	}
	if !opts.noRefresh {
		script.WriteString(remoteCacheRefreshScript(a.effectiveCacheURL(), false))
	}
	script.WriteString("exec " + strings.Join(command, " "))

	// A terminal allows nh/sudo to prompt on the remote host.
	return a.runSSH(cmd, host, true, script.String())
}

func (a *app) remoteClean(cmd *cobra.Command, host string) error {
	return a.runSSH(cmd, host, true, "exec nh clean all")
}
