package main

import (
	"errors"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"strings"
	"testing"

	"github.com/spf13/cobra"
)

func TestSyncLocalRepoGuards(t *testing.T) {
	t.Run("dirty working tree fails before fetch", func(t *testing.T) {
		a, calls, _ := testApp(t)
		origOut := a.output
		a.output = func(cmd *cobra.Command, dir, tool string, args []string) (string, error) {
			if tool == "git" && len(args) > 0 && args[0] == "status" {
				return "?? untracked.nix\n", nil
			}
			return origOut(cmd, dir, tool, args)
		}
		_, err := execute(a, "pull")
		if err == nil || !strings.Contains(err.Error(), "uncommitted changes") || len(*calls) != 0 {
			t.Fatalf("err=%v, calls=%#v", err, *calls)
		}
	})

	t.Run("in-progress rebase fails before fetch", func(t *testing.T) {
		a, calls, repo := testApp(t)
		if err := os.MkdirAll(filepath.Join(repo, ".git", "rebase-merge"), 0o755); err != nil {
			t.Fatal(err)
		}
		_, err := execute(a, "pull")
		if err == nil || !strings.Contains(err.Error(), "in-progress Git operation") || len(*calls) != 0 {
			t.Fatalf("err=%v, calls=%#v", err, *calls)
		}
	})

	t.Run("detached HEAD fails before fetch", func(t *testing.T) {
		a, calls, _ := testApp(t)
		origOut := a.output
		a.output = func(cmd *cobra.Command, dir, tool string, args []string) (string, error) {
			if tool == "git" && len(args) > 0 && args[0] == "symbolic-ref" {
				return "", errors.New("not on branch")
			}
			return origOut(cmd, dir, tool, args)
		}
		_, err := execute(a, "pull")
		if err == nil || !strings.Contains(err.Error(), "detached HEAD") || len(*calls) != 0 {
			t.Fatalf("err=%v, calls=%#v", err, *calls)
		}
	})

	t.Run("missing upstream fails before fetch", func(t *testing.T) {
		a, calls, _ := testApp(t)
		origOut := a.output
		a.output = func(cmd *cobra.Command, dir, tool string, args []string) (string, error) {
			if tool == "git" && slices.Contains(args, "@{u}") {
				return "", errors.New("no upstream")
			}
			return origOut(cmd, dir, tool, args)
		}
		_, err := execute(a, "pull")
		if err == nil || !strings.Contains(err.Error(), "no upstream") || len(*calls) != 0 {
			t.Fatalf("err=%v, calls=%#v", err, *calls)
		}
	})

	t.Run("not a git checkout fails", func(t *testing.T) {
		a, calls, repo := testApp(t)
		if err := os.RemoveAll(filepath.Join(repo, ".git")); err != nil {
			t.Fatal(err)
		}
		_, err := execute(a, "pull")
		if err == nil || !strings.Contains(err.Error(), "not a Git checkout") || len(*calls) != 0 {
			t.Fatalf("err=%v, calls=%#v", err, *calls)
		}
	})

	t.Run("missing local checkout auto-clones", func(t *testing.T) {
		a, calls, _ := testApp(t)
		missingRepo := filepath.Join(t.TempDir(), "fresh-dotfiles")
		t.Setenv("DOTFILES_DIR", missingRepo)
		a.run = func(_ *cobra.Command, dir, tool string, args []string) error {
			*calls = append(*calls, invocation{dir, tool, args})
			if tool == "git" && len(args) >= 4 && args[0] == "clone" {
				return os.MkdirAll(filepath.Join(args[3], ".git"), 0o755)
			}
			return nil
		}
		if _, err := execute(a, "pull"); err != nil {
			t.Fatal(err)
		}
		want := []invocation{
			{"", "git", []string{"clone", "--", cloneURL, missingRepo}},
			{missingRepo, "git", []string{"fetch", "--prune"}},
			{missingRepo, "git", []string{"pull", "--rebase"}},
		}
		if !reflect.DeepEqual(*calls, want) {
			t.Fatalf("got %#v, want %#v", *calls, want)
		}
	})

	t.Run("reset discards dirty tree and aborts in-progress rebase", func(t *testing.T) {
		a, calls, repo := testApp(t)
		if err := os.MkdirAll(filepath.Join(repo, ".git", "rebase-merge"), 0o755); err != nil {
			t.Fatal(err)
		}
		origOut := a.output
		a.output = func(cmd *cobra.Command, dir, tool string, args []string) (string, error) {
			if tool == "git" && len(args) > 0 && args[0] == "status" {
				t.Fatal("status check should be skipped when --reset is set")
			}
			return origOut(cmd, dir, tool, args)
		}
		if _, err := execute(a, "pull", "--reset"); err != nil {
			t.Fatal(err)
		}
		want := []invocation{
			{repo, "git", []string{"rebase", "--abort"}},
			{repo, "git", []string{"reset", "--hard", "HEAD"}},
			{repo, "git", []string{"clean", "-fd"}},
			{repo, "git", []string{"fetch", "--prune"}},
			{repo, "git", []string{"pull", "--rebase"}},
		}
		if !reflect.DeepEqual(*calls, want) {
			t.Fatalf("got %#v, want %#v", *calls, want)
		}
	})
}
