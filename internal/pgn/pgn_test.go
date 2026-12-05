package pgn

import (
	"reflect"
	"testing"
)

func sans(g *Game) []string {
	out := make([]string, len(g.Moves))
	for i, m := range g.Moves {
		out[i] = m.SAN
	}
	return out
}

func TestTagsMovesAndResult(t *testing.T) {
	g, err := Parse(`[Event "Casual"]
[White "Sam Cornwell"]
[Black "Shashi \"S\" N"]
[Result "1-0"]

1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 1-0`)
	if err != nil {
		t.Fatal(err)
	}
	if g.Tags["White"] != "Sam Cornwell" || g.Tags["Black"] != `Shashi "S" N` {
		t.Errorf("tags = %v", g.Tags)
	}
	if want := []string{"e4", "e5", "Nf3", "Nc6", "Bb5", "a6"}; !reflect.DeepEqual(sans(g), want) {
		t.Errorf("moves = %v, want %v", sans(g), want)
	}
	if g.Result != "1-0" {
		t.Errorf("result = %q", g.Result)
	}
}

func TestClocksCommentsVariationsAndNAGs(t *testing.T) {
	g, err := Parse(`1. e4 { [%clk 0:10:00] } 1... e5 { [%eval 0.2] [%clk 0:09:58.7] }
2. Nf3!? (2. Bc4 Nf6 (2... Bc5) 3. d3) 2... Nc6 $1 ; a line comment
3.Bb5 *`)
	if err != nil {
		t.Fatal(err)
	}
	if want := []string{"e4", "e5", "Nf3", "Nc6", "Bb5"}; !reflect.DeepEqual(sans(g), want) {
		t.Errorf("moves = %v, want %v", sans(g), want)
	}
	if g.Moves[0].Clock != 600 || g.Moves[1].Clock != 598 || g.Moves[2].Clock != -1 {
		t.Errorf("clocks = %d %d %d", g.Moves[0].Clock, g.Moves[1].Clock, g.Moves[2].Clock)
	}
	if g.Result != "*" {
		t.Errorf("result = %q", g.Result)
	}
}

func TestDrawResultAndOnlyFirstGame(t *testing.T) {
	g, err := Parse("[Result \"1/2-1/2\"]\n\n1. d4 d5 1/2-1/2\n\n[Event \"Second\"]\n\n1. c4 *")
	if err != nil {
		t.Fatal(err)
	}
	if want := []string{"d4", "d5"}; !reflect.DeepEqual(sans(g), want) || g.Result != "1/2-1/2" {
		t.Errorf("moves = %v result = %q", sans(g), g.Result)
	}
}

func TestEmptyTextIsAnError(t *testing.T) {
	if _, err := Parse("   \n "); err != ErrNoMoves {
		t.Errorf("err = %v, want ErrNoMoves", err)
	}
}
