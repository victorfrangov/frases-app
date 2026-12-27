# Frases

A free iPhone app for learning Spanish from 9,263 real sentences, each one read aloud by a native speaker.

You see a sentence with one word missing, and its English translation. Think of the word, check it, and say how well
you knew it. Frases decides when to show it again. It works offline, with no account, no ads and no tracking.

**[Website](https://frases-site.vercel.app)** · **[Download Frases.ipa](https://github.com/victorfrangov/frases-app/releases/latest/download/Frases.ipa)**

<img src="docs/images/study.webp" width="200" alt="The study screen, with a Spanish sentence that has a word missing"> <img src="docs/images/answer.webp" width="200" alt="The answer, highlighted in yellow, above four buttons: Again, Hard, Good and Easy"> <img src="docs/images/browse.webp" width="200" alt="The list of all sentences, with the word each one teaches highlighted"> <img src="docs/images/stats.webp" width="200" alt="Charts of the sentences seen so far and the cards coming back">

## Put it on your iPhone

Frases isn't in the App Store. You sign it with your own Apple account (a free one works) and install it yourself.
Your iPhone needs iOS 26 or later.

**With the ready-made file.** Download [Frases.ipa](https://github.com/victorfrangov/frases-app/releases/latest/download/Frases.ipa),
then sign and install it with a tool made for that, such as [AltStore](https://altstore.io). You need a Mac or a PC to set
that up.

**With Xcode 27, on a Mac.** Get the code and the deck, then open the project:

    git clone https://github.com/victorfrangov/frases-app.git
    cd frases-app
    tools/get_deck.sh
    open Frases.xcodeproj

Click the Frases project at the top of the sidebar and choose your team under Signing & Capabilities. Then connect your
iPhone, pick it at the top of the window and press Run.

The first time, your iPhone asks you to turn on Developer Mode, under Settings > Privacy & Security, and to trust your own
account, under Settings > General > VPN & Device Management.

With a free Apple account the app stops opening after 7 days, until you install or refresh it again. With a paid
developer account it lasts a year. Installing it again keeps your progress. Deleting the app erases it.

## What you may do with it

The code is under the [MIT License](LICENSE), so you can use it, change it and share it.

The deck inside the app isn't covered by that license, because other people made it:

| Part | Made by | Terms |
| --- | --- | --- |
| 9,260 recordings | [arh](https://tatoeba.org/spa/user/profile/arh) on Tatoeba | [CC BY-NC-ND 3.0](https://creativecommons.org/licenses/by-nc-nd/3.0/) |
| 3 recordings | [marcelostockle](https://tatoeba.org/en/user/profile/marcelostockle) on Tatoeba | [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) |
| Sentences and translations | [Tatoeba](https://tatoeba.org) | [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/deed.en) |
| Choice and order of sentences | [9000 Spanish sentences](https://ankiweb.net/shared/info/1713698257) on AnkiWeb | Free to share with credit |

You can pass the app on for free with these credits. You can't sell it with the recordings inside.
The app shows the full terms under Settings > Licenses, and they're in [Licenses.md](App/Resources/Licenses.md).

## Where things are

- `Core/` – everything that isn't a screen: the review schedule, the daily queue, saved progress, search. Has the tests.
- `App/` – the screens, in SwiftUI.
- `App/Resources/deck.sqlite` – the cards and recordings. It's too big for git, so `tools/get_deck.sh` downloads it.
- `Config/Signing.xcconfig` – the app id, and how to set your team without editing the project.
- `docs/images/` – the pictures in this README.
- On the phone, progress is one file, `Library/Application Support/progress.sqlite`, separate from the deck.

## Tools

- `tools/build_ipa.sh` makes your own unsigned `build/Frases.ipa`.
- `tools/install.sh <id>` builds, signs and installs from the command line. Find the id with `xcrun devicectl list devices`,
  and put `DEVELOPMENT_TEAM = <your team id>` in `Config/Local.xcconfig` first.
- `tools/build_deck.py <path to the .apkg>` makes the deck from the original
  [Anki package](https://ankiweb.net/shared/info/1713698257).

## How it differs from the original deck

- Cards run from most to least common vocabulary. The package's own order starts part-way through.
- Two cards that Anki shows blank ("Lo vi en YouTube." and "Esto costará 30 €.") are repaired.
- Scheduling is FSRS-6 with Anki's default steps. Days turn over at 4 a.m.

## Tests

    cd Core && swift test

`FSRSTests` replays 4,800 reviews recorded from py-fsrs, the reference scheduler, by `tools/record_fsrs_reviews.py`.
