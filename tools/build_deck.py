#!/usr/bin/env python3
"""Turn the Anki package into the single read-only file the app ships with.

    python3 tools/build_deck.py ~/Downloads/9000_Spanish_sentences_-_difficulty_sorted_with_native_audio.apkg

Writes App/Resources/deck.sqlite. Cards keep their Anki note id, so rebuilding the deck
never disconnects the progress already saved on the phone.
"""
import html
import json
import re
import sqlite3
import sys
import tempfile
import zipfile
from pathlib import Path

OUTPUT = Path(__file__).resolve().parent.parent / "App/Resources/deck.sqlite"
CLOZE = re.compile(r"\{\{c\d+::(.*?)(?:::.*?)?\}\}")
FIELDS = ["english_id", "spanish_id", "english", "spanish", "word", "difficulty", "text", "audio", "words", "extra", "other"]


def clean(text):
    """Plain text: no HTML, no entities, single spaces."""
    text = html.unescape(re.sub(r"<[^>]+>", " ", text))
    return re.sub(r"\s+", " ", text).strip()


def marked_sentence(note):
    """The Spanish sentence with the word to recall wrapped in ⟦ ⟧.

    The card's own text is the source of truth: the separate sentence and word fields
    disagree with it (and with the recording) on a handful of cards.
    """
    if CLOZE.search(note["text"]):
        return clean(CLOZE.sub(r"⟦\1⟧", note["text"]))
    # Two notes have "." for a card, so in Anki they show a blank question. Rebuild them.
    sentence, word = clean(note["spanish"]), clean(note["word"])
    assert word in sentence, f"cannot rebuild {note}"
    return sentence.replace(word, f"⟦{word}⟧")


def read_cards(package):
    with tempfile.TemporaryDirectory() as folder:
        collection = sqlite3.connect(package.extract("collection.anki2", folder))
        rows = collection.execute(
            "SELECT n.id, n.flds, c.due FROM cards c JOIN notes n ON n.id = c.nid"
        ).fetchall()
        collection.close()

    member_named = {name: member for member, name in json.loads(package.read("media")).items()}
    cards = []
    for note_id, fields, due in rows:
        note = dict(zip(FIELDS, fields.split("\x1f"), strict=True))
        sound = re.fullmatch(r"\[sound:(.+)\]", note["audio"].strip()).group(1)
        cards.append({
            "id": note_id,
            "spanish": marked_sentence(note),
            "english": clean(note["english"]),
            "difficulty": int(note["difficulty"]),
            "stored_order": due,
            "mp3": package.read(member_named[sound]),
        })

    # Easiest first. The package's stored order starts part-way through the deck. Words too
    # rare for the author's frequency list all share the top rank, so shorter ones go first.
    cards.sort(key=lambda c: (c["difficulty"], len(c["spanish"].split()), c["stored_order"]))
    return cards


def check(cards):
    assert len(cards) == 9263, len(cards)
    assert len({c["id"] for c in cards}) == len(cards)
    for c in cards:
        text = c["spanish"] + c["english"]
        assert re.search(r"⟦[^⟦⟧]+⟧", c["spanish"]), c["spanish"]
        assert c["spanish"].count("⟦") == c["spanish"].count("⟧"), c["spanish"]
        assert not re.search(r"\{\{|\}\}|[<>\xa0]|&\w+;|&#|\[sound", text), text
        assert len(c["english"]) > 1 and text == text.strip(), text
        # An MP3 opens with either an ID3 tag or the 11 set bits of an MPEG frame header.
        assert c["mp3"][:3] == b"ID3" or (c["mp3"][0] == 0xFF and c["mp3"][1] >= 0xE0), c["id"]
        assert len(c["mp3"]) > 1000, c["id"]


def write(cards, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    # The app bundle is read-only on a real phone, so no write-ahead log may be needed to open it.
    db.executescript("""
        PRAGMA page_size = 1024;
        PRAGMA journal_mode = DELETE;
        CREATE TABLE card (
            id INTEGER PRIMARY KEY,
            position INTEGER NOT NULL UNIQUE,
            spanish TEXT NOT NULL,
            english TEXT NOT NULL,
            difficulty INTEGER NOT NULL
        );
        CREATE TABLE audio (card_id INTEGER PRIMARY KEY, mp3 BLOB NOT NULL);
    """)
    with db:
        for position, c in enumerate(cards):
            db.execute("INSERT INTO card VALUES (?, ?, ?, ?, ?)", (c["id"], position, c["spanish"], c["english"], c["difficulty"]))
            db.execute("INSERT INTO audio VALUES (?, ?)", (c["id"], c["mp3"]))
    assert db.execute("PRAGMA integrity_check").fetchone()[0] == "ok"
    db.close()


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    with zipfile.ZipFile(Path(sys.argv[1]).expanduser()) as package:
        cards = read_cards(package)
    check(cards)
    write(cards, OUTPUT)
    print(f"{len(cards):,} cards, {OUTPUT.stat().st_size / 1e6:.0f} MB -> {OUTPUT}")
