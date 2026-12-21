package main

// The window: one WebView2 page (ui.html), made on its own thread when opened and destroyed when closed, so nothing
// draws while it's shut. The page asks for the state with mtState() and acts with mtDo(action, value).

import (
	"encoding/json"
	"path/filepath"
	"runtime"
	"sync"
	"syscall"
	"time"
	"unsafe"

	webview2 "github.com/jchv/go-webview2"
)

var (
	winMu sync.Mutex
	win   webview2.WebView
)

type view struct {
	First     bool             `json:"first"`
	Wow       string           `json:"wow"`
	WowFound  bool             `json:"wowFound"`
	Addon     string           `json:"addon"`
	Accounts  int              `json:"accounts"`
	Prices    bool             `json:"prices"`
	Uploads   bool             `json:"uploads"`
	Paused    bool             `json:"paused"`
	Startup   bool             `json:"startup"`
	PricesAt  string           `json:"pricesAt"`
	PricesFor string           `json:"pricesFor"`
	NextPrice int              `json:"nextPrice"` // minutes
	SentAt    string           `json:"sentAt"`
	What      string           `json:"what"`
	Problem   string           `json:"problem"`
	Busy      bool             `json:"busy"`
	Doing     map[string]bool  `json:"doing"`
	Said      map[string]said2 `json:"said"`
	Log       []event          `json:"log"`
	Version   string           `json:"version"`
}

func (a *app) view() view {
	a.s.mu.Lock()
	defer a.s.mu.Unlock()
	v := view{First: !a.s.Started, Wow: a.s.Wow, Prices: a.s.Prices, Uploads: a.s.Uploads, Paused: a.s.Paused,
		PricesAt: "", PricesFor: a.s.PricesFor, Problem: a.s.Problem, Version: appVersion}
	v.WowFound = a.s.Wow != "" && isWow(a.s.Wow)
	if v.WowFound {
		v.Addon = addonVersion(a.s.Wow)
		v.Accounts = len(savedFiles(a.s.Wow))
	}
	if a.s.PricesAt > 0 {
		v.PricesAt = clockText(a.s.PricesAt)
	}
	if n := (a.s.NextPrice - time.Now().UnixMilli()) / 60000; n > 0 {
		v.NextPrice = int(n)
	}
	var last *fileState
	for _, f := range a.s.Files {
		if last == nil || f.SentAt > last.SentAt {
			last = f
		}
	}
	if last != nil && last.SentAt > 0 {
		v.SentAt, v.What = clockText(last.SentAt), last.What
	}
	// today's lines, newest first
	y, mo, d := time.Now().Date()
	seen := map[string]bool{} // a repeat (Prices updated, twice an hour) shows once, at its latest time
	for i := len(a.s.Log) - 1; i >= 0 && len(v.Log) < 4; i-- {
		t := time.UnixMilli(a.s.Log[i].At)
		if seen[a.s.Log[i].Text] {
			continue
		}
		seen[a.s.Log[i].Text] = true
		if ty, tm, td := t.Date(); ty == y && tm == mo && td == d {
			v.Log = append(v.Log, event{At: a.s.Log[i].At, Text: t.Format("3:04 PM") + "\t" + a.s.Log[i].Text})
		}
	}
	a.mu.Lock()
	v.Busy = a.working > 0
	v.Doing, v.Said = map[string]bool{}, map[string]said2{}
	for k, d := range a.doing {
		v.Doing[k] = d
	}
	for k, x := range a.said {
		if time.Since(x.At) < 8*time.Second {
			v.Said[k] = said2{Text: x.Text, Bad: x.Bad}
		}
	}
	a.mu.Unlock()
	v.Startup = startsWithWindows()
	return v
}

func (a *app) do(action string, value string) (view, error) {
	switch action {
	case "start":
		a.s.mu.Lock()
		a.s.Started = true
		a.s.note("Margin Tools started")
		a.s.save()
		a.s.mu.Unlock()
		go a.getPrices(true)
		a.sendNow()
	case "prices", "uploads":
		on := value == "on"
		a.s.mu.Lock()
		if action == "prices" {
			a.s.Prices = on
		} else {
			a.s.Uploads = on
			if on {
				a.s.Paused = false
			}
		}
		a.s.save()
		a.s.mu.Unlock()
	case "startup":
		if err := setStartWithWindows(value == "on"); err != nil {
			a.problem("Couldn't change Start with Windows: " + err.Error())
		}
	case "getPrices":
		go a.act("prices")
	case "send":
		go a.act("send")
	case "site":
		openLink(siteURL + value)
	case "folder":
		if dir := pickFolder(); dir != "" {
			if !isWow(dir) && isWow(filepath.Join(dir, "_forever_")) {
				dir = filepath.Join(dir, "_forever_")
			}
			if isWow(dir) {
				a.s.mu.Lock()
				a.s.Wow, a.s.PriceTag = dir, ""
				a.s.save()
				a.s.mu.Unlock()
			} else {
				a.problem("That folder isn't World of Warcraft: Forever (it needs Interface and WTF in it).")
			}
		}
	case "close":
		go closeWindow()
	}
	a.changed()
	return a.view(), nil
}

