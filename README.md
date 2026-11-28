# Taste

Taste is a private reference library for the Mac. Keep the sites, pictures, clips, fonts, code, repositories, skills and bare names that shape your design taste. Find one again from a detail you remember, and share only the references you choose. The [strategy](STRATEGY.md) holds the agreed vision, and the [Workshop handoff](docs/workshop-handoff.md) holds the look.

## What it does

- **Save without sorting.** Paste links, code or text, or drop files anywhere in the window. Choose files opens the Mac file picker. Use File → Save a Reference by Name to keep only a name. To capture a page from your browser, press <kbd>⌃</kbd><kbd>⇧</kbd><kbd>S</kbd> in Arc, Chrome, Brave or Firefox with the Save to Taste add-on. Taste asks for no folder, label or reason. A bare name is kept as typed and never turned into a guessed source.
- **Dated evidence.** A saved site keeps its link first. Then it gets a picture of the visible screen, a whole-page picture of up to 16,000 px, and the scroll stills that make up that picture. An incomplete page says where it ended. A page you paste is captured by Taste itself in a hidden browser view. A page saved from a browser is captured by the add-on.
- **Page assets.** After a site save, you can pick individual pictures, graphics, videos and fonts the page listed. Only the picked ones are kept, each as its own reference linked to the page.
- **Live cards.** A Library card shows what it holds: a saved clip, GIF or animated SVG plays right in the card, a saved HTML page draws with its own CSS motion, a font sets its own name, and code shows its opening lines. Only cards on screen play. With Reduce Motion on, a moving card holds a still with a play control.
- **Find again.** Search reads titles, descriptions, your notes, craft labels, sources, pasted text and file names, and says why each result matched. Filter pills combine: kind pills widen the list, while detail and craft-label pills narrow it.
- **Craft labels.** With labels on, add-on saves can get words from the [craft vocabulary](docs/craft-vocabulary.md). Manual saves never ask Claude automatically. Ask for craft words from a saved reference if you want them. Only vocabulary words are kept, and a word you remove never comes back. Each label opens its word in the Guide, and a word’s Guide page lists your saves that carry it. A reference marked Keep off Claude is never sent. Labels run through the `claude` command on this Mac, with a daily limit you set in Settings.
- **Guide.** Beside Library, the Guide explains all 136 craft words in 15 areas. Each word has a plain meaning, what to look for, an effect to check, a source and an example you can try. Search finds a word from what you noticed, and you can browse by area, by lens or A to Z. The words come from the same [craft vocabulary](docs/craft-vocabulary.md) the labels use.
- **Share only what you chose.** Review share shows exactly what the recipient gets. It starts as text and a link. A copy goes only when you pick that copy and confirm you have permission to pass it on. Prepare writes the text and the chosen copies to a new folder. Nothing is sent from Taste.

The library is plain files in `~/Library/Application Support/Taste`. Each reference has its own folder holding the original, its captures and a `reference.json`. Export and Restore in Settings keep a full backup with a checksum for every file.

## Build and run

Taste builds with the Xcode Command Line Tools alone and needs macOS 14 or later.

```sh
./scripts/build-app.sh     # builds build/Taste.app (signed ad hoc, no signing identity)
open build/Taste.app
./scripts/test.sh          # the core tests
```

For a check run against a disposable library, set `TASTE_HOME` to an empty folder. `TASTE_DEV=1` opens check-only routes on the loopback port: the interface in a normal browser at `http://127.0.0.1:47811/ui/`, and window photographs. `TASTE_CLAUDE` names a stand-in for the `claude` command, so checks spend nothing.

## The browser add-on

The add-on source lives in [`extension/`](extension/). In Taste, choose File › Show Browser Add-on in Finder to find the two packages. The add-on talks only to Taste on this Mac (`127.0.0.1:47811`), and Taste accepts only add-on origins on that port.

- **Arc, Chrome and Brave:** open the extensions page, turn on Developer mode, choose Load unpacked, and pick **Save to Taste add-on**.
- **Firefox:** open `about:debugging`, choose This Firefox, then Load Temporary Add-on, and pick `manifest.json` in **Save to Taste add-on for Firefox**. A temporary add-on lasts until Firefox quits. Keeping it installed needs a signed build.

Then press <kbd>⌃</kbd><kbd>⇧</kbd><kbd>S</kbd> (Control, not Command) on any page, or click the add-on's button. The badge reads OK when the whole page is kept, and ! when only part of it is.

## Checks

[docs/testing.md](docs/testing.md) lists the automated tests, the browser add-on check in throwaway profiles, and the checks that need a person.
