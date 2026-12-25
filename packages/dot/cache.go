package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"

	"github.com/spf13/cobra"
)

const defaultCacheURL = "http://127.0.0.1:7745"

type cacheRefreshResult struct {
	SHA256      string `json:"sha256"`
	GeneratedAt string `json:"generated_at"`
	Paths       int    `json:"paths"`
}

func (a *app) effectiveCacheURL() string {
	if a.cacheURL != "" {
		return a.cacheURL
	}
	return defaultCacheURL
}

func (a *app) cacheClient() *http.Client {
	if a.httpClient != nil {
		return a.httpClient
	}
	return &http.Client{Timeout: 6 * time.Minute}
}

func (a *app) cacheCommand() *cobra.Command {
	cache := &cobra.Command{
		Use: "cache", Short: "Manage the binary cache proxy",
		Args: cobra.NoArgs, ValidArgsFunction: noCompletions,
	}
	var url string
	refresh := &cobra.Command{
		Use:               "refresh [host...|all]",
		Short:             "Download and verify the latest binary cache index",
		ValidArgsFunction: a.completeHosts(true, true),
		RunE: func(cmd *cobra.Command, args []string) error {
			targetURL := url
			if targetURL == "" {
				targetURL = a.effectiveCacheURL()
			}
			if len(args) == 0 {
				return refreshCache(cmd.Context(), a.cacheClient(), targetURL, cmd.OutOrStdout())
			}
			hosts, err := a.resolveHostTargets(args)
			if err != nil {
				return err
			}
			return a.runForHosts(cmd, hosts, func(host string, remote bool) error {
				if !remote {
					return refreshCache(cmd.Context(), a.cacheClient(), targetURL, cmd.OutOrStdout())
				}
				body, err := a.outputSSH(cmd, host, remoteCacheRefreshScript(targetURL, true))
				if err != nil {
					return err
				}
				result, err := decodeCacheRefresh(strings.NewReader(body))
				if err != nil {
					return err
				}
				return formatCacheRefresh(cmd.OutOrStdout(), result)
			})
		},
	}
	refresh.Flags().StringVar(&url, "url", "", "Binary cache proxy URL (default "+defaultCacheURL+")")
	cache.AddCommand(refresh)
	return cache
}

func refreshCache(ctx context.Context, client *http.Client, url string, out io.Writer) error {
	request, err := http.NewRequestWithContext(ctx, http.MethodPost, strings.TrimRight(url, "/")+"/-/refresh", nil)
	if err != nil {
		return fmt.Errorf("create cache refresh request: %w", err)
	}
	response, err := client.Do(request)
	if err != nil {
		return fmt.Errorf("refresh cache: %w", err)
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(io.LimitReader(response.Body, 4096))
		return fmt.Errorf("cache refresh failed (HTTP %d): %s", response.StatusCode, strings.TrimSpace(string(body)))
	}
	result, err := decodeCacheRefresh(io.LimitReader(response.Body, 64*1024))
	if err != nil {
		return err
	}
	return formatCacheRefresh(out, result)
}

func decodeCacheRefresh(r io.Reader) (cacheRefreshResult, error) {
	var result cacheRefreshResult
	if err := json.NewDecoder(r).Decode(&result); err != nil {
		return result, fmt.Errorf("decode cache refresh result: %w", err)
	}
	if result.SHA256 == "" {
		return result, fmt.Errorf("cache refresh response has no index identity")
	}
	return result, nil
}

func formatCacheRefresh(out io.Writer, result cacheRefreshResult) error {
	_, err := fmt.Fprintf(out, "Cache refreshed: sha256:%s (generated %s, %d paths)\n", result.SHA256, result.GeneratedAt, result.Paths)
	return err
}

func checkCacheHealth(ctx context.Context, client *http.Client, url string) string {
	ctx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, strings.TrimRight(url, "/")+"/healthz", nil)
	if err != nil {
		return "unreachable"
	}
	response, err := client.Do(request)
	if err != nil {
		return "unreachable"
	}
	defer response.Body.Close()
	if response.StatusCode == http.StatusOK {
		return "ok"
	}
	return fmt.Sprintf("HTTP %d", response.StatusCode)
}
