package engines

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"runtime"
	"strings"
	"testing"
)

// fakeEngine answers the UCI handshake under the name given.
func fakeEngine(name string) string {
	return "#!/bin/sh\nwhile read line; do case \"$line\" in\n" +
		"uci) echo 'id name " + name + "'; echo uciok;;\n" +
		"isready) echo readyok;;\nquit) exit 0;;\nesac; done\n"
}

// brokenEngine is a build this Mac can't run.
const brokenEngine = "#!/bin/sh\nexit 1\n"

// fakeLite is the lite build's loader: a UCI engine in JavaScript.
const fakeLite = `require("readline").createInterface({input: process.stdin}).on("line", l => {
	if (l === "uci") console.log("id name Fake Lite\nuciok")
	if (l === "isready") console.log("readyok")
	if (l === "quit") process.exit(0)
})`

// archive is a release archive: the engine, and the source it ships with.
func archive(t *testing.T, binary, script string, gzipped bool) []byte {
	t.Helper()
	var buf bytes.Buffer
	var tw *tar.Writer
	var gz *gzip.Writer
	if gzipped {
		gz = gzip.NewWriter(&buf)
		tw = tar.NewWriter(gz)
	} else {
		tw = tar.NewWriter(&buf)
	}
	add := func(name, body string) {
		tw.WriteHeader(&tar.Header{Name: name, Mode: 0o755, Size: int64(len(body)), Typeflag: tar.TypeReg})
		tw.Write([]byte(body))
	}
	add("stockfish/src/stockfish-macos-not-this.cpp", "// source")
	add("stockfish/"+binary, script)
	tw.Close()
	if gz != nil {
		gz.Close()
	}
	return buf.Bytes()
}

// fakeHost serves GitHub's release list, release assets and the lite files.
type fakeHost struct {
	t        *testing.T
	releases []ghRelease
	files    map[string][]byte
	server   *httptest.Server
}

func newFakeHost(t *testing.T) *fakeHost {
	h := &fakeHost{t: t, files: map[string][]byte{}}
	h.server = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/repo/releases" {
			json.NewEncoder(w).Encode(h.releases)
			return
		}
		body, ok := h.files[r.URL.Path]
		if !ok {
			http.NotFound(w, r)
			return
		}
		w.Write(body)
	}))
	t.Cleanup(h.server.Close)
	return h
}

// release publishes tag with builds named to their scripts.
func (h *fakeHost) release(tag string, prerelease bool, builds map[string]string) {
	r := ghRelease{Tag: tag, Prerelease: prerelease}
	for name, script := range builds {
		file := name + ".tar.gz"
		body := archive(h.t, name, script, true)
		h.files["/dl/"+tag+"/"+file] = body
		r.Assets = append(r.Assets, ghAsset{Name: file, URL: h.server.URL + "/dl/" + tag + "/" + file, Size: int64(len(body))})
	}
	h.releases = append(h.releases, r)
}

func (h *fakeHost) installer(t *testing.T) *Installer {
	return &Installer{
		Store:  &Store{Dir: t.TempDir()},
		Client: h.server.Client(),
		GitHub: h.server.URL + "/repo",
		Lite:   h.server.URL + "/lite",
	}
}

func TestInstallsAReleaseAndRunsIt(t *testing.T) {
	host := newFakeHost(t)
	host.release("sf_19", false, map[string]string{"stockfish-macos-universal": fakeEngine("Stockfish 19")})
	in := host.installer(t)
	var done, total int64
	st, err := in.Install(context.Background(), "sf-19", func(d, n int64) { done, total = d, n })
	if err != nil {
		t.Fatal(err)
	}
	if !st.Installed || st.Version != "Stockfish 19" {
		t.Fatalf("status = %+v", st)
	}
	if done == 0 || done != total {
		t.Errorf("progress ended at %d of %d", done, total)
	}
	argv, ok := in.Store.Command("sf-19")
	if !ok || len(argv) != 1 || !strings.HasPrefix(argv[0], in.Store.Dir) {
		t.Fatalf("command = %v %v", argv, ok)
	}
	if name, err := probe(List[0], "", argv); err != nil || name != "Stockfish 19" {
		t.Fatalf("the installed engine runs as %q: %v", name, err)
	}
	if err := in.Store.Remove("sf-19"); err != nil {
		t.Fatal(err)
	}
	if _, ok := in.Store.Command("sf-19"); ok {
		t.Error("a removed engine still runs")
	}
}

