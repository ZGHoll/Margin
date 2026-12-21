package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

// The app must send exactly what the site's auto sync sends: tests/app/trim_js.js runs site/sync.js's trimFile on
// the same file. MARGIN_REAL_FILE (optional) adds a real saved file to the comparison.
func TestTrimMatchesSite(t *testing.T) {
	if _, err := exec.LookPath("node"); err != nil {
		t.Skip("node not installed")
	}
	files, _ := filepath.Glob("testdata/*.lua")
	if real := os.Getenv("MARGIN_REAL_FILE"); real != "" {
		files = append(files, real)
	}
	for _, f := range files {
		b, err := os.ReadFile(f)
		if err != nil {
			t.Fatal(err)
		}
		want, err := exec.Command("node", "../tests/app/trim_js.js", f).Output()
		if err != nil {
			t.Fatalf("%s: node: %v", f, err)
		}
		got, ok := trimFile(string(b))
		if !ok {
			got = "<null>"
		}
		if got != string(want) {
			n := 0
			for n < len(got) && n < len(want) && got[n] == want[n] {
				n++
			}
			t.Errorf("%s: differs from the site at byte %d:\n go: %q\n js: %q", f, n, clip(got, n), clip(string(want), n))
		}
	}
}

func clip(s string, n int) string {
	if n > len(s) {
		n = len(s)
	}
	e := n + 80
	if e > len(s) {
		e = len(s)
	}
	return s[n:e]
}

func TestTrimKeepsPrivateThingsHome(t *testing.T) {
	b, _ := os.ReadFile("testdata/tricky.lua")
	got, ok := trimFile(string(b))
	if !ok {
		t.Fatal("not read")
	}
	for _, s := range []string{"ledger", "Su Ln", "mail", "secret", "PRIEST", "nodeLog", "usage", `["nodes"]`, `["sales"]`} {
		if strings.Contains(got, s) {
			t.Errorf("sent %q", s)
		}
	}
	for _, s := range []string{`["clear"] = 3151`, `["board"] = "Suln"`, `["scanned"]`, `escaped quote`} {
		if !strings.Contains(got, s) {
			t.Errorf("left out %q", s)
		}
	}
	if _, ok := trimFile("not a margin file"); ok {
		t.Error("a file without MarginScannerDB was read")
	}
}
