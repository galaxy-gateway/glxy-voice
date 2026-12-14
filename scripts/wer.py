#!/usr/bin/env python3
"""Word error rate of transcripts against references (stdlib only).

Usage: scripts/wer.py REFS.tsv HYPS.tsv
  REFS.tsv: id<TAB>voice<TAB>text (fixtures/stt/refs.tsv)
  HYPS.tsv: id<TAB>text
Prints per-utterance WER and the corpus WER (total edits / total reference words).
Text is lowercased, camelCase and hyphens split and punctuation dropped before comparing,
so fetchUser matches "fetch user" and speech-to-text matches "speech to text".
Self-check: scripts/wer.py --test
"""
import re
import sys


def words(text):
    text = re.sub(r"([a-z])([A-Z])", r"\1 \2", text)  # fetchUser -> fetch User
    return re.sub(r"[^a-z0-9' ]+", " ", text.lower().replace("-", " ")).split()


def edits(ref, hyp):
    """Levenshtein distance over word lists (substitutions + deletions + insertions)."""
    prev = list(range(len(hyp) + 1))
    for i, r in enumerate(ref, 1):
        cur = [i]
        for j, h in enumerate(hyp, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (r != h)))
        prev = cur
    return prev[-1]


def read_tsv(path, col):
    with open(path) as f:
        return {p[0]: p[col] for p in (line.rstrip("\n").split("\t") for line in f) if len(p) > col}


def main(refs_path, hyps_path):
    refs, hyps = read_tsv(refs_path, 2), read_tsv(hyps_path, 1)
    total_e = total_n = 0
    for uid, ref in refs.items():
        r, h = words(ref), words(hyps.get(uid, ""))
        e = edits(r, h)
        total_e, total_n = total_e + e, total_n + len(r)
        print(f"{uid}\t{e}/{len(r)}\t{e / len(r):.1%}")
    print(f"corpus\t{total_e}/{total_n}\t{total_e / total_n:.1%}")


def test():
    assert words("Cody's pull-request, OK!") == ["cody's", "pull", "request", "ok"]
    assert words("run cargoClippy") == ["run", "cargo", "clippy"]
    assert edits("a b c".split(), "a b c".split()) == 0
    assert edits("a b c".split(), "a x c".split()) == 1  # substitution
    assert edits("a b c".split(), "a c".split()) == 1  # deletion
    assert edits("a b c".split(), "a b c d".split()) == 1  # insertion
    assert edits("a b".split(), []) == 2
    print("ok")


if __name__ == "__main__":
    if sys.argv[1:] == ["--test"]:
        test()
    elif len(sys.argv) == 3:
        main(*sys.argv[1:])
    else:
        sys.exit(__doc__)
