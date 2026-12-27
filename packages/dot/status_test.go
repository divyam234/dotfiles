package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/spf13/cobra"
)

func TestStatusLocal(t *testing.T) {
	a, _, repo := testApp(t)
	origOut := a.output
	a.output = func(cmd *cobra.Command, dir, tool string, args []string) (string, error) {
		if tool == "git" && len(args) > 0 && args[0] == "status" {
			return " M flake.nix\n?? extra.nix\n", nil
		}
		if tool == "git" && slices.Contains(args, "--left-right") {
			return "1\t2\n", nil
		}
		return origOut(cmd, dir, tool, args)
	}
	out, err := execute(a, "status")
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{
		"repo:   " + repo,
		"commit: main @ abc1234 (latest commit)",
		"tree:   dirty (2 file(s))",
		"sync:   diverged (ahead 2, behind 1)",
		"cache:  ok",
	} {
		if !strings.Contains(out, want) {
			t.Fatalf("missing %q in output:\n%s", want, out)
		}
	}
}

func TestStatusRemoteScript(t *testing.T) {
	a, calls, _ := testApp(t)
	home := t.TempDir()
	repo := filepath.Join(home, "dotfiles")
	if err := os.MkdirAll(filepath.Join(repo, ".git"), 0o755); err != nil {
		t.Fatal(err)
	}
	if _, err := execute(a, "status", "netcup"); err != nil {
		t.Fatal(err)
	}
	if len(*calls) != 1 || (*calls)[0].Tool != "ssh" || len((*calls)[0].Args) != 7 {
		t.Fatalf("unexpected calls: %#v", *calls)
	}
	bin := t.TempDir()
	git := `#!/bin/sh
case "$1" in
  symbolic-ref) echo main ;;
  rev-parse)
    if [ "$2" = --git-dir ]; then echo .git; else echo deadbee; fi
    ;;
  log) echo "test subject" ;;
  status) ;;
  rev-list) printf '0\t0\n' ;;
esac
`
	curl := "#!/bin/sh\necho ok\n"
	for name, body := range map[string]string{"git": git, "curl": curl} {
		if err := os.WriteFile(filepath.Join(bin, name), []byte(body), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	cmd := exec.Command("sh", "-c", (*calls)[0].Args[6])
	cmd.Dir = home
	cmd.Env = append(os.Environ(), "HOME="+home, "DOTFILES_DIR=", "PATH="+bin+":"+os.Getenv("PATH"))
	out, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("err=%v, out=%s", err, out)
	}
	for _, want := range []string{
		"repo:   " + repo,
		"commit: main @ deadbee (test subject)",
		"tree:   clean",
		"sync:   up to date",
		"cache:  ok",
	} {
		if !strings.Contains(string(out), want) {
			t.Fatalf("missing %q in output:\n%s", want, out)
		}
	}
}
