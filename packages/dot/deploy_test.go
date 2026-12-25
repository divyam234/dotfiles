package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

func TestRemoteActivationWorkflow(t *testing.T) {
	scenarios := []string{
		"existing",
		"clone",
		"clone-failure",
		"dirty",
		"in-progress",
		"detached-head",
		"no-upstream",
		"pull-failure",
		"cache-failure-continues",
		"activation-failure",
		"not-checkout",
		"explicit-path",
		"environment-path",
		"no-sync-no-refresh",
		"reset-dirty",
		"reset-in-progress",
	}

	for _, action := range []string{"test", "switch", "boot"} {
		for _, scenario := range scenarios {
			t.Run(action+"/"+scenario, func(t *testing.T) {
				a, calls, _ := testApp(t)
				t.Setenv("DOTFILES_DIR", "/missing-local-checkout")
				home := t.TempDir()
				repo := filepath.Join(home, "dotfiles")
				remoteEnv := ""
				args := []string{action, "netcup"}
				if scenario == "explicit-path" || scenario == "environment-path" {
					repo = filepath.Join(home, "repo with 'quotes'; $(touch injected)")
					if scenario == "explicit-path" {
						args = append(args, "--repo", repo)
					} else {
						remoteEnv = repo
					}
				}
				if scenario == "no-sync-no-refresh" {
					args = append(args, "--no-sync", "--no-refresh")
				}
				if scenario == "reset-dirty" || scenario == "reset-in-progress" {
					args = append(args, "--reset")
				}
				if scenario != "clone" && scenario != "clone-failure" {
					dir := filepath.Join(repo, ".git")
					if scenario == "not-checkout" {
						dir = repo
					}
					if err := os.MkdirAll(dir, 0o755); err != nil {
						t.Fatal(err)
					}
					if scenario == "in-progress" || scenario == "reset-in-progress" {
						if err := os.MkdirAll(filepath.Join(repo, ".git", "rebase-merge"), 0o755); err != nil {
							t.Fatal(err)
						}
					}
					if scenario == "no-sync-no-refresh" {
						if err := os.WriteFile(filepath.Join(repo, "flake.nix"), nil, 0o644); err != nil {
							t.Fatal(err)
						}
					}
				}
				if _, err := execute(a, args...); err != nil {
					t.Fatal(err)
				}
				if len(*calls) != 1 || (*calls)[0].Tool != "ssh" || (*calls)[0].Dir != "" || len((*calls)[0].Args) != 6 {
					t.Fatalf("unexpected invocation: %#v", *calls)
				}
				bin := t.TempDir()
				log := filepath.Join(home, "commands")
				git := `#!/bin/sh
case "$1" in
  clone)
    printf 'git %s\n' "$*" >> "$TEST_LOG"
    [ "$SCENARIO" != clone-failure ] || exit 21
    [ "$2" = -- ] && [ "$3" = 'https://github.com/divyam234/dotfiles.git' ] || exit 22
    mkdir -p "$4/.git"
    ;;
  rev-parse)
    if [ "$2" = --git-dir ]; then
      echo .git
      exit 0
    fi
    if [ "$SCENARIO" = no-upstream ]; then
      exit 1
    fi
    echo origin/main
    ;;
  status)
    if [ "$SCENARIO" = dirty ]; then
      echo ' M flake.nix'
    fi
    ;;
  symbolic-ref)
    if [ "$SCENARIO" = detached-head ]; then
      exit 1
    fi
    echo main
    ;;
  rebase|reset|clean)
    printf 'git %s\n' "$*" >> "$TEST_LOG"
    ;;
  fetch)
    [ "$PWD" = "$EXPECTED_REPO" ] && [ "$2" = --prune ] || exit 23
    printf 'git %s\n' "$*" >> "$TEST_LOG"
    ;;
  pull)
    [ "$PWD" = "$EXPECTED_REPO" ] && [ "$2" = --rebase ] || exit 24
    printf 'git %s\n' "$*" >> "$TEST_LOG"
    [ "$SCENARIO" != pull-failure ] || exit 25
    ;;
  *) exit 26 ;;
esac
`
				curl := `#!/bin/sh
printf 'curl %s\n' "$*" >> "$TEST_LOG"
[ "$SCENARIO" != cache-failure-continues ] || exit 22
echo '{"sha256":"abc","generated_at":"2026-12-25T10:00:00Z","paths":1}'
`
				nh := `#!/bin/sh
[ "$PWD" = "$EXPECTED_REPO" ] || exit 27
printf 'nh %s\n' "$*" >> "$TEST_LOG"
[ "$SCENARIO" != activation-failure ] || exit 28
`
				for name, body := range map[string]string{"git": git, "curl": curl, "nh": nh} {
					if err := os.WriteFile(filepath.Join(bin, name), []byte(body), 0o755); err != nil {
						t.Fatal(err)
					}
				}
				cmd := exec.Command("sh", "-c", (*calls)[0].Args[5])
				cmd.Dir = home
				cmd.Env = append(os.Environ(), "HOME="+home, "DOTFILES_DIR="+remoteEnv,
					"PATH="+bin+":"+os.Getenv("PATH"), "TEST_LOG="+log, "EXPECTED_REPO="+repo, "SCENARIO="+scenario)
				out, err := cmd.CombinedOutput()

				fail := strings.HasSuffix(scenario, "failure") ||
					scenario == "not-checkout" ||
					scenario == "dirty" ||
					scenario == "in-progress" ||
					scenario == "detached-head" ||
					scenario == "no-upstream"
				if (err != nil) != fail {
					t.Fatalf("unexpected result: err=%v, output=%s", err, out)
				}
				data, readErr := os.ReadFile(log)
				if readErr != nil && !os.IsNotExist(readErr) {
					t.Fatal(readErr)
				}
				want := ""
				switch scenario {
				case "clone":
					want = "git clone -- " + cloneURL + " " + repo + "\n" +
						"git fetch --prune\n" +
						"git pull --rebase\n" +
						"curl -fsS --max-time 360 -X POST " + a.cacheURL + "/-/refresh\n" +
						"nh os " + action + " . -H netcup\n"
				case "clone-failure":
					want = "git clone -- " + cloneURL + " " + repo + "\n"
				case "not-checkout", "dirty", "in-progress", "detached-head", "no-upstream":
					want = ""
				case "pull-failure":
					want = "git fetch --prune\ngit pull --rebase\n"
				case "no-sync-no-refresh":
					want = "nh os " + action + " . -H netcup\n"
				case "reset-dirty":
					want = "git reset --hard HEAD\n" +
						"git clean -fd\n" +
						"git fetch --prune\n" +
						"git pull --rebase\n" +
						"curl -fsS --max-time 360 -X POST " + a.cacheURL + "/-/refresh\n" +
						"nh os " + action + " . -H netcup\n"
				case "reset-in-progress":
					want = "git rebase --abort\n" +
						"git reset --hard HEAD\n" +
						"git clean -fd\n" +
						"git fetch --prune\n" +
						"git pull --rebase\n" +
						"curl -fsS --max-time 360 -X POST " + a.cacheURL + "/-/refresh\n" +
						"nh os " + action + " . -H netcup\n"
				default:
					want = "git fetch --prune\n" +
						"git pull --rebase\n" +
						"curl -fsS --max-time 360 -X POST " + a.cacheURL + "/-/refresh\n" +
						"nh os " + action + " . -H netcup\n"
				}
				if string(data) != want {
					t.Fatalf("commands=%q, want=%q", data, want)
				}
				if _, err := os.Stat(filepath.Join(home, "injected")); !os.IsNotExist(err) {
					t.Fatal("repository path was executed as code")
				}
			})
		}
	}
}
