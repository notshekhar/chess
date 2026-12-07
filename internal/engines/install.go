package engines

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"

	"github.com/notshekhar/chess/internal/engine"
)

// Progress reports a download: bytes so far, and the size (0 when unknown).
type Progress func(done, total int64)

// Installer downloads engines into a Store. The URLs are fields so tests
// can point them at a fake server.
type Installer struct {
	Store  *Store
	Client *http.Client
	// GitHub is the Stockfish repository's API root.
	GitHub string
	// Lite is the folder the lite build's files are served from: the npm
	// package through unpkg, which serves single files, where npm only
	// serves the whole 161 MB package for 3.5 MB of it.
	Lite string
}

// LiteVersion is the npm "stockfish" package the lite build comes from.
const LiteVersion = "19.0.1"

// NewInstaller downloads from GitHub and unpkg into store.
func NewInstaller(store *Store) *Installer {
	return &Installer{
		Store:  store,
		Client: http.DefaultClient,
		GitHub: "https://api.github.com/repos/official-stockfish/Stockfish",
		Lite:   "https://unpkg.com/stockfish@" + LiteVersion + "/bin",
	}
}

// Install downloads the engine with id (again, for an update), checks it
// answers as a UCI engine, and only then replaces what was there.
func (in *Installer) Install(ctx context.Context, id string, progress Progress) (Status, error) {
	e, ok := Find(id)
	if !ok || e.kind == installed {
		return Status{}, fmt.Errorf("engines: nothing to download for %q", id)
	}
	if err := os.MkdirAll(in.Store.Dir, 0o755); err != nil {
		return Status{}, err
	}
	// Downloaded beside its final place, so the swap is a rename.
	tmp, err := os.MkdirTemp(in.Store.Dir, id+".part-")
	if err != nil {
		return Status{}, err
	}
	defer os.RemoveAll(tmp)
	m, err := in.fetch(ctx, e, tmp, progress)
	if err != nil {
		return Status{}, err
	}
	if err := writeMeta(tmp, m); err != nil {
		return Status{}, err
	}
	if err := replace(tmp, in.Store.folder(id)); err != nil {
		return Status{}, err
	}
	return in.Store.Status(e), nil
}

func (in *Installer) fetch(ctx context.Context, e Entry, dir string, progress Progress) (meta, error) {
	if e.kind == lite {
		return in.fetchLite(ctx, e, dir, progress)
	}
	return in.fetchGitHub(ctx, e, dir, progress)
}

// replace swaps a finished download in for the folder at dst.
func replace(src, dst string) error {
	if err := os.RemoveAll(dst); err != nil {
		return err
	}
	return os.Rename(src, dst)
}

// probe runs a downloaded engine through the UCI handshake and returns its name.
func probe(e Entry, dir string, stored []string) (string, error) {
	argv, ok := command(e, dir, stored)
	if !ok {
		return "", errors.New("engines: Node.js is needed to run " + e.Name)
	}
	eng, err := engine.StartCommand(argv, 1, 16)
	if err != nil {
		return "", fmt.Errorf("engines: %s downloaded but doesn't run: %w", e.Name, err)
	}
	defer eng.Close()
	return eng.Name(), nil
}

// get fetches url, failing on anything but 200.
func (in *Installer) get(ctx context.Context, url string) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	res, err := in.Client.Do(req)
	if err != nil {
		return nil, err
	}
	if res.StatusCode != http.StatusOK {
		res.Body.Close()
		return nil, fmt.Errorf("engines: %s: %s", url, res.Status)
	}
	return res, nil
}

// download saves url to path, counting its bytes.
func (in *Installer) download(ctx context.Context, url, path string, mode os.FileMode, counted *counter) error {
	res, err := in.get(ctx, url)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	return writeFile(path, counted.reading(res.Body), mode)
}

// writeFile saves r to dst.
func writeFile(dst string, r io.Reader, mode os.FileMode) error {
	f, err := os.OpenFile(dst, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, mode)
	if err != nil {
		return err
	}
	if _, err := io.Copy(f, r); err != nil {
		f.Close()
		return err
	}
	return f.Close()
}

// counter adds up bytes read across a download's files.
type counter struct {
	done, total int64
	progress    Progress
}

func (c *counter) reading(r io.Reader) io.Reader { return &countingReader{r: r, c: c} }

type countingReader struct {
	r io.Reader
	c *counter
}

func (cr *countingReader) Read(p []byte) (int, error) {
	n, err := cr.r.Read(p)
	cr.c.done += int64(n)
	if cr.c.progress != nil && n > 0 {
		cr.c.progress(cr.c.done, cr.c.total)
	}
	return n, err
}
