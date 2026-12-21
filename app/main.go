// Margin Tools app: a tray icon that puts fresh prices into the Margin Tools addon every 30 minutes and sends
// Margin's saved file when the game saves it, as the site's auto sync does. One small window, built when opened and
// gone when closed. Windows only for now. See app/README.md.
package main

import (
	"embed"
	"os"
	"sync"
	"time"

	"fyne.io/systray"
	"golang.org/x/sys/windows"
)

const appVersion = "0.1.0"

//go:embed assets/*.ico ui.html
var files embed.FS

type app struct {
	s        *state
	mu       sync.Mutex
	working  int
	onChange []func()
	kick     chan bool // a "look now" for the watcher (true: send now)
}

func (a *app) busy(on bool) {
	a.mu.Lock()
	if on {
		a.working++
	} else if a.working > 0 {
		a.working--
	}
	a.mu.Unlock()
	a.changed()
}

func (a *app) isBusy() bool { a.mu.Lock(); defer a.mu.Unlock(); return a.working > 0 }

// changed tells the tray and an open window to redraw.
func (a *app) changed() {
	a.mu.Lock()
	fs := append([]func(){}, a.onChange...)
	a.mu.Unlock()
	for _, f := range fs {
		f()
	}
}

// listen adds a redraw; the returned func takes it away again (a closed window).
func (a *app) listen(f func()) func() {
	a.mu.Lock()
	a.onChange = append(a.onChange, f)
	n := len(a.onChange) - 1
	a.mu.Unlock()
	return func() {
		a.mu.Lock()
		if n < len(a.onChange) {
			a.onChange[n] = func() {}
		}
		a.mu.Unlock()
	}
}

// watch: every 5 seconds look at each account's saved file (a stat, no reading unless it changed); prices on their
// own clock. Nothing else runs in the background.
func (a *app) watch() {
	tick := time.NewTicker(5 * time.Second)
	defer tick.Stop()
	for {
		force := false
		select {
		case <-tick.C:
		case force = <-a.kick:
		}
		a.s.mu.Lock()
		wow, started, next := a.s.Wow, a.s.Started, a.s.NextPrice
		a.s.mu.Unlock()
		if !started || wow == "" {
			continue
		}
		for _, f := range savedFiles(wow) {
			a.checkFile(f, force)
		}
		if time.Now().UnixMilli() >= next {
			a.getPrices(false)
		}
	}
}

func main() {
	// One copy at a time: a second start opens the first one's window instead.
	name, _ := windows.UTF16PtrFromString("MarginToolsApp.Running")
	showName, _ := windows.UTF16PtrFromString("MarginToolsApp.Show")
	m, err := windows.CreateMutex(nil, false, name)
	if err == windows.ERROR_ALREADY_EXISTS {
		if ev, err := windows.OpenEvent(windows.EVENT_MODIFY_STATE, false, showName); err == nil {
			windows.SetEvent(ev)
			windows.CloseHandle(ev)
		}
		return
	}
	defer windows.CloseHandle(m)
	show, _ := windows.CreateEvent(nil, 0, 0, showName)

	a := &app{s: loadState(), kick: make(chan bool, 1)}
	a.s.mu.Lock()
	if a.s.Wow == "" || !isWow(a.s.Wow) {
		a.s.Wow = findWow()
	}
	first := !a.s.Started
	a.s.mu.Unlock()

	go func() { // the second copy's "show yourself"
		for {
			if _, err := windows.WaitForSingleObject(show, windows.INFINITE); err != nil {
				return
			}
			openWindow(a)
		}
	}()
	a.onOpen() // an unsent save goes now, not after the hour
	go a.watch()
	systray.Run(func() {
		setupTray(a)
		hidden := len(os.Args) > 1 && os.Args[1] == "--tray" // started with Windows: just the icon
		if first || !hidden {
			openWindow(a)
		}
		go func() {
			a.s.mu.Lock()
			ok := a.s.Started
			a.s.mu.Unlock()
			if ok {
				a.getPrices(false)
			}
		}()
	}, func() {})
}