func openWindow(a *app) {
	winMu.Lock()
	if win != nil {
		w := win
		winMu.Unlock()
		w.Dispatch(func() { bringToFront(w) })
		return
	}
	winMu.Unlock()
	go func() {
		runtime.LockOSThread()
		data := filepath.Join(stateDir(), "WebView2") // the window's own browser files, not in the app's folder
		w := webview2.NewWithOptions(webview2.WebViewOptions{AutoFocus: true, DataPath: data,
			WindowOptions: webview2.WindowOptions{Title: "Margin Tools", Width: 430, Height: 636, Center: true}})
		if w == nil {
			a.problem("This PC is missing Microsoft Edge WebView2, which the window needs.")
			return
		}
		winMu.Lock()
		win = w
		winMu.Unlock()
		setWindowIcon(w)
		// Fixed size (12/20/2026): the page is laid out to fit 414 x 597 exactly, and a narrower or shorter window put
		// Settings under the footer. Scaled for displays above 100%.
		scale := 1.0
		if dpi, _, _ := getDpiForWindow.Call(uintptr(w.Window())); dpi > 96 {
			scale = float64(dpi) / 96
		}
		w.SetSize(int(414*scale+0.5), int(597*scale+0.5), webview2.HintFixed)
		_ = w.Bind("mtState", func() view { return a.view() })
		_ = w.Bind("mtDo", func(action, value string) (view, error) { return a.do(action, value) })
		page, _ := files.ReadFile("ui.html")
		w.SetHtml(string(page))
		redraw := func() {
			winMu.Lock()
			cur := win
			winMu.Unlock()
			if cur != w {
				return
			}
			b, _ := json.Marshal(a.view())
			w.Dispatch(func() { w.Eval("window.mtDraw && mtDraw(" + string(b) + ")") })
		}
		stop := a.listen(redraw)
		w.Run()
		stop()
		winMu.Lock()
		win = nil
		winMu.Unlock()
		w.Destroy()
	}()
}

func closeWindow() {
	winMu.Lock()
	w := win
	winMu.Unlock()
	if w != nil {
		w.Terminate()
	}
}

var (
	user32          = syscall.NewLazyDLL("user32.dll")
	setForeground   = user32.NewProc("SetForegroundWindow")
	showWindow      = user32.NewProc("ShowWindow")
	sendMessage     = user32.NewProc("SendMessageW")
	createIconRes   = user32.NewProc("CreateIconFromResourceEx")
	getDpiForWindow = user32.NewProc("GetDpiForWindow")
)

func bringToFront(w webview2.WebView) {
	h := uintptr(w.Window())
	showWindow.Call(h, 9) // SW_RESTORE
	setForeground.Call(h)
}

// setWindowIcon: the window's title bar and taskbar icon, from the app's own .ico (the 32 and 16 px images).
func setWindowIcon(w webview2.WebView) {
	b := icon("app")
	if len(b) < 6 {
		return
	}
	n := int(b[4]) | int(b[5])<<8
	for i := 0; i < n; i++ {
		e := b[6+16*i:]
		size := int(e[0])
		if size == 0 {
			size = 256
		}
		bytes := int(e[8]) | int(e[9])<<8 | int(e[10])<<16 | int(e[11])<<24
		off := int(e[12]) | int(e[13])<<8 | int(e[14])<<16 | int(e[15])<<24
		if off+bytes > len(b) || (size != 32 && size != 16) {
			continue
		}
		img := b[off : off+bytes]
		h, _, _ := createIconRes.Call(uintptr(unsafe.Pointer(&img[0])), uintptr(bytes), 1, 0x00030000, uintptr(size), uintptr(size), 0)
		if h != 0 {
			which := uintptr(1) // ICON_BIG
			if size == 16 {
				which = 0
			}
			sendMessage.Call(uintptr(w.Window()), 0x0080, which, h) // WM_SETICON
		}
	}
}

type said2 struct {
	Text string `json:"text"`
	Bad  bool   `json:"bad"`
}