func TestPreviewIsTheNewestDevelopmentBuild(t *testing.T) {
	host := newFakeHost(t)
	host.release("stockfish-dev-20261206-4b89b17c", true, map[string]string{"stockfish-macos-universal": fakeEngine("Stockfish dev-20261206")})
	host.release("stockfish-dev-20261130-aaaaaaaa", true, map[string]string{"stockfish-macos-universal": fakeEngine("Stockfish dev-20261130")})
	host.release("sf_19", false, map[string]string{"stockfish-macos-universal": fakeEngine("Stockfish 19")})
	st, err := host.installer(t).Install(context.Background(), "sf-preview", nil)
	if err != nil {
		t.Fatal(err)
	}
	if st.Version != "Stockfish dev-20261206" {
		t.Fatalf("version = %q", st.Version)
	}
}

// A build the Mac can't run is skipped for the next one that suits it.
func TestABuildThatDoesntRunGivesWayToTheNext(t *testing.T) {
	host := newFakeHost(t)
	second := macBuilds[runtime.GOARCH][1]
	host.release("sf_18", false, map[string]string{
		"stockfish-macos-universal": brokenEngine,
		second:                      fakeEngine("Stockfish 18"),
	})
	st, err := host.installer(t).Install(context.Background(), "sf-18", nil)
	if err != nil || st.Version != "Stockfish 18" {
		t.Fatalf("status = %+v, %v", st, err)
	}
}

// An update that fails keeps the engine that was there.
func TestAFailedUpdateKeepsTheOldEngine(t *testing.T) {
	host := newFakeHost(t)
	host.release("stockfish-dev-1", true, map[string]string{"stockfish-macos-universal": fakeEngine("Old preview")})
	in := host.installer(t)
	if _, err := in.Install(context.Background(), "sf-preview", nil); err != nil {
		t.Fatal(err)
	}
	host.releases = nil
	host.release("stockfish-dev-2", true, map[string]string{"stockfish-macos-universal": brokenEngine})
	if _, err := in.Install(context.Background(), "sf-preview", nil); err == nil {
		t.Fatal("a build that doesn't run installed")
	}
	if st := in.Store.Status(mustFind(t, "sf-preview")); !st.Installed || !strings.HasPrefix(st.Version, "Old preview") {
		t.Fatalf("after a failed update: %+v", st)
	}
}

func TestLiteRunsUnderNode(t *testing.T) {
	if NodePath() == "" {
		t.Skip("node not installed")
	}
	host := newFakeHost(t)
	host.files["/lite/"+liteFiles[0].name] = []byte(fakeLite)
	host.files["/lite/"+liteFiles[1].name] = []byte("wasm")
	in := host.installer(t)
	st, err := in.Install(context.Background(), "sf-19-lite", nil)
	if err != nil || !st.Installed || st.Version != "Fake Lite" {
		t.Fatalf("status = %+v, %v", st, err)
	}
	argv, ok := in.Store.Command("sf-19-lite")
	if !ok || argv[0] != NodePath() || !strings.HasSuffix(argv[1], "/sf-19-lite/"+liteFiles[0].name) {
		t.Fatalf("command = %v", argv)
	}
}

func TestOnlyInstalledEnginesRun(t *testing.T) {
	s := &Store{Dir: t.TempDir()}
	if _, ok := s.Command(System); ok {
		t.Error("the installed Stockfish runs with none installed")
	}
	if _, ok := s.Command("sf-17"); ok {
		t.Error("an engine never downloaded runs")
	}
	s.Stockfish = "/opt/homebrew/bin/stockfish"
	if argv, ok := s.Command("no-such-engine"); ok {
		t.Errorf("an unknown engine runs as %v", argv)
	}
	if argv, ok := s.Command(System); !ok || argv[0] != s.Stockfish {
		t.Errorf("the installed Stockfish runs as %v", argv)
	}
}

func TestMacBuildsBestFirst(t *testing.T) {
	assets := []ghAsset{{Name: "stockfish-macos-x86-64.tar"}, {Name: "stockfish-macos-x86-64-avx2.tar"},
		{Name: "stockfish-macos-m1-apple-silicon.tar"}, {Name: "stockfish-windows-x86-64.zip"}}
	names := func(as []ghAsset) (out []string) {
		for _, a := range as {
			out = append(out, a.Name)
		}
		return out
	}
	if got := names(macAssets(assets, "arm64")); strings.Join(got, ",") != "stockfish-macos-m1-apple-silicon.tar" {
		t.Errorf("arm64: %v", got)
	}
	if got := names(macAssets(assets, "amd64")); strings.Join(got, ",") != "stockfish-macos-x86-64-avx2.tar,stockfish-macos-x86-64.tar" {
		t.Errorf("amd64: %v", got)
	}
}

func mustFind(t *testing.T, id string) Entry {
	e, ok := Find(id)
	if !ok {
		t.Fatalf("no engine %q", id)
	}
	return e
}
