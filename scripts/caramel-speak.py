#!/usr/bin/env python3
"""Speak text with the Caramel-2 checkout in backends/caramel-2.

Usage:
  scripts/caramel-speak.py TEXTFILE OUT.wav
  scripts/caramel-speak.py --fixtures REFS.tsv OUTDIR
  scripts/caramel-speak.py --check

Env: VOICE TONE BEST_OF SEED STEPS WARM TTFA CARAMEL_ROOT
WARM=1 generates a second time in the same process and prints both.
TTFA=1 times CaramelEngine.stream. The PyTorch port has no stream method.
--check validates the env and does not load the model.
"""
import os
import sys
import time
from pathlib import Path

VOICES = ("caramel-2-female", "caramel-2-male")
TONES = ("normal", "thinking", "happy", "excited", "serious", "shout")


def die(msg):
    print(msg, file=sys.stderr)
    raise SystemExit(1)


def settings():
    voice = os.environ.get("VOICE", "caramel-2-female")
    tone = os.environ.get("TONE", "normal")
    if voice not in VOICES:
        die(f"caramel voice must be {' or '.join(VOICES)} (got {voice})")
    if tone not in TONES:
        die(f"caramel tone must be {', '.join(TONES)} (got {tone})")
    try:
        best = int(os.environ.get("BEST_OF", "1"))
        seed = int(os.environ.get("SEED", "697"))
        steps = int(os.environ.get("STEPS", "16"))
    except ValueError:
        die("BEST_OF, SEED and STEPS must be integers")
    if best not in (1, 2, 3, 4):
        die("BEST_OF must be 1, 2, 3 or 4")
    if steps < 2:
        die("STEPS must be at least 2")
    return voice, tone, best, seed, steps


def text_of(path):
    text = Path(path).read_text().replace("\n", " ").strip()
    if not text:
        die("there is no text to speak")
    return text


def default_root():
    # An explicit CARAMEL_ROOT is resolved from the cwd. The default sits next to this script,
    # so the model is found when the script is started from another directory.
    override = os.environ.get("CARAMEL_ROOT")
    if override:
        return Path(override).resolve()
    return Path(__file__).resolve().parent.parent / "backends" / "caramel-2"


def abs_out(path):
    # caramel's generate() keeps only the file name unless the path is absolute
    dest = Path(path)
    if not dest.is_absolute():
        dest = Path.cwd() / dest
    return dest


def load_engine():
    import platform

    root = default_root()
    weights = root / "weights" / "model.safetensors"
    if not weights.is_file():
        die(f"the model isn't in {root / 'weights'}. Run CARAMEL=1 scripts/setup.sh.")
    sys.path.insert(0, str(root))
    apple = platform.system() == "Darwin" and platform.machine() == "arm64"
    try:
        if apple:
            import caramel as mod
        else:
            import caramel_torch as mod
    except ImportError as exc:
        die(f"could not import the Caramel engine from {root} ({exc}). Run CARAMEL=1 scripts/setup.sh.")
    t0 = time.perf_counter()
    engine = mod.CaramelEngine()
    return engine, mod, time.perf_counter() - t0


def generate(engine, text, dest, voice, tone, best, seed, steps):
    # A path that does not end in .wav is rewritten by generate(); return that path.
    path, duration, elapsed = engine.generate(
        text, voice=voice, seed=seed, steps=steps, style=tone,
        output=dest, best_of=best,
    )
    print(f"generate_s={elapsed:.2f} audio_s={duration:.2f}", flush=True)
    return Path(path)


def time_stream(engine, mod, text, voice, tone, dest):
    if not hasattr(engine, "stream"):
        print("ttfa_s=na", flush=True)
        print("time to first audio needs CaramelEngine.stream; the PyTorch port does not provide it", file=sys.stderr)
        return
    if tone != "normal":
        print("stream() times the normal tone; TONE applies to generate()", file=sys.stderr)
    import numpy as np
    import soundfile as sf

    stream_path = dest.with_name(dest.stem + ".stream.wav")
    for run in (1, 2):
        chunks = []
        first = None
        t0 = time.perf_counter()
        for chunk in engine.stream(text, voice):
            if first is None:
                first = time.perf_counter() - t0
            chunks.append(np.asarray(chunk, dtype=np.float32).reshape(-1))
        elapsed = time.perf_counter() - t0
        if not chunks or first is None:
            die("stream produced no audio")
        audio = np.concatenate(chunks)
        if run == 2:
            sf.write(str(stream_path), audio, mod.SAMPLE_RATE, subtype="PCM_24")
        print(
            f"ttfa_run={run} ttfa_s={first:.2f} stream_s={elapsed:.2f} stream_audio_s={len(audio) / mod.SAMPLE_RATE:.2f}",
            flush=True,
        )


def speak_one(engine, mod, text, out, voice, tone, best, seed, steps):
    dest = abs_out(out)
    path = generate(engine, text, dest, voice, tone, best, seed, steps)
    if os.environ.get("WARM") == "1":
        path = generate(engine, text, dest, voice, tone, best, seed, steps)
    if os.environ.get("TTFA") == "1":
        time_stream(engine, mod, text, voice, tone, dest)
    print(f"wrote={path}", flush=True)


def speak_fixtures(engine, refs, outdir, voice, tone, best, seed, steps):
    outdir = Path(outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    failed = False
    for line in Path(refs).read_text().splitlines():
        if not line.strip():
            continue
        parts = line.split("\t")
        if len(parts) < 3:
            print(f"FAILED fixture: bad line: {line}", flush=True)
            failed = True
            continue
        uid, text = parts[0], "\t".join(parts[2:]).replace("\n", " ").strip()
        dest = abs_out(outdir / f"{uid}.wav")
        if dest.is_file() and dest.stat().st_size > 0:
            print(f"skip {uid}", flush=True)
            continue
        if not text:
            print(f"FAILED {uid}: there is no text to speak", flush=True)
            failed = True
            continue
        print(f"{uid}", flush=True)
        try:
            generate(engine, text, dest, voice, tone, best, seed, steps)
        except (Exception, SystemExit) as exc:
            failed = True
            detail = exc.args[0] if exc.args else exc
            print(f"FAILED {uid}: {detail}", flush=True)
    if failed:
        raise SystemExit(1)


def main():
    args = sys.argv[1:]
    if args == ["--check"]:
        settings()
        print("ok")
        return
    if args[:1] == ["--fixtures"]:
        if len(args) != 3:
            die(__doc__)
        if not Path(args[1]).is_file():
            die(f"no fixture file {args[1]}")
        text = None
    elif len(args) == 2:
        text = text_of(args[0])
    else:
        die(__doc__)
    voice, tone, best, seed, steps = settings()
    engine, mod, load_s = load_engine()
    kind = "mlx" if mod.__name__ == "caramel" else "pytorch"
    device = f" device={mod.DEV}" if kind == "pytorch" else ""
    print(f"engine={kind}{device} load_s={load_s:.2f}", flush=True)
    if text is None:
        speak_fixtures(engine, args[1], args[2], voice, tone, best, seed, steps)
        return
    speak_one(engine, mod, text, args[1], voice, tone, best, seed, steps)


if __name__ == "__main__":
    main()
