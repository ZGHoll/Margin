package main

// Finding World of Warcraft: Forever and Margin's files in it. Only Margin's own saved file and its addon folder are
// ever read or written.

import (
	"os"
	"path/filepath"
	"strings"

	"golang.org/x/sys/windows/registry"
)

// Places to look, most likely first. The Battle.net install path is in the registry; Forever lives in _forever_.
func wowCandidates() []string {
	var out []string
	for _, key := range []string{`SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft`, `SOFTWARE\Blizzard Entertainment\World of Warcraft`} {
		if k, err := registry.OpenKey(registry.LOCAL_MACHINE, key, registry.QUERY_VALUE); err == nil {
			if p, _, err := k.GetStringValue("InstallPath"); err == nil && p != "" {
				root := filepath.Clean(p)
				// InstallPath points at a flavour folder (_retail_, _classic_...): Forever sits beside it
				out = append(out, filepath.Join(filepath.Dir(root), "_forever_"), filepath.Join(root, "_forever_"))
			}
			k.Close()
		}
	}
	for _, d := range []string{"C", "D", "E", "F"} {
		out = append(out, d+`:\World of Warcraft\_forever_`, d+`:\Program Files (x86)\World of Warcraft\_forever_`,
			d+`:\Program Files\World of Warcraft\_forever_`, d+`:\Games\World of Warcraft\_forever_`)
	}
	return out
}

// isWow: a Forever folder has Interface\AddOns or WTF in it.
func isWow(dir string) bool {
	for _, sub := range []string{`Interface\AddOns`, "WTF"} {
		if st, err := os.Stat(filepath.Join(dir, sub)); err == nil && st.IsDir() {
			return true
		}
	}
	return false
}

func findWow() string {
	for _, c := range wowCandidates() {
		if isWow(c) {
			return c
		}
	}
	return ""
}

// savedFiles: MarginScanner.lua for each WoW account on this PC.
func savedFiles(wow string) []string {
	m, _ := filepath.Glob(filepath.Join(wow, "WTF", "Account", "*", "SavedVariables", "MarginScanner.lua"))
	return m
}

func addonDir(wow string) string { return filepath.Join(wow, "Interface", "AddOns", "MarginScanner") }

// addonVersion reads "## Version:" from the addon's .toc ("" when Margin Tools isn't installed).
func addonVersion(wow string) string {
	b, err := os.ReadFile(filepath.Join(addonDir(wow), "MarginScanner.toc"))
	if err != nil {
		return ""
	}
	for _, line := range strings.Split(string(b), "\n") {
		if strings.HasPrefix(line, "## Version:") {
			return strings.TrimSpace(strings.TrimPrefix(line, "## Version:"))
		}
	}
	return ""
}

// readsExtras: 1.9's addon (MarginItems.lua) reads the full price file the site publishes.
func readsExtras(wow string) bool {
	_, err := os.Stat(filepath.Join(addonDir(wow), "MarginItems.lua"))
	return err == nil
}

// accountName: the account folder's name ("53750971#1"), for the activity list.
func accountName(saved string) string {
	return filepath.Base(filepath.Dir(filepath.Dir(saved)))
}
