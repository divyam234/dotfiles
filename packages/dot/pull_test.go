package main

import (
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	"github.com/spf13/cobra"
)

func TestPullLocal(t *testing.T) {
	for _, args := range [][]string{{"pull"}, {"pull", "laptop"}} {
		a, calls, repo := testApp(t)
		if _, err := execute(a, args...); err != nil {
			t.Fatal(err)
		}
		want := []invocation{
			{repo, "git", []string{"fetch", "--prune"}},
			{repo, "git", []string{"pull", "--rebase"}},
		}
		if !reflect.DeepEqual(*calls, want) {
			t.Fatalf("got %#v, want %#v", *calls, want)
		}
	}
}

func TestPullRemotePaths(t *testing.T) {
	for _, mode := range []string{"home", "environment", "explicit", "clone"} {
		t.Run(mode, func(t *testing.T) {
			a, calls, _ := testApp(t)
			t.Setenv("DOTFILES_DIR", "/missing-local-checkout")
			home := t.TempDir()
			remoteRepo := filepath.Join(home, "dotfiles")
			remoteEnv := ""
			args := []string{"pull", "netcup"}
			if mode == "environment" || mode == "explicit" {
				remoteRepo = filepath.Join(home, "repo with 'quotes'; $(touch injected)")
				if mode == "environment" {
					remoteEnv = remoteRepo
				} else {
					args = append(args, "--repo", remoteRepo)
				}
			}
			if mode != "clone" {
				if err := os.MkdirAll(filepath.Join(remoteRepo, ".git"), 0o755); err != nil {
					t.Fatal(err)
				}
			}
			if _, err := execute(a, args...); err != nil {
				t.Fatal(err)
			}
			if len(*calls) != 1 {
				t.Fatalf("calls=%#v", *calls)
			}
			call := (*calls)[0]
			if call.Tool != "ssh" || call.Dir != "" || len(call.Args) != 7 ||
				!reflect.DeepEqual(call.Args[:6], []string{"-o", "ConnectTimeout=10", "-o", "BatchMode=yes", "--", "netcup"}) {
				t.Fatalf("unexpected SSH invocation: %#v", call)
			}
			bin := t.TempDir()
			log := filepath.Join(home, "git.log")
			git := `#!/bin/sh
case "$1" in
  clone)
    printf 'clone %s\n' "$4" >> "$TEST_LOG"
    mkdir -p "$4/.git"
    ;;
  rev-parse)
    if [ "$2" = --git-dir ]; then echo .git; else echo origin/main; fi
    ;;
  status) ;;
  symbolic-ref) echo main ;;
  fetch|pull)
    printf '%s %s %s\n' "$PWD" "$1" "$2" >> "$TEST_LOG"
    ;;
  *) exit 1 ;;
esac
`
			if err := os.WriteFile(filepath.Join(bin, "git"), []byte(git), 0o755); err != nil {
				t.Fatal(err)
			}
			cmd := exec.Command("sh", "-c", call.Args[6])
			cmd.Dir = home
			cmd.Env = append(os.Environ(), "HOME="+home, "DOTFILES_DIR="+remoteEnv,
				"PATH="+bin+":"+os.Getenv("PATH"), "TEST_LOG="+log)
			out, err := cmd.CombinedOutput()
			if err != nil {
				t.Fatalf("output=%q, err=%v", out, err)
			}
			data, err := os.ReadFile(log)
			if err != nil {
				t.Fatal(err)
			}
			want := ""
			if mode == "clone" {
				want += "clone " + remoteRepo + "\n"
			}
			want += remoteRepo + " fetch --prune\n" + remoteRepo + " pull --rebase\n"
			if string(data) != want {
				t.Fatalf("log=%q, want=%q", data, want)
			}
			if _, err := os.Stat(filepath.Join(home, "injected")); !os.IsNotExist(err) {
				t.Fatal("repository path was interpreted as shell code")
			}
		})
	}
}

func TestPullAll(t *testing.T) {
	a, calls, repo := testApp(t)
	out, err := execute(a, "pull", "all")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(out, "==> laptop") || !strings.Contains(out, "==> netcup") || !strings.Contains(out, "Summary: 2/2 succeeded") {
		t.Fatalf("unexpected output: %q", out)
	}
	if len(*calls) != 3 || (*calls)[0].Dir != repo || (*calls)[2].Tool != "ssh" {
		t.Fatalf("unexpected calls: %#v", *calls)
	}
}

func TestPullRejectsInvalidTargets(t *testing.T) {
	for _, args := range [][]string{{"pull", "unknown"}, {"pull", "all", "netcup"}} {
		a, calls, _ := testApp(t)
		a.hostname = func() (string, error) { t.Fatal("unexpected hostname lookup"); return "", nil }
		if _, err := execute(a, args...); err == nil || len(*calls) != 0 {
			t.Fatalf("err=%v, calls=%#v", err, *calls)
		}
	}
}

func TestPullFailures(t *testing.T) {
	a, calls, _ := testApp(t)
	a.hostname = func() (string, error) { return "", errors.New("unavailable") }
	if _, err := execute(a, "pull", "netcup"); err == nil || !strings.Contains(err.Error(), "hostname") || len(*calls) != 0 {
		t.Fatalf("err=%v, calls=%#v", err, *calls)
	}
	want := errors.New("SSH or Git failed")
	a.hostname = func() (string, error) { return "workstation", nil }
	a.run = func(_ *cobra.Command, _, _ string, _ []string) error { return want }
	if _, err := execute(a, "pull", "netcup"); !errors.Is(err, want) {
		t.Fatalf("got %v, want %v", err, want)
	}
}
