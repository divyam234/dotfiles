package main

import "github.com/spf13/cobra"

func (a *app) pullCommand() *cobra.Command {
	var reset bool
	cmd := &cobra.Command{
		Use:               "pull [host...|all]",
		Short:             "Sync the local or remote dotfiles checkout with git pull --rebase",
		ValidArgsFunction: a.completeHosts(true, true),
		RunE: func(cmd *cobra.Command, args []string) error {
			if len(args) == 0 {
				_, err := a.syncLocalRepo(cmd, reset)
				return err
			}
			hosts, err := a.resolveHostTargets(args)
			if err != nil {
				return err
			}
			return a.runForHosts(cmd, hosts, func(host string, remote bool) error {
				if !remote {
					_, err := a.syncLocalRepo(cmd, reset)
					return err
				}
				return a.runSSH(cmd, host, false, remoteSyncScript(a.remoteRepo(), reset))
			})
		},
	}
	cmd.Flags().BoolVar(&reset, "reset", false, "Abort in-progress Git ops and discard uncommitted/untracked changes before syncing")
	return cmd
}
