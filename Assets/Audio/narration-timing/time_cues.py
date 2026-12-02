"""Times a narration's 15 subtitle cues (StoryNarration.Recording.starts) from its recording.

Each cue starts where the voice starts its sentence: whisper.cpp's words say which word opens each cue (matched to
the text with difflib), and the end of ffmpeg's pause just before that word is the start. Checked on the English
take against its hand-measured times: all 15 within 0.01 s.

Needs: brew install whisper-cpp ffmpeg, and a multilingual model (ggml-base.bin, from
https://huggingface.co/ggerganov/whisper.cpp). From the repository's root, for Persian (fa) say:

    ffmpeg -i Assets/Audio/story_narration_fa.mp3 -ar 16000 -ac 1 /tmp/fa.wav
    whisper-cli -m ggml-base.bin -f /tmp/fa.wav -l fa -ml 1 -sow -oj -of /tmp/fa
    python3 Assets/Audio/narration-timing/time_cues.py Assets/Audio/story_narration_fa.mp3 /tmp/fa.json fa

It prints the 15 starts, and how each cue's first word was heard: check any marked "(later word)" or "(no pause)".
The cues' text is read from the string catalog, in the order of StoryNarration.lines (cue_keys.json here).
"""

import difflib, json, re, subprocess, sys, unicodedata

def norm(word):
    word = unicodedata.normalize("NFKC", word).lower().replace("‌", "")
    return re.sub(r"[^\w]", "", word)

def pauses(path, noise=-34, minimum=0.1):
    out = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af",
                          f"silencedetect=noise={noise}dB:d={minimum}", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    s = [float(x) for x in re.findall(r"silence_start: ([\d.]+)", out)]
    e = [float(x) for x in re.findall(r"silence_end: ([\d.]+)", out)]
    return list(zip(s, e))

def main(audio, whisper_json, cues):
    heard = [(seg["offsets"]["from"] / 1000, norm(seg["text"])) for seg in json.load(open(whisper_json))["transcription"]]
    heard = [(t, w) for t, w in heard if w]
    text_words, cue_first = [], []
    for cue in cues:
        cue_first.append(len(text_words))
        text_words += [w for w in (norm(x) for x in cue.split()) if w]
    matcher = difflib.SequenceMatcher(a=text_words, b=[w for _, w in heard], autojunk=False)
    mapping = {}
    for a, b, size in matcher.get_matching_blocks():
        for k in range(size):
            mapping[a + k] = b + k
    gaps = pauses(audio)
    starts, report = [], []
    for index, first in enumerate(cue_first):
        if index == 0:
            starts.append(0.0)
            continue
        # The first word heard of this cue (or the nearest matched word after it, minus nothing).
        probe = first
        while probe not in mapping and probe < first + 3:
            probe += 1
        if probe not in mapping:
            starts.append(None)
            report.append(f"cue {index + 1}: no word matched")
            continue
        word_time = heard[mapping[probe]][0]
        near = [e for s, e in gaps if word_time - 0.7 <= e <= word_time + 0.15]
        start = max(near) if near else word_time - 0.05
        starts.append(round(start, 2))
        report.append(f"cue {index + 1}: '{text_words[first]}' heard '{heard[mapping[probe]][1]}' at {word_time:.2f}"
                      f"{'' if probe == first else ' (later word)'} -> {start:.2f}{'' if near else ' (no pause)'}")
    return starts, report, matcher.ratio()

if __name__ == "__main__":
    import os
    here = os.path.dirname(os.path.abspath(__file__))
    audio, whisper_json, lang = sys.argv[1:4]
    catalog = os.path.join(here, "../../../Sources/Macrowavers/Resources/Localizable.xcstrings")
    english = os.path.join(here, "cue_keys.json")
    cat = json.load(open(catalog, encoding="utf-8"))["strings"]
    keys = json.load(open(english, encoding="utf-8"))
    cues = keys if lang == "en" else [cat[k]["localizations"][lang]["stringUnit"]["value"] for k in keys]
    starts, report, ratio = main(audio, whisper_json, cues)
    print(json.dumps({"starts": starts, "match": round(ratio, 2)}))
    print("\n".join(report))
