package engines

import (
	"archive/tar"
	"bufio"
	"compress/gzip"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"path"
	"path/filepath"
	"runtime"
	"strings"
)

// binary is a downloaded Stockfish's file name in its folder.
const binary = "stockfish"

// devTag starts the tag of every development build Stockfish publishes.
const devTag = "stockfish-dev-"

type ghRelease struct {
	Tag        string    `json:"tag_name"`
	Prerelease bool      `json:"prerelease"`
	Assets     []ghAsset `json:"assets"`
}

type ghAsset struct {
	Name string `json:"name"`
	URL  string `json:"browser_download_url"`
	Size int64  `json:"size"`
}

// fetchGitHub downloads a release's Mac build into dir, trying the builds
// that suit this Mac best first: an Intel Mac too old for AVX2 fails the
// handshake on that build and gets the next.
func (in *Installer) fetchGitHub(ctx context.Context, e Entry, dir string, progress Progress) (meta, error) {
	rel, err := in.release(ctx, e)
	if err != nil {
		return meta{}, err
	}
	assets := macAssets(rel.Assets, runtime.GOARCH)
	if len(assets) == 0 {
		return meta{}, fmt.Errorf("engines: %s has no build for this Mac", rel.Tag)
	}
	var tried error
	for _, a := range assets {
		if err := in.extractAsset(ctx, a, filepath.Join(dir, binary), progress); err != nil {
			return meta{}, err
		}
		name, err := probe(e, dir, []string{binary})
		if err == nil {
			return meta{Command: []string{binary}, Name: name, Build: rel.Tag}, nil
		}
		tried = err
	}
	return meta{}, tried
}

// release finds the entry's release: its tag, or for the preview the newest
// development build. The list is used rather than the by-tag endpoint,
// which answers 404 for some of Stockfish's tags.
func (in *Installer) release(ctx context.Context, e Entry) (ghRelease, error) {
	res, err := in.get(ctx, in.GitHub+"/releases?per_page=30")
	if err != nil {
		return ghRelease{}, err
	}
	defer res.Body.Close()
	var all []ghRelease
	if err := json.NewDecoder(res.Body).Decode(&all); err != nil {
		return ghRelease{}, fmt.Errorf("engines: reading GitHub's releases: %w", err)
	}
	for _, r := range all {
		if (e.kind == release && r.Tag == e.tag) || (e.kind == preview && strings.HasPrefix(r.Tag, devTag)) {
			return r, nil
		}
	}
	return ghRelease{}, fmt.Errorf("engines: no GitHub release for %s", e.Name)
}

// macBuilds are the Mac builds Stockfish publishes, best first for each
// processor: one universal build since 19, one per CPU before it.
var macBuilds = map[string][]string{
	"arm64": {"stockfish-macos-universal", "stockfish-macos-m1-apple-silicon"},
	"amd64": {"stockfish-macos-universal", "stockfish-macos-x86-64-avx2", "stockfish-macos-x86-64-sse41-popcnt", "stockfish-macos-x86-64"},
}

func macAssets(assets []ghAsset, arch string) []ghAsset {
	var out []ghAsset
	for _, build := range macBuilds[arch] {
		for _, a := range assets {
			if a.Name == build+".tar" || a.Name == build+".tar.gz" {
				out = append(out, a)
			}
		}
	}
	return out
}

// extractAsset streams a release archive and writes only its engine to
// dst: the archives also carry the source and the licence.
func (in *Installer) extractAsset(ctx context.Context, a ghAsset, dst string, progress Progress) error {
	res, err := in.get(ctx, a.URL)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	c := &counter{total: a.Size, progress: progress}
	archive, err := untarred(c.reading(res.Body))
	if err != nil {
		return err
	}
	for {
		h, err := archive.Next()
		if errors.Is(err, io.EOF) {
			return fmt.Errorf("engines: %s has no engine in it", a.Name)
		}
		if err != nil {
			return fmt.Errorf("engines: reading %s: %w", a.Name, err)
		}
		if isEngine(h) {
			return writeFile(dst, archive, 0o755)
		}
	}
}

// untarred reads a tar archive, gzipped or not.
func untarred(r io.Reader) (*tar.Reader, error) {
	buffered := bufio.NewReader(r)
	magic, err := buffered.Peek(2)
	if err != nil {
		return nil, err
	}
	if magic[0] != 0x1f || magic[1] != 0x8b {
		return tar.NewReader(buffered), nil
	}
	gz, err := gzip.NewReader(buffered)
	if err != nil {
		return nil, err
	}
	return tar.NewReader(gz), nil
}

// isEngine is the engine in a release archive: stockfish/stockfish-macos-….
func isEngine(h *tar.Header) bool {
	dir, name := path.Split(h.Name)
	return h.Typeflag == tar.TypeReg && dir == "stockfish/" && strings.HasPrefix(name, "stockfish-macos")
}
